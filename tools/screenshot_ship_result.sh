#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT=docs/screenshots/m2-11
mkdir -p "$OUT"
shot() {
  local loc="$1" dest="$2"
  local args=(--path . res://game/scenes/ship/ship_result.tscn -- --locale="$loc" --screenshot-scale=2 --screenshot="$dest")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
shot ko "$OUT/result_ko.png"
shot en "$OUT/result_en.png"
shot ja "$OUT/result_ja.png"
shot zh_Hans "$OUT/result_zh_Hans.png"
echo "wrote $OUT/result_{ko,en,ja,zh_Hans}.png"
