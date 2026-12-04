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
DATAKIT := build/datakit

# Cinc is the free build of Chef Infra Client. make bootstrap installs this version in the guest
# and checks the download. To change it, override all three.
CINC_VERSION ?= 19.4.46
CINC_URL ?= https://packages.cinc.sh/files/stable/cinc/$(CINC_VERSION)/ubuntu/26.04/cinc_$(CINC_VERSION)-3_amd64.deb
CINC_SHA256 ?= 7c472ed514722a660d796ada98232e7ce3e1d166ad3f1b6a786d12a1cef22c11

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
DATAKIT_PID := $(VM_DIR)/datakit.pid
TUNNEL_PID := $(VM_DIR)/tunnel.pid
CONSOLE := $(VM_DIR)/console.log
VPNKIT_LOG := $(VM_DIR)/vpnkit.log
DATAKIT_LOG := $(VM_DIR)/datakit.log
# DataKit serves the Git repository in this folder over 9P, on the socket below. It reads and
# writes $(DB)/.git, even though it treats it as a bare repository.
DB := $(VM_DIR)/db
# vpnkit listens on this socket for the guest's network card. All the sockets are relative
# paths because a Unix socket path can't be longer than about 100 characters.
ETHERNET := $(VM_DIR)/ethernet.sock
# HyperKit's virtio-9p device connects the guest to DataKit through this socket.
DB_SOCK := $(VM_DIR)/db.sock
# HyperKit's virtio-sock device creates a socket here for each guest port it forwards.
# 0x16 is port 22, where Ubuntu's systemd starts an SSH listener on the vsock.
VSOCK := $(VM_DIR)/vsock
SSH_SOCK := $(VSOCK)/guest.00000016

# The UUID decides the guest's MAC address.
UUID := 2f94f706-7c00-4967-a4cb-05b0fd8e4176

# The guest has no address on your network, so SSH goes through the vsock socket with nc.
SSH_OPTS := -i $(KEY) -o ProxyCommand='nc -U $(SSH_SOCK)' -o IdentitiesOnly=yes \
	-o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR \
	-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
SSH := ssh $(SSH_OPTS) ubuntu@guest

# Commits site/ into DataKit's repository, whatever your Git settings are.
GIT_DB := git --git-dir=$(DB)/.git --work-tree=site -c user.name=publish \
	-c user.email=publish@localhost -c commit.gpgsign=false
# client.rb and cookbooks/ go to a branch of their own, so that the web server, which serves
# master, doesn't hand them out. It has its own index file, to leave master's alone.
GIT_CHEF := GIT_INDEX_FILE=$(DB)/.git/index.chef git --git-dir=$(DB)/.git --work-tree=. \
	-c user.name=publish -c user.email=publish@localhost -c commit.gpgsign=false
# where the guest sees that branch, through the DataKit mount
CHEF_DIR := /mnt/db/branch/chef/ro
MOUNT_UNIT := cookbooks/hello_web/files/default/mnt-db.mount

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
.PHONY: compile fetch image doctor up start publish bootstrap provision verify url ssh status halt reload destroy purge

# Compile the programs, or prepare the VM's disk and seed, without starting anything.
compile: $(HYPERKIT) $(VPNKIT) $(DATAKIT)

image: $(KERNEL) $(INITRD) $(DISK) $(SEED)

# Download Ubuntu without preparing a disk.
fetch: $(IMAGE) $(KERNEL) $(INITRD)

doctor:
	@HTTP_PORT=$(HTTP_PORT) scripts/doctor

up: start
	@if [ "$(PROVISION)" = true ]; then $(MAKE) provision; fi

# DataKit has to be listening before the guest uses the 9P device, and has to outlive
# HyperKit: HyperKit exits as soon as it loses the connection.
start: compile image $(DB)
	@if $(RUNNING); then \
		echo "VM is already running."; \
	else \
		echo "Starting vpnkit, DataKit and HyperKit."; \
		$(call stop,$(VPNKIT_PID)); \
		$(call stop,$(DATAKIT_PID)); \
		rm -rf $(PID) $(ETHERNET) $(DB_SOCK) $(VSOCK); \
		mkdir -p $(VSOCK); \
		touch $(CONSOLE); \
		$(VPNKIT) --ethernet $(ETHERNET) >$(VPNKIT_LOG) 2>&1 </dev/null & echo $$! > $(VPNKIT_PID); \
		$(DATAKIT) --listen-9p=file://$(DB_SOCK) --git=$(DB) -v >$(DATAKIT_LOG) 2>&1 </dev/null & echo $$! > $(DATAKIT_PID); \
		for i in $$(seq 1 20); do [ -S $(ETHERNET) ] && [ -S $(DB_SOCK) ] && break; sleep 1; done; \
		[ -S $(ETHERNET) ] || { echo "vpnkit did not start; see $(VPNKIT_LOG)" >&2; exit 1; }; \
		[ -S $(DB_SOCK) ] || { echo "DataKit did not start; see $(DATAKIT_LOG)" >&2; exit 1; }; \
		script -q $(CONSOLE) $(HYPERKIT) -A -c $(CPUS) -m $(MEMORY) -U $(UUID) -F $(PID) \
			-s 0:0,hostbridge -s 31,lpc -l com1,stdio \
			-s 2:0,virtio-vpnkit,path=$(ETHERNET) \
			-s 3,virtio-blk,$(DISK) -s 4,ahci-cd,$(SEED) \
			-s 5,virtio-sock,guest_cid=3,path=$(VSOCK),guest_forwards=22 \
			-s 6,virtio-9p,path=$(DB_SOCK),tag=db \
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

# Commit site/index.html to the master branch, and client.rb and cookbooks/ to the chef branch.
# The guest serves the page straight from DataKit, so this changes it without Chef, and works
# whether the VM is running or not.
# read-tree starts from the branch's latest commit, which may not be one made here.
publish: $(DB)
	@if $(GIT_DB) rev-parse -q --verify HEAD >/dev/null; then $(GIT_DB) read-tree HEAD; fi
	@$(GIT_DB) add -f index.html
	@if $(GIT_DB) diff --cached --quiet; then \
		echo "Nothing new to publish."; \
	else \
		$(GIT_DB) commit -q --no-verify -m "Publish site/index.html" && \
		echo "Published as commit $$($(GIT_DB) rev-parse --short HEAD)."; \
	fi
	@$(GIT_CHEF) read-tree --empty
	@$(GIT_CHEF) add -f -- client.rb cookbooks ':(exclude,glob)**/.DS_Store'
	@tree=$$($(GIT_CHEF) write-tree) || exit 1; \
	parent=$$($(GIT_CHEF) rev-parse -q --verify refs/heads/chef); \
	if [ -n "$$parent" ] && [ "$$tree" = "$$($(GIT_CHEF) rev-parse "$$parent^{tree}")" ]; then \
		echo "No new cookbooks to publish."; \
	else \
		commit=$$($(GIT_CHEF) commit-tree "$$tree" $${parent:+-p $$parent} -m "Publish client.rb and cookbooks/") && \
		$(GIT_CHEF) update-ref refs/heads/chef "$$commit" && \
		echo "Published the cookbooks as commit $$($(GIT_CHEF) rev-parse --short "$$commit")."; \
	fi

# Install Cinc in the guest, and mount the database, which is how the cookbooks get there. Safe
# to run again.
bootstrap:
	$(SSH) "sudo bash -s -- '$(CINC_VERSION)' '$(CINC_URL)' '$(CINC_SHA256)'" <scripts/install-cinc.sh
	$(SSH) "sudo tee /etc/systemd/system/mnt-db.mount >/dev/null && sudo systemctl daemon-reload && sudo systemctl enable --quiet --now mnt-db.mount" <$(MOUNT_UNIT)

provision: publish bootstrap
	$(SSH) "sudo cinc-client --local-mode --config $(CHEF_DIR)/client.rb \
		--override-runlist 'recipe[hello_web]' --force-formatter --no-color"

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
		$(call alive,$(DATAKIT_PID)) && echo "DataKit running (pid $$(cat $(DATAKIT_PID)))" || echo "DataKit NOT running"; \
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
	@$(call stop,$(DATAKIT_PID))

reload:
	@$(MAKE) halt
	@$(MAKE) up

destroy:
	@$(call stop,$(PID))
	@$(call stop,$(TUNNEL_PID))
	@$(call stop,$(VPNKIT_PID))
	@$(call stop,$(DATAKIT_PID))
	rm -rf $(VM_DIR)

# HyperKit isn't in Homebrew, so build it. ../../compile/Makefile pins the commit; override it
# with HYPERKIT_REF=... on the make command line.
$(HYPERKIT):
	$(MAKE) --no-print-directory -C ../../compile hyperkit OUT_DIR=$(CURDIR)/build

# vpnkit isn't in Homebrew and doesn't publish binaries, so build it. The first build installs
# an OCaml compiler and libraries into build/opam, which takes several minutes. Override the
# pinned commit with VPNKIT_REF=...
$(VPNKIT):
	$(MAKE) --no-print-directory -C ../../compile vpnkit OUT_DIR=$(CURDIR)/build

# The same for DataKit, with a second, older OCaml compiler. Override the pinned commit with
# DATAKIT_REF=...
$(DATAKIT):
	$(MAKE) --no-print-directory -C ../../compile datakit OUT_DIR=$(CURDIR)/build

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
	ssh-keygen -q -t ed25519 -N '' -C hyperkit-datakit-chef-example -f $@

$(SEED): cloud-init/user-data cloud-init/meta-data | $(KEY)
	mkdir -p $(VM_DIR)/seed
	sed -e "s|@SSH_KEY@|$$(cat $(KEY).pub)|" cloud-init/user-data > $(VM_DIR)/seed/user-data
	cp cloud-init/meta-data $(VM_DIR)/seed/meta-data
	hdiutil makehybrid -quiet -ov -iso -joliet -default-volume-name cidata -o $@ $(VM_DIR)/seed

# Not --bare: DataKit looks for the .git folder inside. Nothing is ever checked out here. The
# branch is master, DataKit's own default. gc.auto off keeps Git from repacking the repository
# while DataKit is reading it, and denyCurrentBranch lets you push to master from a clone.
$(DB):
	mkdir -p $(VM_DIR)
	git init -q --initial-branch=master $@
	git -C $@ config gc.auto 0
	git -C $@ config receive.denyCurrentBranch ignore

purge:
	rm -rf images build
