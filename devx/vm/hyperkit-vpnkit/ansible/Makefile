CPUS ?= 2
MEMORY ?= 4G
DISK_SIZE ?= 20G
HTTP_PORT ?= 8080
PROVISION ?= false

HYPERKIT_REPO ?= https://github.com/moby/hyperkit.git
HYPERKIT_REF ?= 3cb0d5475244761c61e6fd4a562702c26b46f846
HYPERKIT_SRC := build/hyperkit-src
HYPERKIT := build/hyperkit

VPNKIT_REPO ?= https://github.com/moby/vpnkit.git
VPNKIT_REF ?= 42340d105737658de198210f3fac377ff56c7256
VPNKIT_SRC := build/vpnkit-src
VPNKIT := build/vpnkit
# vpnkit is built with OCaml. opam keeps its compiler and libraries in build/, not in your home.
OPAMROOT := $(CURDIR)/build/opam
OPAM_INIT_FLAGS ?= --disable-sandboxing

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
# vpnkit listens on this socket for the guest's network card. Both sockets are relative paths
# because a Unix socket path can't be longer than about 100 characters.
ETHERNET := $(VM_DIR)/ethernet.sock
# HyperKit's virtio-sock device creates a socket here for each guest port it forwards.
# 0x16 is port 22, where Ubuntu's systemd starts an SSH listener on the vsock.
VSOCK := $(VM_DIR)/vsock
SSH_SOCK := $(VSOCK)/guest.00000016

# The UUID decides the guest's MAC address.
UUID := 6a1e2f4c-0b3d-4a5e-8c7f-1d2e3f405162

# The guest has no address on your network, so SSH goes through the vsock socket with nc.
SSH_OPTS := -i $(KEY) -o ProxyCommand='nc -U $(SSH_SOCK)' -o IdentitiesOnly=yes \
	-o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
SSH := ssh $(SSH_OPTS) ubuntu@guest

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
.PHONY: up start provision verify url ssh status halt reload destroy purge

up: start
	@if [ "$(PROVISION)" = true ]; then $(MAKE) provision; fi

start: $(HYPERKIT) $(VPNKIT) $(KERNEL) $(INITRD) $(DISK) $(SEED)
	@if $(RUNNING); then \
		echo "VM is already running."; \
	else \
		echo "Starting vpnkit and HyperKit."; \
		$(call stop,$(VPNKIT_PID)); \
		rm -rf $(PID) $(ETHERNET) $(VSOCK); \
		mkdir -p $(VSOCK); \
		touch $(CONSOLE); \
		$(VPNKIT) --ethernet $(ETHERNET) >$(VPNKIT_LOG) 2>&1 </dev/null & echo $$! > $(VPNKIT_PID); \
		for i in $$(seq 1 20); do [ -S $(ETHERNET) ] && break; sleep 1; done; \
		[ -S $(ETHERNET) ] || { echo "vpnkit did not start; see $(VPNKIT_LOG)" >&2; exit 1; }; \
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

provision:
	ansible-playbook playbook.yaml

verify:
	curl --include --fail --max-time 10 http://localhost:$(HTTP_PORT)

url:
	@echo http://localhost:$(HTTP_PORT)

ssh:
	$(SSH) -t

status:
	@if $(RUNNING); then \
		echo "running (hyperkit pid $$(cat $(PID))), http://localhost:$(HTTP_PORT)"; \
		$(call alive,$(VPNKIT_PID)) && echo "vpnkit running (pid $$(cat $(VPNKIT_PID)))" || echo "vpnkit NOT running"; \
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

# HyperKit isn't in Homebrew, so build it. Its own build signs it with the hypervisor
# entitlement. -w because current clang rejects the old code's warnings.
$(HYPERKIT):
	@test "$$(uname -m)" = x86_64 || { echo "HyperKit only runs on Intel Macs." >&2; exit 1; }
	mkdir -p build
	test -d $(HYPERKIT_SRC) || git clone -q $(HYPERKIT_REPO) $(HYPERKIT_SRC)
	git -C $(HYPERKIT_SRC) checkout -q $(HYPERKIT_REF)
	$(MAKE) -C $(HYPERKIT_SRC) clean >/dev/null
	$(MAKE) -C $(HYPERKIT_SRC) CFLAGS_WARN=-w
	cp $(HYPERKIT_SRC)/build/hyperkit $@

# vpnkit isn't in Homebrew and doesn't publish binaries, so build it. This installs an OCaml
# compiler and libraries into build/opam, which takes several minutes the first time.
$(VPNKIT):
	@command -v opam >/dev/null || { echo "opam is missing; install it with: brew install opam" >&2; exit 1; }
	mkdir -p build
	test -d $(VPNKIT_SRC) || git clone -q $(VPNKIT_REPO) $(VPNKIT_SRC)
	git -C $(VPNKIT_SRC) checkout -q $(VPNKIT_REF)
	cd $(VPNKIT_SRC) && \
	export OPAMROOT=$(OPAMROOT) OPAMYES=1 OPAMCOLOR=never && \
	{ test -d $(OPAMROOT) || opam init --bare --no-setup $(OPAM_INIT_FLAGS); } && \
	{ test -d _opam || opam switch create ./ ocaml-base-compiler.4.14.3 --no-install; } && \
	eval "$$(opam env --switch=./ --set-switch)" && \
	{ opam repo list | grep -q archive-without-constraint || \
		opam repo add archive-without-constraint git+https://github.com/tarides/moby-vpnkit-opam-repository-archive#remove-dune-upper-constraint; } && \
	opam pin add vpnkit . --kind=path --no-action && \
	opam install vpnkit --deps-only && \
	dune build --profile release @install
	cp $(VPNKIT_SRC)/_build/install/default/bin/vpnkit $@

$(IMAGE):
	mkdir -p $(dir $@)
	curl -fL --progress-bar -o $@ $(IMAGE_BASE_URL)/$(IMAGE_NAME)
	curl -fsSL $(IMAGE_BASE_URL)/SHA256SUMS | grep ' \*$(IMAGE_NAME)$$' | sed 's| \*.*|  $@|' | shasum -a 256 -c

# HyperKit boots the kernel directly, so it needs them as separate files.
$(KERNEL) $(INITRD):
	mkdir -p $(dir $@)
	curl -fL --progress-bar -o $@ $(IMAGE_BASE_URL)/unpacked/$(notdir $@)
	curl -fsSL $(IMAGE_BASE_URL)/unpacked/SHA256SUMS | grep ' \*$(notdir $@)$$' | sed 's| \*.*|  $@|' | shasum -a 256 -c

# Ubuntu publishes qcow2, and HyperKit only reads raw disks. The guest grows its filesystem
# into the extra space on first boot.
$(DISK): $(IMAGE)
	mkdir -p $(VM_DIR)
	qemu-img convert -O raw $< $@
	qemu-img resize -f raw -q $@ $(DISK_SIZE)

$(KEY):
	mkdir -p $(VM_DIR)
	ssh-keygen -q -t ed25519 -N '' -C hyperkit-vpnkit-example -f $@

$(SEED): cloud-init/user-data cloud-init/meta-data | $(KEY)
	mkdir -p $(VM_DIR)/seed
	sed -e "s|@SSH_KEY@|$$(cat $(KEY).pub)|" cloud-init/user-data > $(VM_DIR)/seed/user-data
	cp cloud-init/meta-data $(VM_DIR)/seed/meta-data
	hdiutil makehybrid -quiet -ov -iso -joliet -default-volume-name cidata -o $@ $(VM_DIR)/seed

purge:
	rm -rf images build
