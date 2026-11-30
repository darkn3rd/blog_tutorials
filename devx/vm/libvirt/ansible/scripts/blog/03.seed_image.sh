mkdir -p "$VM_DIR/seed"

# Create an SSH keypair once so the VM can trust your machine
if [ -f "$SSH_KEY" ]; then
  echo "skip: SSH key $SSH_KEY exists"
else
  ssh-keygen -q -t ed25519 -N '' -C libvirt-example -f "$SSH_KEY" &&
    echo "ok: created SSH key $SSH_KEY"
fi

# Inject your public key into user-data; copy meta-data beside it
PUBLIC_KEY=$(cat "$SSH_KEY.pub") \
  && sed "s|@SSH_KEY@|$PUBLIC_KEY|" cloud-init/user-data \
       > "$VM_DIR/seed/user-data" \
  && cp cloud-init/meta-data "$VM_DIR/seed/meta-data" \
  && echo "ok: wrote cloud-init files to $VM_DIR/seed"

# Build a fresh FAT image labelled CIDATA with mtools (no ISO tool)
rm -f "$VM_DIR/seed.img"
mformat -i "$VM_DIR/seed.img" -C -f 1440 -v CIDATA :: \
  && mcopy -i "$VM_DIR/seed.img" \
       "$VM_DIR/seed/user-data" "$VM_DIR/seed/meta-data" :: \
  && echo "ok: built $VM_DIR/seed.img"
