FROM nixos/nix:2.36.0@sha256:746280551ddc1c72177d1a597c05eacac86dfaa18d5d649bf86411278bcd5470

# nixpkgs commit the tools come from; Renovate moves it along the branch below.
# renovate: branch=nixos-unstable
ARG NIXPKGS_REV=f13cc2263db2091fb4650f8029eb334455cbde33

# Same base and restrictions as ccc/Dockerfile, with Gemini CLI as the agent.

# Single-user nix owned by an unprivileged user, so gemini can run nix
# (build, shell, profile add) without root. Done before installing the tools:
# gemini-cli's closure is tens of thousands of files, and a chown -R over it
# afterwards copies every one into a new layer (minutes, and double the size).
RUN echo "gemini:x:1000:1000:gemini:/home/gemini:/bin/sh" >> /etc/passwd \
  && echo "gemini:x:1000:" >> /etc/group \
  && rm /etc/nix/nix.conf \
  && printf '%s\n' \
  'build-users-group =' \
  'sandbox = false' \
  'experimental-features = nix-command flakes' \
  'trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=' \
  > /etc/nix/nix.conf \
  && mkdir -p /home/gemini /workspace \
  && chown -R 1000:1000 /nix /home/gemini /workspace

# Install as uid 1000 so the store paths are already owned by it. The profile
# under /nix/var/nix/profiles is a GC root. Nix's fetch cache goes to /tmp so
# nothing lands in /home/gemini (which the gcc-home volume would copy).
# iptables + util-linux (setpriv) are used by the root entrypoint firewall.
USER 1000:1000
RUN XDG_CACHE_HOME=/tmp/nix-cache nix \
  profile add --profile /nix/var/nix/profiles/tools \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#gemini-cli \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#ripgrep \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#iptables \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#util-linux \
  && rm -rf /tmp/nix-cache
USER root

ENV PATH=/nix/var/nix/profiles/tools/bin:$PATH

# Root-owned entrypoint: sets up the internet-only firewall, then drops to
# uid 1000 with all capabilities removed and starts $CCC_AGENT.
COPY --chmod=755 firewall-entrypoint.sh /usr/local/bin/firewall-entrypoint.sh

# The Gemini CLI binary is `gemini`.
ENV HOME=/home/gemini USER=gemini CCC_AGENT=gemini
ENV PATH=/home/gemini/.nix-profile/bin:$PATH
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/firewall-entrypoint.sh"]
