#!/usr/bin/env bash
# A-10/A-11 ship-art quality shots: 1x/2x mid-battle, English, two room cursors, placeholder
# fallback, plus before/after and a 4x room close-up (needs Pillow).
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
run "$OUT/cursor-bridge.png" --locale=ko --demo-battle --cursor=bridge --aim=bridge
run "$OUT/cursor-reactor.png" --locale=ko --demo-battle --cursor=reactor --aim=reactor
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
close = Image.open(out / "cursor-reactor.png").convert("RGB").crop((40, 70, 300, 240))
close.resize((close.width * 4, close.height * 4), Image.NEAREST).save(out / "room-closeup-4x.png")
print("boards ->", out)
PY
echo "wrote $OUT"
