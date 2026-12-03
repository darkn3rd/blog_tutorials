# shellcheck shell=bash
#
# Defaults for scripts/vm. Sourced, never executed.
#
# Every value can be overridden from the environment. The names match
# scripts/blog/env.sh, so a shell that has pasted env.sh drives `vm`
# with the same settings.

# Project root: the directory holding Makefile and cloud-init/
: "${PROJECT_DIR:=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"

# The guest runs the Mac's architecture, and Ubuntu names its images
# for it: arm64 on Apple Silicon, amd64 on an Intel Mac. Anything else
# stays empty, and `vm` stops with a clear message when it needs it.
if [[ -z ${ARCH:-} ]]; then
  case "$(uname -m)" in
    arm64) ARCH=arm64 ;;
    x86_64) ARCH=amd64 ;;
    *) ARCH= ;;
  esac
fi

: "${CPUS:=2}"
: "${MEMORY:=4096}" # MiB
: "${DISK_SIZE:=20G}"
: "${SSH_PORT:=2222}"
: "${HTTP_PORT:=8080}"
: "${PROVISION:=false}"

: "${VM_DIR:=$PROJECT_DIR/.vm}"
: "${SEED_DIR:=$VM_DIR/cloud-init}"
: "${IMAGE_DIR:=$PROJECT_DIR/images}"
: "${IMAGE:=ubuntu-26.04-server-cloudimg-$ARCH.img}"
: "${RAW_IMAGE:=${IMAGE%.img}.raw}"
: "${IMAGE_URL:=https://cloud-images.ubuntu.com/releases/26.04/release}"

: "${DISK:=$VM_DIR/disk.raw}"
: "${SSH_KEY:=$VM_DIR/id_ed25519}"
: "${SSH_CONFIG:=$VM_DIR/ssh_config}"
: "${SSH_HOST:=vfkit-dev}"
: "${NET_SOCK:=$VM_DIR/net.sock}"
: "${PROXY_SOCK:=$VM_DIR/gvproxy.sock}"
: "${VFKIT_SOCK:=$VM_DIR/vfkit.sock}"

# gvproxy gives the guest this address for this MAC address, and its
# port forwards point there
: "${GUEST_MAC:=5a:94:ef:e4:0c:ee}"
: "${GUEST_IP:=192.168.127.2}"

# vfkit and gvproxy: VFKIT and GVPROXY, if set, name the copies to
# use. Otherwise vm looks on the PATH, then in Podman's install, then
# in BIN_DIR, where `vm fetch` downloads these releases. Both releases
# are universal binaries, so the download works on either kind of Mac.
# vfkit publishes no checksums, so VFKIT_SHA256 is the SHA-256 of its
# v0.6.4 file.
: "${BIN_DIR:=$PROJECT_DIR/bin}"
: "${VFKIT_URL:=https://github.com/crc-org/vfkit/releases/download/v0.6.4/vfkit}"
: "${VFKIT_SHA256:=0ed83fc8ca7aa708598835480dba1362406aa7cd1dab3b27464eb76327d9652d}"
: "${GVPROXY_URL:=https://github.com/containers/gvisor-tap-vsock/releases/download/v0.9.1}"

# Seconds to wait for gvproxy's sockets, for SSH, and for a clean
# shutdown
: "${SOCKET_TIMEOUT:=5}"
: "${WAIT_TIMEOUT:=120}"
: "${HALT_TIMEOUT:=60}"
