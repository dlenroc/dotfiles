#!/bin/sh
# Makes an SSH key, ~/.ssh/id_ed25519, if there is none.
set -eu
key=$HOME/.ssh/id_ed25519
[ ! -f "$key" ] || exit 0
echo "New SSH key: give it a passphrase (on macOS, the Keychain keeps it)."
ssh-keygen -t ed25519 -f "$key"
