# Locked-down agent containers (internet only, no LAN/host/tailnet).
#   just build            build all images
#   just claude [args]    run Claude Code in the current directory
#   just opencode [args]  run opencode in the current directory
#   just gemini [args]    run Gemini CLI in the current directory
# From another directory: just -f ~/projects/ccc/justfile claude --resume

set positional-arguments

# List recipes
default:
    @just --list --justfile {{justfile()}}

# Build all images
build: build-claude build-opencode build-gemini

# Build the Claude Code image (ccc)
build-claude: check
    docker build --network=host -t ccc {{justfile_directory()}}/ccc

# Build the opencode image (occ)
build-opencode: check
    docker build --network=host -t occ {{justfile_directory()}}/occ

# Build the Gemini CLI image (gcc)
build-gemini: check
    docker build --network=host -t gcc {{justfile_directory()}}/gcc

# The firewall entrypoint is copied into each image's folder; the copies must match
check:
    @for d in occ gcc; do \
        [ "$(cat {{justfile_directory()}}/ccc/firewall-entrypoint.sh)" = "$(cat {{justfile_directory()}}/$d/firewall-entrypoint.sh)" ] \
            || { echo "ccc/ and $d/firewall-entrypoint.sh differ: make them identical" >&2; exit 1; }; \
    done

# Run Claude Code with the invoking directory mounted at /workspace
[no-cd]
claude *args:
    CCC_AGENT=claude {{justfile_directory()}}/run.sh "$@"

# Run opencode with the invoking directory mounted at /workspace
[no-cd]
opencode *args:
    CCC_AGENT=opencode {{justfile_directory()}}/run.sh "$@"

# Run Gemini CLI with the invoking directory mounted at /workspace
[no-cd]
gemini *args:
    CCC_AGENT=gemini {{justfile_directory()}}/run.sh "$@"
