#!/usr/bin/env bash
# Art-01 32px concept-stack shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
# Camera is fixed. Object yaw only. --zoom=1 (default) or 0.5 for tactical overview.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/quality2
REPO=docs/art-direction/quality2
mkdir -p "$BOX" "$REPO" /tmp/quality2-frames

run() {
  shift || true
  local args=(--path . --headless=false res://game/scenes/art/quality2.tscn -- "$@")
  # Godot 4 ignores a leading --headless=false; omit --headless so a display is used.
  args=(--path . res://game/scenes/art/quality2.tscn -- "$@")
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

run _ --screenshot="$BOX/quality2-0-640.png" --screenshot-scale=1 --unit-yaw=0 --zoom=1
run _ --screenshot="$BOX/quality2-0-1280.png" --screenshot-scale=2 --unit-yaw=0 --zoom=1
run _ --screenshot="$BOX/quality2-90-640.png" --screenshot-scale=1 --unit-yaw=90 --zoom=1
run _ --screenshot="$BOX/quality2-90-1280.png" --screenshot-scale=2 --unit-yaw=90 --zoom=1
run _ --screenshot="$BOX/quality2-180-640.png" --screenshot-scale=1 --unit-yaw=180 --zoom=1
run _ --screenshot="$BOX/quality2-180-1280.png" --screenshot-scale=2 --unit-yaw=180 --zoom=1
run _ --screenshot="$BOX/quality2-zoom05-640.png" --screenshot-scale=1 --unit-yaw=0 --zoom=0.5
run _ --screenshot="$BOX/quality2-zoom05-1280.png" --screenshot-scale=2 --unit-yaw=0 --zoom=0.5

copy_pair quality2-0
copy_pair quality2-90
copy_pair quality2-180
copy_pair quality2-zoom05

# Python compositor previews (concept vs stack, 4x close-ups).
for f in c-sheet-640.png c-sheet-1280.png \
         c-soldier-0-4x.png c-soldier-90-4x.png c-soldier-180-4x.png \
         c-crate-0-4x.png c-crate-90-4x.png c-wall-0-4x.png c-door-0-4x.png \
         c-compare-soldier.png c-compare-top.png \
         ref-front-4x.png ref-side-4x.png ref-top-4x.png \
         c-soldier-0.png c-soldier-90.png c-soldier-180.png \
         c-crate-0.png c-door-0.png c-wall-0.png; do
  if [[ -f /tmp/quality2-preview/$f ]]; then
    cp -f "/tmp/quality2-preview/$f" "$BOX/$f"
    cp -f "/tmp/quality2-preview/$f" "$REPO/$f"
  fi
done

rm -rf /tmp/quality2-frames
mkdir -p /tmp/quality2-frames
run _ --spin-frames=16 --screenshot-dir=/tmp/quality2-frames --screenshot-scale=2 --zoom=1
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/quality2-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no spin frames"
out_box = Path("/workspace/art-dir/quality2")
out_repo = Path("docs/art-direction/quality2")
out_box.mkdir(parents=True, exist_ok=True)
out_repo.mkdir(parents=True, exist_ok=True)
for dest in (out_box / "quality2-turn.gif", out_repo / "quality2-turn.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=90, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/quality2-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/quality2-turn.mp4"
  cp -f "$BOX/quality2-turn.mp4" "$REPO/quality2-turn.mp4"
  echo "wrote $BOX/quality2-turn.mp4"
fi
echo "wrote $BOX and $REPO"
