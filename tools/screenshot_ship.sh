#!/usr/bin/env bash
# 4-language ship-combat shots at 1280×720 (640×360 ×2 nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT=docs/screenshots/m2-09
mkdir -p "$OUT"
shot() {
  local loc="$1" dest="$2"
  local args=(--path . res://game/scenes/ship/ship_screen.tscn -- --locale="$loc" --seed=5 --screenshot-scale=2 --screenshot="$dest")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
shot ko "$OUT/ko.png"
shot en "$OUT/en.png"
shot ja "$OUT/ja.png"
shot zh_Hans "$OUT/zh_Hans.png"
echo "wrote $OUT/{ko,en,ja,zh_Hans}.png"
