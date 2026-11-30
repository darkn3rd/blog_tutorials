# shellcheck shell=bash
#
# Checks for scripts/doctor: can this machine run the libvirt tutorial?
# Sourced, never executed.
#
# Read-only: it reports problems and collects the commands that fix
# them for this distribution (Debian/Ubuntu, Arch, Fedora, openSUSE).
# Adapted from the doctor in https://github.com/darkn3rd/hako
# (scripts/doctor-lib.sh).
#
# Expects the variables from scripts/defaults.sh. doctor_main returns
# 1 if any check fails; warnings do not fail it.
#
# DOCTOR_OS_RELEASE (a file in /etc/os-release format) stands in for
# /etc/os-release, to preview the install hints for another distro.
# Only the hints change; the checks still look at this machine.

# Colour the marks and headings only on a terminal, and never when
# NO_COLOR is set. Warnings are orange with 256 colours, else yellow.
GREEN="" RED="" ORANGE="" HEADING="" RESET=""
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  GREEN=$'\033[32m' RED=$'\033[31m' HEADING=$'\033[1;36m' RESET=$'\033[0m'
  if (($(tput colors 2>/dev/null || echo 8) >= 256)); then
    ORANGE=$'\033[38;5;214m'
  else
    ORANGE=$'\033[33m'
  fi
fi

ERRORS=0
WARNINGS=0
FIXES=()
TOOLS_MISSING=0

# Each takes its message as one or more words, so long messages can
# be split across lines in the source
ok() { printf '  %s✓%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() {
  printf '  %s⚠%s %s\n' "$ORANGE" "$RESET" "$*"
  WARNINGS=$((WARNINGS + 1))
}
fail() {
  printf '  %s✗%s %s\n' "$RED" "$RESET" "$*"
  ERRORS=$((ERRORS + 1))
}
note() { printf '    %s\n' "$*"; }
fix() { FIXES+=("$*"); }
section() { printf '\n%s=== %s ===%s\n' "$HEADING" "$1" "$RESET"; }
have() { command -v "$1" >/dev/null 2>&1; }

# First dotted version number in a string: "QEMU emulator 6.2.0" -> 6.2.0
version_of() { grep -Eo '[0-9]+(\.[0-9]+)+' <<<"$1" | head -1; }

# Every virsh call names the connection, so the fixes printed below
# work when pasted into any shell (no alias needed)
VIRSH="virsh -c $LIBVIRT_URI"

# ---------------------------------------------------------------------
# Platform and install hints
# ---------------------------------------------------------------------

# Sets HOST_OS, HOST_ARCH, DISTRO_NAME, IS_WSL (0|1) and
# PKG (apt|pacman|dnf|zypper|unknown).
detect_platform() {
  local -r OS_RELEASE=${DOCTOR_OS_RELEASE:-/etc/os-release}
  local IDS
  HOST_OS=$(uname -s)
  HOST_ARCH=$(uname -m)
  PKG=unknown
  IS_WSL=0

  # $(...) already runs in a subshell, so os-release's variables do not
  # leak. Its path is only known at run time, so shellcheck cannot
  # follow it.
  # shellcheck source=/dev/null
  IDS=$(
    . "$OS_RELEASE" 2>/dev/null
    echo "${ID:-} ${ID_LIKE:-}"
  )
  # shellcheck source=/dev/null
  DISTRO_NAME=$(
    . "$OS_RELEASE" 2>/dev/null
    echo "${PRETTY_NAME:-${ID:-unknown}}"
  )
  case " $IDS " in
    *" debian "* | *" ubuntu "*) PKG=apt ;;
    *" arch "*) PKG=pacman ;;
    *" fedora "* | *" rhel "* | *" centos "*) PKG=dnf ;;
    *" suse "* | *" opensuse "*) PKG=zypper ;;
  esac
  if grep -qi microsoft /proc/version 2>/dev/null; then
    IS_WSL=1
  fi
}

# install_hint REQUIREMENT: the command that installs it here
install_hint() {
  case "$PKG:$1" in
    apt:qemu) echo "sudo apt-get install qemu-system-x86" ;;
    apt:qemu-img) echo "sudo apt-get install qemu-utils" ;;
    apt:libvirt)
      echo "sudo apt-get install libvirt-daemon-system libvirt-clients"
      ;;
    apt:ssh) echo "sudo apt-get install openssh-client" ;;
    apt:*) echo "sudo apt-get install $1" ;;

    pacman:qemu) echo "sudo pacman -S qemu-base" ;;
    pacman:qemu-img) echo "sudo pacman -S qemu-img" ;;
    pacman:libvirt)
      echo "sudo pacman -S libvirt dnsmasq" \
        "&& sudo systemctl enable --now libvirtd"
      ;;
    pacman:ssh) echo "sudo pacman -S openssh" ;;
    pacman:*) echo "sudo pacman -S $1" ;;

    dnf:qemu) echo "sudo dnf install qemu-kvm" ;;
    dnf:qemu-img) echo "sudo dnf install qemu-img" ;;
    dnf:libvirt)
      echo "sudo dnf install libvirt" \
        "&& sudo systemctl enable --now libvirtd"
      ;;
    dnf:ssh) echo "sudo dnf install openssh-clients" ;;
    dnf:*) echo "sudo dnf install $1" ;;

    zypper:qemu) echo "sudo zypper install qemu-x86" ;;
    zypper:qemu-img) echo "sudo zypper install qemu-tools" ;;
    zypper:libvirt)
      echo "sudo zypper install libvirt" \
        "&& sudo systemctl enable --now libvirtd"
      ;;
    zypper:ssh) echo "sudo zypper install openssh-clients" ;;
    zypper:*) echo "sudo zypper install $1" ;;

    *) echo "install $1 with your package manager" ;;
  esac
}

# ---------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------

check_platform() {
  section "Platform"
  if [[ $HOST_OS != Linux ]]; then
    fail "$HOST_OS is not supported: this tutorial needs Linux with KVM"
    return 1
  fi
  ok "Linux, $DISTRO_NAME ($HOST_ARCH)"

  if [[ $HOST_ARCH != x86_64 ]]; then
    fail "domain.xml and the cloud image are x86_64; this is $HOST_ARCH"
    return 1
  fi
  if ((IS_WSL)); then
    note "WSL2 works only with nested virtualization (/dev/kvm)."
  fi
  if [[ $PKG == unknown ]]; then
    warn "unrecognised distribution: install hints below are generic"
  fi
}

check_virtualization() {
  section "Hardware virtualization"
  if [[ -e /dev/kvm ]]; then
    ok "/dev/kvm exists"
  else
    fail "/dev/kvm does not exist (VMs would run without KVM, very slowly)"
    if ((IS_WSL)); then
      fix "set nestedVirtualization=true under [wsl2] in" \
        "%UserProfile%\\.wslconfig, then: wsl --shutdown"
    elif grep -Eqw 'vmx|svm' /proc/cpuinfo 2>/dev/null; then
      fix "sudo modprobe kvm_intel   # or kvm_amd on AMD"
    else
      fix "enable VT-x / AMD-V in the firmware (BIOS/UEFI) settings"
    fi
  fi

  # Under qemu:///system QEMU runs as libvirt's own user, so only a
  # session connection needs your user to open /dev/kvm
  if [[ $LIBVIRT_URI == qemu:///session && -e /dev/kvm ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then
      ok "/dev/kvm is usable by you (needed for qemu:///session)"
    else
      fail "no read/write access to /dev/kvm (needed for qemu:///session)"
      fix "sudo usermod -aG kvm \"\$USER\"   # then log out and back in"
    fi
  fi
}

# tool_version CMD: print its version, or nothing
tool_version() {
  case $1 in
    virsh) virsh --version 2>/dev/null ;;
    qemu-system-x86_64 | ansible-playbook | rsync | mformat | curl)
      version_of "$("$1" --version 2>/dev/null | head -1)"
      ;;
  esac
}

# check_cmd CMD REQUIREMENT WHY
check_cmd() {
  local -r CMD=$1 REQ=$2 WHY=$3
  local VERSION
  if have "$CMD"; then
    VERSION=$(tool_version "$CMD")
    ok "$CMD${VERSION:+ $VERSION}"
  else
    fail "$CMD not found ($WHY)"
    fix "$(install_hint "$REQ")"
    TOOLS_MISSING=1
  fi
}

check_tools() {
  section "Tools"
  check_cmd qemu-system-x86_64 qemu "runs the VM"
  check_cmd qemu-img qemu-img "libvirt uses it to create qcow2 disks"
  check_cmd virsh libvirt "talks to libvirt"
  check_cmd mformat mtools "builds the cloud-init seed"
  check_cmd mcopy mtools "builds the cloud-init seed"
  check_cmd curl curl "downloads the cloud image"
  check_cmd sha256sum coreutils "verifies the cloud image"
  check_cmd ssh-keygen ssh "creates the VM's SSH key"
  check_cmd ssh ssh "logs into the VM"
  check_cmd rsync rsync "copies the project to the VM"
  check_cmd ansible-playbook ansible "provisions the VM"
}

# True if NAME is one of the groups of THIS login session. Exact match:
# grep -w would also accept "libvirt-qemu" for "libvirt".
in_session_group() { id -nG | tr ' ' '\n' | grep -qx "$1"; }

# True if the group database lists USER as a member of GROUP
in_group_db() {
  getent group "$1" | cut -d: -f4 | tr ',' '\n' | grep -qx "$2"
}

check_daemon() {
  local UNIT ACTIVE=""
  if ! have systemctl; then
    warn "no systemctl: cannot tell whether the libvirt daemon runs"
    return
  fi
  # libvirtd (monolithic) or virtqemud (modular), often socket-started
  for UNIT in libvirtd.service libvirtd.socket \
    virtqemud.service virtqemud.socket; do
    if systemctl is-active --quiet "$UNIT"; then
      ACTIVE=$UNIT
      break
    fi
  done
  if [[ -n $ACTIVE ]]; then
    ok "libvirt daemon: $ACTIVE is active"
  else
    fail "no libvirt daemon is running"
    fix "sudo systemctl enable --now libvirtd"
  fi
}

check_group() {
  local -r ME=$(id -un)
  if [[ $LIBVIRT_URI != qemu:///system || $ME == root ]]; then
    return
  fi
  if in_session_group libvirt; then
    ok "this login session is in the libvirt group"
  elif ! getent group libvirt >/dev/null; then
    fail "there is no libvirt group (is libvirt installed?)"
    fix "$(install_hint libvirt)"
  elif in_group_db libvirt "$ME"; then
    fail "you are in the libvirt group, but this login session predates it"
    fix "log out and back in   # or, for this shell only: newgrp libvirt"
  else
    fail "you are not in the libvirt group"
    fix "sudo usermod -aG libvirt \"\$USER\"   # then log out and back in"
  fi
}

# pool_gib_free: free space in POOL as whole GiB, from virsh pool-info
pool_gib_free() {
  LC_ALL=C virsh pool-info "$POOL" 2>/dev/null \
    | awk '/^Available:/ {
        v = $2
        if ($3 == "TiB") v *= 1024
        else if ($3 == "MiB") v /= 1024
        else if ($3 == "KiB") v /= 1048576
        printf "%d\n", v
      }'
}

check_pool() {
  local INFO FREE
  if ! INFO=$(LC_ALL=C virsh pool-info "$POOL" 2>/dev/null); then
    fail "no storage pool \"$POOL\""
    fix "$VIRSH pool-define-as $POOL dir --target /var/lib/libvirt/images" \
      "&& $VIRSH pool-build $POOL && $VIRSH pool-start $POOL" \
      "&& $VIRSH pool-autostart $POOL"
    return
  fi
  if grep -q '^State: *running' <<<"$INFO"; then
    ok "storage pool \"$POOL\" is running"
  else
    fail "storage pool \"$POOL\" is not running"
    fix "$VIRSH pool-start $POOL"
  fi
  if ! grep -q '^Autostart: *yes' <<<"$INFO"; then
    warn "storage pool \"$POOL\" does not start at boot"
    fix "$VIRSH pool-autostart $POOL"
  fi

  # The base image is ~1 GiB; the VM's disk grows up to DISK_SIZE
  FREE=$(pool_gib_free)
  if [[ -z $FREE ]]; then
    warn "could not read free space in pool \"$POOL\""
  elif ((FREE >= 10)); then
    ok "pool \"$POOL\" has $FREE GiB free"
  else
    warn "pool \"$POOL\" has only $FREE GiB free" \
      "(the VM disk can grow to $DISK_SIZE)"
  fi
}

check_network() {
  local INFO
  if ! INFO=$(LC_ALL=C virsh net-info "$NETWORK" 2>/dev/null); then
    fail "no libvirt network \"$NETWORK\""
    if [[ $NETWORK == default ]]; then
      fix "$VIRSH net-define /usr/share/libvirt/networks/default.xml" \
        "&& $VIRSH net-start default && $VIRSH net-autostart default"
    fi
    return
  fi
  if grep -q '^Active: *yes' <<<"$INFO"; then
    ok "network \"$NETWORK\" is active" \
      "(bridge $(awk '/^Bridge:/ { print $2 }' <<<"$INFO"))"
  else
    fail "network \"$NETWORK\" is not active"
    fix "$VIRSH net-start $NETWORK"
  fi
  if ! grep -q '^Autostart: *yes' <<<"$INFO"; then
    warn "network \"$NETWORK\" does not start at boot"
    fix "$VIRSH net-autostart $NETWORK"
  fi
}

# Not problems, just what `vm up` or the blog steps will find
report_state() {
  local STATE
  if virsh vol-info --pool "$POOL" "$IMAGE" >/dev/null 2>&1; then
    ok "base image volume $IMAGE is in pool \"$POOL\""
  else
    note "base image volume not uploaded yet (step 02 or vm up does it)"
  fi
  if virsh dominfo "$NAME" >/dev/null 2>&1; then
    STATE=$(LC_ALL=C virsh domstate "$NAME" 2>/dev/null)
    note "VM \"$NAME\" already exists ($STATE); destroy it to rebuild"
  fi
}

check_libvirt() {
  section "libvirt ($LIBVIRT_URI)"
  check_daemon
  check_group
  if ! have virsh; then
    return
  fi
  if virsh uri >/dev/null 2>&1; then
    ok "connected to $LIBVIRT_URI"
  else
    fail "cannot connect to $LIBVIRT_URI"
    note "fix the daemon or group problems above first"
    return
  fi
  check_pool
  check_network
  report_state
}

check_project() {
  section "Project ($PROJECT_DIR)"
  local FILE MISSING=""
  for FILE in domain.xml cloud-init/user-data cloud-init/meta-data \
    playbook.yaml inventory.yaml ansible.cfg; do
    if [[ ! -f $PROJECT_DIR/$FILE ]]; then
      MISSING+=" $FILE"
    fi
  done
  if [[ -z $MISSING ]]; then
    ok "domain.xml, cloud-init/, playbook and inventory present"
  else
    fail "missing:$MISSING"
    fix "run from a full checkout of devx/vm/libvirt/ansible"
  fi

  if [[ -f $IMAGE_DIR/$IMAGE ]]; then
    ok "cloud image already downloaded"
    return
  fi
  local AVAIL_KB
  AVAIL_KB=$(df -Pk "$PROJECT_DIR" 2>/dev/null | awk 'NR == 2 { print $4 }')
  if [[ -z $AVAIL_KB ]]; then
    warn "could not read free disk space for $PROJECT_DIR"
  elif ((AVAIL_KB >= 2 * 1024 * 1024)); then
    ok "$((AVAIL_KB / 1024 / 1024)) GiB free for the ~1 GiB cloud image"
  else
    warn "only $((AVAIL_KB / 1024)) MiB free; the cloud image is ~1 GiB"
  fi
}

doctor_main() {
  printf 'Checking this machine for the libvirt tutorial (VM "%s")\n' \
    "$NAME"
  detect_platform
  if check_platform; then
    check_virtualization
    check_tools
    check_libvirt
    check_project
  fi
  echo

  # The project's mise.toml installs the Debian/Ubuntu packages
  if ((TOOLS_MISSING)) \
    && [[ $PKG == apt && -f $PROJECT_DIR/mise.toml ]] \
    && have mise; then
    FIXES=("mise run deps   # installs libvirt, mtools, rsync, Ansible"
      "${FIXES[@]}")
  fi
  if ((${#FIXES[@]})); then
    printf '%s=== To fix ===%s\n' "$HEADING" "$RESET"
    printf '  %s\n' "${FIXES[@]}" | awk '!seen[$0]++'
    echo
  fi
  echo "$ERRORS error(s), $WARNINGS warning(s)"
  ((ERRORS == 0))
}
