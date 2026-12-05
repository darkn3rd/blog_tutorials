#!/usr/bin/env bash
#
# Copy the policy that was delivered to this host into place, then run it with cf-agent.
# make provision runs this in the guest, as root:
#
#   bash -s -- SOURCE <apply.sh
#
# The policy runs from /var/cfengine/inputs, CFEngine's usual place for it. cf-agent refuses
# policy files that their group can write to, which those in SOURCE may be.
#
# cf-agent exits 0 when a promise fails, so this fails if cf-agent reports an error.

set -euo pipefail

inputs=/var/cfengine/inputs
policy=$inputs/promises.cf
bin=/var/cfengine/bin

# this script arrives on stdin, so nothing here may read from it
# --checksum, because a share may not keep modification times: by size and date alone, rsync
# would miss a change that keeps a file's size.
rsync -r --checksum --delete --chmod=go-w "$1/" "$inputs/" </dev/null

# Check first: given a broken policy, cf-agent runs its built-in failsafe policy instead.
"$bin/cf-promises" -c -f "$policy" </dev/null

log=$(mktemp)
trap 'rm -f "$log"' EXIT
# -I lists changes. -K runs every promise, even one that ran moments ago.
"$bin/cf-agent" -IK -f "$policy" </dev/null | tee "$log"

if grep -q '^ *error:' "$log"; then
  echo "cf-agent reported errors." >&2
  exit 1
fi
