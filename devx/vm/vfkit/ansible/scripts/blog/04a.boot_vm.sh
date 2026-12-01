EFI_STORE="$VM_DIR/efi-vars.fd"
EFI_BOOT="efi,variable-store=$EFI_STORE"
CLOUD_INIT="$SEED_DIR/user-data,$SEED_DIR/meta-data"
MAC="5a:94:ef:e4:0c:ee"
NET_DEVICE="virtio-net,unixSocketPath=$NET_SOCK,mac=$MAC"
SHARE_DEVICE="virtio-fs,sharedDir=$PROJECT_DIR,mountTag=workspace"

running() {
  local pidfile="$VM_DIR/$1.pid"
  [ -s "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}

if running vfkit; then
  echo "VM is already running."
else
  rm -f "$VFKIT_SOCK"
  if [ ! -f "$EFI_STORE" ]; then
    EFI_BOOT="$EFI_BOOT,create"
  fi

  nohup "$VFKIT" --cpus "$CPUS" --memory "$MEMORY" \
    --bootloader "$EFI_BOOT" \
    --cloud-init "$CLOUD_INIT" \
    --device "virtio-blk,path=$VM_DIR/disk.raw" \
    --device "$NET_DEVICE" \
    --device "$SHARE_DEVICE" \
    --device "virtio-serial,logFilePath=$VM_DIR/console.log" \
    --device virtio-rng \
    --restful-uri "unix://$VFKIT_SOCK" \
    < /dev/null > "$VM_DIR/vfkit.log" 2>&1 &
  echo "$!" > "$VM_DIR/vfkit.pid"
fi
