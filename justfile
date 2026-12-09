# Locked-down agent containers (internet only, no LAN/host/tailnet).
#   just build            build both images
#   just claude [args]    run Claude Code in the current directory
#   just opencode [args]  run opencode in the current directory
# From another directory: just -f ~/projects/ccc/justfile claude --resume

set positional-arguments

# List recipes
default:
    @just --list --justfile {{justfile()}}

# Build both images
build: build-claude build-opencode

# Build the Claude Code image (ccc)
build-claude: check
    docker build --network=host -t ccc {{justfile_directory()}}/ccc

# Build the opencode image (occ)
build-opencode: check
    docker build --network=host -t occ {{justfile_directory()}}/occ

# The firewall entrypoint is copied into each image's folder; the copies must match
check:
    @[ "$(cat {{justfile_directory()}}/ccc/firewall-entrypoint.sh)" = "$(cat {{justfile_directory()}}/occ/firewall-entrypoint.sh)" ] \
        || { echo "ccc/ and occ/firewall-entrypoint.sh differ: make them identical" >&2; exit 1; }

# Run Claude Code with the invoking directory mounted at /workspace
[no-cd]
claude *args:
    CCC_AGENT=claude {{justfile_directory()}}/run.sh "$@"

# Run opencode with the invoking directory mounted at /workspace
[no-cd]
opencode *args:
    CCC_AGENT=opencode {{justfile_directory()}}/run.sh "$@"
