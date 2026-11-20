#!/usr/bin/env bash
# Art-07 enemy diorama at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a07
REPO=docs/art-direction/a07
mkdir -p "$BOX" "$REPO"

run() {
  shift || true
  local args=(--path . res://game/scenes/art/a07.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

run _ --screenshot="$BOX/a07-diorama-1x-1280.png" --screenshot-scale=2
# Also keep a 1x 640 for the repo, but the brief asks for 1280 wide.
run _ --screenshot="$BOX/a07-diorama-640.png" --screenshot-scale=1
cp -f "$BOX/a07-diorama-1x-1280.png" "$REPO/a07-diorama-1x-1280.png"
cp -f "$BOX/a07-diorama-640.png" "$REPO/a07-diorama-640.png"
# Generator previews (idle sheets, lineup, turgan board) are already in both folders.
echo "wrote $BOX and $REPO"
