# Security

What the containers protect, and what they don't. Threat model: a coding
agent that runs commands you didn't review, possibly steered by malicious
content it reads (a prompt-injected web page, issue or dependency).

## What it protects

| Layer | How | Stops the agent from |
|---|---|---|
| Files | Only `/workspace` (current dir), `/mnt/*` (extra dirs you pass) and the agent's home volume are mounted. No Docker socket. | Reading `~/.ssh`, other projects, browser data, the rest of the host. |
| Privileges | Starts with 4 capabilities only; the entrypoint sets the firewall, then `setpriv` drops to uid 1000 with an empty bounding set and `no-new-privs`. Docker's default seccomp/AppArmor stay on. | Becoming root, regaining capabilities, using setuid binaries, changing the firewall. |
| Network | iptables in the container's own namespace reject private IPv4 (`10/8`, `172.16/12`, `192.168/16`), Tailscale (`100.64/10`), link-local (incl. cloud metadata), multicast, reserved; all IPv6. Exceptions are TCP/UDP port 53 to Docker-configured IPv4 DNS servers and entries from `allowed-hosts` / `CCC_ALLOW`. | Reaching other ports on the host, Docker bridge, LAN, tailnet or local services. |
| Resources | 8 GB memory (incl. swap), 4096 processes. | Freezing the host with a memory leak or fork bomb. |

## Attack surface (what it does NOT protect)

1. **Exfiltration.** Outbound internet is open. Anything the agent can read
   (mounted code, secrets in it, its own API key/login) can be sent anywhere.
   Don't mount secrets.
2. **Writable mounts run on the host later.** The agent can edit files the
   host executes: `.git/hooks`, `.envrc`, `justfile`, `Makefile`,
   `package.json` scripts, `flake.nix`, editor config. Review changes before
   running anything from those directories on the host; mount extras `:ro`.
3. **Container escape.** Plain Docker maps container uid 1000 to host uid 1000
   and the daemon runs as root. A kernel/runtime bug could escape. Hardening
   reduces but doesn't remove this; rootless Podman, `userns-remap` or gVisor
   would add a layer.
4. **Host public IP.** Only private ranges are blocked: services the host
   exposes on a public IPv4 are reachable.
5. **Allowed hosts.** Each `allowed-hosts` / `CCC_ALLOW` entry is a deliberate
   hole to that IP (one port or all).
6. **Home volume persists.** The agent can change its own settings, hooks and
   installed tools for future sessions (inside the container only).
7. **Small leaks.** `/proc/self/mountinfo` shows host paths (e.g. username).
   CPU is unlimited by default, so a busy agent can slow the host.
8. **DNS access.** The agent can query Docker-configured DNS servers, including for private names. Any service on those server addresses using TCP or UDP port 53 is reachable. Resolver addresses are read once when the container starts.
