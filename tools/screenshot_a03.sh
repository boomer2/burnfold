#!/usr/bin/env bash
# Art-03 diorama shots at 640 and 1280 (nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${PWD}/../tools/godot/godot}"
if [[ ! -x "$GODOT" && -x /workspace/tools/godot/godot ]]; then
  GODOT=/workspace/tools/godot/godot
fi
BOX=/workspace/art-dir/a03
REPO=docs/art-direction/a03
mkdir -p "$BOX" "$REPO" /tmp/a03-frames

run() {
  shift || true
  local args=(--path . res://game/scenes/art/a03.tscn -- "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}

run _ --screenshot="$BOX/a03-diorama-640.png" --screenshot-scale=1
run _ --screenshot="$BOX/a03-diorama-1280.png" --screenshot-scale=2
cp -f "$BOX/a03-diorama-640.png" "$REPO/a03-diorama-640.png"
cp -f "$BOX/a03-diorama-1280.png" "$REPO/a03-diorama-1280.png"

for f in anim-fire-E-4x.png anim-reload-E-4x.png anim-downed-E-4x.png \
         sheet-fire0-8dir-4x.png sheet-reload0-8dir-4x.png sheet-downed-8dir-4x.png \
         muzzle-flash-4x.png sheet-actions-1x.png sheet-actions-2x.png \
         idle-aim-E-4x.png fire0-E-4x.png downed-E-4x.png reload0-E-4x.png; do
  if [[ -f /tmp/a03-preview/$f ]]; then
    cp -f "/tmp/a03-preview/$f" "$BOX/$f"
    cp -f "/tmp/a03-preview/$f" "$REPO/$f"
  elif [[ -f $REPO/$f ]]; then
    cp -f "$REPO/$f" "$BOX/$f"
  fi
done

# Isolated E-cycle gifs from the sheet (no display needed).
python3 - << 'PY'
from pathlib import Path
from PIL import Image

sheet = Image.open("art/units/soldier.png").convert("RGBA")
fw, fh = 48, 40
col = 2  # E
bg = (7, 8, 12, 255)
box = Path("/workspace/art-dir/a03")
repo = Path("docs/art-direction/a03")

def frames(row0, n, scale=4, hold=1):
    out = []
    for i in range(n):
        fr = sheet.crop((col * fw, (row0 + i) * fh, (col + 1) * fw, (row0 + i + 1) * fh))
        canv = Image.new("RGBA", (fw * scale + 8, fh * scale + 8), bg)
        canv.alpha_composite(fr.resize((fw * scale, fh * scale), Image.Resampling.NEAREST), (4, 4))
        pal = canv.convert("P", palette=Image.ADAPTIVE, colors=64)
        out.extend([pal] * hold)
    return out

def save_gif(name, imgs, duration):
    for dest in (box / name, repo / name):
        dest.parent.mkdir(parents=True, exist_ok=True)
        imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=duration, loop=0, disposal=2)
        print("wrote", dest)

# fire: aim + 3 recoil, 12 fps (~83ms)
fire = frames(7, 1, hold=3) + frames(8, 3, hold=1)
save_gif("anim-fire-E.gif", fire, 83)
# reload 6 frames at 8 fps (~125ms)
save_gif("anim-reload-E.gif", frames(11, 6), 125)
# flinch + kneel + downed breathe
down = frames(17, 2, hold=1) + frames(19, 2, hold=1) + frames(21, 2, hold=4)
save_gif("anim-downed-E.gif", down, 125)
PY

rm -rf /tmp/a03-frames
mkdir -p /tmp/a03-frames
run _ --cycle-frames=36 --screenshot-dir=/tmp/a03-frames --screenshot-scale=2
python3 - << 'PY'
from pathlib import Path
from PIL import Image
frames = sorted(Path("/tmp/a03-frames").glob("frame_*.png"))
imgs = [Image.open(p).convert("P", palette=Image.ADAPTIVE, colors=64) for p in frames]
assert imgs, "no cycle frames"
out_box = Path("/workspace/art-dir/a03")
out_repo = Path("docs/art-direction/a03")
for dest in (out_box / "a03-diorama.gif", out_repo / "a03-diorama.gif"):
    imgs[0].save(dest, save_all=True, append_images=imgs[1:], duration=83, loop=0, disposal=2)
    print("wrote", dest)
PY
if command -v ffmpeg >/dev/null 2>&1; then
  ffmpeg -y -loglevel error -framerate 12 -i /tmp/a03-frames/frame_%02d.png \
    -pix_fmt yuv420p -movflags +faststart "$BOX/a03-diorama.mp4"
  cp -f "$BOX/a03-diorama.mp4" "$REPO/a03-diorama.mp4"
  echo "wrote $BOX/a03-diorama.mp4"
fi
echo "wrote $BOX and $REPO"
