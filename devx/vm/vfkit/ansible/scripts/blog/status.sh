# Show the VM state, plus where to reach it when it is running
if running vfkit; then
  echo "running (pid $(cat "$VM_DIR/vfkit.pid")):" \
    "ssh 127.0.0.1:$SSH_PORT, http 127.0.0.1:$HTTP_PORT"
elif [ -f "$DISK" ]; then
  echo "stopped"
else
  echo "not created"
fi
