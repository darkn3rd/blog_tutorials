mkdir -p "$SEED_DIR"

# Clone the raw image as the VM's disk, then grow it; cp -c makes an
# APFS clone, which only uses space for what the guest writes
if [ -f "$DISK" ]; then
  echo "skip: disk $DISK exists"
else
  cp -c "$IMAGE_DIR/$RAW_IMAGE" "$DISK" \
    && truncate -s "$DISK_SIZE" "$DISK" \
    && echo "ok: created $DISK ($DISK_SIZE)"
fi

# Create an SSH keypair once so the VM can trust your machine
if [ -f "$SSH_KEY" ]; then
  echo "skip: SSH key $SSH_KEY exists"
else
  ssh-keygen -q -t ed25519 -N '' -C vfkit-example -f "$SSH_KEY" &&
    echo "ok: created SSH key $SSH_KEY"
fi

# Inject your public key and your Mac's UID (so the guest user can
# write to the shared /workspace) into user-data; copy meta-data
PUBLIC_KEY=$(cat "$SSH_KEY.pub") \
  && sed -e "s|@SSH_KEY@|$PUBLIC_KEY|" -e "s|@UID@|$(id -u)|" \
       cloud-init/user-data > "$SEED_DIR/user-data" \
  && cp cloud-init/meta-data "$SEED_DIR/meta-data" \
  && echo "ok: wrote cloud-init files to $SEED_DIR"

# Write a project-scoped SSH config; gvproxy forwards the guest's
# SSH server to 127.0.0.1:$SSH_PORT
cat > "$SSH_CONFIG" <<EOF
Host vfkit-dev
  HostName 127.0.0.1
  Port $SSH_PORT
  User ubuntu
  IdentityFile "$SSH_KEY"
  IdentitiesOnly yes
  BatchMode yes
  ConnectTimeout 5
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "$VM_DIR/known_hosts"
EOF
echo "ok: wrote $SSH_CONFIG"
