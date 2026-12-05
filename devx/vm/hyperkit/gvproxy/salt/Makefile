CPUS ?= 2
MEMORY ?= 4G
DISK_SIZE ?= 20G
HTTP_PORT ?= 8080
SSH_PORT ?= 2222
PROVISION ?= false
# Downloads are mise tasks (see mise.toml)
MISE ?= mise
NEED_MISE = command -v $(MISE) >/dev/null || { echo "mise is missing; install it with: brew install mise" >&2; exit 1; }

HYPERKIT := build/hyperkit
GVPROXY := build/gvproxy

# make bootstrap installs this Salt package in the guest and checks the download. It's
# the one with salt-call; there's no master or minion daemon. To change it, override all three.
SALT_VERSION ?= 3008.6
SALT_URL ?= https://packages.broadcom.com/artifactory/saltproject-deb/pool/salt-common_$(SALT_VERSION)_amd64.deb
SALT_SHA256 ?= f7afcb0b8d8858fbba9fa7418df8b47a2f701ee2c9adbccda4ba4951d551966e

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
CONSOLE := $(VM_DIR)/console.log
NET_PID := $(VM_DIR)/gvproxy.pid
NET_LOG := $(VM_DIR)/gvproxy.log
# HyperKit's network card connects to this socket, and gvproxy's API listens on the other.
ETHERNET := $(VM_DIR)/net.sock
NET_API := $(VM_DIR)/api.sock

# The VM's own UUID.
UUID := 3e6df902-07fd-468f-959e-0e5353eb5655
# gvproxy knows this network card UUID. It gives the card the MAC address that has the DHCP
# lease for GUEST_IP, which is where it forwards 127.0.0.1:$(SSH_PORT).
NIC_UUID := c3d68012-0208-11ea-9fd7-f2189899ab08
GUEST_IP := 192.168.127.2

SSH_OPTS := -i $(KEY) -p $(SSH_PORT) -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
	-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
SSH := ssh $(SSH_OPTS) ubuntu@127.0.0.1
# where salt/ and the formulas are copied to in the guest
SALT_DIR := /home/ubuntu/salt
# salt-call --local applies the states without a Salt master: top.sls in SALT_DIR says which.
APPLY = sudo salt-call --local --file-root=$(SALT_DIR) \
	--pillar-root=$(SALT_DIR)/pillar state.apply

# The braces matter: without them, `! $(call alive,...)` negates only the first test.
alive = { test -s $(1) && kill -0 "$$(cat $(1))"; } 2>/dev/null
RUNNING := $(call alive,$(PID))
# Ask HyperKit to exit, and force it to if it hasn't after 10 seconds.
STOP_VM := if $(RUNNING); then \
		kill "$$(cat $(PID))"; \
		for i in $$(seq 1 10); do $(RUNNING) || break; sleep 1; done; \
		if $(RUNNING); then kill -9 "$$(cat $(PID))"; fi; \
	fi
# gvproxy keeps no state, and in testing it didn't exit on SIGTERM while listening for a
# VPNKit network card, so stop it with SIGKILL.
STOP_NET := if $(call alive,$(NET_PID)); then kill -9 "$$(cat $(NET_PID))"; wait 2>/dev/null; fi; rm -f $(NET_PID)

.DELETE_ON_ERROR:
.PHONY: compile fetch image doctor up start bootstrap sync provision verify url ssh status halt reload destroy purge

# Compile and download the programs, or prepare the VM's disk and seed, without starting.
compile: $(HYPERKIT) $(GVPROXY)

image: $(KERNEL) $(INITRD) $(DISK) $(SEED)

# Download Ubuntu without preparing a disk.
fetch: $(IMAGE) $(KERNEL) $(INITRD)

doctor:
	@HTTP_PORT=$(HTTP_PORT) SSH_PORT=$(SSH_PORT) scripts/doctor

up: start
	@if [ "$(PROVISION)" = true ]; then $(MAKE) provision; fi

# gvproxy takes its sockets as URLs, which need absolute paths, and macOS limits a socket's
# path to 103 characters.
start: compile image
	@if $(RUNNING); then \
		echo "VM is already running."; \
	else \
		sock="$(CURDIR)/$(ETHERNET)"; \
		if [ $${#sock} -gt 103 ]; then \
			echo "Socket path is too long, move this folder somewhere shorter: $$sock" >&2; exit 1; \
		fi; \
		echo "Starting gvproxy and HyperKit."; \
		$(STOP_NET); \
		rm -f $(PID) $(ETHERNET) $(NET_API); \
		touch $(CONSOLE); \
		$(GVPROXY) -listen-vpnkit "unix://$$sock" -listen "unix://$(CURDIR)/$(NET_API)" \
			-ssh-port $(SSH_PORT) -pid-file $(NET_PID) </dev/null >$(NET_LOG) 2>&1 & \
		for i in $$(seq 1 50); do [ -S $(ETHERNET) ] && [ -S $(NET_API) ] && break; sleep 0.2; done; \
		[ -S $(ETHERNET) ] && [ -S $(NET_API) ] || \
			{ echo "gvproxy did not start; see $(NET_LOG)" >&2; exit 1; }; \
		curl -fsS --unix-socket $(NET_API) http://gvproxy/services/forwarder/expose -X POST \
			-d '{"local":"127.0.0.1:$(HTTP_PORT)","remote":"$(GUEST_IP):80"}' || \
			{ echo "Could not forward port $(HTTP_PORT); is it in use?" >&2; $(STOP_NET); exit 1; }; \
		script -q $(CONSOLE) $(HYPERKIT) -A -c $(CPUS) -m $(MEMORY) -U $(UUID) -F $(PID) \
			-s 0:0,hostbridge -s 31,lpc -l com1,stdio \
			-s 2:0,virtio-vpnkit,path=$(ETHERNET),uuid=$(NIC_UUID) \
			-s 3,virtio-blk,$(DISK) -s 4,ahci-cd,$(SEED) \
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

# Install Salt in the guest. Safe to run again.
bootstrap:
	$(SSH) "sudo bash -s -- '$(SALT_VERSION)' '$(SALT_URL)' '$(SALT_SHA256)'" <scripts/install-salt.sh

# Copy salt/ and the shared formulas in ../../provision/salt/formulas/ into the guest, through
# gvproxy's SSH port, removing files you've removed here
sync:
	rsync -rt --delete --exclude=.DS_Store -e "ssh $(SSH_OPTS)" salt/ ../../provision/salt/formulas/ ubuntu@127.0.0.1:$(SALT_DIR)/

provision: bootstrap sync
	$(SSH) '$(APPLY)'

verify:
	curl --include --fail --max-time 10 http://localhost:$(HTTP_PORT)

url:
	@echo http://localhost:$(HTTP_PORT)

ssh:
	$(SSH) -t

status:
	@if $(RUNNING); then \
		echo "running (hyperkit pid $$(cat $(PID))), http://localhost:$(HTTP_PORT), SSH on port $(SSH_PORT)"; \
		$(call alive,$(NET_PID)) && echo "gvproxy running (pid $$(cat $(NET_PID)))" || echo "gvproxy NOT running"; \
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
		$(STOP_VM); \
	fi
	@$(STOP_NET)

reload:
	@$(MAKE) halt
	@$(MAKE) up

destroy:
	@$(STOP_VM)
	@$(STOP_NET)
	rm -rf $(VM_DIR)

# HyperKit isn't in Homebrew, so build it. ../../compile/mise.toml pins the commit; override
# it with HYPERKIT_REF=...
$(HYPERKIT):
	$(MAKE) --no-print-directory -C ../../compile hyperkit OUT_DIR=$(CURDIR)/build

# gvproxy publishes binaries. Override the release with GVPROXY_VERSION=...
$(GVPROXY):
	$(MAKE) --no-print-directory -C ../../compile gvproxy OUT_DIR=$(CURDIR)/build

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
	ssh-keygen -q -t ed25519 -N '' -C hyperkit-gvproxy-salt-example -f $@

$(SEED): cloud-init/user-data cloud-init/meta-data | $(KEY)
	mkdir -p $(VM_DIR)/seed
	sed -e "s|@SSH_KEY@|$$(cat $(KEY).pub)|" cloud-init/user-data > $(VM_DIR)/seed/user-data
	cp cloud-init/meta-data $(VM_DIR)/seed/meta-data
	hdiutil makehybrid -quiet -ov -iso -joliet -default-volume-name cidata -o $@ $(VM_DIR)/seed

purge:
	rm -rf images build
