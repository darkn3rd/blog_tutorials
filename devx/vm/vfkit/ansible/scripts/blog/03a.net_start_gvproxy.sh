running() {
  local pidfile="$VM_DIR/$1.pid"
  [ -s "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}

if ! running gvproxy; then
  # remove any existing socket left over from earlier
  rm -f "$NET_SOCK" "$PROXY_SOCK"
  # run in backround and ignore hangups if term closes
  nohup "$GVPROXY" \
    -listen-vfkit "unixgram://$NET_SOCK" \
    -listen "unix://$PROXY_SOCK" \
    -ssh-port "$SSH_PORT" \
    -pid-file "$VM_DIR/gvproxy.pid" \
    -log-file "$VM_DIR/gvproxy.log" \
    < /dev/null > "$VM_DIR/gvproxy.stdout.log" 2>&1 &
fi
