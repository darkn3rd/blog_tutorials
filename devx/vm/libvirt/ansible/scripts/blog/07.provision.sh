# Look up the VM's current IPv4 address from its DHCP lease
VM_IP=$(
  LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null \
    | awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
)

# Run the playbook against that address (inventory.yaml, ansible.cfg)
if [ -n "$VM_IP" ]; then
  ansible-playbook -e "ansible_host=$VM_IP" playbook.yaml
else
  echo "error: $NAME has no address; is it running?" >&2
fi
