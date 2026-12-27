mkdir -p "$IMAGE_DIR"

# Download the cloud image once; a .part file avoids keeping a
# half-finished download if curl is interrupted
if [ -f "$IMAGE_DIR/$IMAGE" ]; then
  echo "skip: $IMAGE already downloaded"
else
  curl -fL --progress-bar -o "$IMAGE_DIR/$IMAGE.part" \
      "$IMAGE_URL/$IMAGE" \
    && mv "$IMAGE_DIR/$IMAGE.part" "$IMAGE_DIR/$IMAGE" \
    && echo "ok: downloaded $IMAGE"
fi

# Fetch the checksum manifest, pick out the line for our image, and
# verify it (shasum prints OK or FAILED)
if curl -fsSL -o "$IMAGE_DIR/SHA256SUMS" "$IMAGE_URL/SHA256SUMS"; then
  awk -v file="*$IMAGE" -v path="$IMAGE_DIR/$IMAGE" \
      '$2 == file { print $1 "  " path }' "$IMAGE_DIR/SHA256SUMS" \
    | shasum -a 256 -c
fi

# Ubuntu publishes qcow2, but Apple's Virtualization framework only
# reads raw disks, so convert the image once
if [ -f "$IMAGE_DIR/$RAW_IMAGE" ]; then
  echo "skip: $RAW_IMAGE already converted"
else
  qemu-img convert -O raw \
      "$IMAGE_DIR/$IMAGE" "$IMAGE_DIR/$RAW_IMAGE.part" \
    && mv "$IMAGE_DIR/$RAW_IMAGE.part" "$IMAGE_DIR/$RAW_IMAGE" \
    && echo "ok: converted $IMAGE to $RAW_IMAGE"
fi
