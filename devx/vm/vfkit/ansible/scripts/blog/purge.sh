# Delete the downloaded image, its raw copy and checksum manifest;
# the VM's disk is a clone, so it keeps working without them
rm -f "${IMAGE_DIR:?}/${IMAGE:?}" "$IMAGE_DIR/${RAW_IMAGE:?}" \
    "$IMAGE_DIR/SHA256SUMS" &&
  echo "ok: removed downloaded files from $IMAGE_DIR"
