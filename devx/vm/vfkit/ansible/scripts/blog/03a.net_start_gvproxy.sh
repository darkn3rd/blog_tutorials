# Start gvproxy, the VM's network (DHCP, DNS, NAT, SSH forward) in
# the background; nohup keeps it running if the terminal closes
if running gvproxy; then
  echo "skip: gvproxy is already running"
else
  rm -f "$NET_SOCK" "$PROXY_SOCK"
  nohup "$GVPROXY" \
    -listen-vfkit "unixgram://$NET_SOCK" \
    -listen "unix://$PROXY_SOCK" \
    -ssh-port "$SSH_PORT" \
    -pid-file "$VM_DIR/gvproxy.pid" \
    -log-file "$VM_DIR/gvproxy.log" \
    < /dev/null > "$VM_DIR/gvproxy.stdout.log" 2>&1 &
fi

# Wait up to 5 seconds for gvproxy to create both sockets
wait_for_sockets() {
  local i
  for i in {1..50}; do
    if [ -S "$NET_SOCK" ] && [ -S "$PROXY_SOCK" ]; then
      echo "ok: gvproxy is listening"
      return 0
    fi
    sleep 0.1
  done
  echo "error: gvproxy did not start; see $VM_DIR/gvproxy.log" >&2
  return 1
}

wait_for_sockets
