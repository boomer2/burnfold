#!/usr/bin/env bash
# Art-04b CQB HUD second slice: full HUD per language at Steam Deck 1280x800 (real window
# capture: 640x360 viewport, integer 2x, letterbox), gamepad wheel, alarm levels, 0.5x tooltip,
# cursor behind a wall, and 4x crops of each new widget. Needs xvfb-run (or a display).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a04b
REPO=docs/art-direction/a04b
mkdir -p "$BOX" "$REPO"

run() {  # viewport capture (640x360 x scale)
  xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path . res://game/scenes/art/a04.tscn -- "$@"
}
deck() {  # whole 1280x800 window, as on a Steam Deck
  xvfb-run -a -s "-screen 0 1280x800x24" "$GODOT" --path . --resolution 1280x800 --position 0,0 \
    res://game/scenes/art/a04.tscn -- --window-shot=1 "$@"
}

for l in en ko ja zh_Hans; do
  deck --locale=$l --screenshot="$BOX/a04b-hud-$l-deck-1280x800.png"
  run --locale=$l --screenshot="$BOX/a04b-hud-$l-640.png" --screenshot-scale=1
done
deck --wheel=open --screenshot="$BOX/a04b-wheel-open-deck-1280x800.png"
deck --locale=ja --wheel=open --screenshot="$BOX/a04b-wheel-open-ja-deck-1280x800.png"
run --wheel=open --screenshot="$BOX/a04b-wheel-open-640.png" --screenshot-scale=1
for a in 0 1 2 3; do
  run --alarm=$a --screenshot="$BOX/a04b-alarm-$a-640.png" --screenshot-scale=1
done
run --zoom=0.5 --screenshot="$BOX/a04b-zoom05-tooltip-1280.png" --screenshot-scale=2
run --zoom=0.5 --screenshot="$BOX/a04b-zoom05-tooltip-640.png" --screenshot-scale=1
run --hud=move --cursor=3,4 --screenshot="$BOX/a04b-cursor-wall-640.png" --screenshot-scale=1
run --hover=512,200 --screenshot="$BOX/a04b-hover-kit-640.png" --screenshot-scale=1
run --hover=600,345 --screenshot="$BOX/a04b-hover-end-640.png" --screenshot-scale=1
run --hover=270,335 --screenshot="$BOX/a04b-hover-slot-640.png" --screenshot-scale=1

python3 - << 'PY'
from PIL import Image, ImageDraw
box = "/workspace/art-dir/a04b"
def crop4(src, rect, name, k=4):
    im = Image.open(f"{box}/{src}").crop(rect)
    im.resize((im.width * k, im.height * k), Image.NEAREST).save(f"{box}/{name}")
crop4("a04b-hud-en-640.png", (0, 200, 50, 264), "crop-portrait-4x.png")
crop4("a04b-hud-en-640.png", (496, 36, 640, 172), "crop-log-en-4x.png")
crop4("a04b-hud-ja-640.png", (496, 36, 640, 172), "crop-log-ja-4x.png")
crop4("a04b-hover-kit-640.png", (496, 170, 640, 262), "crop-kit-hover-4x.png")
crop4("a04b-hover-end-640.png", (536, 300, 640, 360), "crop-buttons-hover-4x.png")
crop4("a04b-hover-slot-640.png", (200, 312, 540, 360), "crop-action-bar-hover-4x.png", 3)
crop4("a04b-wheel-open-640.png", (40, 60, 260, 230), "crop-wheel-4x.png", 3)
crop4("a04b-cursor-wall-640.png", (120, 190, 230, 270), "crop-cursor-behind-wall-4x.png")
crop4("a04b-zoom05-tooltip-640.png", (180, 80, 360, 200), "crop-zoom05-tooltip-4x.png", 3)
# alarm levels 0-3: top 64 px of the screen and the bottom edge, stacked, 2x
rows = []
for a in range(4):
    im = Image.open(f"{box}/a04b-alarm-{a}-640.png")
    top = im.crop((0, 0, 640, 52)); bot = im.crop((0, 344, 640, 360))
    t = Image.new("RGB", (640, 70), (0, 0, 0)); t.paste(top, (0, 0)); t.paste(bot, (0, 54))
    d = ImageDraw.Draw(t); d.text((580, 30), f"lvl {a}", fill=(0, 255, 255))
    rows.append(t.resize((1280, 140), Image.NEAREST))
strip = Image.new("RGB", (1280, 4 * 146), (0, 0, 0))
for i, t in enumerate(rows):
    strip.paste(t, (0, i * 146))
strip.save(f"{box}/crop-alarm-levels-2x.png")
# 0.5x tooltip before (A-04) / after
old = "/workspace/art-dir/a04/a04-hud-attack-05x-1280.png"
try:
    a = Image.open(old).crop((360, 160, 1000, 520))
    b = Image.open(f"{box}/a04b-zoom05-tooltip-1280.png").crop((360, 160, 1000, 520))
    out = Image.new("RGB", (a.width, a.height * 2 + 8), (0, 0, 0))
    out.paste(a, (0, 0)); out.paste(b, (0, a.height + 8))
    d = ImageDraw.Draw(out)
    d.text((6, 4), "BEFORE A-04 (0.5x)", fill=(0, 255, 255)); d.text((6, a.height + 12), "AFTER A-04b (0.5x)", fill=(0, 255, 255))
    out.save(f"{box}/before-after-zoom05-tooltip.png")
except FileNotFoundError:
    pass
PY
cp -f "$BOX"/*.png "$REPO/"
echo "wrote $BOX and $REPO"
