#!/usr/bin/env bash
# Art-03b warship diorama: 1x and 0.5x shots (640 + 1280) and a cycle mp4/gif.
# Needs a display or xvfb-run. Run tools/gen_eva_sprites.py and tools/gen_a03b_tileset.py first.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a03b
REPO=docs/art-direction/a03b
FR=/tmp/a03b-frames
mkdir -p "$BOX" "$REPO"

run() {
  local args=(--path . res://game/scenes/art/a03.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

rm -f "$BOX"/a03b-diorama-z*.png
for z in 1 0.5; do
  tag=$([[ $z == 1 ]] && echo 1x || echo 05x)
  run --screenshot="$BOX/a03b-diorama-$tag-640.png" --screenshot-scale=1 --zoom=$z
  run --screenshot="$BOX/a03b-diorama-$tag-1280.png" --screenshot-scale=2 --zoom=$z
  cp -f "$BOX/a03b-diorama-$tag-640.png" "$BOX/a03b-diorama-$tag-1280.png" "$REPO/"
done

rm -rf "$FR"; mkdir -p "$FR"
run --cycle-frames=36 --screenshot-dir="$FR" --screenshot-scale=2
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/a03b-frames").glob("frame_*.png"))
assert frames, "no cycle frames"
imgs = [Image.open(p).resize((640, 360), Image.NEAREST).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
for dest in (Path("/workspace/art-dir/a03b/a03b-diorama.gif"),):  # box only; the repo keeps the mp4
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=83, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i "$FR/frame_%02d.png" -pix_fmt yuv420p -movflags +faststart "$BOX/a03b-diorama.mp4"
  cp -f "$BOX/a03b-diorama.mp4" "$REPO/a03b-diorama.mp4"
fi
echo "wrote $BOX and $REPO"
