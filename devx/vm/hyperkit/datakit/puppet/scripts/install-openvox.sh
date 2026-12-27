#!/usr/bin/env bash
#
# Install the OpenVox agent in the guest. make bootstrap runs this there, as root:
#
#   bash -s -- VERSION URL SHA256 <install-openvox.sh
#
# Skips the download if that version is already installed. The tutorial only uses `puppet apply`,
# so this also disables the agent daemon, which the package enables to start on boot.

set -euo pipefail

version=$1 url=$2 sha256=$3

install_agent() {
  local dir
  dir=$(mktemp -d)
  # shellcheck disable=SC2064 # expand now: dir is gone when the trap runs
  trap "rm -rf '$dir'" EXIT
  chmod 755 "$dir" # apt reads the package as its own user

  echo "Downloading OpenVox agent $version..."
  curl -fsSL -o "$dir/openvox-agent.deb" "$url"
  echo "$sha256  $dir/openvox-agent.deb" | sha256sum --check --quiet -
  # this script arrives on stdin, so nothing here may read from it
  DEBIAN_FRONTEND=noninteractive NEEDRESTART_SUSPEND=1 \
    apt-get -o DPkg::Lock::Timeout=120 install -y -qq "$dir/openvox-agent.deb" </dev/null >/dev/null
  echo "Installed OpenVox agent $(/opt/puppetlabs/bin/puppet --version)."
}

installed=$(dpkg-query -W -f='${Version}' openvox-agent 2>/dev/null || true)
if [[ $installed == "$version"-* ]]; then
  echo "OpenVox agent $version is already installed."
else
  install_agent
fi

systemctl disable --quiet --now puppet
