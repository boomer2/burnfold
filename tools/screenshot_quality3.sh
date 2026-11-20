#!/usr/bin/env bash
# Art-01 hybrid quality3 shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/quality3
REPO=docs/art-direction/quality3
mkdir -p "$BOX" "$REPO" /tmp/quality3-frames

run() {
  shift || true
  local args=(--path . res://game/scenes/art/quality3.tscn -- "$@")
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

run _ --screenshot="$BOX/quality3-0-640.png" --screenshot-scale=1 --unit-yaw=0 --anim=idle
run _ --screenshot="$BOX/quality3-0-1280.png" --screenshot-scale=2 --unit-yaw=0 --anim=idle
run _ --screenshot="$BOX/quality3-90-640.png" --screenshot-scale=1 --unit-yaw=90 --anim=idle
run _ --screenshot="$BOX/quality3-90-1280.png" --screenshot-scale=2 --unit-yaw=90 --anim=idle
run _ --screenshot="$BOX/quality3-180-640.png" --screenshot-scale=1 --unit-yaw=180 --anim=idle
run _ --screenshot="$BOX/quality3-180-1280.png" --screenshot-scale=2 --unit-yaw=180 --anim=idle
run _ --screenshot="$BOX/quality3-walk-640.png" --screenshot-scale=1 --unit-yaw=0 --anim=walk
run _ --screenshot="$BOX/quality3-walk-1280.png" --screenshot-scale=2 --unit-yaw=0 --anim=walk
run _ --screenshot="$BOX/quality3-aim-640.png" --screenshot-scale=1 --unit-yaw=45 --anim=aim
run _ --screenshot="$BOX/quality3-aim-1280.png" --screenshot-scale=2 --unit-yaw=45 --anim=aim

copy_pair quality3-0
copy_pair quality3-90
copy_pair quality3-180
copy_pair quality3-walk
copy_pair quality3-aim

for f in sheet-idle-8dir-4x.png sheet-1x.png sheet-2x.png \
         compare-front.png compare-side.png compare-back.png \
         anim-S-4x.png anim-SE-4x.png \
         idle-S-4x.png idle-SE-4x.png idle-E-4x.png idle-NE-4x.png \
         idle-N-4x.png idle-NW-4x.png idle-W-4x.png idle-SW-4x.png \
         floor-tile-4x.png floor-field-4x.png; do
  if [[ -f /tmp/quality3-preview/$f ]]; then
    cp -f "/tmp/quality3-preview/$f" "$BOX/$f"
    cp -f "/tmp/quality3-preview/$f" "$REPO/$f"
  fi
done

rm -rf /tmp/quality3-frames
mkdir -p /tmp/quality3-frames
run _ --walk-frames=24 --screenshot-dir=/tmp/quality3-frames --screenshot-scale=2
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/quality3-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no walk frames"
out_box = Path("/workspace/art-dir/quality3")
out_repo = Path("docs/art-direction/quality3")
out_box.mkdir(parents=True, exist_ok=True)
out_repo.mkdir(parents=True, exist_ok=True)
for dest in (out_box / "quality3-walk.gif", out_repo / "quality3-walk.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=90, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/quality3-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/quality3-walk.mp4"
  cp -f "$BOX/quality3-walk.mp4" "$REPO/quality3-walk.mp4"
  echo "wrote $BOX/quality3-walk.mp4"
fi
echo "wrote $BOX and $REPO"
