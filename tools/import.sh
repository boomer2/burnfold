#!/usr/bin/env bash
# Headless import that stays error-free on a fresh clone (M0-12).
# project.godot points at imported files (4 translations from strings.csv; the theme's font). On the very
# first import those do not exist yet, so Godot logs ~20 "Cannot open file" errors before importing
# (harmless, one time only; the editor shows the same once on a fresh clone). override.cfg is ignored
# by the importer, so: import once with a copy of project.godot that leaves out those two settings,
# then restore the original (always, via trap) and import again (a no-op that must be clean).
# Usage: GODOT=/path/to/godot tools/import.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
if [ ! -d .godot/imported ]; then
  cp project.godot /tmp/burnfold_project.godot.$$
  trap 'cp /tmp/burnfold_project.godot.$$ project.godot; rm -f /tmp/burnfold_project.godot.$$' EXIT
  grep -vE '^(theme/custom=|locale/translations=)' /tmp/burnfold_project.godot.$$ > project.godot
  "$GODOT" --headless --path . --import
  cp /tmp/burnfold_project.godot.$$ project.godot
fi
"$GODOT" --headless --path . --import
