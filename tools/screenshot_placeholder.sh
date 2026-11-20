#!/usr/bin/env bash
# 4-language CQB shots at 1280×720 (640×360 ×2 nearest). Needs a display or xvfb-run.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT=docs/screenshots/m2-01
mkdir -p "$OUT"
run() {
  local loc="$1"
  local dest="$PWD/$OUT/cqb_${loc}.png"
  local args=(--path . res://game/scenes/cqb/cqb_screen.tscn -- --locale="$loc" --seed=5 --cqb-demo --screenshot-scale=2 --screenshot="$dest")
  if command -v xvfb-run >/dev/null 2>&1; then
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" "${args[@]}"
  else
    "$GODOT" "${args[@]}"
  fi
}
for loc in ko en ja zh_Hans; do
  run "$loc"
done
echo "wrote $OUT/cqb_{ko,en,ja,zh_Hans}.png"
