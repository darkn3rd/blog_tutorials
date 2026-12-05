# shellcheck shell=bash
#
# Helpers and checks shared by the HyperKit doctors. Sourced, never run.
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
OCAML_TOOLS_CHECKED=0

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
    opam)
      BREW=opam PORT=opam
      URL=https://opam.ocaml.org/doc/Install.html
      ;;
    pkg-config)
      BREW=pkgconf PORT=pkgconfig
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
    fail "$(uname -s) is not supported: HyperKit needs macOS"
    return 1
  fi
  # ask the kernel: uname says x86_64 under Rosetta on Apple Silicon
  if [[ $(sysctl -n hw.optional.arm64 2>/dev/null) == 1 ]]; then
    fail "macOS $(sw_vers -productVersion), Apple Silicon: HyperKit only runs on Intel Macs"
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

# check_hyperkit_build BUILD_DIR HOW_TO_COMPILE
check_hyperkit_build() {
  local -r BIN=$1/hyperkit HOW=$2
  if [[ ! -x $BIN ]]; then
    warn "hyperkit not compiled yet"
    fix "$HOW"
    return
  fi
  ok "hyperkit compiled"
  if codesign -d --entitlements - "$BIN" 2>/dev/null | grep -q com.apple.security.hypervisor; then
    ok "hyperkit is signed with the hypervisor entitlement"
  else
    fail "$BIN lacks the com.apple.security.hypervisor entitlement, so it can't start VMs"
    fix "rm $BIN && $HOW"
  fi
}

# check_ocaml_build BUILD_DIR HOW_TO_COMPILE NAME SIZE
# vpnkit and DataKit are both built with opam, from BUILD_DIR/NAME-src.
check_ocaml_build() {
  local -r OUT=$1 HOW=$2 NAME=$3 SIZE=$4
  local FREE_GB DIR=$1
  if [[ -x $OUT/$NAME ]]; then
    ok "$NAME compiled"
    return
  fi
  warn "$NAME not compiled yet"
  fix "$HOW"
  # both OCaml builds need these, so report them once
  if ((!OCAML_TOOLS_CHECKED)); then
    check_cmd opam "vpnkit and DataKit are written in OCaml"
    check_cmd pkg-config "some OCaml libraries need it"
    OCAML_TOOLS_CHECKED=1
  fi
  # the folder may not exist yet, so measure its closest parent
  while [[ ! -d $DIR ]]; do DIR=$(dirname -- "$DIR"); done
  FREE_GB=$(df -Pk "$DIR" | awk 'NR == 2 { print int($4 / 1048576) }')
  if ((FREE_GB < 3)); then
    warn "only $FREE_GB GiB free; the $NAME build takes about $SIZE"
  fi
  if [[ ! -d $OUT/$NAME-src/_opam ]]; then
    note "opam isn't set up for $NAME yet; compiling does that first"
  fi
}

check_vpnkit_build() { check_ocaml_build "$1" "$2" vpnkit "1.2 GB"; }
check_datakit_build() { check_ocaml_build "$1" "$2" datakit "1.1 GB"; }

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
    fix "run from a full checkout of devx/vm/hyperkit"
  fi
}

# check_tutorial_project DIR [FILE...]: the files every HyperKit Ansible tutorial needs, the
# shared roles included, plus any FILEs of its own. Paths are relative to DIR.
check_tutorial_project() {
  local -r DIR=$1 ROLES=../../provision/ansible/roles
  shift
  check_project "$DIR" "Makefile, cloud-init/, playbook, inventory, provision/ and compile/" \
    Makefile mise.toml cloud-init/user-data cloud-init/meta-data playbook.yaml \
    inventory.yaml ansible.cfg ../../compile/Makefile \
    "$ROLES"/common_base/tasks/main.yaml "$ROLES"/hello_web/tasks/main.yaml \
    "$ROLES"/hello_web/handlers/main.yaml "$ROLES"/hello_web/defaults/main.yaml \
    "$ROLES"/hello_web/templates/nginx.conf.j2 "$ROLES"/hello_web/templates/index.html.j2 "$@"
}

# ---------------------------------------------------------------------
# Checks for the VMs that run without root, with helper processes
# ---------------------------------------------------------------------

# vm_process TUTORIAL_DIR PID: if one of the VM's PID files holds PID, print its name
vm_process() {
  local FILE NAME
  for FILE in "$1"/.vm/*.pid; do
    if [[ -f $FILE && $(cat "$FILE") == "$2" ]]; then
      NAME=${FILE##*/}
      echo "${NAME%.pid}"
      return 0
    fi
  done
  return 1
}

# port_free PORT: nothing listens on it. lsof sees your own listeners on any address;
# nc sees another user's on 127.0.0.1
port_free() {
  [[ -z $(lsof -nP -t -iTCP:"$1" -sTCP:LISTEN 2>/dev/null) ]] &&
    ! /usr/bin/nc -z -G 1 127.0.0.1 "$1" >/dev/null 2>&1
}

# next_free_port PORT TAKEN...: print the first of the 20 ports above PORT that is free
# and not TAKEN
next_free_port() {
  local -r FROM=$1
  local NEXT
  shift
  for ((NEXT = FROM + 1; NEXT <= FROM + 20 && NEXT <= 65535; NEXT++)); do
    if [[ " $* " != *" $NEXT "* ]] && port_free "$NEXT"; then
      echo "$NEXT"
      return 0
    fi
  done
  return 1
}

# vm_port TUTORIAL_DIR GUEST_PORT: print the Mac port the running VM forwards to
# GUEST_PORT, as told by what forwards it: the SSH tunnel's command line, or gvproxy
vm_port() {
  local -r DIR=$1 GUEST=$2
  if pid_running "$DIR/.vm/tunnel.pid"; then
    ps -ww -o command= -p "$(cat "$DIR/.vm/tunnel.pid")" |
      sed -nE "s/.* -L 127\.0\.0\.1:([0-9]+):127\.0\.0\.1:$GUEST .*/\1/p"
  elif pid_running "$DIR/.vm/gvproxy.pid"; then
    # a JSON array of {"local":...,"remote":...} objects, split into one a line
    curl -fs --max-time 2 --unix-socket "$DIR/.vm/api.sock" \
      http://gvproxy/services/forwarder/all 2>/dev/null | tr '{' '\n' |
      sed -nE "/\"remote\":\"[0-9.]+:$GUEST\"/s/.*\"local\":\"127\.0\.0\.1:([0-9]+)\".*/\1/p"
  fi
}

# use_vm_port TUTORIAL_DIR VARIABLE: if the running VM uses another port than
# VARIABLE says, warn, and set VARIABLE to the VM's port for the later checks
use_vm_port() {
  local -r DIR=$1 VAR=$2
  local GUEST ACTUAL
  case $VAR in
    HTTP_PORT) GUEST=80 ;;
    SSH_PORT) GUEST=22 ;;
    *) return 0 ;;
  esac
  ACTUAL=$(vm_port "$DIR" "$GUEST")
  if [[ -n $ACTUAL && $ACTUAL != "${!VAR}" ]]; then
    warn "the running VM uses port $ACTUAL, but $VAR is ${!VAR}"
    fix "export $VAR=$ACTUAL   # what the running VM uses"
    printf -v "$VAR" '%s' "$ACTUAL"
  fi
}

# check_ports TUTORIAL_DIR VARIABLE...: each VARIABLE (HTTP_PORT, SSH_PORT) names a
# port, which should be free or held only by this VM's processes. One that another
# program holds is a warning, with a free port to export instead. A running VM's own
# ports take over from the variables'.
check_ports() {
  local -r DIR=$1
  local VAR PORT PID NAME OURS OTHER NEXT TAKEN=()
  shift
  # never suggest a port the tutorial already wants
  for VAR; do
    use_vm_port "$DIR" "$VAR"
    TAKEN+=("${!VAR}")
  done
  for VAR; do
    PORT=${!VAR} OURS='' OTHER=''
    # every listener, IPv4 and IPv6; without root lsof lists only your own processes
    for PID in $(lsof -nP -t -iTCP:"$PORT" -sTCP:LISTEN 2>/dev/null); do
      if NAME=$(vm_process "$DIR" "$PID"); then
        OURS="$NAME, pid $PID"
      else
        NAME=$(ps -o comm= -p "$PID")
        OTHER="${NAME##*/} (pid $PID)"
      fi
    done
    if [[ -z $OTHER && -n $OURS ]]; then
      ok "port $PORT is held by this VM ($OURS)"
      continue
    fi
    if [[ -z $OTHER ]] && port_free "$PORT"; then
      ok "port $PORT is free"
      continue
    fi
    OTHER=${OTHER:-another user (sudo lsof -nP -iTCP:$PORT shows what)}
    if NEXT=$(next_free_port "$PORT" "${TAKEN[@]}"); then
      TAKEN+=("$NEXT")
      warn "port $PORT is in use by $OTHER"
      fix "export $VAR=$NEXT   # $PORT is in use; $NEXT is free"
    else
      fail "port $PORT is in use by $OTHER, and so are the ports just above it"
      fix "stop what holds port $PORT, or export $VAR with a free port"
    fi
  done
}

# check_helper_vm TUTORIAL_DIR HTTP_PORT HELPER...
# Each helper has a PID file in TUTORIAL_DIR/.vm, and must run when the VM does
check_helper_vm() {
  local -r DIR=$1 PORT=$2
  local NAME
  shift 2
  section 'VM "dev"'
  if pid_running "$DIR/.vm/hyperkit.pid"; then
    ok "HyperKit is running"
    for NAME; do
      if pid_running "$DIR/.vm/$NAME.pid"; then
        ok "$NAME is running"
      else
        fail "$NAME is not running"
        fix "make -C $DIR reload"
      fi
    done
    if curl -fs -o /dev/null --max-time 5 "http://localhost:$PORT/"; then
      ok "the web page answers at http://localhost:$PORT"
    else
      note "no web page at http://localhost:$PORT yet; make provision sets it up"
    fi
    return
  fi
  for NAME; do
    if pid_running "$DIR/.vm/$NAME.pid"; then
      warn "$NAME is running but HyperKit isn't"
      note "make up starts the VM, or make halt stops $NAME"
    fi
  done
  if [[ -f $DIR/.vm/disk.raw ]]; then
    note "stopped; make up starts it"
  else
    note "not created yet; make up creates it"
  fi
}

# summary DIR: print the fixes and the totals; returns 1 if any check failed
summary() {
  local -r DIR=$1
  echo
  # the project's mise.toml installs the missing tools
  if ((TOOLS_MISSING)) && grep -q '^\[tasks.deps\]' "$DIR/mise.toml" 2>/dev/null &&
    have brew && have mise; then
    # ${FIXES[@]+...} keeps bash 3.2 happy under `set -u` when the array is empty
    FIXES=("mise -C $DIR run deps   # installs the missing tools" ${FIXES[@]+"${FIXES[@]}"})
  fi
  if ((${#FIXES[@]})); then
    printf '%s=== To fix ===%s\n' "$HEADING" "$RESET"
    printf '  %s\n' "${FIXES[@]}" | awk '!seen[$0]++'
    echo
  fi
  echo "$ERRORS error(s), $WARNINGS warning(s)"
  ((ERRORS == 0))
}
