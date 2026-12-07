FROM nixos/nix:latest

# claude-code is unfree in nixpkgs
ENV NIXPKGS_ALLOW_UNFREE=1

# Install into a profile under /nix/var/nix/profiles so it is a GC root and
# readable by the unprivileged user.
RUN nix --extra-experimental-features "nix-command flakes" \
        profile add --impure --profile /nix/var/nix/profiles/tools \
        nixpkgs#claude-code \
        nixpkgs#ripgrep

ENV PATH=/nix/var/nix/profiles/tools/bin:$PATH

# Single-user nix owned by an unprivileged user, so claude can run nix
# (build, shell, profile add) without root.
RUN echo "claude:x:1000:1000:claude:/home/claude:/bin/sh" >> /etc/passwd \
    && echo "claude:x:1000:" >> /etc/group \
    && rm /etc/nix/nix.conf \
    && printf '%s\n' \
        'build-users-group =' \
        'sandbox = false' \
        'experimental-features = nix-command flakes' \
        'trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=' \
        > /etc/nix/nix.conf \
    && mkdir -p /home/claude /workspace \
    && chown -R 1000:1000 /nix /home/claude /workspace

USER claude
ENV HOME=/home/claude USER=claude
ENV PATH=/home/claude/.nix-profile/bin:$PATH
WORKDIR /workspace

ENTRYPOINT ["claude"]
