# Usage: source env.sh   (works in bash and zsh)
# No "set -e" here: it would apply to your interactive shell.
 
export PODMAN_LIBEXEC="$(brew --prefix podman)/libexec/podman"
export VFKIT="$PODMAN_LIBEXEC/vfkit"
export GVPROXY="$PODMAN_LIBEXEC/gvproxy"

# Directory containing this file, wherever you source it from
export PROJECT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null && pwd
)"
export VM_DIR="$PROJECT_DIR/.vm"
export SEED_DIR="$VM_DIR/cloud-init"
export SSH_KEY="$VM_DIR/id_ed25519"
 
export IMAGE_URL="https://cloud-images.ubuntu.com/releases/26.04/release"
export IMAGE_NAME="ubuntu-26.04-server-cloudimg-arm64"
export DISK_SIZE=20G
export CPUS=2
export MEMORY=4096
export SSH_PORT=2222
 
export NET_SOCK="$VM_DIR/net.sock"
export PROXY_SOCK="$VM_DIR/gvproxy.sock"
export VFKIT_SOCK="$VM_DIR/vfkit.sock"
