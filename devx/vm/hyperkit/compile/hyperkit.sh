#!/usr/bin/env bash
#
# Build HyperKit from source into OUTDIR/hyperkit. HyperKit isn't in
# Homebrew. Its own build signs it with the hypervisor entitlement.
#
# Usage: hyperkit.sh OUTDIR
# Override HYPERKIT_REPO or HYPERKIT_REF to build something else.

set -euo pipefail

# HyperKit's last commit, from February 2022.
: "${HYPERKIT_REPO:=https://github.com/moby/hyperkit.git}"
: "${HYPERKIT_REF:=3cb0d5475244761c61e6fd4a562702c26b46f846}"

die() {
  echo "$*" >&2
  exit 1
}

[[ $# -eq 1 ]] || die "usage: ${0##*/} OUTDIR"
[[ "$(uname -m)" == x86_64 ]] || die "HyperKit only runs on Intel Macs."

mkdir -p -- "$1"
OUT=$(cd -- "$1" && pwd)
readonly OUT
readonly SRC="$OUT/hyperkit-src"

[[ -d $SRC ]] || git clone -q "$HYPERKIT_REPO" "$SRC"
git -C "$SRC" checkout -q "$HYPERKIT_REF"
make -C "$SRC" clean >/dev/null
# -w because current clang rejects the old code's warnings
make -C "$SRC" CFLAGS_WARN=-w
cp "$SRC/build/hyperkit" "$OUT/hyperkit"
