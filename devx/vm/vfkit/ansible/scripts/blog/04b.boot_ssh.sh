# Poll SSH until the VM accepts your key (up to ~2 minutes); on
# timeout, try once more without hiding the error so you see why
# (-n: ssh reads no input, so it cannot swallow pasted lines)
wait_for_ssh() {
  local i
  echo "Waiting for SSH on 127.0.0.1:$SSH_PORT..."
  for i in {1..60}; do
    if ssh -n -F "$SSH_CONFIG" vfkit-dev true 2>/dev/null; then
      echo "ok: SSH is up"
      return 0
    fi
    sleep 2
  done
  echo "error: SSH did not come up; last attempt said:" >&2
  ssh -n -F "$SSH_CONFIG" vfkit-dev true
  echo "see $VM_DIR/console.log and $VM_DIR/vfkit.log" >&2
  return 1
}

# Wait for SSH, then for cloud-init to finish its first-boot tasks
wait_for_ssh &&
  ssh -n -F "$SSH_CONFIG" vfkit-dev cloud-init status --wait
