#!/usr/bin/env bash
# A-08 ship-combat layout shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${GODOT_BIN:-godot}}"
OUT="${OUT:-/workspace/art-dir/a08}"
mkdir -p "$OUT"
run() {
  local dest="$1"
  shift
  local args=(--path . res://game/scenes/ship/ship_screen.tscn -- --seed=5 --screenshot="$dest" "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
run "$OUT/ship-1x.png" --locale=ko --demo-battle --screenshot-scale=1
run "$OUT/ship-2x.png" --locale=ko --demo-battle --screenshot-scale=2
run "$OUT/ship-en-1x.png" --locale=en --demo-battle --screenshot-scale=1
echo "wrote $OUT/ship-{1x,2x,en-1x}.png"
