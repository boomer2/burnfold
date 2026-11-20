#!/usr/bin/env bash
# Art-02 CQB tileset shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a02
REPO=docs/art-direction/a02
mkdir -p "$BOX" "$REPO" /tmp/a02-frames

run() {
  shift || true
  local args=(--path . res://game/scenes/art/a02.tscn -- "$@")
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

run _ --screenshot="$BOX/a02-0-640.png" --screenshot-scale=1 --unit-yaw=0 --anim=idle
run _ --screenshot="$BOX/a02-0-1280.png" --screenshot-scale=2 --unit-yaw=0 --anim=idle
run _ --screenshot="$BOX/a02-90-640.png" --screenshot-scale=1 --unit-yaw=90 --anim=idle
run _ --screenshot="$BOX/a02-90-1280.png" --screenshot-scale=2 --unit-yaw=90 --anim=idle
run _ --screenshot="$BOX/a02-180-640.png" --screenshot-scale=1 --unit-yaw=180 --anim=idle
run _ --screenshot="$BOX/a02-180-1280.png" --screenshot-scale=2 --unit-yaw=180 --anim=idle
run _ --screenshot="$BOX/a02-walk-640.png" --screenshot-scale=1 --unit-yaw=0 --anim=walk
run _ --screenshot="$BOX/a02-walk-1280.png" --screenshot-scale=2 --unit-yaw=0 --anim=walk
run _ --screenshot="$BOX/a02-aim-640.png" --screenshot-scale=1 --unit-yaw=45 --anim=aim
run _ --screenshot="$BOX/a02-aim-1280.png" --screenshot-scale=2 --unit-yaw=45 --anim=aim

copy_pair a02-0
copy_pair a02-90
copy_pair a02-180
copy_pair a02-walk
copy_pair a02-aim

for f in sheet-idle-8dir-4x.png sheet-1x.png sheet-2x.png \
         compare-front.png compare-side.png compare-back.png compare-east.png compare-ne.png \
         anim-S-4x.png anim-SE-4x.png anim-E-4x.png anim-NE-4x.png \
         idle-S-4x.png idle-SE-4x.png idle-E-4x.png idle-NE-4x.png \
         idle-N-4x.png idle-NW-4x.png idle-W-4x.png idle-SW-4x.png \
         stride-E-4x.png tileset-sheet-640.png tileset-sheet-1280.png \
         wall_straight-4x.png wall_corner-4x.png wall_t-4x.png wall_end-4x.png \
         door_closed-4x.png door_open-4x.png \
         cover_crate-4x.png cover_barrier-4x.png cover_high-4x.png \
         floor_base-4x.png floor_wear-4x.png floor_hazard-4x.png; do
  if [[ -f /tmp/a02-preview/$f ]]; then
    cp -f "/tmp/a02-preview/$f" "$BOX/$f"
    cp -f "/tmp/a02-preview/$f" "$REPO/$f"
  fi
done

rm -rf /tmp/a02-frames
mkdir -p /tmp/a02-frames
run _ --walk-frames=24 --screenshot-dir=/tmp/a02-frames --screenshot-scale=2
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/a02-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no walk frames"
out_box = Path("/workspace/art-dir/a02")
out_repo = Path("docs/art-direction/a02")
out_box.mkdir(parents=True, exist_ok=True)
out_repo.mkdir(parents=True, exist_ok=True)
for dest in (out_box / "a02-walk.gif", out_repo / "a02-walk.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=90, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/a02-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/a02-walk.mp4"
  cp -f "$BOX/a02-walk.mp4" "$REPO/a02-walk.mp4"
  echo "wrote $BOX/a02-walk.mp4"
fi
echo "wrote $BOX and $REPO"
