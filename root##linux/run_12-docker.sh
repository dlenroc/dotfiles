#!/bin/sh
# Installs Docker Engine from Docker's apt repository.
# You are not in the docker group, as that would be the same as root: use sudo.
# Restarts Docker when /etc/docker/daemon.json changed.
set -eu
# shellcheck source=/dev/null # the system file
. /etc/os-release
# The release name, on Debian only.
case ${ID:-} in debian | raspbian) codename=${VERSION_CODENAME:-} ;; *) codename='' ;; esac
url=https://download.docker.com/linux/debian
key=/etc/apt/keyrings/docker.asc
src=/etc/apt/sources.list.d/docker.sources
repo="Types: deb
URIs: $url
Suites: $codename
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: $key"
packages='docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin'
found() { [ -n "$codename" ] && curl --proto =https --tlsv1.2 -fsI "$1" >/dev/null; }

if [ "$(cat "$src" 2>/dev/null)" != "$repo" ] && ! found "$url/dists/$codename/Release"; then
  echo "Docker has no apt repository for ${PRETTY_NAME:-this system}." >&2
  exit 1
fi
[ -s "$key" ] || curl --proto =https --tlsv1.2 -fsSL -o "$key" "$url/gpg"
[ "$(cat "$src" 2>/dev/null)" = "$repo" ] || printf '%s\n' "$repo" >"$src"

set --
for p in $packages; do
  dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q ' installed$' || set -- "$@" "$p"
done
if [ "$#" -gt 0 ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -y -q "$@"
fi

if grep -qx /etc/docker/daemon.json "$CHANGED" && systemctl -q is-active docker; then
  systemctl restart docker
fi
