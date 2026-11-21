#!/usr/bin/env bash
# A-10 ship-art quality shots: 1x/2x mid-battle, English, every deck, placeholder
# fallback, plus before/after and a 4x deck close-up board (needs Pillow).
# Needs a display or xvfb-run. BEFORE=path to the A-08 2x shot for the comparison.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-${GODOT_BIN:-godot}}"
OUT="${OUT:-/workspace/art-dir/a10}"
mkdir -p "$OUT"
run() {
  local dest="$1"
  shift
  local args=(--path . res://game/scenes/ship/ship_screen.tscn -- --seed=5 --screenshot="$dest" "$@")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
run "$OUT/ship-1x.png" --locale=ko --demo-battle --screenshot-scale=1
run "$OUT/ship-2x.png" --locale=ko --demo-battle --screenshot-scale=2
run "$OUT/ship-en-1x.png" --locale=en --demo-battle --screenshot-scale=1
run "$OUT/deck-d2.png" --locale=ko --demo-battle --cursor=bridge --aim=bridge
run "$OUT/deck-d1.png" --locale=ko --demo-battle --cursor=life --aim=pdc
run "$OUT/deck-d0.png" --locale=ko --demo-battle --cursor=reactor --aim=reactor
run "$OUT/placeholder-1x.png" --locale=ko --demo-battle --placeholder
python3 - "$OUT" "${BEFORE:-$OUT/before-ship-2x.png}" <<'PY'
import sys
from pathlib import Path
from PIL import Image, ImageDraw
out = Path(sys.argv[1]); before = Path(sys.argv[2])
after = Image.open(out / "ship-2x.png").convert("RGB")
if before.exists():
    b = Image.open(before).convert("RGB")
    board = Image.new("RGB", (b.width + after.width + 16, max(b.height, after.height)), (14, 15, 18))
    board.paste(b, (0, 0)); board.paste(after, (b.width + 16, 0))
    board.save(out / "before-after-2x.png")
# 4x close-ups: each deck, player panel then enemy panel (tile areas 312x220).
tiles = []
for d in ("d2", "d1", "d0"):
    im = Image.open(out / f"deck-{d}.png").convert("RGB")
    for x0 in (4, 324):
        tiles.append(im.crop((x0, 36, x0 + 312, 256)))
cols, s = 2, 2
w, h = 312 * s, 220 * s
cat = Image.new("RGB", (cols * w + 8, 3 * h + 16), (14, 15, 18))
for i, t in enumerate(tiles):
    cat.paste(t.resize((w, h), Image.NEAREST), ((i % cols) * (w + 8), (i // cols) * (h + 8)))
cat.save(out / "deck-catalog-2x.png")
close = Image.open(out / "deck-d0.png").convert("RGB").crop((40, 70, 300, 240))
close.resize((close.width * 4, close.height * 4), Image.NEAREST).save(out / "room-closeup-4x.png")
print("boards ->", out)
PY
echo "wrote $OUT"
