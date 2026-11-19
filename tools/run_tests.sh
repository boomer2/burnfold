#!/usr/bin/env bash
# Run GUT tests headless. Exit code 1 if any test fails. JUnit XML -> reports/junit.xml
# GODOT defaults to "godot" on PATH; on the dev box: GODOT=/workspace/tools/godot/godot
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p reports
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s addons/gut/gut_cmdln.gd \
  -gdir=res://tests/unit -ginclude_subdirs -gprefix=test_ -gsuffix=.gd \
  -gjunit_xml_file=res://reports/junit.xml -gexit "$@"
