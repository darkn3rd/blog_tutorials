SSH_PORT ?= 2222
CPUS ?= 2
# vfkit takes memory in MiB.
MEMORY ?= 4096
DISK_SIZE ?= 20G
# Name for this VM in the benchmark results, and the llama.cpp release to build.
LABEL ?= vfkit
LLAMA_REF ?= master

# Fedora, like the other macOS projects, so the guests only differ in the VM tool.
FEDORA_RELEASE ?= 45
FEDORA_BUILD ?= 1.4
IMAGE_BASE_URL ?= https://download.fedoraproject.org/pub/fedora/linux/releases/$(FEDORA_RELEASE)/Cloud/aarch64/images
IMAGE_NAME := Fedora-Cloud-Base-Generic-$(FEDORA_RELEASE)-$(FEDORA_BUILD).aarch64.qcow2
CHECKSUM_NAME := Fedora-Cloud-$(FEDORA_RELEASE)-$(FEDORA_BUILD)-aarch64-CHECKSUM
IMAGE ?= images/$(IMAGE_NAME)
RAW_IMAGE := $(basename $(IMAGE)).raw

VM_DIR := $(CURDIR)/.vm
DISK := $(VM_DIR)/disk.raw
VARS := $(VM_DIR)/efi-vars.fd
USER_DATA := $(VM_DIR)/cloud-init/user-data
META_DATA := $(VM_DIR)/cloud-init/meta-data
KEY := $(VM_DIR)/id_ed25519
PID := $(VM_DIR)/vfkit.pid
API := $(VM_DIR)/vfkit.sock
NET_PID := $(VM_DIR)/gvproxy.pid
NET_SOCK := $(VM_DIR)/net.sock
NET_API := $(VM_DIR)/gvproxy.sock

# gvproxy gives the guest 192.168.127.2 for this MAC address.
GUEST_MAC := 5a:94:ef:e4:0c:ee

# Podman ships vfkit and gvproxy; use those copies if they aren't on the PATH.
PODMAN_LIBEXEC = $(shell brew --prefix)/opt/podman/libexec/podman
VFKIT ?= $(shell command -v vfkit || echo $(PODMAN_LIBEXEC)/vfkit)
GVPROXY ?= $(shell command -v gvproxy || echo $(PODMAN_LIBEXEC)/gvproxy)

SSH := ssh -i $(KEY) -p $(SSH_PORT) -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
	-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
	fedora@127.0.0.1
RUNNING := { test -f $(PID) && kill -0 "$$(cat $(PID))"; } 2>/dev/null
NET_RUNNING := { test -f $(NET_PID) && kill -0 "$$(cat $(NET_PID))"; } 2>/dev/null

.DELETE_ON_ERROR:
.PHONY: up network gpu hwinfo gpu-check bench ssh status halt reload destroy purge

# gvproxy is the VM's network: DHCP, DNS, NAT and SSH on 127.0.0.1.
network:
	@if ! $(NET_RUNNING); then \
		if lsof -nP -iTCP:$(SSH_PORT) -sTCP:LISTEN >/dev/null; then \
			echo "Port $(SSH_PORT) is in use; pick another with SSH_PORT=...:" >&2; \
			lsof -nP -iTCP:$(SSH_PORT) -sTCP:LISTEN >&2; exit 1; \
		fi; \
		mkdir -p $(VM_DIR); \
		rm -f $(NET_SOCK) $(NET_API); \
		$(GVPROXY) -listen-vfkit unixgram://$(NET_SOCK) -listen unix://$(NET_API) \
			-ssh-port $(SSH_PORT) -pid-file $(NET_PID) -log-file $(VM_DIR)/gvproxy.log \
			</dev/null >/dev/null 2>&1 & \
		for i in $$(seq 1 50); do test -S $(NET_API) && break; sleep 0.1; done; \
		test -S $(NET_API) || { echo "gvproxy did not start:" >&2; cat $(VM_DIR)/gvproxy.log >&2; exit 1; }; \
	fi

# vfkit runs the VM with Apple's Virtualization framework, whose only GPU for a Linux
# guest is a 2D virtio-gpu: a display adapter without 3D, so Vulkan and OpenGL run on
# the guest's CPU. vfkit creates the EFI variable store on the first boot, and
# --cloud-init builds the seed disk from user-data and meta-data each time it starts.
up: $(DISK) $(USER_DATA) $(META_DATA) network
	@if $(RUNNING); then \
		echo "VM is already running."; \
	else \
		rm -f $(API); \
		create=; test -f $(VARS) || create=,create; \
		$(VFKIT) --cpus $(CPUS) --memory $(MEMORY) \
			--bootloader efi,variable-store=$(VARS)$$create \
			--cloud-init $(USER_DATA),$(META_DATA) \
			--device virtio-blk,path=$(DISK) \
			--device virtio-net,unixSocketPath=$(NET_SOCK),mac=$(GUEST_MAC) \
			--device virtio-fs,sharedDir=$(CURDIR),mountTag=workspace \
			--device virtio-gpu,width=1280,height=800 \
			--device virtio-serial,logFilePath=$(VM_DIR)/console.log \
			--device virtio-rng \
			--restful-uri unix://$(API) --pidfile $(PID) \
			</dev/null >$(VM_DIR)/vfkit.log 2>&1 & \
		for i in $$(seq 1 50); do $(RUNNING) && break; sleep 0.1; done; \
		$(RUNNING) || { echo "vfkit did not start:" >&2; cat $(VM_DIR)/vfkit.log >&2; exit 1; }; \
	fi
	@echo "Waiting for SSH..."
	@for i in $$(seq 1 60); do \
		$(SSH) true 2>/dev/null && break; \
		if [ "$$i" = 60 ]; then echo "SSH did not come up; see $(VM_DIR)/console.log and vfkit.log" >&2; exit 1; fi; \
		sleep 2; \
	done
	@echo "Waiting for cloud-init to install the packages..."
	@# Fedora lets only root read cloud-init's state; as another user, --wait never ends.
	@$(SSH) sudo cloud-init status --wait >/dev/null

# The full report of the virtual hardware the guest sees, GPU included, from hwinfo.sh.
# HWINFO_ARGS=--tsv prints raw section/field/value rows instead of Markdown.
hwinfo:
	@$(SSH) 'sudo /workspace/hwinfo.sh $(HWINFO_ARGS)'

# Checks the guest for what a GPU needs, from gpu-check.sh.
gpu-check:
	@$(SSH) '/workspace/gpu-check.sh'

# What the guest sees: the virtio-gpu, its features, and the Vulkan and OpenGL devices.
gpu:
	@$(SSH) 'ls -l /dev/dri; \
		echo; sudo dmesg | grep -E "\[drm\] (features|cap set)" || true; \
		echo; vulkaninfo --summary 2>&1 | grep -E "deviceName|driverName|ERROR" || true; \
		echo; eglinfo -B -p surfaceless 2>/dev/null | grep -E "renderer" || true'

# Builds llama-bench in the guest and runs it. The results land in results/ through
# the virtio-fs share; the build stays in the guest's home folder, which is faster.
bench:
	$(SSH) 'LABEL=$(LABEL) LLAMA_REF=$(LLAMA_REF) RESULTS=/workspace/results /workspace/gpu-bench.sh'

ssh:
	$(SSH) -t 'cd /workspace && exec bash -l'

status:
	@if $(RUNNING); then \
		echo "running (pid $$(cat $(PID))), ssh 127.0.0.1:$(SSH_PORT)"; \
	elif [ -f $(DISK) ]; then \
		echo "stopped"; \
	else \
		echo "not created"; \
	fi

# "Stop" asks the guest to shut down; "HardStop" stops the VM without asking.
halt:
	@if $(RUNNING); then \
		curl -fsS --unix-socket $(API) http://vfkit/vm/state -X POST -d '{"state":"Stop"}' >/dev/null; \
		for i in $$(seq 1 60); do $(RUNNING) || break; sleep 1; done; \
		if $(RUNNING); then \
			echo "Guest did not shut down; stopping vfkit." >&2; \
			curl -fsS --unix-socket $(API) http://vfkit/vm/state -X POST -d '{"state":"HardStop"}' >/dev/null; \
			for i in $$(seq 1 10); do $(RUNNING) || break; sleep 1; done; \
			if $(RUNNING); then kill "$$(cat $(PID))"; fi; \
		fi; \
	fi
	@if $(NET_RUNNING); then kill "$$(cat $(NET_PID))"; fi
	@rm -f $(PID) $(NET_PID)

reload:
	@$(MAKE) halt
	@$(MAKE) up

# Waits for both processes to exit, so a `make up` right after finds the SSH port free.
# vfkit deletes its API socket when it exits, even one a newer VM made.
destroy:
	@for p in $(PID) $(NET_PID); do \
		pid=$$(cat $$p 2>/dev/null) || continue; \
		kill $$pid 2>/dev/null || continue; \
		for i in $$(seq 1 50); do kill -0 $$pid 2>/dev/null || break; sleep 0.1; done; \
		kill -0 $$pid 2>/dev/null && kill -9 $$pid || true; \
	done
	rm -rf $(VM_DIR)

$(IMAGE):
	mkdir -p $(dir $@)
	curl -fL --progress-bar -o $@ $(IMAGE_BASE_URL)/$(IMAGE_NAME)
	curl -fsSL $(IMAGE_BASE_URL)/$(CHECKSUM_NAME) | grep -F 'SHA256 ($(IMAGE_NAME)) =' \
		| awk '{ print $$NF "  $@" }' | shasum -a 256 -c

# Fedora publishes qcow2, and the Virtualization framework only reads raw disks.
$(RAW_IMAGE): $(IMAGE)
	qemu-img convert -O raw $< $@

# cp -c makes an APFS clone, so the 20 GiB disk only uses space for what the guest writes.
$(DISK): | $(RAW_IMAGE)
	mkdir -p $(VM_DIR)
	cp -c $(RAW_IMAGE) $@
	truncate -s $(DISK_SIZE) $@

$(KEY):
	mkdir -p $(VM_DIR)
	ssh-keygen -q -t ed25519 -N '' -C vfkit-gpu -f $@

$(USER_DATA): cloud-init/user-data | $(KEY)
	mkdir -p $(dir $@)
	sed -e "s|@SSH_KEY@|$$(cat $(KEY).pub)|" -e "s|@UID@|$$(id -u)|" $< > $@

$(META_DATA): cloud-init/meta-data
	mkdir -p $(dir $@)
	cp $< $@

purge:
	rm -f $(IMAGE) $(RAW_IMAGE)
