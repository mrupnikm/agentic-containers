# ccc / occ / gcc: sandboxed coding agents

Run AI coding agents (**Claude Code** = `ccc`, **opencode** = `occ`, **Gemini CLI** = `gcc`)
inside a locked-down Docker container instead of directly on the host.

## Why

Coding agents run shell commands on your behalf. On the host that means they
can read your whole home directory, reach your LAN, Tailscale machines and
local services, and act with your full user permissions. These containers
limit an agent to:

- **the current directory** (mounted at `/workspace`) and its own home volume,
- **the public internet** (needed for the model API, packages, docs),
- **no privileges**: no root, no Linux capabilities, no way to change the
  firewall from inside.

So the agent can work on a project and use the internet, but can't
read other files or reach anything on your private networks.

## Usage

Requires Docker and [`just`](https://github.com/casey/just).

```sh
just build              # build all images (ccc, occ, gcc)
just claude             # Claude Code in the current directory
just claude --resume    # pick a previous session
just opencode           # opencode in the current directory
just gemini             # Gemini CLI in the current directory
```

Arguments after the recipe name go to the agent, except leading ones that are
existing directories: those are mounted too, at `/mnt/<name>`, read-write
(append `:ro` for read-only). Use `--` to end the directory list early.

```sh
just claude ../api ~/docs:ro           # also mounts /mnt/api and /mnt/docs (ro)
just gemini ../api -- --resume         # agent args after the directories
```

From another directory:
`just -f ~/projects/ccc/justfile claude`.
On tp-sun, the `ccc` fish command does the same (`ccc help` for details).

On Windows, install Git for Windows and run `just` from PowerShell with Docker Desktop running. From your project directory, use `just -f 'C:\path\to\agentic-containers\justfile' claude` (or `gemini` or `opencode`).

Claude Code prompts you to sign in on first launch. Choose your Claude subscription account and open the login link in your browser if it does not open automatically. Use `/resume` inside Claude Code, or start with `just -f 'C:\path\to\agentic-containers\justfile' claude --resume`, to browse saved CLI sessions. The `ccc-home` volume retains the login and session history between runs.

Rebuild (`just build`) after changing anything in `ccc/`, `occ/` or `gcc/`.

## Versions and releases

All images are pinned: the `nixos/nix` base by version and digest, and the
tools (claude-code, opencode, gemini-cli, ...) by one nixpkgs commit (`NIXPKGS_REV`).
Renovate (`renovate.json`) opens PRs for new `nixos/nix` releases, and once a
week for the latest `nixos-unstable` commit.

A release is a tag per image, `ccc/vX.Y.Z`, `occ/vX.Y.Z` or `gcc/vX.Y.Z`. Pushing one runs
`.forgejo/workflows/<image>.yml`: build and push
`git.olmden.si/matic_rupnik/agentic-containers/<image>:vX.Y.Z` (also moving
`latest`, `vX.Y` and `vX`), then a Forgejo release with the commits to that
image's folder since its previous tag.

```sh
git tag ccc/v1.0.0 && git push olmden ccc/v1.0.0
```

## What the sandbox does

| | |
|---|---|
| Network | Outbound internet only. Host, Docker bridge, LAN (`10/8`, `172.16/12`, `192.168/16`), Tailscale (`100.64/10`), link-local, multicast and all IPv6 are rejected, except TCP/UDP port 53 to Docker-configured IPv4 DNS servers. |
| Privileges | Starts as root just long enough to set the firewall, then switches to uid 1000 with all capabilities removed and `no-new-privileges` set. |
| Files | Only the current directory, any extra directories given to `just <agent>`, and the agent's home volume (`ccc-home` / `occ-home` / `gcc-home`), which keeps logins, settings and sessions. |
| Resources | 8 GB memory, 4096 processes by default (see Limits). |
| Tools | Nix-based image; the agent can install more tools itself with `nix shell nixpkgs#<pkg>`. |

## Per-project color (Claude Code)

The `ccc` status line shows a colored label with the host directory, e.g.
` ~/projects/ccc `, so different projects' windows are easy to tell apart.
The color is derived from the path (stable per project); force one with
`-e CCC_COLOR=196` (256-color index, 196 = red). Needs `CCC_DIR` passed in,
which `run.sh` does.

## Allowing a private host

To let the agent reach one specific tailnet/LAN service, add `HOST[:PORT]` to
`allowed-hosts`. `HOST` is a name or an IPv4 address. Names are resolved via
Tailscale DNS on the host (needs `dig` or `nslookup`) at start; IPs are used
as given. For one run only:
`CCC_ALLOW="10.0.0.5:5432 myhost" just claude`.

```
10.0.0.5:5432      # one TCP port on that IP
192.168.1.20       # all ports on that IP
```

Each entry is a single IPv4 address (no ranges like `10.0.0.0/24`, no IPv6)
with one port or none (all ports). `run.sh` prints `allowing ...` for each.

Note: containers reaching Tailscale IPs also needs the host to forward
Docker traffic into Tailscale, which currently doesn't work on tp-sun.

## Files

| File | Purpose |
|---|---|
| `ccc/` | `ccc` image (Claude Code): its build folder, everything it copies in |
| `ccc/Dockerfile` | The image |
| `ccc/firewall-entrypoint.sh` | Start script: firewall, then drop privileges and start the agent |
| `ccc/ccc-statusline.sh` | Claude Code status line: colored label per host directory |
| `ccc/managed-settings.json` | Enables that status line for every `ccc` session (`/etc/claude-code/`) |
| `occ/` | `occ` image (opencode): `Dockerfile` and its own copy of `firewall-entrypoint.sh` (must match `ccc/`'s; `just build` checks) |
| `gcc/` | `gcc` image (Gemini CLI): same layout as `occ/` |
| `.forgejo/workflows/` | Build and release per image on `ccc/v*` / `occ/v*` / `gcc/v*` tags |
| `renovate.json` | Updates for the base image and the nixpkgs pin |
| `run.sh` | Starts a container (used by `just`): caps, DNS, mounts, allow-list |
| `allowed-hosts` | Optional private hosts to allow through the firewall |
| `justfile` | Build and run recipes |
| `SECURITY.md` | What the sandbox protects and its attack surface |

## Limits

- Inside the container, `/proc/self/mountinfo` shows the host path of the
  mounted directory (e.g. your username). Docker can't hide this.
- Resources are capped by `run.sh`: 8 GB memory (swap included), 4096
  processes, CPU unlimited. Override per run with `CCC_MEMORY`, `CCC_PIDS`,
  `CCC_CPUS`, e.g. `CCC_MEMORY=16g CCC_CPUS=4 just claude`. When a container
  hits the memory limit, the kernel kills processes in it; the host is unaffected.
- USB/serial devices need `--device` plus host-side permissions for uid 1000.
