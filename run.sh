#!/usr/bin/env bash
# Build: docker build --network=host -t ccc .
# Usage: ./run.sh [claude args...]   (mounts the current dir at /workspace)
#
# NET_ADMIN/SETUID/SETGID/SETPCAP are only held by the root entrypoint long
# enough to install the firewall, clear the capability bounding set and switch
# to uid 1000; claude itself runs with none.
#
# Private hosts to allow through the firewall: see ./allowed-hosts, or set
# CCC_ALLOW="host[:port] ..." for a single run.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALLOW_FILE="${CCC_ALLOW_FILE:-$SCRIPT_DIR/allowed-hosts}"
TS_DNS="${TS_DNS:-100.100.100.100}"

# Resolve a name to IPv4 addresses via Tailscale DNS.
resolve() {
    local name=$1
    if [[ $name =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
        echo "$name"
    elif command -v dig >/dev/null; then
        dig +short +time=2 +tries=1 A "$name" @"$TS_DNS" | grep -E '^[0-9]+(\.[0-9]+){3}$'
    elif command -v nslookup >/dev/null; then
        nslookup -type=A "$name" "$TS_DNS" | sed -n '/^Name:/,$s/^Address: *//p'
    else
        echo "run.sh: need dig or nslookup to query $TS_DNS" >&2
        return 1
    fi
}

entries=()
if [[ -f $ALLOW_FILE ]]; then
    while IFS= read -r line; do
        line="${line%%#*}"; line="${line//[[:space:]]/}"
        if [[ -n $line ]]; then entries+=("$line"); fi
    done <"$ALLOW_FILE"
fi
read -ra extra <<<"${CCC_ALLOW:-}"
entries+=("${extra[@]}")

allow=()      # ip[:port] list handed to the firewall entrypoint
add_hosts=()  # --add-host flags so the names resolve inside the container
for e in "${entries[@]}"; do
    host="${e%%:*}"; port=""
    [[ $e == *:* ]] && port="${e#*:}"
    if [[ -n $port && ! $port =~ ^[0-9]+$ ]]; then
        echo "run.sh: bad port in '$e'" >&2; exit 1
    fi
    mapfile -t ips < <(resolve "$host" || true)
    if ((${#ips[@]} == 0)); then
        echo "run.sh: could not resolve '$host' via $TS_DNS" >&2; exit 1
    fi
    for ip in "${ips[@]}"; do
        allow+=("$ip${port:+:$port}")
        [[ $host == "$ip" ]] || add_hosts+=(--add-host "$host:$ip")
    done
    echo "run.sh: allowing $host -> ${ips[*]}${port:+ port $port}" >&2
done

exec docker run --rm -it \
    --dns 1.1.1.1 \
    --dns-search . \
    --cap-drop ALL \
    --cap-add NET_ADMIN \
    --cap-add SETUID \
    --cap-add SETGID \
    --cap-add SETPCAP \
    --security-opt no-new-privileges \
    -e CCC_ALLOW="${allow[*]}" \
    "${add_hosts[@]}" \
    -v ccc-home:/home/claude \
    -v "$PWD":/workspace \
    ccc "$@"
