CPUS ?= 2
MEMORY ?= 4G
DISK_SIZE ?= 20G
HTTP_PORT ?= 8080
PROVISION ?= false
# Downloads are mise tasks (see mise.toml)
MISE ?= mise
NEED_MISE = command -v $(MISE) >/dev/null || { echo "mise is missing; install it with: brew install mise" >&2; exit 1; }

HYPERKIT := build/hyperkit
VPNKIT := build/vpnkit

# make bootstrap installs CFEngine Community's package in the guest and checks the download.
# To change it, override all three.
CFENGINE_VERSION ?= 3.27.3
CFENGINE_URL ?= https://cfengine-package-repos.s3.amazonaws.com/community_binaries/Community-$(CFENGINE_VERSION)/agent_ubuntu26_x86_64/cfengine-community_$(CFENGINE_VERSION)-1.ubuntu26_amd64.deb
CFENGINE_SHA256 ?= f3b2c7b4c05f2ae97164c68981348ee5cb484bf57f2bfab587837512c7117a1a

IMAGE_BASE_URL ?= https://cloud-images.ubuntu.com/releases/26.04/release
IMAGE_NAME := ubuntu-26.04-server-cloudimg-amd64.img
IMAGE ?= images/$(IMAGE_NAME)
KERNEL := images/ubuntu-26.04-server-cloudimg-amd64-vmlinuz-generic
INITRD := images/ubuntu-26.04-server-cloudimg-amd64-initrd-generic

VM_DIR := .vm
DISK := $(VM_DIR)/disk.raw
SEED := $(VM_DIR)/seed.iso
KEY := $(VM_DIR)/id_ed25519
PID := $(VM_DIR)/hyperkit.pid
VPNKIT_PID := $(VM_DIR)/vpnkit.pid
TUNNEL_PID := $(VM_DIR)/tunnel.pid
CONSOLE := $(VM_DIR)/console.log
VPNKIT_LOG := $(VM_DIR)/vpnkit.log
# VPNKit listens on this socket for the guest's network card. Both sockets are relative paths
# because a Unix socket path can't be longer than about 100 characters.
ETHERNET := $(VM_DIR)/ethernet.sock
# HyperKit's virtio-sock device creates a socket here for each guest port it forwards.
# 0x16 is port 22, where Ubuntu's systemd starts an SSH listener on the vsock.
VSOCK := $(VM_DIR)/vsock
SSH_SOCK := $(VSOCK)/guest.00000016

# The UUID decides the guest's MAC address.
UUID := e84591b5-96df-4211-8326-940db096f981

# The guest has no address on your network, so SSH goes through the vsock socket with nc.
SSH_OPTS := -i $(KEY) -o ProxyCommand='nc -U $(SSH_SOCK)' -o IdentitiesOnly=yes \
	-o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
SSH := ssh $(SSH_OPTS) ubuntu@guest
# where cfengine/ is copied to in the guest
CF_DIR := /home/ubuntu/cfengine

# The braces matter: without them, `! $(call alive,...)` negates only the first test.
alive = { test -s $(1) && kill -0 "$$(cat $(1))"; } 2>/dev/null
RUNNING := $(call alive,$(PID))
# Ask a process to exit, and force it to if it hasn't after 10 seconds.
stop = if $(call alive,$(1)); then \
		kill "$$(cat $(1))"; \
		for i in $$(seq 1 10); do $(call alive,$(1)) || break; sleep 1; done; \
		if $(call alive,$(1)); then kill -9 "$$(cat $(1))"; fi; \
	fi

.DELETE_ON_ERROR:
.PHONY: compile fetch image doctor up start bootstrap sync provision verify url ssh status halt reload destroy purge

# Compile the programs, or prepare the VM's disk and seed, without starting anything.
compile: $(HYPERKIT) $(VPNKIT)

image: $(KERNEL) $(INITRD) $(DISK) $(SEED)

# Download Ubuntu without preparing a disk.
fetch: $(IMAGE) $(KERNEL) $(INITRD)

doctor:
	@HTTP_PORT=$(HTTP_PORT) scripts/doctor

up: start
	@if [ "$(PROVISION)" = true ]; then $(MAKE) provision; fi

start: compile image
	@if $(RUNNING); then \
		echo "VM is already running."; \
	else \
		echo "Starting VPNKit and HyperKit."; \
		$(call stop,$(VPNKIT_PID)); \
		rm -rf $(PID) $(ETHERNET) $(VSOCK); \
		mkdir -p $(VSOCK); \
		touch $(CONSOLE); \
		$(VPNKIT) --ethernet $(ETHERNET) >$(VPNKIT_LOG) 2>&1 </dev/null & echo $$! > $(VPNKIT_PID); \
		for i in $$(seq 1 20); do [ -S $(ETHERNET) ] && break; sleep 1; done; \
		[ -S $(ETHERNET) ] || { echo "VPNKit did not start; see $(VPNKIT_LOG)" >&2; exit 1; }; \
		script -q $(CONSOLE) $(HYPERKIT) -A -c $(CPUS) -m $(MEMORY) -U $(UUID) -F $(PID) \
			-s 0:0,hostbridge -s 31,lpc -l com1,stdio \
			-s 2:0,virtio-vpnkit,path=$(ETHERNET) \
			-s 3,virtio-blk,$(DISK) -s 4,ahci-cd,$(SEED) \
			-s 5,virtio-sock,guest_cid=3,path=$(VSOCK),guest_forwards=22 \
			-f kexec,$(KERNEL),$(INITRD),"root=LABEL=cloudimg-rootfs ro console=ttyS0 tsc=reliable" \
			</dev/null >/dev/null 2>&1 & \
	fi
	@echo "Waiting for SSH..."
	@for i in $$(seq 1 90); do \
		$(SSH) true 2>/dev/null && break; \
		if [ "$$i" = 90 ]; then echo "SSH did not come up; see $(CONSOLE)" >&2; exit 1; fi; \
		sleep 2; \
	done
	@echo "Waiting for cloud-init..."
	@$(SSH) cloud-init status --wait >/dev/null
	@if ! $(call alive,$(TUNNEL_PID)); then \
		echo "Forwarding localhost:$(HTTP_PORT) to the guest's port 80."; \
		ssh $(SSH_OPTS) -o ExitOnForwardFailure=yes -N -L 127.0.0.1:$(HTTP_PORT):127.0.0.1:80 ubuntu@guest \
			</dev/null >$(VM_DIR)/tunnel.log 2>&1 & echo $$! > $(TUNNEL_PID); \
		sleep 2; \
		$(call alive,$(TUNNEL_PID)) || { echo "Could not forward port $(HTTP_PORT); is it in use?" >&2; exit 1; }; \
	fi

# Install CFEngine in the guest. Safe to run again.
bootstrap:
	$(SSH) "sudo bash -s -- '$(CFENGINE_VERSION)' '$(CFENGINE_URL)' '$(CFENGINE_SHA256)'" <scripts/install-cfengine.sh

# Copy cfengine/ and the shared code in ../../provision/cfengine/ into the guest, removing files you've removed here
sync:
	rsync -rt --delete --exclude=.DS_Store -e "ssh $(SSH_OPTS)" cfengine/ ../../provision/cfengine/ ubuntu@guest:$(CF_DIR)/

# In the guest: copy the synced policy into place, then run cf-agent (see scripts/apply.sh)
provision: bootstrap sync
	$(SSH) "sudo bash -s -- '$(CF_DIR)'" <scripts/apply.sh

verify:
	curl --include --fail --max-time 10 http://localhost:$(HTTP_PORT)

url:
	@echo http://localhost:$(HTTP_PORT)

ssh:
	$(SSH) -t

status:
	@if $(RUNNING); then \
		echo "running (hyperkit pid $$(cat $(PID))), http://localhost:$(HTTP_PORT)"; \
		$(call alive,$(VPNKIT_PID)) && echo "VPNKit running (pid $$(cat $(VPNKIT_PID)))" || echo "VPNKit NOT running"; \
		$(call alive,$(TUNNEL_PID)) && echo "port forward running (pid $$(cat $(TUNNEL_PID)))" || echo "port forward NOT running"; \
	elif [ -f $(DISK) ]; then \
		echo "stopped"; \
	else \
		echo "not created"; \
	fi

halt:
	@if $(RUNNING); then \
		$(SSH) sudo poweroff >/dev/null 2>&1 || true; \
		for i in $$(seq 1 60); do $(RUNNING) || break; sleep 1; done; \
		if $(RUNNING); then echo "Guest did not shut down; stopping HyperKit." >&2; fi; \
		$(call stop,$(PID)); \
	fi
	@$(call stop,$(TUNNEL_PID))
	@$(call stop,$(VPNKIT_PID))

reload:
	@$(MAKE) halt
	@$(MAKE) up

destroy:
	@$(call stop,$(PID))
	@$(call stop,$(TUNNEL_PID))
	@$(call stop,$(VPNKIT_PID))
	rm -rf $(VM_DIR)

# HyperKit isn't in Homebrew, so build it. ../../compile/Makefile pins the commit; override it
# with HYPERKIT_REF=... on the make command line.
$(HYPERKIT):
	$(MAKE) --no-print-directory -C ../../compile hyperkit OUT_DIR=$(CURDIR)/build

# VPNKit isn't in Homebrew and doesn't publish binaries, so build it. The first build installs
# an OCaml compiler and libraries into build/opam, which takes several minutes. Override the
# pinned commit with VPNKIT_REF=...
$(VPNKIT):
	$(MAKE) --no-print-directory -C ../../compile vpnkit OUT_DIR=$(CURDIR)/build

$(IMAGE):
	@$(NEED_MISE)
	URL=$(IMAGE_BASE_URL)/$(IMAGE_NAME) DEST=$@ $(MISE) run download

# HyperKit boots the kernel directly, so it needs them as separate files.
$(KERNEL) $(INITRD):
	@$(NEED_MISE)
	URL=$(IMAGE_BASE_URL)/unpacked/$(notdir $@) DEST=$@ $(MISE) run download

# Ubuntu publishes qcow2, and HyperKit only reads raw disks. The guest grows its filesystem
# into the extra space on first boot.
# The | keeps a newer image, such as one downloaded again, from replacing the VM's disk.
$(DISK): | $(IMAGE)
	mkdir -p $(VM_DIR)
	qemu-img convert -O raw $(IMAGE) $@
	qemu-img resize -f raw -q $@ $(DISK_SIZE)

$(KEY):
	mkdir -p $(VM_DIR)
	ssh-keygen -q -t ed25519 -N '' -C hyperkit-vpnkit-cfengine-example -f $@

$(SEED): cloud-init/user-data cloud-init/meta-data | $(KEY)
	mkdir -p $(VM_DIR)/seed
	sed -e "s|@SSH_KEY@|$$(cat $(KEY).pub)|" cloud-init/user-data > $(VM_DIR)/seed/user-data
	cp cloud-init/meta-data $(VM_DIR)/seed/meta-data
	hdiutil makehybrid -quiet -ov -iso -joliet -default-volume-name cidata -o $@ $(VM_DIR)/seed

purge:
	rm -rf images build
