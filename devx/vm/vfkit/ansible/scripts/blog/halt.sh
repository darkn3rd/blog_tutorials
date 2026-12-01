# Send a state using vfkit API socket
vm_state() {
  curl -fsS --unix-socket "$VFKIT_SOCK" \
    -H 'Content-Type: application/json' \
    -d "{\"state\":\"$1\"}" \
    http://vfkit/vm/state > /dev/null
}

wait_for_exit() {
  local i
  for ((i = 0; i < $2; i++)); do
    running "$1" || return 0
    sleep 1
  done
  ! running "$1"
}

running() {
  local pidfile="$VM_DIR/$1.pid"
  [ -s "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}

(
  set -e

  # stop vfkit
  if running "vfkit"; then
    vm_state "Stop" || echo "Graceful stop request failed." >&2
    if ! wait_for_exit "vfkit" 60; then
      vm_state "HardStop"
      wait_for_exit "vfkit" 10
    fi
  fi

  # Stop gvproxy
  if running "gvproxy"; then
    kill "$(cat "$VM_DIR/gvproxy.pid")"
    wait_for_exit "gvproxy" 10 ||
      { echo "gvproxy did not exit." >&2; exit 1; }
  fi

  rm -f "$VM_DIR/vfkit.pid" "$VM_DIR/gvproxy.pid"
)
