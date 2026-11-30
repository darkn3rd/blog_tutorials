# Copy a local file into a new raw volume in the storage pool
upload_file() {
  local VOLUME="$1" FILE="$2" SIZE

  # Size the volume to match the file exactly
  SIZE=$(stat -c %s "$FILE") || return 1
  virsh vol-create-as "$POOL" "$VOLUME" "$SIZE" --format raw ||
    return 1

  # Remove the half-created volume if the upload fails
  if ! virsh vol-upload --pool "$POOL" "$VOLUME" "$FILE"; then
    virsh vol-delete --pool "$POOL" "$VOLUME"
    return 1
  fi
}

# Upload the base image once
if virsh vol-info --pool "$POOL" "$IMAGE" >/dev/null 2>&1; then
  echo "skip: volume $IMAGE already in pool $POOL"
elif upload_file "$IMAGE" "$IMAGE_DIR/$IMAGE"; then
  echo "ok: uploaded $IMAGE to pool $POOL"
else
  echo "error: could not upload $IMAGE" >&2
fi
