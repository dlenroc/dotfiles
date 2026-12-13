#!/bin/sh
# Installs Homebrew, then the packages and apps below that are missing.
set -eu
# Add a package or an app here. A formula from another tap needs its full name
# (docker/tap/sbx): brew then trusts that formula only, not the whole tap.
formulas='zsh-autosuggestions zsh-syntax-highlighting docker/tap/sbx'
casks='visual-studio-code docker-desktop'

brew=/opt/homebrew/bin/brew
if [ ! -x "$brew" ]; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

set --
for f in $formulas; do "$brew" list --formula "${f##*/}" >/dev/null 2>&1 || set -- "$@" "$f"; done
[ "$#" -eq 0 ] || "$brew" install "$@"
set --
for c in $casks; do "$brew" list --cask "$c" >/dev/null 2>&1 || set -- "$@" "$c"; done
[ "$#" -eq 0 ] || "$brew" install --cask "$@"
