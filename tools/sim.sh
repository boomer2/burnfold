#!/usr/bin/env bash
# Headless seeded sims (M0-13). Same seed + same data => byte-identical JSON report.
#   tools/sim.sh short     PR preset: 5 seeds x 50 contracts + 10-day economy + 100 CQB + 20 ship battles -> reports/sim/short.json
#   tools/sim.sh long      nightly: 20 seeds x 1000 contracts + 100-day economy + 10,000 CQB + 100 ship battles -> reports/sim/long.json
#   tools/sim.sh golden    print the summary_hash for tests/fixtures/sim_golden (after an intended sim change)
# Short mode runs twice in-process (--check-determinism) and once more in a second process.
# Long/nightly mode skips the in-process rerun (Stefan, 2026-11-20) and keeps only the second-process
# compare, so a 10,000 CQB + 100 ship-battle night stays around 6 minutes on the dev box. The two report files
# must be byte-identical. Extra args go to the runner, e.g. tools/sim.sh long --seeds=50
# GODOT defaults to "godot" on PATH; on the dev box: GODOT=/workspace/tools/godot/godot
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mode="${1:-short}"; shift || true
run() { "$GODOT" --headless --path . -s res://game/sim/sim_cli.gd -- "$@"; }
case "$mode" in
  short|long)
    out="reports/sim/$mode.json"
    if [ "$mode" = "short" ]; then
      run --mode="$mode" --out="$out" --check-determinism "$@"
    else
      run --mode="$mode" --out="$out" "$@"
    fi
    run --mode="$mode" --out="reports/sim/$mode.rerun.json" "$@" >/dev/null
    if ! cmp -s "$out" "reports/sim/$mode.rerun.json"; then
      echo "[sim] NONDETERMINISTIC: second process wrote a different report" >&2; exit 1
    fi
    rm -f "reports/sim/$mode.rerun.json"
    echo "[sim] second process byte-identical: $out"
    ;;
  golden)
    run --mode=short --data=res://tests/fixtures/sim_golden/data --out=reports/sim/golden.json "$@"
    python3 -c "import json;print('summary_hash', json.load(open('reports/sim/golden.json'))['summary_hash'])"
    ;;
  *) echo "usage: tools/sim.sh short|long|golden [runner args]" >&2; exit 2 ;;
esac
