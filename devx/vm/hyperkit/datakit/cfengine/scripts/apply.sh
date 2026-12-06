#!/usr/bin/env bash
#
# Check the policy that was delivered to this host, copy it into place, then run it with
# cf-agent. make provision runs this in the guest, as root:
#
#   bash -s -- SOURCE <apply.sh
#
# The policy runs from /var/cfengine/inputs, CFEngine's usual place for it. cf-agent refuses
# policy files that their group can write to, which those in SOURCE may be.
#
# The check runs on a copy, so a broken policy never replaces the last good one in inputs.
# cf-agent exits 0 when a promise fails, so this fails if cf-agent reports an error.

set -euo pipefail

inputs=/var/cfengine/inputs
policy=$inputs/promises.cf
bin=/var/cfengine/bin

# root's alone, on the same disk as inputs
staging=$(mktemp -d /var/cfengine/staging.XXXXXX)
log=$(mktemp)
trap 'rm -rf "$staging" "$log"' EXIT

# this script arrives on stdin, so nothing here may read from it
rsync -r --chmod=go-w "$1/" "$staging/" </dev/null

# Check first: given a broken policy, cf-agent runs its built-in failsafe policy instead.
"$bin/cf-promises" -c -f "$staging/promises.cf" </dev/null

# --checksum copies only the files whose contents changed: the staged copies are all new, so
# their dates say nothing.
rsync -r --checksum --delete --chmod=go-w "$staging/" "$inputs/" </dev/null

# -I lists changes. -K runs every promise, even one that ran moments ago.
"$bin/cf-agent" -IK -f "$policy" </dev/null | tee "$log"

if grep -q '^ *error:' "$log"; then
  echo "cf-agent reported errors." >&2
  exit 1
fi
