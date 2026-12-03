# Build the long vfkit arguments up front to keep the command short
EFI_STORE="$VM_DIR/efi-vars.fd"
EFI_BOOT="efi,variable-store=$EFI_STORE"
CLOUD_INIT="$SEED_DIR/user-data,$SEED_DIR/meta-data"
NET_DEVICE="virtio-net,unixSocketPath=$NET_SOCK,mac=$GUEST_MAC"
SHARE_DEVICE="virtio-fs,sharedDir=$PROJECT_DIR,mountTag=workspace"
CONSOLE_DEVICE="virtio-serial,logFilePath=$VM_DIR/console.log"

# vfkit creates the EFI variable store on first boot only
[ -f "$EFI_STORE" ] || EFI_BOOT="$EFI_BOOT,create"

# Start the VM in the background, record its PID, and check that
# vfkit is still alive a moment later (bad flags make it exit)
if running vfkit; then
  echo "skip: VM is already running"
elif ! running gvproxy; then
  echo "error: gvproxy is not running; start it first" >&2
else
  rm -f "$VFKIT_SOCK"
  nohup "$VFKIT" --cpus "$CPUS" --memory "$MEMORY" \
    --bootloader "$EFI_BOOT" \
    --cloud-init "$CLOUD_INIT" \
    --device "virtio-blk,path=$DISK" \
    --device "$NET_DEVICE" \
    --device "$SHARE_DEVICE" \
    --device "$CONSOLE_DEVICE" \
    --device virtio-rng \
    --restful-uri "unix://$VFKIT_SOCK" \
    < /dev/null > "$VM_DIR/vfkit.log" 2>&1 &
  VFKIT_PID=$!
  echo "$VFKIT_PID" > "$VM_DIR/vfkit.pid"
  sleep 2
  if running vfkit; then
    echo "ok: VM started (pid $VFKIT_PID)"
  else
    echo "error: vfkit exited; see $VM_DIR/vfkit.log" >&2
  fi
fi
