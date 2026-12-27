# Usage: source env.sh   (works in bash and zsh)
# No "set -e" here: it would apply to your interactive shell.

# zsh treats pasted "# comment" lines as commands unless this is on
[ -n "$ZSH_VERSION" ] && setopt interactivecomments

export LIBVIRT_URI="qemu:///system"
export POOL="default"
export NETWORK="default"
export NAME="dev"
export MEMORY=4096
export CPUS=2
export DISK_SIZE="20G"

export VM_DIR="$PWD/.vm"
export IMAGE_DIR="$PWD/images"
export IMAGE="ubuntu-26.04-server-cloudimg-amd64.img"
export IMAGE_URL="https://cloud-images.ubuntu.com/releases/26.04/release"

export DISK_VOL="${NAME}.qcow2"
export SEED_VOL="${NAME}-seed.img"
export SSH_KEY="$VM_DIR/id_ed25519"
export SSH_CONFIG="$VM_DIR/ssh_config"
export PROVISION=false

alias virsh='command virsh --connect "$LIBVIRT_URI"'
