#!/usr/bin/env bash
# Normally used via the justfile:  just build | just claude ... | just opencode ... | just gemini ...
# Direct use: ./run.sh [agent args...]                      claude (default)
#             CCC_AGENT=opencode ./run.sh [agent args...]   opencode
#             CCC_AGENT=gemini ./run.sh [agent args...]     Gemini CLI
# (mounts the current dir at /workspace)
#
# Extra directories: leading arguments that are existing directories are
# mounted too, at /mnt/<name>, read-write (append :ro for read-only). The
# first argument that is not a directory, or "--", starts the agent's args:
#   just claude ../api ~/docs:ro --resume
#
# NET_ADMIN/SETUID/SETGID/SETPCAP are only held by the root entrypoint long
# enough to install the firewall, clear the capability bounding set and switch
# to uid 1000; the agent itself runs with none.
#
# Private hosts to allow through the firewall: see ./allowed-hosts, or set
# CCC_ALLOW="host[:port] ..." for a single run.
#
# Limits: CCC_MEMORY (default 8g), CCC_PIDS (default 4096), CCC_CPUS (default
# unlimited), e.g. CCC_MEMORY=16g CCC_CPUS=4 just claude
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALLOW_FILE="${CCC_ALLOW_FILE:-$SCRIPT_DIR/allowed-hosts}"
TS_DNS="${TS_DNS:-100.100.100.100}"

# Resource limits, so a runaway process or fork bomb can't take down the host.
# Memory includes swap (--memory-swap = --memory: no extra swap on top).
MEMORY="${CCC_MEMORY:-8g}"
PIDS="${CCC_PIDS:-4096}"
cpus=()
[[ -n ${CCC_CPUS:-} ]] && cpus=(--cpus "$CCC_CPUS")

# Image + persistent home volume per agent (separate logins/sessions).
case "${CCC_AGENT:-claude}" in
    claude)   IMAGE=ccc; HOME_VOL=ccc-home:/home/claude ;;
    opencode) IMAGE=occ; HOME_VOL=occ-home:/home/opencode ;;
    gemini)   IMAGE=gcc; HOME_VOL=gcc-home:/home/gemini ;;
    *) echo "run.sh: unknown CCC_AGENT '${CCC_AGENT}' (claude|opencode|gemini)" >&2; exit 1 ;;
esac

workspace=$PWD
if [[ $OSTYPE == msys* ]]; then
    export MSYS_NO_PATHCONV=1
    workspace=$(cygpath -m "$workspace")
fi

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

# Leading directory arguments -> extra mounts under /mnt.
mounts=()          # -v flags
declare -A used=() # /mnt targets already taken
while (($#)); do
    arg=$1 mode=rw path=$1
    if [[ $arg == -- ]]; then shift; break; fi
    case $arg in
        *:ro) path=${arg%:ro}; mode=ro ;;
        *:rw) path=${arg%:rw} ;;
    esac
    [[ -d $path ]] || break
    abs=$(cd "$path" && pwd -P)
    name=${abs##*/}; [[ -n $name ]] || name=root
    target=/mnt/$name; n=2
    while [[ -n ${used[$target]:-} ]]; do target=/mnt/$name-$((n++)); done
    used[$target]=1
    if [[ $OSTYPE == msys* ]]; then abs=$(cygpath -m "$abs"); fi
    mounts+=(-v "$abs:$target:$mode")
    echo "run.sh: mounting $abs -> $target ($mode)" >&2
    shift
done

exec docker run --rm -it \
    --dns-search . \
    --cap-drop ALL \
    --cap-add NET_ADMIN \
    --cap-add SETUID \
    --cap-add SETGID \
    --cap-add SETPCAP \
    --security-opt no-new-privileges \
    --memory "$MEMORY" \
    --memory-swap "$MEMORY" \
    --pids-limit "$PIDS" \
    "${cpus[@]}" \
    -e CCC_ALLOW="${allow[*]}" \
    -e CCC_DIR="$workspace" \
    -e TERM="${TERM:-xterm-256color}" \
    -e COLORTERM="${COLORTERM:-truecolor}" \
    "${add_hosts[@]}" \
    -v "$HOME_VOL" \
    -v "$workspace":/workspace \
    "${mounts[@]}" \
    "$IMAGE" "$@"
