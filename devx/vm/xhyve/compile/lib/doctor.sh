# shellcheck shell=bash
#
# Helpers and checks shared by the xhyve doctors. Sourced, never run.
# The doctors are read-only: they report, and print the commands that would
# fix things. The output follows the doctor in devx/vm/vfkit/ansible.
# Written for bash 3.2, the bash macOS ships. No `set -e`: failing checks are
# expected and must not stop the run.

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

# Each takes its message as one or more words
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

# First dotted version number in a string: "gvproxy version v0.9.1" -> 0.9.1
version_of() { grep -Eo '[0-9]+(\.[0-9]+)+' <<<"$1" | head -1; }

# True if the PID file names a live process of yours
pid_running() { [[ -f $1 ]] && kill -0 "$(cat "$1")" 2>/dev/null; }

# fix_install CMD: how to get CMD on this Mac. Homebrew if it's installed,
# else MacPorts, else the tool's own install page.
fix_install() {
  local -r CMD=$1
  local BREW="" PORT="" URL=""
  case $CMD in
    mise)
      BREW=mise PORT=mise
      URL=https://mise.jdx.dev/installing-mise.html
      ;;
    qemu-img)
      BREW=qemu PORT=qemu
      ;;
    ansible-playbook)
      BREW=ansible
      PORT='py313-ansible && sudo port select --set ansible py313-ansible'
      URL=https://docs.ansible.com/ansible/latest/installation_guide/intro_installation.html
      ;;
  esac
  if have brew; then
    fix "brew install $BREW"
  elif have port && [[ -n $PORT ]]; then
    fix "sudo port install $PORT"
  else
    if ! have port; then
      fix "no package manager found: Homebrew (https://brew.sh) is the easiest," \
        "or MacPorts (https://www.macports.org/install.php)"
    fi
    fix "$CMD: ${URL:-comes from Homebrew or MacPorts}"
  fi
}

# check_cmd CMD WHY: report CMD's version, or how to install it
check_cmd() {
  local -r CMD=$1 WHY=$2
  local VERSION
  if have "$CMD"; then
    VERSION=$(version_of "$("$CMD" --version 2>&1 | head -1)")
    ok "$CMD${VERSION:+ $VERSION}"
  else
    fail "$CMD not found ($WHY)"
    fix_install "$CMD"
    TOOLS_MISSING=1
  fi
}

# ---------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------

# Returns 1 when this isn't macOS, as nothing else is worth checking
check_platform() {
  section "Platform"
  if [[ $(uname -s) != Darwin ]]; then
    fail "$(uname -s) is not supported: xhyve needs macOS"
    return 1
  fi
  # ask the kernel: uname says x86_64 under Rosetta on Apple Silicon
  if [[ $(sysctl -n hw.optional.arm64 2>/dev/null) == 1 ]]; then
    fail "macOS $(sw_vers -productVersion), Apple Silicon: xhyve only runs on Intel Macs"
  else
    ok "macOS $(sw_vers -productVersion), Intel"
  fi
  if [[ $(sysctl -n kern.hv_support 2>/dev/null) == 1 ]]; then
    ok "hardware virtualization is available"
  else
    fail "hardware virtualization is not available (kern.hv_support)"
    note "Inside a VM, the host has to allow nested virtualization."
  fi
}

# mise and the Command Line Tools: every doctor needs them
check_base_tools() {
  section "Tools"
  check_cmd mise "the Makefiles use it to download"
  if xcode-select -p >/dev/null 2>&1; then
    ok "Command Line Tools"
  else
    fail "Command Line Tools not found (they provide git, make and the compiler)"
    fix "xcode-select --install"
  fi
}

check_vm_tools() {
  check_base_tools
  check_cmd qemu-img "converts Ubuntu's qcow2 image to a raw disk"
  check_cmd ansible-playbook "provisions the VM"
}

# check_xhyve_build BINARY HOW_TO_COMPILE
check_xhyve_build() {
  local -r BIN=$1 HOW=$2
  if [[ ! -x $BIN ]]; then
    warn "${BIN##*/} not compiled yet"
    fix "$HOW"
    return
  fi
  ok "${BIN##*/} compiled"
  if codesign -d --entitlements - "$BIN" 2>/dev/null | grep -q com.apple.security.hypervisor; then
    ok "${BIN##*/} is signed with the hypervisor entitlement"
  else
    fail "$BIN lacks the com.apple.security.hypervisor entitlement, so it can't start VMs"
    fix "rm $BIN && $HOW"
  fi
}

# check_gvproxy BUILD_DIR HOW_TO_FETCH
check_gvproxy() {
  local -r BIN=$1/gvproxy HOW=$2
  if [[ -x $BIN ]]; then
    ok "gvproxy $(version_of "$("$BIN" -version 2>&1 | head -1)")"
  else
    warn "gvproxy not downloaded yet"
    fix "$HOW"
  fi
}

# check_downloads TUTORIAL_DIR
check_downloads() {
  local -r DIR=$1
  local PATTERN MISSING=0
  for PATTERN in '*-cloudimg-amd64.img' '*-vmlinuz-generic' '*-initrd-generic'; do
    compgen -G "$DIR/images/$PATTERN" >/dev/null || MISSING=1
  done
  if ((MISSING)); then
    note "the Ubuntu files aren't all downloaded yet; make up gets them"
  else
    ok "the Ubuntu image, kernel and initrd are downloaded"
  fi
}

# check_space DIR
check_space() {
  local AVAIL_KB
  AVAIL_KB=$(df -Pk "$1" 2>/dev/null | awk 'NR == 2 { print $4 }')
  if [[ -z $AVAIL_KB ]]; then
    warn "could not read free disk space for $1"
  elif ((AVAIL_KB >= 10 * 1024 * 1024)); then
    ok "$((AVAIL_KB / 1024 / 1024)) GiB free on the project's disk"
  else
    warn "only $((AVAIL_KB / 1024 / 1024)) GiB free on the project's disk;" \
      "the image needs about 5 GiB, and the VM's disk grows"
  fi
}

# check_project DIR SUMMARY FILE...
check_project() {
  local -r DIR=$1 SUMMARY=$2
  local FILE MISSING=""
  shift 2
  section "Project ($DIR)"
  for FILE; do
    [[ -f $DIR/$FILE ]] || MISSING+=" $FILE"
  done
  if [[ -z $MISSING ]]; then
    ok "$SUMMARY present"
  else
    fail "missing:$MISSING"
    fix "run from a full checkout of devx/vm/xhyve"
  fi
}

check_tutorial_project() {
  check_project "$1" "Makefile, cloud-init/, playbook, inventory, site/ and compile/" \
    Makefile mise.toml cloud-init/user-data cloud-init/meta-data playbook.yaml \
    inventory.yaml ansible.cfg site/index.html site/nginx.conf ../../compile/Makefile
}

# summary DIR: print the fixes and the totals; returns 1 if any check failed
summary() {
  local -r DIR=$1
  echo
  # the project's mise.toml installs the missing tools
  if ((TOOLS_MISSING)) && grep -q '^\[tasks.deps\]' "$DIR/mise.toml" 2>/dev/null &&
    have brew && have mise; then
    # ${FIXES[@]+...} keeps bash 3.2 happy under `set -u` when the array is empty
    FIXES=("mise -C $DIR run deps   # installs qemu and Ansible" ${FIXES[@]+"${FIXES[@]}"})
  fi
  if ((${#FIXES[@]})); then
    printf '%s=== To fix ===%s\n' "$HEADING" "$RESET"
    printf '  %s\n' "${FIXES[@]}" | awk '!seen[$0]++'
    echo
  fi
  echo "$ERRORS error(s), $WARNINGS warning(s)"
  ((ERRORS == 0))
}
