# Copy the project to /workspace on the VM, leaving out local state
rsync -a --delete \
  --exclude '/.vm/' \
  --exclude '/images/' \
  -e "ssh -F \"$SSH_CONFIG\"" \
  ./ libvirt-dev:/workspace/ &&
  echo "ok: synced project to libvirt-dev:/workspace/"
