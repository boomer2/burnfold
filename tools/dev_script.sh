#!/usr/bin/env bash
# SR-10: run a dev script (or just dump state) against the ship or CQB screen. Dev only.
#   tools/dev_script.sh ship|cqb path/to/cmds.txt [extra screen args...]   run a script (xvfb-run when present)
#   tools/dev_script.sh ship|cqb --dump [extra screen args...]             print state only (no display needed)
# Extra args are the screen's own flags, e.g. --seed=7 --locale=en --screenshot-scale=2 --cqb-preview.
# GODOT defaults to "godot" on PATH; on the dev box: GODOT=/workspace/tools/godot/godot
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
kind="${1:?usage: dev_script.sh ship|cqb <script.txt|--dump> [args...]}"; shift
what="${1:?usage: dev_script.sh ship|cqb <script.txt|--dump> [args...]}"; shift
case "$kind" in ship|cqb) ;; *) echo "kind must be ship or cqb" >&2; exit 2;; esac
if [ "$what" = "--dump" ]; then flag=(--dump-state); else flag=(--script="$what"); fi
args=(--path . "res://game/scenes/$kind/${kind}_screen.tscn" -- --seed=5 "${flag[@]}" "$@")
if [ "$what" = "--dump" ]; then
  exec "$GODOT" --headless "${args[@]}"
elif command -v xvfb-run >/dev/null 2>&1; then
  exec xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
else
  exec "$GODOT" "${args[@]}"
fi
