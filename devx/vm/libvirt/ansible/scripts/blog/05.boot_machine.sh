# Start the VM unless it is already running
if [ "$(LC_ALL=C virsh domstate "$NAME" 2>/dev/null)" = running ]; then
  echo "skip: VM $NAME is already running"
else
  virsh start "$NAME"
fi

# Poll DHCP leases until an IPv4 address shows up (up to ~2 minutes)
wait_for_ip() {
  local _
  echo "Waiting for $NAME to get an IP address..."
  for _ in {1..60}; do
    VM_IP=$(
      LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null \
        | awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
    )
    if [ -n "$VM_IP" ]; then
      echo "ok: $NAME has address $VM_IP"
      return 0
    fi
    sleep 2
  done
  echo "error: no DHCP address; try: virsh console $NAME" >&2
  return 1
}

# Poll SSH until the VM accepts your key (up to ~2 minutes); on
# timeout, try once more without hiding the error so you see why
wait_for_ssh() {
  local _
  echo "Waiting for SSH on $VM_IP..."
  for _ in {1..60}; do
    if ssh -F "$SSH_CONFIG" libvirt-dev true 2>/dev/null; then
      echo "ok: SSH is up"
      return 0
    fi
    sleep 2
  done
  echo "error: SSH did not come up; last attempt said:" >&2
  ssh -F "$SSH_CONFIG" libvirt-dev true
  return 1
}

# Write a project-scoped SSH config, wait for SSH, then wait for
# cloud-init to finish its first-boot tasks
if wait_for_ip; then
  cat > "$SSH_CONFIG" <<EOF
Host libvirt-dev
  HostName $VM_IP
  User ubuntu
  IdentityFile "$SSH_KEY"
  IdentitiesOnly yes
  BatchMode yes
  ConnectTimeout 5
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "$VM_DIR/known_hosts"
EOF
  echo "ok: wrote $SSH_CONFIG"
  wait_for_ssh &&
    ssh -F "$SSH_CONFIG" libvirt-dev cloud-init status --wait
fi
