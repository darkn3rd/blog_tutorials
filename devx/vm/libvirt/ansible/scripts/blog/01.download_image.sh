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
# verify it (sha256sum prints OK or FAILED)
if curl -fsSL -o "$IMAGE_DIR/SHA256SUMS" "$IMAGE_URL/SHA256SUMS"; then
  awk -v file="*$IMAGE" -v path="$IMAGE_DIR/$IMAGE" \
      '$2 == file { print $1 "  " path }' "$IMAGE_DIR/SHA256SUMS" \
    | sha256sum -c
fi
