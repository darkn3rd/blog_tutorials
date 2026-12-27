# Ask vfkit to change the VM state through its API socket: "Stop"
# asks the guest to shut down, "HardStop" turns the VM off
vm_state() {
  curl -fsS --unix-socket "$VFKIT_SOCK" \
    -H 'Content-Type: application/json' \
    -d "{\"state\":\"$1\"}" \
    http://vfkit/vm/state > /dev/null
}

# Wait up to $2 seconds for process $1 (vfkit or gvproxy) to exit
wait_for_exit() {
  local i
  for i in $(seq 1 "$2"); do
    running "$1" || return 0
    sleep 1
  done
  ! running "$1"
}

# Shut down the guest cleanly; force it off after ~60 seconds
if ! running vfkit; then
  echo "skip: VM is not running"
else
  vm_state Stop
  echo "Waiting for the VM to shut down..."
  if wait_for_exit vfkit 60; then
    echo "ok: VM shut down"
  else
    echo "warn: no clean shutdown; forcing the VM off" >&2
    vm_state HardStop && wait_for_exit vfkit 10 &&
      echo "ok: VM forced off"
  fi
fi

# Stop gvproxy, which keeps running after the VM stops
if ! running gvproxy; then
  echo "skip: gvproxy is not running"
else
  kill "$(cat "$VM_DIR/gvproxy.pid")"
  if wait_for_exit gvproxy 10; then
    echo "ok: gvproxy stopped"
  else
    echo "error: gvproxy did not exit" >&2
  fi
fi
