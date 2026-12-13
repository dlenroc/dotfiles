#!/bin/sh
# The firewall (ufw): from outside Tailscale only Tailscale's own peer traffic
# (41641/udp) comes in; everything on tailscale0 comes in. Ports that Docker
# publishes do not pass through ufw. This is the last step, and ufw is turned on
# only when that cannot cut you off: Tailscale is signed in, and no SSH session
# comes over the local network. Otherwise a later apply, from the console or
# over Tailscale, turns it on.
set -eu
added=$(ufw show added)

rule() { # COMMENT RULE...: adds the rule if ufw does not have it
  comment=$1
  shift
  printf '%s\n' "$added" | grep -Fq -- "ufw $* comment" || ufw "$@" comment "$comment" >/dev/null
}
policy() { # NAME POLICY DIRECTION: sets a default policy if it is different
  grep -qx "DEFAULT_$1_POLICY=\"$2\"" /etc/default/ufw 2>/dev/null || ufw default "$3" >/dev/null
}

policy INPUT DROP 'deny incoming'
policy OUTPUT ACCEPT 'allow outgoing'
policy FORWARD DROP 'deny routed'
rule 'Private access via Tailscale' allow in on tailscale0
rule 'Tailscale peer connectivity' allow 41641/udp

ufw status | grep -qx 'Status: active' && exit 0
if ! tailscale status --json | grep -q '"BackendState": *"Running"'; then
  echo "The firewall stays off until Tailscale is signed in: apply again after."
  exit 0
fi
# An SSH session whose local address is not a Tailscale one (100.x or fd7a:)
if ss -Htn state established '( sport = :22 )' | awk '{ print $3 }' |
  grep -qv '^100\.\|^\[fd7a:'; then
  echo "The firewall stays off while SSH comes over the local network: apply again" \
    "over Tailscale or from the console."
  exit 0
fi
ufw --force enable >/dev/null
echo "The firewall is on: SSH and everything else only through Tailscale."
