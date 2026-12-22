#!/bin/sh
# Runs as root at container start: allow outbound internet, block every
# local/private destination (host, LAN, Docker bridge, Tailscale), then drop
# to the unprivileged uid 1000 with ALL capabilities removed, so the rules
# cannot be changed from inside the session. The agent to start comes from
# the image's CCC_AGENT (claude, opencode, gemini, ...).
# Identical copy in ccc/, occ/ and gcc/: each image builds from its own folder.
# `just build` refuses to build if the copies differ.
set -eu
AGENT="${CCC_AGENT:?CCC_AGENT not set in image}"

# Keep the user's PATH for later, but resolve root-side tools only from the
# root-owned image profile (never from the persistent ccc-home volume).
USER_PATH="$PATH"
PATH=/nix/var/nix/profiles/tools/bin:/nix/var/nix/profiles/default/bin
export PATH

# ---- IPv4: reject non-internet destinations ----
iptables -A OUTPUT -o lo -j ACCEPT

# Docker supplies the resolver addresses; allow only their DNS ports.
dns_servers=0
while read -r directive resolver rest || [ -n "$directive" ]; do
    [ "$directive" = nameserver ] || continue
    case $resolver in
        *:*) echo "firewall: IPv6 DNS server $resolver is blocked" >&2; continue ;;
    esac
    if ! printf '%s\n' "$resolver" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; then
        echo "firewall: invalid DNS server '$resolver'" >&2
        exit 1
    fi
    iptables -A OUTPUT -d "$resolver/32" -p udp --dport 53 -j ACCEPT
    iptables -A OUTPUT -d "$resolver/32" -p tcp --dport 53 -j ACCEPT
    dns_servers=$((dns_servers + 1))
done < /etc/resolv.conf
if [ "$dns_servers" -eq 0 ]; then
    echo "firewall: no IPv4 DNS servers configured" >&2
fi

# Explicit exceptions, resolved on the host by run.sh: "IP[:PORT] ...".
# Read once here as root; changing the env later has no effect.
for entry in ${CCC_ALLOW:-}; do
    ip=${entry%%:*}
    port=
    case $entry in *:*) port=${entry#*:} ;; esac
    if ! printf '%s\n' "$ip" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' ||
       ! printf '%s\n' "${port:-0}" | grep -Eq '^[0-9]{1,5}$'; then
        echo "firewall: invalid CCC_ALLOW entry '$entry'" >&2
        exit 1
    fi
    if [ -n "$port" ]; then
        iptables -A OUTPUT -d "$ip" -p tcp --dport "$port" -j ACCEPT
    else
        iptables -A OUTPUT -d "$ip" -j ACCEPT
    fi
    echo "firewall: allowing $entry" >&2
done
unset CCC_ALLOW
for net in \
    0.0.0.0/8 \
    10.0.0.0/8 \
    100.64.0.0/10 \
    127.0.0.0/8 \
    169.254.0.0/16 \
    172.16.0.0/12 \
    192.0.0.0/24 \
    192.168.0.0/16 \
    198.18.0.0/15 \
    224.0.0.0/4 \
    240.0.0.0/4
do
    iptables -A OUTPUT -d "$net" -j REJECT
done

# ---- IPv6: loopback only (Docker's default bridge has no IPv6 anyway) ----
ip6tables -A OUTPUT -o lo -j ACCEPT
ip6tables -A OUTPUT -j REJECT

# ---- Drop to the agent user with no capabilities, permanently ----
PATH="$USER_PATH"
export PATH
exec setpriv \
    --reuid=1000 --regid=1000 --clear-groups \
    --inh-caps=-all --ambient-caps=-all --bounding-set=-all \
    --no-new-privs \
    -- "$AGENT" "$@"
