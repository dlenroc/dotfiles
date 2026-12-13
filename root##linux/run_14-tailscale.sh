#!/bin/sh
# Installs Tailscale from its apt repository.
set -eu
# shellcheck source=/dev/null # the system file
. /etc/os-release
# The release name, on Debian only.
case ${ID:-} in debian | raspbian) codename=${VERSION_CODENAME:-} ;; *) codename='' ;; esac
url=https://pkgs.tailscale.com/stable/${ID:-}/$codename
key=/usr/share/keyrings/tailscale-archive-keyring.gpg
src=/etc/apt/sources.list.d/tailscale.list
supported() {
  [ -n "$codename" ] && curl --proto =https --tlsv1.2 -fs "$url/installer-supported" | grep -q OK
}
get() { curl --proto =https --tlsv1.2 -fsSL -o "$2" "$1"; }

if { [ ! -s "$key" ] || [ ! -s "$src" ]; } && ! supported; then
  echo "Tailscale has no apt repository for ${PRETTY_NAME:-this system}." >&2
  exit 1
fi
[ -s "$key" ] || get "$url.noarmor.gpg" "$key"
[ -s "$src" ] || get "$url.tailscale-keyring.list" "$src"
if ! dpkg-query -W -f='${Status}' tailscale 2>/dev/null | grep -q ' installed$'; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -q
  apt-get install -y -q tailscale tailscale-archive-keyring
fi
