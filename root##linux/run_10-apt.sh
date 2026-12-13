#!/bin/sh
# Installs the Debian packages below that are missing.
set -eu
# Add a package here.
packages='zsh git zsh-autosuggestions zsh-syntax-highlighting curl ufw'

set --
for p in $packages; do
  dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q ' installed$' || set -- "$@" "$p"
done
[ "$#" -gt 0 ] || exit 0
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q --no-install-recommends "$@"
