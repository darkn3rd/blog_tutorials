# shellcheck shell=bash
#
# Defaults for scripts/vm. Sourced, never executed.
#
# Every value can be overridden from the environment. The names match
# scripts/blog/env.sh, so a shell that has pasted env.sh drives `vm`
# with the same settings.

# Project root: the directory holding domain.xml and cloud-init/
: "${PROJECT_DIR:=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"

: "${LIBVIRT_URI:=qemu:///system}"
: "${POOL:=default}"
: "${NETWORK:=default}"
: "${NAME:=dev}"
: "${MEMORY:=4096}"
: "${CPUS:=2}"
: "${DISK_SIZE:=20G}"

: "${VM_DIR:=$PROJECT_DIR/.vm}"
: "${IMAGE_DIR:=$PROJECT_DIR/images}"
: "${IMAGE:=ubuntu-26.04-server-cloudimg-amd64.img}"
: "${IMAGE_URL:=https://cloud-images.ubuntu.com/releases/26.04/release}"

: "${DISK_VOL:=${NAME}.qcow2}"
: "${SEED_VOL:=${NAME}-seed.img}"
: "${SSH_KEY:=$VM_DIR/id_ed25519}"
: "${SSH_CONFIG:=$VM_DIR/ssh_config}"
: "${SSH_HOST:=libvirt-dev}"
: "${PROVISION:=false}"

# Seconds to wait for a DHCP lease, for SSH, and for a clean shutdown
: "${WAIT_TIMEOUT:=120}"
: "${HALT_TIMEOUT:=60}"

# Scripts cannot use the blog's `alias virsh=...`; virsh reads this
# variable instead whenever --connect is not given.
export LIBVIRT_DEFAULT_URI="$LIBVIRT_URI"
