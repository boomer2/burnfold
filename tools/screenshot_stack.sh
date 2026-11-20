#!/usr/bin/env bash
# Sprite-stack prototype shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
# Camera is fixed. --fade=1 hides a unit behind a wall; --fade=0 moves them into the open.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/stack
REPO=docs/art-direction/stack
mkdir -p "$BOX" "$REPO" /tmp/stack-frames

run() {
  local dest="$1"; shift
  local args=(--path . res://game/scenes/art/stack_prototype.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
  # dest is written by the scene itself
}

copy_pair() {
  local name="$1"
  cp -f "$BOX/${name}-640.png" "$REPO/${name}-640.png"
  cp -f "$BOX/${name}-1280.png" "$REPO/${name}-1280.png"
}

# Fade on (default): walls covering units go translucent.
run "$BOX/proto-fade-on-640.png" --screenshot="$BOX/proto-fade-on-640.png" --screenshot-scale=1 --fade=1 --unit-yaw=40 --turret-yaw=-25
run "$BOX/proto-fade-on-1280.png" --screenshot="$BOX/proto-fade-on-1280.png" --screenshot-scale=2 --fade=1 --unit-yaw=40 --turret-yaw=-25
# Fade off: same yaw, units in the open, walls solid.
run "$BOX/proto-fade-off-640.png" --screenshot="$BOX/proto-fade-off-640.png" --screenshot-scale=1 --fade=0 --unit-yaw=40 --turret-yaw=-25
run "$BOX/proto-fade-off-1280.png" --screenshot="$BOX/proto-fade-off-1280.png" --screenshot-scale=2 --fade=0 --unit-yaw=40 --turret-yaw=-25
# Extra object-yaw stills (camera still fixed).
run "$BOX/proto-yaw90-640.png" --screenshot="$BOX/proto-yaw90-640.png" --screenshot-scale=1 --fade=1 --unit-yaw=90 --turret-yaw=90
run "$BOX/proto-yaw90-1280.png" --screenshot="$BOX/proto-yaw90-1280.png" --screenshot-scale=2 --fade=1 --unit-yaw=90 --turret-yaw=90
run "$BOX/proto-yaw180-640.png" --screenshot="$BOX/proto-yaw180-640.png" --screenshot-scale=1 --fade=1 --unit-yaw=180 --turret-yaw=180
run "$BOX/proto-yaw180-1280.png" --screenshot="$BOX/proto-yaw180-1280.png" --screenshot-scale=2 --fade=1 --unit-yaw=180 --turret-yaw=180

# Also publish under shorter names used in the doc.
cp -f "$BOX/proto-fade-on-640.png" "$BOX/proto-640.png"
cp -f "$BOX/proto-fade-on-1280.png" "$BOX/proto-1280.png"
copy_pair proto-fade-on
copy_pair proto-fade-off
copy_pair proto-yaw90
copy_pair proto-yaw180
cp -f "$BOX/proto-640.png" "$REPO/proto-640.png"
cp -f "$BOX/proto-1280.png" "$REPO/proto-1280.png"

# Object/turret rotation gif + mp4 (camera fixed).
rm -rf /tmp/stack-frames
mkdir -p /tmp/stack-frames
run /tmp/stack-frames --spin-frames=16 --screenshot-dir=/tmp/stack-frames --screenshot-scale=2 --fade=1
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/stack-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no spin frames"
out_box = Path("/workspace/art-dir/stack")
out_repo = Path("docs/art-direction/stack")
out_box.mkdir(parents=True, exist_ok=True)
out_repo.mkdir(parents=True, exist_ok=True)
for dest in (out_box / "proto-turn.gif", out_repo / "proto-turn.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=90, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/stack-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/proto-turn.mp4"
  cp -f "$BOX/proto-turn.mp4" "$REPO/proto-turn.mp4"
  echo "wrote $BOX/proto-turn.mp4"
fi
echo "wrote $BOX and $REPO"
