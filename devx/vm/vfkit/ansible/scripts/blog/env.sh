[ -n "$ZSH_VERSION" ] && setopt interactivecomments
# ^ zsh treats pasted "# comment" lines as commands unless this is on

# Usage: source scripts/blog/env.sh   (from the project directory;
# works in bash and zsh)
# No "set -e" here: it would apply to your interactive shell.

# vfkit and gvproxy come with Podman (brew install podman); to use
# other copies, export VFKIT or GVPROXY before sourcing this file
PODMAN_LIBEXEC="$(brew --prefix)/opt/podman/libexec/podman"
export VFKIT="${VFKIT:-$PODMAN_LIBEXEC/vfkit}"
export GVPROXY="${GVPROXY:-$PODMAN_LIBEXEC/gvproxy}"

# The guest runs the Mac's architecture; Ubuntu calls it arm64/amd64
if [ "$(uname -m)" = arm64 ]; then ARCH=arm64; else ARCH=amd64; fi

export CPUS=2
export MEMORY=4096          # MiB
export DISK_SIZE="20G"
export SSH_PORT=2222
export HTTP_PORT=8080

export PROJECT_DIR="$PWD"
export VM_DIR="$PWD/.vm"
export SEED_DIR="$VM_DIR/cloud-init"
export IMAGE_DIR="$PWD/images"
export IMAGE="ubuntu-26.04-server-cloudimg-$ARCH.img"
export RAW_IMAGE="${IMAGE%.img}.raw"
export IMAGE_URL="https://cloud-images.ubuntu.com/releases/26.04/release"

export DISK="$VM_DIR/disk.raw"
export SSH_KEY="$VM_DIR/id_ed25519"
export SSH_CONFIG="$VM_DIR/ssh_config"
export NET_SOCK="$VM_DIR/net.sock"
export PROXY_SOCK="$VM_DIR/gvproxy.sock"
export VFKIT_SOCK="$VM_DIR/vfkit.sock"

# gvproxy gives the guest 192.168.127.2 for this MAC address
export GUEST_MAC="5a:94:ef:e4:0c:ee"
export GUEST_IP="192.168.127.2"

# True if .vm/NAME.pid names a live process (vfkit or gvproxy)
running() {
  local pidfile="$VM_DIR/$1.pid"
  [ -s "$pidfile" ] && kill -0 "$(cat "$pidfile")" 2>/dev/null
}
