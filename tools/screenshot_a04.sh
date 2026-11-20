#!/usr/bin/env bash
# Art-04 CQB HUD first slice: attack / move previews at 640 and 1280, 0.5x, and 4x HUD crops.
# Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a04
REPO=docs/art-direction/a04
mkdir -p "$BOX" "$REPO"

run() {
  local args=(--path . res://game/scenes/art/a04.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

for m in attack move; do
  run --hud=$m --screenshot="$BOX/a04-hud-$m-640.png" --screenshot-scale=1
  run --hud=$m --screenshot="$BOX/a04-hud-$m-1280.png" --screenshot-scale=2
done
run --hud=attack --zoom=0.5 --screenshot="$BOX/a04-hud-attack-05x-1280.png" --screenshot-scale=2
python3 - << 'PY'
from PIL import Image
box = "/workspace/art-dir/a04"
im = Image.open(f"{box}/a04-hud-attack-640.png")
crops = {
    "hud-unit-panel-4x.png": (0, 260, 204, 360),
    "hud-action-bar-4x.png": (200, 250, 460, 290 + 70),
    "hud-shot-tooltip-4x.png": (280, 110, 440, 200),
    "hud-top-bar-4x.png": (0, 0, 320, 22),
}
for name, box_ in crops.items():
    c = im.crop(box_)
    c.resize((c.width * 4, c.height * 4), Image.NEAREST).save(f"{box}/{name}")
mv = Image.open(f"{box}/a04-hud-move-640.png").crop((120, 140, 400, 260))
mv.resize((mv.width * 4, mv.height * 4), Image.NEAREST).save(f"{box}/hud-move-path-4x.png")
PY
cp -f "$BOX"/*.png "$REPO/"
echo "wrote $BOX and $REPO"
