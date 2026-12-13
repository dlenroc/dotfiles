#!/bin/sh
# Stops sbx sandboxes from using the SSH agent of this Mac.
set -eu
sbx=/opt/homebrew/bin/sbx
[ -x "$sbx" ] || exit 0
[ "$("$sbx" settings get ssh.agentForwardingEnabled)" != false ] || exit 0
"$sbx" settings set ssh.agentForwardingEnabled false >/dev/null
"$sbx" daemon restart >/dev/null # running sandboxes take the change too
echo "sbx: sandboxes no longer use the SSH agent."
