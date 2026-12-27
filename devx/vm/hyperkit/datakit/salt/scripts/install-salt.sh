#!/usr/bin/env bash
#
# Install Salt in the guest. make bootstrap runs this there, as root:
#
#   bash -s -- VERSION URL SHA256 <install-salt.sh
#
# Skips the download if that version is already installed. The tutorial only uses
# `salt-call --local`, so the package is salt-common, which starts no daemon.

set -euo pipefail

version=$1 url=$2 sha256=$3

install_salt() {
  local dir
  dir=$(mktemp -d)
  # shellcheck disable=SC2064 # expand now: dir is gone when the trap runs
  trap "rm -rf '$dir'" EXIT
  chmod 755 "$dir" # apt reads the package as its own user

  echo "Downloading Salt $version..."
  curl -fsSL -o "$dir/salt-common.deb" "$url"
  echo "$sha256  $dir/salt-common.deb" | sha256sum --check --quiet -
  # this script arrives on stdin, so nothing here may read from it
  DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1 \
    apt-get -o DPkg::Lock::Timeout=120 install -y -qq "$dir/salt-common.deb" </dev/null >/dev/null
  echo "Installed $(salt-call --version)."
}

installed=$(dpkg-query -W -f='${Version}' salt-common 2>/dev/null || true)
if [[ $installed == "$version" ]]; then
  echo "Salt $version is already installed."
else
  install_salt
fi
