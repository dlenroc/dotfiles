#!/bin/sh
# SSH login with a key only, and never as root. Password login stays on while
# ~/.ssh/authorized_keys has no key, so this cannot lock you out. The file is
# 00-, so it wins over later files such as 50-cloud-init.conf.
set -eu
conf=/etc/ssh/sshd_config.d/00-local-hardening.conf
want='PermitRootLogin no'
if grep -qvE '^[[:space:]]*(#|$)' "$APPLY_HOME/.ssh/authorized_keys" 2>/dev/null; then
  want="$want
PasswordAuthentication no"
else
  echo "SSH still takes passwords: ~/.ssh/authorized_keys has no key."
fi
[ "$(cat "$conf" 2>/dev/null)" != "$want" ] || exit 0

old=$(cat "$conf" 2>/dev/null || true)
printf '%s\n' "$want" >"$conf"
if ! sshd -t; then
  if [ -n "$old" ]; then printf '%s\n' "$old" >"$conf"; else rm -f "$conf"; fi
  echo "sshd refused the new settings: $conf is as it was." >&2
  exit 1
fi
systemctl reload ssh
