#!/usr/bin/env bash
# A-09 playable-screen shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${GODOT_BIN:-godot}}"
OUT="${OUT:-/workspace/art-dir/a09}"
mkdir -p "$OUT"
run() {
  local scene="$1" dest="$2"
  shift 2
  local args=(--path . "$scene" -- --locale=ko --seed=5 --screenshot="$dest" "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
run res://game/scenes/cqb/cqb_screen.tscn "$OUT/cqb-1x.png" --cqb-demo --screenshot-scale=1
run res://game/scenes/cqb/cqb_screen.tscn "$OUT/cqb-2x.png" --cqb-demo --screenshot-scale=2
run res://game/scenes/ship/ship_screen.tscn "$OUT/ship-1x.png" --screenshot-scale=1
run res://game/scenes/ship/ship_screen.tscn "$OUT/ship-2x.png" --screenshot-scale=2
echo "wrote $OUT/{cqb,ship}-{1x,2x}.png"
