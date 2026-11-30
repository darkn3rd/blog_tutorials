# shellcheck shell=bash
#
# libvirt helpers for scripts/vm. Sourced, never executed.
#
# Expects:
#   - the variables from scripts/defaults.sh
#   - `set -euo pipefail` in the caller
#
# Conventions:
#   - progress and errors go to stderr; stdout carries only data
#     (e.g. `vm ip`), so callers can capture it
#   - every step is idempotent: it reports "skip:" when already done
#   - functions that "check" return a status; they never call die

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
# exits. Add to it with: _CLEANUP+=("$path")
_CLEANUP=()
cleanup() {
  if ((${#_CLEANUP[@]})); then
    rm -rf -- "${_CLEANUP[@]}"
  fi
}

# require CMD...: fail early, with a clear message, if a tool is missing
require() {
  local cmd
  for cmd; do
    command -v "$cmd" >/dev/null || die "missing command: $cmd"
  done
}

# wait_until TIMEOUT INTERVAL CMD [ARGS...]
# Run CMD every INTERVAL seconds until it succeeds; return 1 once
# TIMEOUT seconds have passed. Uses bash's built-in SECONDS counter.
wait_until() {
  local -r timeout=$1 interval=$2
  shift 2
  local -r deadline=$((SECONDS + timeout))
  until "$@"; do
    ((SECONDS < deadline)) || return 1
    sleep "$interval"
  done
}

# ---------------------------------------------------------------------
# Queries (return a status or print data; never fail the script)
# ---------------------------------------------------------------------

has_access() { virsh uri >/dev/null 2>&1; }
vm_exists() { virsh dominfo "$NAME" >/dev/null 2>&1; }
vol_exists() { virsh vol-info --pool "$POOL" "$1" >/dev/null 2>&1; }

# Print the VM state ("running", "shut off", ...) or nothing at all.
# LC_ALL=C keeps the words English so comparisons work everywhere.
vm_state() { LC_ALL=C virsh domstate "$NAME" 2>/dev/null || true; }
vm_running() { [[ $(vm_state) == running ]]; }
vm_off() { [[ $(vm_state) == "shut off" ]]; }

# Print the VM's IPv4 address from its DHCP lease, or nothing.
# The `|| true` inside the braces keeps pipefail from tripping when
# the VM does not exist.
vm_ip() {
  { LC_ALL=C virsh domifaddr "$NAME" --source lease 2>/dev/null ||
    true; } |
    awk '$3 == "ipv4" { sub("/.*", "", $4); print $4; exit }'
}

# Set the global VM_IP; succeed only if there is one.
_has_ip() {
  VM_IP=$(vm_ip)
  [[ -n $VM_IP ]]
}

check_access() {
  has_access && return
  die "cannot connect to $LIBVIRT_DEFAULT_URI." \
    "Is this login session in the libvirt group? Check: id -nG"
}

# ---------------------------------------------------------------------
# Image and volumes
# ---------------------------------------------------------------------

# Download the cloud image into IMAGE_DIR and verify its checksum.
# The download goes to a temp file first, so an interrupted transfer
# never leaves a file that looks complete.
download_image() {
  local -r img="$IMAGE_DIR/$IMAGE" sums="$IMAGE_DIR/SHA256SUMS"
  if [[ -f $img ]]; then
    say "skip: $IMAGE already downloaded"
    return
  fi

  mkdir -p -- "$IMAGE_DIR"
  local tmp
  tmp=$(mktemp -- "$img.XXXXXX")
  _CLEANUP+=("$tmp")

  say "downloading $IMAGE"
  curl -fL --progress-bar -o "$tmp" "$IMAGE_URL/$IMAGE"
  curl -fsSL -o "$sums" "$IMAGE_URL/SHA256SUMS"

  # Pick the line for our image (marked "*name" in SHA256SUMS), point
  # it at the temp file, and fail if the line is missing or mismatched
  awk -v file="*$IMAGE" -v path="$tmp" '
    $2 == file { print $1 "  " path; found = 1 }
    END { exit !found }
  ' "$sums" | sha256sum --check --quiet ||
    die "checksum verification failed for $IMAGE"

  mv -- "$tmp" "$img"
  say "ok: downloaded and verified $IMAGE"
}

# upload_file VOLUME FILE: copy FILE into a new raw volume in POOL,
# removing the half-created volume if the upload fails.
upload_file() {
  local -r vol=$1 file=$2
  local size
  size=$(stat -c %s -- "$file")
  virsh vol-create-as "$POOL" "$vol" "$size" --format raw >/dev/null
  if ! virsh vol-upload --pool "$POOL" "$vol" "$file"; then
    virsh vol-delete --pool "$POOL" "$vol" >/dev/null 2>&1 || true
    die "uploading $file to volume $POOL/$vol failed"
  fi
}

upload_base() {
  if vol_exists "$IMAGE"; then
    say "skip: base volume $IMAGE exists in pool $POOL"
    return
  fi
  [[ -f $IMAGE_DIR/$IMAGE ]] ||
    die "$IMAGE_DIR/$IMAGE not found; run: vm fetch"
  upload_file "$IMAGE" "$IMAGE_DIR/$IMAGE"
  say "ok: uploaded base volume $IMAGE"
}

# ---------------------------------------------------------------------
# Machine definition
# ---------------------------------------------------------------------

# Create the SSH key (once) and a CIDATA seed image for cloud-init.
build_seed() {
  local -r seed_dir="$VM_DIR/seed" seed_img="$VM_DIR/seed.img"
  mkdir -p -- "$seed_dir"

  if [[ ! -f $SSH_KEY ]]; then
    ssh-keygen -q -t ed25519 -N '' -C libvirt-example -f "$SSH_KEY"
    say "ok: created SSH key $SSH_KEY"
  fi

  local pub
  pub=$(<"$SSH_KEY.pub")
  sed "s|@SSH_KEY@|$pub|" "$PROJECT_DIR/cloud-init/user-data" \
    >"$seed_dir/user-data"
  cp -- "$PROJECT_DIR/cloud-init/meta-data" "$seed_dir/meta-data"

  rm -f -- "$seed_img"
  mformat -i "$seed_img" -C -f 1440 -v CIDATA ::
  mcopy -i "$seed_img" "$seed_dir/user-data" "$seed_dir/meta-data" ::
  say "ok: built $seed_img"
}

# Create the disk and seed volumes, render domain.xml, define the VM.
define_vm() {
  if vm_exists; then
    say "skip: VM $NAME already defined"
    return
  fi

  build_seed

  # A disk volume without a VM is left over from a failed run. Its
  # cloud-init state would make the guest ignore the new seed (and
  # your new SSH key), so start from a fresh overlay instead.
  if vol_exists "$DISK_VOL"; then
    warn "removing orphaned disk volume $DISK_VOL"
    virsh vol-delete --pool "$POOL" "$DISK_VOL" >/dev/null
  fi
  virsh vol-create-as "$POOL" "$DISK_VOL" "$DISK_SIZE" \
    --format qcow2 --backing-vol "$IMAGE" --backing-vol-format qcow2 \
    >/dev/null
  say "ok: created disk volume $DISK_VOL"

  if vol_exists "$SEED_VOL"; then
    virsh vol-upload --pool "$POOL" "$SEED_VOL" "$VM_DIR/seed.img"
  else
    upload_file "$SEED_VOL" "$VM_DIR/seed.img"
  fi
  say "ok: uploaded seed volume $SEED_VOL"

  local disk seed
  disk=$(virsh vol-path --pool "$POOL" "$DISK_VOL")
  seed=$(virsh vol-path --pool "$POOL" "$SEED_VOL")
  sed -e "s|@NAME@|$NAME|" \
    -e "s|@MEMORY@|$MEMORY|" \
    -e "s|@CPUS@|$CPUS|" \
    -e "s|@NETWORK@|$NETWORK|" \
    -e "s|@DISK@|$disk|" \
    -e "s|@SEED@|$seed|" \
    "$PROJECT_DIR/domain.xml" >"$VM_DIR/domain.xml"
  virsh define "$VM_DIR/domain.xml" >/dev/null
  say "ok: defined VM $NAME"
}

# ---------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------

start_vm() {
  vm_exists || die "VM $NAME is not defined; run: vm up"
  if vm_running; then
    say "skip: VM $NAME already running"
    return
  fi
  virsh start "$NAME" >/dev/null
  say "ok: started $NAME"
}

wait_for_ip() {
  say "waiting for $NAME to get an IP address"
  wait_until "$WAIT_TIMEOUT" 2 _has_ip ||
    die "no DHCP lease after ${WAIT_TIMEOUT}s; try: virsh console $NAME"
  say "ok: $NAME has address $VM_IP"
}

# Write a project-scoped ssh_config pointing at the current VM_IP.
write_ssh_config() {
  mkdir -p -- "$VM_DIR"
  cat >"$SSH_CONFIG" <<EOF
Host $SSH_HOST
  HostName $VM_IP
  User ubuntu
  IdentityFile "$SSH_KEY"
  IdentitiesOnly yes
  BatchMode yes
  ConnectTimeout 5
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "$VM_DIR/known_hosts"
EOF
}

ssh_vm() { ssh -F "$SSH_CONFIG" "$SSH_HOST" "$@"; }
_ssh_ok() { ssh_vm true 2>/dev/null; }

wait_for_ssh() {
  say "waiting for SSH on $VM_IP"
  if ! wait_until "$WAIT_TIMEOUT" 2 _ssh_ok; then
    log "error: SSH did not come up; last attempt said:"
    ssh_vm true || true
    exit 1
  fi
  say "ok: SSH is up"
}

# cloud-init exits 0 when done, 2 when done with recoverable errors.
wait_for_cloud_init() {
  say "waiting for cloud-init to finish"
  local rc=0
  ssh_vm cloud-init status --wait >/dev/null || rc=$?
  case $rc in
    0) say "ok: cloud-init finished" ;;
    2) warn "cloud-init finished with recoverable errors;" \
      "see: vm ssh, then cloud-init status --long" ;;
    *) die "cloud-init failed (exit $rc)" ;;
  esac
}

# Commands that talk to a running VM look the address up fresh and
# rewrite ssh_config, so a changed DHCP lease never breaks them.
require_running() {
  vm_running || die "VM $NAME is not running; run: vm up"
  _has_ip || die "VM $NAME has no IP address yet"
  write_ssh_config
}

sync_vm() {
  rsync -a --delete \
    --exclude '/.vm/' \
    --exclude '/images/' \
    -e "ssh -F \"$SSH_CONFIG\"" \
    "$PROJECT_DIR/" "$SSH_HOST:/workspace/"
  say "ok: synced project to $SSH_HOST:/workspace/"
}

# Run in a subshell so the cd does not leak; ansible.cfg and
# inventory.yaml use paths relative to the project directory.
provision_vm() {
  (cd -- "$PROJECT_DIR" &&
    ansible-playbook -e "ansible_host=$VM_IP" playbook.yaml)
}

halt_vm() {
  if ! vm_running; then
    say "skip: VM $NAME is not running"
    return
  fi
  virsh shutdown "$NAME" >/dev/null
  say "waiting up to ${HALT_TIMEOUT}s for $NAME to shut down"
  if wait_until "$HALT_TIMEOUT" 1 vm_off; then
    say "ok: $NAME shut down"
  else
    warn "no clean shutdown; forcing $NAME off"
    virsh destroy "$NAME" >/dev/null
    say "ok: $NAME forced off"
  fi
}

# Remove the VM, the volumes it uses, UEFI vars (if any) and VM_DIR.
# The base image volume and the downloaded image stay.
destroy_vm() {
  if vm_exists; then
    if vm_running; then
      virsh destroy "$NAME" >/dev/null
      say "ok: powered off $NAME"
    fi
    virsh undefine "$NAME" --remove-all-storage --nvram >/dev/null
    say "ok: undefined $NAME and removed its volumes"
  else
    say "skip: VM $NAME is not defined"
  fi

  local vol
  for vol in "$DISK_VOL" "$SEED_VOL"; do
    if vol_exists "$vol"; then
      virsh vol-delete --pool "$POOL" "$vol" >/dev/null
      say "ok: removed leftover volume $vol"
    fi
  done

  # ${VM_DIR:?} aborts if VM_DIR is ever empty, so this can never
  # turn into `rm -rf /`
  rm -rf -- "${VM_DIR:?}"
  say "ok: removed $VM_DIR"
}

# Remove the base image volume and the downloaded image.
purge_vm() {
  if vm_exists; then
    die "VM $NAME still uses the base image; run: vm destroy"
  fi
  if vol_exists "$IMAGE"; then
    virsh vol-delete --pool "$POOL" "$IMAGE" >/dev/null
    say "ok: removed base volume $IMAGE"
  else
    say "skip: no base volume $IMAGE in pool $POOL"
  fi
  rm -f -- "$IMAGE_DIR/$IMAGE" "$IMAGE_DIR/SHA256SUMS"
  say "ok: removed downloaded files from $IMAGE_DIR"
}
