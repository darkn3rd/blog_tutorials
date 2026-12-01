vm_ssh() {
  ssh -i "$SSH_KEY" -p "$SSH_PORT" \
    -o IdentitiesOnly="yes" \
    -o BatchMode="yes" \
    -o ConnectTimeout=5 \
    -o StrictHostKeyChecking="accept-new" \
    -o UserKnownHostsFile="\"$VM_DIR/known_hosts\"" \
    ubuntu@127.0.0.1 "$@"
}

wait_for_ssh() {
  local _
  for _ in {1..60}; do
    vm_ssh true 2>/dev/null && return 0
    sleep 2
  done

  echo "SSH timed out. See .vm/console.log and .vm/vfkit.log." >&2
  return 1
}

wait_for_ssh && vm_ssh cloud-init status --wait
