FROM nixos/nix:2.36.0@sha256:746280551ddc1c72177d1a597c05eacac86dfaa18d5d649bf86411278bcd5470

# nixpkgs commit the tools come from; Renovate moves it along the branch below.
# renovate: branch=nixos-unstable
ARG NIXPKGS_REV=f13cc2263db2091fb4650f8029eb334455cbde33

# Same base and restrictions as ccc/Dockerfile, with opencode as the agent.

# Install into a profile under /nix/var/nix/profiles so it is a GC root and
# readable by the unprivileged user.
# iptables + util-linux (setpriv) are used by the root entrypoint firewall.
# Then drop everything not needed at runtime, in the same layer: nixpkgs
# source trees (the one fetched for evaluation, and the channel the base image
# bundles; their test keys and fixture lockfiles otherwise show up in image
# scans) and the fetcher cache. Nothing here uses channels.
RUN nix --extra-experimental-features "nix-command flakes" \
  profile add --profile /nix/var/nix/profiles/tools \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#opencode \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#ripgrep \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#iptables \
  github:NixOS/nixpkgs/${NIXPKGS_REV}#util-linux \
  && rm -rf /nix/var/nix/profiles/per-user/root/channels* \
  /root/.nix-defexpr/channels /root/.nix-channels \
  && nix --extra-experimental-features nix-command store gc \
  && rm -rf /root/.cache/nix

ENV PATH=/nix/var/nix/profiles/tools/bin:$PATH

# Single-user nix owned by an unprivileged user, so opencode can run nix
# (build, shell, profile add) without root.
RUN echo "opencode:x:1000:1000:opencode:/home/opencode:/bin/sh" >> /etc/passwd \
  && echo "opencode:x:1000:" >> /etc/group \
  && rm /etc/nix/nix.conf \
  && printf '%s\n' \
  'build-users-group =' \
  'sandbox = false' \
  'experimental-features = nix-command flakes' \
  'trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=' \
  > /etc/nix/nix.conf \
  && mkdir -p /home/opencode /workspace \
  && chown -R 1000:1000 /nix /home/opencode /workspace

# Root-owned entrypoint: sets up the internet-only firewall, then drops to
# uid 1000 with all capabilities removed and starts $CCC_AGENT.
COPY --chmod=755 firewall-entrypoint.sh /usr/local/bin/firewall-entrypoint.sh

ENV HOME=/home/opencode USER=opencode CCC_AGENT=opencode
ENV PATH=/home/opencode/.nix-profile/bin:$PATH
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/firewall-entrypoint.sh"]
