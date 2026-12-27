#!/usr/bin/env bash
#
# Install CFEngine Community in the guest. make bootstrap runs this there, as root:
#
#   bash -s -- VERSION URL SHA256 <install-cfengine.sh
#
# Skips the download if that version is already installed.

set -euo pipefail

version=$1 url=$2 sha256=$3

install_cfengine() {
  local dir
  dir=$(mktemp -d)
  # shellcheck disable=SC2064 # expand now: dir is gone when the trap runs
  trap "rm -rf '$dir'" EXIT
  chmod 755 "$dir" # apt reads the package as its own user

  echo "Downloading CFEngine $version..."
  curl -fsSL -o "$dir/cfengine.deb" "$url"
  echo "$sha256  $dir/cfengine.deb" | sha256sum --check --quiet -
  # this script arrives on stdin, so nothing here may read from it
  DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1 \
    apt-get -o DPkg::Lock::Timeout=120 install -y -qq "$dir/cfengine.deb" </dev/null >/dev/null
  echo "Installed $(/var/cfengine/bin/cf-agent --version)."
}

installed=$(dpkg-query -W -f='${Version}' cfengine-community 2>/dev/null || true)
if [[ $installed == "$version"-* ]]; then
  echo "CFEngine $version is already installed."
else
  install_cfengine
fi

# packages: promises need the apt module and the Python that runs it. CFEngine's own update
# policy would set these up; here there's no policy server to run it.
install -D -m 755 /var/cfengine/masterfiles/modules/packages/vendored/apt_get.mustache \
  /var/cfengine/modules/packages/apt_get
ln -sfn /usr/bin/python3 /var/cfengine/bin/cfengine-selected-python

# The policy runs when make provision says so, not on a schedule.
systemctl disable --quiet --now cfengine3
