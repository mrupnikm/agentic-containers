#!/usr/bin/env bash
# Build: docker build --network=host -t ccc .
# Usage: ./run.sh [claude args...]   (mounts the current dir at /workspace)
set -euo pipefail

exec docker run --rm -it \
    --dns 1.1.1.1 \
    --cap-drop ALL \
    --security-opt no-new-privileges \
    -v ccc-home:/home/claude \
    -v "$PWD":/workspace \
    ccc "$@"
