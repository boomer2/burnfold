#!/usr/bin/env bash
# Art-01 quality-target shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
# Camera is fixed. Object yaw only.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/quality
REPO=docs/art-direction/quality
mkdir -p "$BOX" "$REPO" /tmp/quality-frames

run() {
  shift || true
  local args=(--path . res://game/scenes/art/quality_target.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

copy_pair() {
  local name="$1"
  cp -f "$BOX/${name}-640.png" "$REPO/${name}-640.png"
  cp -f "$BOX/${name}-1280.png" "$REPO/${name}-1280.png"
}

run _ --screenshot="$BOX/quality-0-640.png" --screenshot-scale=1 --unit-yaw=0
run _ --screenshot="$BOX/quality-0-1280.png" --screenshot-scale=2 --unit-yaw=0
run _ --screenshot="$BOX/quality-90-640.png" --screenshot-scale=1 --unit-yaw=90
run _ --screenshot="$BOX/quality-90-1280.png" --screenshot-scale=2 --unit-yaw=90
run _ --screenshot="$BOX/quality-180-640.png" --screenshot-scale=1 --unit-yaw=180
run _ --screenshot="$BOX/quality-180-1280.png" --screenshot-scale=2 --unit-yaw=180

copy_pair quality-0
copy_pair quality-90
copy_pair quality-180

# Also keep the python style-sheet previews next to the in-engine shots.
for f in q-16-640.png q-16-1280.png q-32-640.png q-32-1280.png \
         hero-soldier-0-4x.png hero-soldier-90-4x.png hero-crate-0-4x.png \
         hero-crate-90-4x.png hero-wall-0-4x.png hero-door-0-4x.png \
         sol16-0-4x.png crate16-0-4x.png; do
  if [[ -f /tmp/quality-preview/$f ]]; then
    cp -f "/tmp/quality-preview/$f" "$BOX/$f"
    cp -f "/tmp/quality-preview/$f" "$REPO/$f"
  fi
done

rm -rf /tmp/quality-frames
mkdir -p /tmp/quality-frames
run _ --spin-frames=16 --screenshot-dir=/tmp/quality-frames --screenshot-scale=2
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/quality-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no spin frames"
out_box = Path("/workspace/art-dir/quality")
out_repo = Path("docs/art-direction/quality")
out_box.mkdir(parents=True, exist_ok=True)
out_repo.mkdir(parents=True, exist_ok=True)
for dest in (out_box / "quality-turn.gif", out_repo / "quality-turn.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=90, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/quality-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/quality-turn.mp4"
  cp -f "$BOX/quality-turn.mp4" "$REPO/quality-turn.mp4"
  echo "wrote $BOX/quality-turn.mp4"
fi
echo "wrote $BOX and $REPO"
