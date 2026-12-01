running() {
  local pidfile="$VM_DIR/$1.pid"
  [ -s "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}

if running "vfkit" || running "gvproxy"; then
  echo "Halt the VM before deleting .vm." >&2
else
  rm -rf "$VM_DIR"
fi
