#!/usr/bin/env bash
# Art-03f warship diorama at 1x (battle-stations red). Needs a display or xvfb-run.
# Run tools/gen_eva_sprites.py first.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a03f
REPO=docs/art-direction/a03f
mkdir -p "$BOX" "$REPO"

run() {
  local args=(--path . res://game/scenes/art/a03.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

run --screenshot="$BOX/a03f-diorama-1x-640.png" --screenshot-scale=1 --zoom=1
run --screenshot="$BOX/a03f-diorama-1x-1280.png" --screenshot-scale=2 --zoom=1
cp -f "$BOX"/a03f-diorama-1x-640.png "$BOX"/a03f-diorama-1x-1280.png "$REPO/"
echo "diorama -> $BOX $REPO"
