WORKSPACE := /workspace
PROVISION ?= false
PROVISION_FLAG := $(if $(filter true,$(PROVISION)),--provision,--no-provision)

# The provider has no port forwarding, so the page is served from the VM's NAT address.
VM_IP = $$(vagrant ssh-config 2>/dev/null | awk '/^  HostName /{print $$2}')

.PHONY: up provision playbook verify url ssh status halt reload destroy purge doctor

up:
	vagrant up --provider=vz $(PROVISION_FLAG)

provision:
	vagrant provision

playbook:
	vagrant ssh-config > .vagrant/ssh.config
	ansible-playbook playbook.yaml

verify:
	curl --include --fail "http://$(VM_IP)/"

url:
	@echo "http://$(VM_IP)/"

ssh:
	vagrant ssh -- -t 'cd $(WORKSPACE) && exec bash -l'

status:
	vagrant status

halt:
	vagrant halt

reload:
	vagrant reload $(PROVISION_FLAG)

destroy:
	vagrant destroy --force

purge:
	@if vagrant box list | grep -q '^hako/ubuntu-26.04 *(libvirt'; then \
		vagrant box remove hako/ubuntu-26.04 --provider libvirt --all --force; \
	else \
		echo "No cached box to remove."; \
	fi

doctor:
	@scripts/doctor
