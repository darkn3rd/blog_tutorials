#!/usr/bin/env bash
#
# Build vpnkit from source into OUTDIR/vpnkit. vpnkit isn't in Homebrew
# and publishes no binaries. It is written in OCaml, so this installs a
# compiler and libraries into OUTDIR/opam, not your home folder, which
# takes several minutes the first time.
#
# Usage: vpnkit.sh OUTDIR
# Override VPNKIT_REPO or VPNKIT_REF to build something else. Set
# OPAM_INIT_FLAGS to an empty string to keep opam's build sandbox.

set -euo pipefail

: "${VPNKIT_REPO:=https://github.com/moby/vpnkit.git}"
: "${VPNKIT_REF:=42340d105737658de198210f3fac377ff56c7256}"
# no colon: an empty value is a choice, and stays empty
: "${OPAM_INIT_FLAGS=--disable-sandboxing}"

readonly OCAML=ocaml-base-compiler.4.14.3
readonly ARCHIVE=archive-without-constraint
readonly ARCHIVE_URL=git+https://github.com/tarides/moby-vpnkit-opam-repository-archive#remove-dune-upper-constraint

die() {
  echo "$*" >&2
  exit 1
}

[[ $# -eq 1 ]] || die "usage: ${0##*/} OUTDIR"
command -v opam >/dev/null ||
  die "opam is missing; install it with: brew install opam"

mkdir -p -- "$1"
OUT=$(cd -- "$1" && pwd)
readonly OUT
readonly SRC="$OUT/vpnkit-src"

[[ -d $SRC ]] || git clone -q "$VPNKIT_REPO" "$SRC"
git -C "$SRC" checkout -q "$VPNKIT_REF"
cd -- "$SRC"

export OPAMROOT="$OUT/opam" OPAMYES=1 OPAMCOLOR=never
if [[ ! -d $OPAMROOT ]]; then
  # shellcheck disable=SC2086 # the flags are meant to split into words
  opam init --bare --no-setup $OPAM_INIT_FLAGS
fi
[[ -d _opam ]] || opam switch create ./ "$OCAML" --no-install
OPAM_ENV=$(opam env --switch=./ --set-switch)
eval "$OPAM_ENV"

# read the whole list first: with pipefail, `| grep -q` can fail on a match
REPOS=$(opam repo list)
[[ $REPOS == *"$ARCHIVE"* ]] || opam repo add "$ARCHIVE" "$ARCHIVE_URL"

opam pin add vpnkit . --kind=path --no-action
opam install vpnkit --deps-only
dune build --profile release @install
cp "$SRC/_build/install/default/bin/vpnkit" "$OUT/vpnkit"
