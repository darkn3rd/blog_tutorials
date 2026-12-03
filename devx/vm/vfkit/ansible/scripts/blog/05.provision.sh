# Run the playbook (inventory.yaml, ansible.cfg) on the guest
if running vfkit; then
  ansible-playbook -e "ansible_port=$SSH_PORT" playbook.yaml
else
  echo "error: VM is not running" >&2
fi
