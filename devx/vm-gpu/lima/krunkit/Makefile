# The Lima instance name. Lima keeps it in ~/.lima/<name>.
VM ?= vm-gpu-lima-krunkit
# Name for this VM in the benchmark results, and the llama.cpp release to build.
LABEL ?= lima-krunkit
LLAMA_REF ?= master

# Fedora, like the other macOS projects, so the guests only differ in the VM tool.
FEDORA_RELEASE ?= 45
FEDORA_BUILD ?= 1.4
IMAGE_BASE_URL ?= https://download.fedoraproject.org/pub/fedora/linux/releases/$(FEDORA_RELEASE)/Cloud/aarch64/images
IMAGE_NAME := Fedora-Cloud-Base-Generic-$(FEDORA_RELEASE)-$(FEDORA_BUILD).aarch64.qcow2
CHECKSUM_NAME := Fedora-Cloud-$(FEDORA_RELEASE)-$(FEDORA_BUILD)-aarch64-CHECKSUM
IMAGE ?= images/$(IMAGE_NAME)

# Settings that depend on where this folder is: the image, and the project mounted at
# /workspace, writable so that the benchmark results land in results/.
SETTINGS := .images=[{"location":"$(abspath $(IMAGE))","arch":"aarch64"}] | \
	.mounts=[{"location":"$(CURDIR)","mountPoint":"/workspace","writable":true}]

SHELL_IN := limactl shell --workdir /workspace $(VM)
EXISTS := limactl list -q 2>/dev/null | grep -qx '$(VM)'

.PHONY: up gpu hwinfo gpu-check bench ssh status halt reload destroy purge

# Creates the VM on the first run and starts it after that. limactl start returns once
# the guest is up and the provisioning script in lima.yaml has installed the packages.
up: $(IMAGE)
	@if $(EXISTS); then \
		limactl start --tty=false $(VM); \
	else \
		limactl start --tty=false --name=$(VM) --set '$(SETTINGS)' lima.yaml; \
	fi

# The full report of the virtual hardware the guest sees, GPU included, from hwinfo.sh.
# HWINFO_ARGS=--tsv prints raw section/field/value rows instead of Markdown.
hwinfo:
	@$(SHELL_IN) sudo /workspace/hwinfo.sh $(HWINFO_ARGS)

# Checks the guest for what a GPU needs, from gpu-check.sh.
gpu-check:
	@$(SHELL_IN) /workspace/gpu-check.sh

# What the guest sees: its GPU devices, and the Vulkan and OpenGL devices.
gpu:
	@$(SHELL_IN) bash -c 'ls -l /dev/dri 2>&1; \
		echo; sudo dmesg | grep -E "\[drm\] (features|cap set)" || true; \
		echo; vulkaninfo --summary 2>&1 | grep -E "deviceName|driverName|ERROR" || true; \
		echo; eglinfo -B -p surfaceless 2>/dev/null | grep -E "renderer" || true'

# Builds llama-bench in the guest and runs it. The results land in results/ through
# the mount; the build stays in the guest's home folder, which is faster.
bench:
	$(SHELL_IN) env LABEL=$(LABEL) LLAMA_REF=$(LLAMA_REF) RESULTS=/workspace/results /workspace/gpu-bench.sh

ssh:
	@$(SHELL_IN) || true

status:
	@if $(EXISTS); then limactl list --format '{{.Status}} ({{.VMType}})' $(VM); else echo "not created"; fi

halt:
	@if $(EXISTS); then limactl stop $(VM); fi

reload:
	@$(MAKE) halt
	@$(MAKE) up

destroy:
	@if $(EXISTS); then limactl delete --force $(VM); fi

purge:
	rm -f $(IMAGE)

$(IMAGE):
	mkdir -p $(dir $@)
	curl -fL --progress-bar -o $@ $(IMAGE_BASE_URL)/$(IMAGE_NAME)
	curl -fsSL $(IMAGE_BASE_URL)/$(CHECKSUM_NAME) | grep -F 'SHA256 ($(IMAGE_NAME)) =' \
		| awk '{ print $$NF "  $@" }' | shasum -a 256 -c
