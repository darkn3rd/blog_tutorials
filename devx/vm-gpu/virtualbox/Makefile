# The VirtualBox VM name, kept apart from the devx/vm tutorials' "dev".
VM := vm-gpu-virtualbox
SSH_PORT ?= 2222
CPUS ?= 2
MEMORY_MB ?= 4096
DISK_SIZE_MB ?= 20480
# The guest's display adapter. VMSVGA with 3D on is the only VirtualBox option that
# forwards anything to the host's GPU, and it forwards OpenGL only, never Vulkan.
GRAPHICS ?= vmsvga
ACCEL3D ?= on
# Name for this VM in the benchmark results, and the llama.cpp release to build.
LABEL ?= virtualbox
LLAMA_REF ?= master

# Fedora, like the other macOS projects, so the guests only differ in the VM tool.
FEDORA_RELEASE ?= 45
FEDORA_BUILD ?= 1.4
IMAGE_BASE_URL ?= https://download.fedoraproject.org/pub/fedora/linux/releases/$(FEDORA_RELEASE)/Cloud/aarch64/images
IMAGE_NAME := Fedora-Cloud-Base-Generic-$(FEDORA_RELEASE)-$(FEDORA_BUILD).aarch64.qcow2
CHECKSUM_NAME := Fedora-Cloud-$(FEDORA_RELEASE)-$(FEDORA_BUILD)-aarch64-CHECKSUM
IMAGE ?= images/$(IMAGE_NAME)

VM_DIR := $(CURDIR)/.vm
DISK := $(VM_DIR)/disk.vdi
SEED := $(VM_DIR)/seed.iso
KEY := $(VM_DIR)/id_ed25519
CREATED := $(VM_DIR)/created

VBOX := VBoxManage -q
SSH_OPTS := -i $(KEY) -p $(SSH_PORT) -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
	-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
SSH := ssh $(SSH_OPTS) fedora@127.0.0.1
VM_STATE := $(VBOX) showvminfo $(VM) --machinereadable 2>/dev/null | sed -n 's/^VMState="\(.*\)"$$/\1/p'

.DELETE_ON_ERROR:
.PHONY: up sync gpu hwinfo gpu-check bench ssh status halt reload destroy purge

up: $(CREATED)
	@if [ "$$($(VM_STATE))" = running ]; then \
		echo "VM is already running."; \
	else \
		$(VBOX) startvm $(VM) --type headless; \
	fi
	@echo "Waiting for SSH on 127.0.0.1:$(SSH_PORT)..."
	@for i in $$(seq 1 90); do \
		$(SSH) true 2>/dev/null && break; \
		if [ "$$i" = 90 ]; then echo "SSH did not come up; see $(VM_DIR)/console.log" >&2; exit 1; fi; \
		sleep 2; \
	done
	@echo "Waiting for cloud-init to install the packages..."
	@# Fedora lets only root read cloud-init's state; as another user, --wait never ends.
	@$(SSH) sudo cloud-init status --wait >/dev/null
	@$(MAKE) --no-print-directory sync

# The Fedora cloud image has no VirtualBox Guest Additions, so no shared folder: the
# project is copied to /workspace with rsync instead.
sync:
	@rsync -a --delete --exclude /.vm/ --exclude /images/ --exclude /results/ \
		-e "ssh $(SSH_OPTS)" ./ fedora@127.0.0.1:/workspace/

# The full report of the virtual hardware the guest sees, GPU included, from hwinfo.sh.
# HWINFO_ARGS=--tsv prints raw section/field/value rows instead of Markdown.
hwinfo: sync
	@$(SSH) 'sudo /workspace/hwinfo.sh $(HWINFO_ARGS)'

# Checks the guest for what a GPU needs, from gpu-check.sh.
gpu-check: sync
	@$(SSH) '/workspace/gpu-check.sh'

# What the guest sees: its GPUs, and the Vulkan and OpenGL devices.
gpu:
	@$(SSH) 'lspci -nnk | grep -A2 -iE "vga|3d|display"; \
		echo; ls -l /dev/dri 2>&1; \
		echo; vulkaninfo --summary 2>&1 | grep -E "deviceName|driverName|ERROR" || true; \
		echo; eglinfo -B -p surfaceless 2>/dev/null | grep -E "renderer" || true'

# Builds llama-bench in the guest, runs it, and copies the results back to results/.
bench: sync
	@$(SSH) 'LABEL=$(LABEL) LLAMA_REF=$(LLAMA_REF) RESULTS=/workspace/results /workspace/gpu-bench.sh'; \
	rc=$$?; mkdir -p results; \
	rsync -a -e "ssh $(SSH_OPTS)" fedora@127.0.0.1:/workspace/results/ results/; \
	exit $$rc

ssh:
	@$(SSH) -t 'cd /workspace && exec bash -l'

status:
	@state="$$($(VM_STATE))"; \
	if [ "$$state" = running ]; then echo "running, ssh 127.0.0.1:$(SSH_PORT)"; else echo "$${state:-not created}"; fi

halt:
	@if [ "$$($(VM_STATE))" = running ]; then \
		$(VBOX) controlvm $(VM) acpipowerbutton; \
		for i in $$(seq 1 60); do [ "$$($(VM_STATE))" = running ] || exit 0; sleep 1; done; \
		echo "Guest did not shut down; powering off." >&2; \
		$(VBOX) controlvm $(VM) poweroff; \
	fi

reload:
	@$(MAKE) halt
	@$(MAKE) up

# Waits for VirtualBox to release the VM, so a `make up` right after finds the SSH port free.
destroy:
	@if [ "$$($(VM_STATE))" = running ]; then \
		$(VBOX) controlvm $(VM) poweroff; \
		for i in $$(seq 1 30); do [ "$$($(VM_STATE))" = running ] || break; sleep 1; done; \
		sleep 1; \
	fi
	@if [ -n "$$($(VM_STATE))" ]; then $(VBOX) unregistervm $(VM) --delete; fi
	rm -rf $(VM_DIR)

purge:
	rm -f $(IMAGE)

$(IMAGE):
	mkdir -p $(dir $@)
	curl -fL --progress-bar -o $@ $(IMAGE_BASE_URL)/$(IMAGE_NAME)
	curl -fsSL $(IMAGE_BASE_URL)/$(CHECKSUM_NAME) | grep -F 'SHA256 ($(IMAGE_NAME)) =' \
		| awk '{ print $$NF "  $@" }' | shasum -a 256 -c

$(DISK): | $(IMAGE)
	mkdir -p $(VM_DIR)
	qemu-img convert -O vdi $(IMAGE) $@
	$(VBOX) modifymedium disk $@ --resize $(DISK_SIZE_MB)

$(KEY):
	mkdir -p $(VM_DIR)
	ssh-keygen -q -t ed25519 -N '' -C virtualbox-gpu -f $@

$(SEED): cloud-init/user-data cloud-init/meta-data | $(KEY)
	mkdir -p $(VM_DIR)/seed
	sed "s|@SSH_KEY@|$$(cat $(KEY).pub)|" cloud-init/user-data > $(VM_DIR)/seed/user-data
	cp cloud-init/meta-data $(VM_DIR)/seed/meta-data
	hdiutil makehybrid -quiet -ov -iso -joliet -default-volume-name cidata -o $@ $(VM_DIR)/seed

$(CREATED): | $(DISK) $(SEED)
	$(VBOX) createvm --name=$(VM) --platform-architecture=arm --ostype=Fedora_arm64 --basefolder=$(VM_DIR) --register
	$(VBOX) modifyvm $(VM) --cpus=$(CPUS) --memory=$(MEMORY_MB) --chipset=armv8virtual --firmware=efi \
		--graphicscontroller=$(GRAPHICS) --accelerate-3d=$(ACCEL3D) --vram=128 \
		--audio-enabled=off --usb-xhci=on \
		--nic1=nat --nic-type1=virtio --cable-connected1=on \
		--nat-pf1=ssh,tcp,127.0.0.1,$(SSH_PORT),,22 \
		--uart1=0x3F8 4 --uart-mode1=file $(VM_DIR)/console.log
	$(VBOX) storagectl $(VM) --name=SATA --add=sata --controller=IntelAhci --portcount=2
	$(VBOX) storageattach $(VM) --storagectl=SATA --port=0 --type=hdd --medium=$(DISK)
	$(VBOX) storageattach $(VM) --storagectl=SATA --port=1 --type=dvddrive --medium=$(SEED)
	touch $@
