(
  set -e
  mkdir -p "$SEED_DIR"

  # Create VM disk
  if [ ! -f "$VM_DIR/disk.raw" ]; then
    # use copy-on-write APFS feature clonefile
    cp -c "images/$IMAGE_NAME.raw" "$VM_DIR/disk.raw"
    # enlarge disk
    truncate -s "$DISK_SIZE" "$VM_DIR/disk.raw"
  fi

  # Create an SSH key pair
  if [ ! -f "$SSH_KEY" ]; then
    ssh-keygen -q -t ed25519 -N '' -C vfkit-example -f "$SSH_KEY"
  fi

  PUBLIC_KEY=$(cat "$SSH_KEY.pub")
  HOST_UID=$(id -u)

  # Generate cloud-init files from templates
  sed -e "s|@SSH_KEY@|$PUBLIC_KEY|" -e "s|@UID@|$HOST_UID|" \
    cloud-init/user-data > "$SEED_DIR/user-data"
  cp cloud-init/meta-data "$SEED_DIR/meta-data"
)
