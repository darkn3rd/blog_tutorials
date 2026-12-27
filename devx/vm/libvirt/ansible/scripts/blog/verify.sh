# Look up the VM's current IPv4 address from its DHCP lease
VM_IP=$(
  LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null \
    | awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
)

# Fetch the page served by nginx on the VM
if [ -n "$VM_IP" ]; then
  curl -sS --include --fail "http://$VM_IP/"
else
  echo "error: $NAME has no address; is it running?" >&2
fi
