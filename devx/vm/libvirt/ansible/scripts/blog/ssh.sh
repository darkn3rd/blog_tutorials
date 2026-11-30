# Look up the VM's current IPv4 address from its DHCP lease
VM_IP=$(
  LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null \
    | awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
)

# Open a login shell in /workspace, reusing the ssh_config from
# boot but with the IP address just looked up
if [ -n "$VM_IP" ]; then
  ssh -F "$SSH_CONFIG" -o HostName="$VM_IP" -t libvirt-dev \
    'cd /workspace && exec bash -l'
else
  echo "error: $NAME has no address; is it running?" >&2
fi
