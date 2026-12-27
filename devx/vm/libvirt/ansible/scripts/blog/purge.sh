# The VM's disk is backed by the base image, so refuse while it exists
if virsh dominfo "$NAME" >/dev/null 2>&1; then
  echo "skip: $NAME still uses the base image; destroy it first" >&2
else
  # Delete the uploaded base image from the storage pool
  if virsh vol-info --pool "$POOL" "$IMAGE" >/dev/null 2>&1; then
    virsh vol-delete --pool "$POOL" "$IMAGE"
  else
    echo "skip: no volume $IMAGE in pool $POOL"
  fi

  # Delete the downloaded image and its checksum manifest
  rm -f "$IMAGE_DIR/$IMAGE" "$IMAGE_DIR/SHA256SUMS" &&
    echo "ok: removed downloaded files from $IMAGE_DIR"
fi
