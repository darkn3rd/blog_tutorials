(
  set -e -o pipefail
  mkdir -p images
  cd images

  IMAGE="$IMAGE_NAME.img"
  curl -fL --progress-bar -o "$IMAGE" "$IMAGE_URL/$IMAGE"
  curl -fsSL -o SHA256SUMS "$IMAGE_URL/SHA256SUMS"

  awk -v file="*$IMAGE" '
    $2 == file { print; found = 1 }
    END { if (!found) exit 1 }
  ' SHA256SUMS | shasum -a 256 -c

  # convert from QCOW2 to raw disk layout
  qemu-img convert -O raw "$IMAGE" "$IMAGE_NAME.raw"
)
