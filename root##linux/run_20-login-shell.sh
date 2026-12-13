#!/bin/sh
# zsh is your login shell.
set -eu
zsh=$(command -v zsh)
[ "$(getent passwd "$APPLY_USER" | cut -d: -f7)" = "$zsh" ] || chsh -s "$zsh" "$APPLY_USER"
