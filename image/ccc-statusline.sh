#!/bin/sh
# Claude Code status line: a colored label per host directory, so each
# project's ccc window is recognisable at a glance.
#   CCC_DIR    host path of /workspace (set by run.sh / the ccc fish command)
#   CCC_COLOR  optional fixed 256-color index (e.g. 196 = red) for this run
# Claude Code passes session info as JSON on stdin.
input=$(cat)
cur=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(printf '%s' "$input" | jq -r '.model.display_name // empty')

dir=${CCC_DIR:-$cur}
# If Claude moved below /workspace, show that subpath on the host path too.
case $cur in /workspace/*) dir="$dir/${cur#/workspace/}" ;; esac
case $dir in /home/*/*) dir="~/${dir#/home/*/}" ;; esac

if [ -n "${CCC_COLOR:-}" ]; then
    color=$CCC_COLOR
else
    # Stable color per project: hash the host dir into a readable palette.
    set -- 25 28 88 94 54 30 130 60 23 125 31 166
    n=$(printf '%s' "${CCC_DIR:-$cur}" | cksum | cut -d' ' -f1)
    shift $((n % $#))
    color=$1
fi

printf '\033[48;5;%sm\033[1;97m %s \033[0m %s' "$color" "$dir" "$model"
