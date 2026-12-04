#!/usr/bin/env bash
#
# Install Cinc Client in the guest. make bootstrap runs this there, as root:
#
#   bash -s -- VERSION URL SHA256 <install-cinc.sh
#
# Does nothing if that version is already installed.

set -euo pipefail

version=$1 url=$2 sha256=$3

installed=$(dpkg-query -W -f='${Version}' cinc 2>/dev/null || true)
if [[ $installed == "$version"-* ]]; then
  echo "Cinc Client $version is already installed."
  exit
fi

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
chmod 755 "$dir" # apt reads the package as its own user

echo "Downloading Cinc Client $version..."
curl -fsSL -o "$dir/cinc.deb" "$url"
echo "$sha256  $dir/cinc.deb" | sha256sum --check --quiet -
# this script arrives on stdin, so nothing here may read from it
DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1 \
  apt-get -o DPkg::Lock::Timeout=120 install -y -qq "$dir/cinc.deb" </dev/null >/dev/null
echo "Installed $(cinc-client --version)."
