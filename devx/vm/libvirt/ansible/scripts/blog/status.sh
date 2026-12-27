# Show the VM state, plus its IPv4 address when it is running

STATE=$(LC_ALL=C virsh domstate "$NAME" 2>/dev/null)
if [ "$STATE" = running ]; then
  VM_IP=$(
    LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null \
      | awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
  )
  echo "running, address ${VM_IP:-pending}"
else
  echo "${STATE:-not created}"
fi
