# shellcheck shell=bash
#
# vfkit and gvproxy helpers for scripts/vm. Sourced, never executed.
#
# Expects:
#   - the variables from scripts/defaults.sh
#   - `set -euo pipefail` in the caller
#   - bash 3.2 or newer, because that is what macOS ships
#
# Conventions:
#   - progress and errors go to stderr; stdout carries only data, so
#     callers can capture it
#   - every step is idempotent: it reports "skip:" when already done
#   - functions that "check" return a status; they never call die
#   - Google Shell Style Guide, except that local variables are
#     ALL_CAPS too

# ---------------------------------------------------------------------
# Output and error handling
# ---------------------------------------------------------------------

log() { printf '%s\n' "$*" >&2; }
say() { [[ -n ${QUIET:-} ]] || log "$*"; }
warn() { log "warn: $*"; }
die() {
  log "error: $*"
  exit 1
}

# Files and directories to remove when the script exits, however it
# exits. Add to it with: _CLEANUP+=("$PATH_TO_REMOVE")
_CLEANUP=()
cleanup() {
  if ((${#_CLEANUP[@]})); then
    rm -rf -- "${_CLEANUP[@]}"
  fi
}

# require CMD...: fail early, with a clear message, if a tool is missing
require() {
  local CMD
  for CMD; do
    command -v "$CMD" >/dev/null || die "missing command: $CMD"
  done
}

# wait_until TIMEOUT INTERVAL CMD [ARGS...]
# Run CMD every INTERVAL seconds until it succeeds; return 1 once
# TIMEOUT seconds have passed. Uses bash's built-in SECONDS counter.
wait_until() {
  local -r TIMEOUT=$1 INTERVAL=$2
  shift 2
  local -r DEADLINE=$((SECONDS + TIMEOUT))
  until "$@"; do
    ((SECONDS < DEADLINE)) || return 1
    sleep "$INTERVAL"
  done
}

# ---------------------------------------------------------------------
# Queries (return a status or print data; never fail the script)
# ---------------------------------------------------------------------

# running NAME: true if $VM_DIR/NAME.pid names a live process (vfkit or
# gvproxy). vfkit's file is written by this script, gvproxy's by gvproxy.
running() {
  local -r PIDFILE="$VM_DIR/$1.pid"
  [[ -s $PIDFILE ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null
}

# Print where one tool should run from: the copy named in its override
# variable, then the PATH, then Podman's copy, then BIN_DIR (where
# fetch_tools puts a download). Podman's Homebrew formula is Apple
# Silicon only, so on an Intel Mac the last one is the usual answer.
#   locate_tool NAME OVERRIDE
locate_tool() {
  local -r NAME=$1 OVERRIDE=$2
  local PREFIX
  if [[ -n $OVERRIDE ]]; then
    echo "$OVERRIDE"
  elif command -v "$NAME"; then
    :
  elif PREFIX=$(brew --prefix 2>/dev/null) \
    && [[ -x $PREFIX/opt/podman/libexec/podman/$NAME ]]; then
    echo "$PREFIX/opt/podman/libexec/podman/$NAME"
  else
    echo "$BIN_DIR/$NAME"
  fi
}

# Set the globals VFKIT and GVPROXY. Call again after fetch_tools only
# if the PATH changed; the BIN_DIR paths stay valid either way.
resolve_tools() {
  VFKIT=$(locate_tool vfkit "${VFKIT:-}")
  GVPROXY=$(locate_tool gvproxy "${GVPROXY:-}")
}

require_arch() {
  [[ -n $ARCH ]] \
    || die "unsupported architecture $(uname -m);" \
      "the guest has to match an arm64 or x86_64 Mac"
}

# ---------------------------------------------------------------------
# Tools
# ---------------------------------------------------------------------

# curl with a progress bar, unless -q was given
_download() {
  local -r FILE=$1 URL=$2
  if [[ -n ${QUIET:-} ]]; then
    curl -fsSL -o "$FILE" "$URL"
  else
    curl -fL --progress-bar -o "$FILE" "$URL"
  fi
}

# Download vfkit and gvproxy into BIN_DIR, unless they are already
# somewhere resolve_tools looks. Each file lands as .part first and
# moves into place only once its checksum matches.
fetch_tools() {
  require curl shasum
  mkdir -p -- "$BIN_DIR"
  _fetch_vfkit
  _fetch_gvproxy
}

_fetch_vfkit() {
  if [[ -x $VFKIT ]]; then
    say "skip: vfkit is at $VFKIT"
    return
  fi
  [[ $VFKIT == "$BIN_DIR/vfkit" ]] \
    || die "VFKIT=$VFKIT is not an executable file"
  say "downloading vfkit"
  _download "$VFKIT.part" "$VFKIT_URL"
  echo "$VFKIT_SHA256  $VFKIT.part" | shasum -a 256 -c >/dev/null \
    || die "vfkit failed its checksum; deleted $VFKIT.part"
  chmod +x "$VFKIT.part"
  mv -- "$VFKIT.part" "$VFKIT"
  say "ok: downloaded vfkit to $VFKIT"
}

# The release is unsigned, and Apple Silicon refuses unsigned code, so
# sign it ad hoc once the checksum has matched.
_fetch_gvproxy() {
  if [[ -x $GVPROXY ]]; then
    say "skip: gvproxy is at $GVPROXY"
    return
  fi
  [[ $GVPROXY == "$BIN_DIR/gvproxy" ]] \
    || die "GVPROXY=$GVPROXY is not an executable file"
  say "downloading gvproxy"
  _download "$GVPROXY.part" "$GVPROXY_URL/gvproxy-darwin"
  curl -fsSL "$GVPROXY_URL/sha256sums" \
    | awk -v path="$GVPROXY.part" \
      '$2 == "gvproxy-darwin" { print $1 "  " path }' \
    | shasum -a 256 -c >/dev/null \
    || die "gvproxy failed its checksum; left $GVPROXY.part to inspect"
  chmod +x "$GVPROXY.part"
  codesign --force -s - "$GVPROXY.part"
  mv -- "$GVPROXY.part" "$GVPROXY"
  say "ok: downloaded gvproxy to $GVPROXY"
}

# ---------------------------------------------------------------------
# Image, disk and cloud-init files
# ---------------------------------------------------------------------

# Download the cloud image once, verify it against Ubuntu's checksum
# list, and convert it to a raw disk, which is the only format Apple's
# Virtualization framework reads.
download_image() {
  require curl shasum
  require_arch
  mkdir -p -- "$IMAGE_DIR"
  if [[ -f $IMAGE_DIR/$IMAGE ]]; then
    say "skip: $IMAGE already downloaded"
  else
    say "downloading $IMAGE"
    _download "$IMAGE_DIR/$IMAGE.part" "$IMAGE_URL/$IMAGE"
    mv -- "$IMAGE_DIR/$IMAGE.part" "$IMAGE_DIR/$IMAGE"
    say "ok: downloaded $IMAGE"
  fi

  curl -fsSL -o "$IMAGE_DIR/SHA256SUMS" "$IMAGE_URL/SHA256SUMS" \
    || die "could not fetch $IMAGE_URL/SHA256SUMS"
  awk -v file="*$IMAGE" -v path="$IMAGE_DIR/$IMAGE" \
    '$2 == file { print $1 "  " path }' "$IMAGE_DIR/SHA256SUMS" \
    | shasum -a 256 -c >/dev/null \
    || die "$IMAGE failed its checksum"
  say "ok: $IMAGE matches Ubuntu's checksum"

  if [[ -f $IMAGE_DIR/$RAW_IMAGE ]]; then
    say "skip: $RAW_IMAGE already converted"
  else
    require qemu-img
    qemu-img convert -O raw \
      "$IMAGE_DIR/$IMAGE" "$IMAGE_DIR/$RAW_IMAGE.part"
    mv -- "$IMAGE_DIR/$RAW_IMAGE.part" "$IMAGE_DIR/$RAW_IMAGE"
    say "ok: converted $IMAGE to $RAW_IMAGE"
  fi
}

# Clone the raw image as the VM's disk, then grow it. cp -c makes an
# APFS clone, which only uses space for what the guest writes.
create_disk() {
  mkdir -p -- "$VM_DIR"
  if [[ -f $DISK ]]; then
    say "skip: disk $DISK exists"
    return
  fi
  [[ -f $IMAGE_DIR/$RAW_IMAGE ]] \
    || die "$IMAGE_DIR/$RAW_IMAGE is missing; run: vm fetch"
  cp -c "$IMAGE_DIR/$RAW_IMAGE" "$DISK" \
    || die "could not clone the image; is the project on APFS?"
  truncate -s "$DISK_SIZE" "$DISK"
  say "ok: created $DISK ($DISK_SIZE)"
}

create_key() {
  mkdir -p -- "$VM_DIR"
  if [[ -f $SSH_KEY ]]; then
    say "skip: SSH key $SSH_KEY exists"
    return
  fi
  ssh-keygen -q -t ed25519 -N '' -C vfkit-example -f "$SSH_KEY"
  say "ok: created SSH key $SSH_KEY"
}

# Write user-data with your public key and your Mac's UID (so the guest
# user can write to the shared /workspace), and copy meta-data. vfkit's
# --cloud-init flag turns the two files into a seed disk at each boot.
build_seed() {
  local PUBLIC_KEY
  PUBLIC_KEY=$(cat "$SSH_KEY.pub")
  mkdir -p -- "$SEED_DIR"
  sed -e "s|@SSH_KEY@|$PUBLIC_KEY|" -e "s|@UID@|$(id -u)|" \
    "$PROJECT_DIR/cloud-init/user-data" >"$SEED_DIR/user-data"
  cp -- "$PROJECT_DIR/cloud-init/meta-data" "$SEED_DIR/meta-data"
  say "ok: wrote cloud-init files to $SEED_DIR"
}

# Write a project-scoped ssh_config; gvproxy forwards the guest's SSH
# server to 127.0.0.1:$SSH_PORT.
write_ssh_config() {
  mkdir -p -- "$VM_DIR"
  cat >"$SSH_CONFIG" <<EOF
Host $SSH_HOST
  HostName 127.0.0.1
  Port $SSH_PORT
  User ubuntu
  IdentityFile "$SSH_KEY"
  IdentitiesOnly yes
  BatchMode yes
  ConnectTimeout 5
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "$VM_DIR/known_hosts"
EOF
}

# ---------------------------------------------------------------------
# Network (gvproxy)
# ---------------------------------------------------------------------

_sockets_ready() { [[ -S $NET_SOCK && -S $PROXY_SOCK ]]; }

# Start gvproxy, the VM's network (DHCP, DNS, NAT and the SSH forward),
# in the background. nohup keeps it running after this script exits.
start_network() {
  if running gvproxy; then
    say "skip: gvproxy is already running"
    return
  fi
  [[ -x $GVPROXY ]] \
    || die "$GVPROXY is not an executable file; run: vm fetch"
  mkdir -p -- "$VM_DIR"
  rm -f -- "$NET_SOCK" "$PROXY_SOCK"
  nohup "$GVPROXY" \
    -listen-vfkit "unixgram://$NET_SOCK" \
    -listen "unix://$PROXY_SOCK" \
    -ssh-port "$SSH_PORT" \
    -pid-file "$VM_DIR/gvproxy.pid" \
    -log-file "$VM_DIR/gvproxy.log" \
    </dev/null >"$VM_DIR/gvproxy.stdout.log" 2>&1 &
  # gvproxy.stdout.log holds the reason when the program could not run
  # at all; gvproxy.log holds it once gvproxy was running
  wait_until "$SOCKET_TIMEOUT" 0.1 _sockets_ready \
    || die "gvproxy did not start; see $VM_DIR/gvproxy.stdout.log" \
      "and $VM_DIR/gvproxy.log"
  say "ok: gvproxy is listening"
}

# Forward 127.0.0.1:$HTTP_PORT on the Mac to port 80 on the guest,
# through gvproxy's API, unless the rule is already there.
add_forward() {
  running gvproxy || die "gvproxy is not running; run: vm up"
  local -r API="http://gvproxy/services/forwarder"
  if curl -fsS --unix-socket "$PROXY_SOCK" "$API/all" \
    | grep -q "127.0.0.1:$HTTP_PORT"; then
    say "skip: 127.0.0.1:$HTTP_PORT is already forwarded"
    return
  fi
  curl -fsS --unix-socket "$PROXY_SOCK" \
    -H 'Content-Type: application/json' \
    -d "{\"local\":\"127.0.0.1:$HTTP_PORT\",\"remote\":\"$GUEST_IP:80\"}" \
    "$API/expose" >/dev/null
  say "ok: forwarding 127.0.0.1:$HTTP_PORT to $GUEST_IP:80"
}

# stop_process NAME: ask vfkit or gvproxy to exit, and force it to if
# it has not after 10 seconds. vfkit keeps running for a moment after
# SIGTERM.
stop_process() {
  local -r NAME=$1
  running "$NAME" || return 0
  local -r PID=$(cat "$VM_DIR/$NAME.pid")
  kill "$PID"
  if ! wait_until 10 0.2 _gone "$PID"; then
    kill -9 "$PID" 2>/dev/null || true
  fi
}
_gone() { ! kill -0 "$1" 2>/dev/null; }

# ---------------------------------------------------------------------
# The VM (vfkit)
# ---------------------------------------------------------------------

# Start vfkit in the background, record its PID, and check it is still
# alive a moment later (bad flags make it exit at once).
start_vm() {
  if running vfkit; then
    say "skip: VM is already running"
    return
  fi
  running gvproxy || die "gvproxy is not running; run: vm up"
  [[ -x $VFKIT ]] \
    || die "$VFKIT is not an executable file; run: vm fetch"

  local EFI_BOOT="efi,variable-store=$VM_DIR/efi-vars.fd"
  # vfkit creates the EFI variable store on first boot only
  [[ -f $VM_DIR/efi-vars.fd ]] || EFI_BOOT="$EFI_BOOT,create"

  rm -f -- "$VFKIT_SOCK"
  nohup "$VFKIT" --cpus "$CPUS" --memory "$MEMORY" \
    --bootloader "$EFI_BOOT" \
    --cloud-init "$SEED_DIR/user-data,$SEED_DIR/meta-data" \
    --device "virtio-blk,path=$DISK" \
    --device "virtio-net,unixSocketPath=$NET_SOCK,mac=$GUEST_MAC" \
    --device "virtio-fs,sharedDir=$PROJECT_DIR,mountTag=workspace" \
    --device "virtio-serial,logFilePath=$VM_DIR/console.log" \
    --device virtio-rng \
    --restful-uri "unix://$VFKIT_SOCK" \
    </dev/null >"$VM_DIR/vfkit.log" 2>&1 &
  echo "$!" >"$VM_DIR/vfkit.pid"
  sleep 2
  running vfkit || die "vfkit exited; see $VM_DIR/vfkit.log"
  say "ok: VM started (pid $(cat "$VM_DIR/vfkit.pid"))"
}

ssh_vm() { ssh -F "$SSH_CONFIG" "$SSH_HOST" "$@"; }
_ssh_ok() { ssh -n -F "$SSH_CONFIG" "$SSH_HOST" true 2>/dev/null; }

wait_for_ssh() {
  say "waiting for SSH on 127.0.0.1:$SSH_PORT"
  if ! wait_until "$WAIT_TIMEOUT" 2 _ssh_ok; then
    log "error: SSH did not come up; last attempt said:"
    ssh -n -F "$SSH_CONFIG" "$SSH_HOST" true || true
    die "see $VM_DIR/console.log and $VM_DIR/vfkit.log"
  fi
  say "ok: SSH is up"
}

# cloud-init exits 0 when done, 2 when done with recoverable errors.
wait_for_cloud_init() {
  say "waiting for cloud-init to finish"
  local RC=0
  ssh -n -F "$SSH_CONFIG" "$SSH_HOST" cloud-init status --wait \
    >/dev/null || RC=$?
  case $RC in
    0) say "ok: cloud-init finished" ;;
    2) warn "cloud-init finished with recoverable errors;" \
      "see: vm ssh, then cloud-init status --long" ;;
    *) die "cloud-init failed (exit $RC)" ;;
  esac
}

# Commands that talk to a running VM rewrite ssh_config first, so a
# changed SSH_PORT or SSH_HOST never leaves a stale one behind.
require_running() {
  running vfkit || die "VM is not running; run: vm up"
  write_ssh_config
}

# Run in a subshell so the cd does not leak; ansible.cfg and
# inventory.yaml use paths relative to the project directory.
# inventory.yaml names the key as .vm/id_ed25519; passing SSH_KEY as an
# extra var (highest precedence) keeps a custom VM_DIR working.
provision_vm() {
  (cd -- "$PROJECT_DIR" \
    && ansible-playbook \
      -e "ansible_port=$SSH_PORT" \
      -e "ansible_ssh_private_key_file=$SSH_KEY" \
      playbook.yaml)
}

# "Stop" asks the guest to shut down; "HardStop" turns the VM off.
_set_state() {
  curl -fsS --unix-socket "$VFKIT_SOCK" \
    -H 'Content-Type: application/json' \
    -d "{\"state\":\"$1\"}" \
    http://vfkit/vm/state >/dev/null
}
_vfkit_gone() { ! running vfkit; }

halt_vm() {
  if running vfkit; then
    _set_state Stop || warn "could not reach vfkit's API at $VFKIT_SOCK"
    say "waiting up to ${HALT_TIMEOUT}s for the VM to shut down"
    if wait_until "$HALT_TIMEOUT" 1 _vfkit_gone; then
      say "ok: VM shut down"
    else
      warn "no clean shutdown; forcing the VM off"
      _set_state HardStop || true
      wait_until 10 1 _vfkit_gone || stop_process vfkit
      say "ok: VM forced off"
    fi
  else
    say "skip: VM is not running"
  fi

  # gvproxy keeps running after the VM stops
  if running gvproxy; then
    stop_process gvproxy
    say "ok: gvproxy stopped"
  else
    say "skip: gvproxy is not running"
  fi
}

# Stop vfkit and gvproxy, then remove VM_DIR: the disk, EFI variables,
# SSH key, cloud-init files and logs. The downloaded image stays.
destroy_vm() {
  stop_process vfkit
  stop_process gvproxy
  # ${VM_DIR:?} aborts if VM_DIR is ever empty, so this can never turn
  # into `rm -rf /`
  if [[ -e ${VM_DIR:?} ]]; then
    rm -rf -- "$VM_DIR"
    say "ok: removed $VM_DIR"
  else
    say "skip: $VM_DIR does not exist"
  fi
}

# Delete the downloaded image, its raw copy and checksum list, and any
# vfkit and gvproxy that fetch_tools put in BIN_DIR. The VM's disk is a
# clone, so it keeps working without the image.
purge_vm() {
  rm -f -- "${IMAGE_DIR:?}/${IMAGE:?}" "$IMAGE_DIR/${RAW_IMAGE:?}" \
    "$IMAGE_DIR/SHA256SUMS" "${BIN_DIR:?}/vfkit" "$BIN_DIR/gvproxy"
  say "ok: removed downloaded files from $IMAGE_DIR and $BIN_DIR"
}
