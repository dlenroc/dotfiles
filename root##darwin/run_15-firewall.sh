#!/bin/sh
# Turns on the macOS firewall.
set -eu
fw=/usr/libexec/ApplicationFirewall/socketfilterfw
"$fw" --getglobalstate | grep -q 'State = [12]' || "$fw" --setglobalstate on
