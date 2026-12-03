# shellcheck shell=bash
#
# Helpers and checks shared by the xhyve doctors. Sourced, never run.
# The doctors are read-only: they report, and print the commands that would fix things.
# Written for bash 3.2, the bash macOS ships. No `set -e`: failing checks are expected.

GREEN='' YELLOW='' RED='' BOLD='' RESET=''
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  GREEN=$'\033[32m' YELLOW=$'\033[33m' RED=$'\033[31m' BOLD=$'\033[1m' RESET=$'\033[0m'
fi

FAILS=0
WARNS=0
FIXES=()

ok() { printf '  %s✓%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() {
  printf '  %s!%s %s\n' "$YELLOW" "$RESET" "$*"
  WARNS=$((WARNS + 1))
}
fail() {
  printf '  %s✗%s %s\n' "$RED" "$RESET" "$*"
  FAILS=$((FAILS + 1))
}
section() { printf '\n%s%s%s\n' "$BOLD" "$1" "$RESET"; }
have() { command -v "$1" >/dev/null 2>&1; }

# fix COMMAND: remember a remedy, once
fix() {
  local F
  for F in ${FIXES[@]+"${FIXES[@]}"}; do
    [[ $F == "$1" ]] && return 0
  done
  FIXES+=("$1")
}

# check_cmd CMD WHY FIX
check_cmd() {
  if have "$1"; then
    ok "$1 ($(command -v "$1"))"
  else
    fail "$1 is missing: $2"
    fix "$3"
  fi
}

# Print the remedies and exit: 1 if any check failed, 0 otherwise
summary() {
  local F
  section "Summary"
  printf '  %s failed, %s warnings\n' "$FAILS" "$WARNS"
  if ((${#FIXES[@]})); then
    section "To fix"
    for F in "${FIXES[@]}"; do
      printf '  %s\n' "$F"
    done
  fi
  ((FAILS == 0))
  exit
}

check_platform() {
  section "Platform"
  # ask the kernel: uname says x86_64 under Rosetta on Apple Silicon
  if [[ $(uname -s) != Darwin ]]; then
    fail "not macOS: xhyve needs Apple's Hypervisor framework"
  elif [[ $(sysctl -n hw.optional.arm64 2>/dev/null) == 1 ]]; then
    fail "Apple Silicon: xhyve only runs on Intel Macs"
  else
    ok "Intel Mac, macOS $(sw_vers -productVersion)"
  fi
  if [[ $(sysctl -n kern.hv_support 2>/dev/null) == 1 ]]; then
    ok "Hypervisor framework is available"
  else
    fail "no hardware virtualization (kern.hv_support is not 1)"
  fi
  if have mise; then
    ok "mise: the Makefiles use it to download"
  else
    fail "mise is missing: the Makefiles use it to download"
    fix "brew install mise"
  fi
}

check_clt() {
  if xcode-select -p >/dev/null 2>&1; then
    ok "Command Line Tools ($(xcode-select -p))"
  else
    fail "Command Line Tools are missing: they provide git, make and the compiler"
    fix "xcode-select --install"
  fi
}

# check_xhyve_build BINARY HOW_TO_COMPILE
check_xhyve_build() {
  local -r BIN=$1 HOW=$2
  section "${BIN##*/}"
  check_clt
  if [[ -x $BIN ]]; then
    ok "compiled: $BIN"
    if codesign -d --entitlements - "$BIN" 2>/dev/null | grep -q com.apple.security.hypervisor; then
      ok "signed with the hypervisor entitlement"
    else
      fail "no hypervisor entitlement, so it can't start a VM"
      fix "rm $BIN && $HOW"
    fi
  else
    warn "not compiled yet"
    fix "$HOW"
  fi
}

# check_gvproxy OUT_DIR HOW_TO_FETCH
check_gvproxy() {
  local -r BIN=$1/gvproxy HOW=$2
  section "gvproxy"
  if [[ -x $BIN ]]; then
    ok "$("$BIN" -version 2>/dev/null): $BIN"
  else
    warn "not downloaded yet"
    fix "$HOW"
  fi
}

# ---------------------------------------------------------------------
# Checks both tutorials share
# ---------------------------------------------------------------------

check_vm_tools() {
  section "Tools"
  check_cmd qemu-img "converts the Ubuntu image to raw" "brew install qemu"
  check_cmd ansible-playbook "configures the VM" "brew install ansible"
  check_cmd hdiutil "makes the cloud-init seed" "reinstall macOS command line utilities"
  check_cmd ssh "reaches the VM" "xcode-select --install"
  check_cmd curl "downloads and checks the web page" "brew install curl"
}

# check_downloads TUTORIAL_DIR
check_downloads() {
  local -r DIR=$1
  local PATTERN FOUND
  section "Ubuntu files"
  for PATTERN in '*-cloudimg-amd64.img' '*-vmlinuz-generic' '*-initrd-generic'; do
    # shellcheck disable=SC2086 # the pattern is meant to expand
    FOUND=$(cd "$DIR/images" 2>/dev/null && ls $PATTERN 2>/dev/null | head -1)
    if [[ -n $FOUND ]]; then
      ok "$FOUND"
    else
      warn "not downloaded: $PATTERN"
      fix "make -C $DIR fetch"
    fi
  done
}
