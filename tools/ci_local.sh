#!/usr/bin/env bash
# Run the real GitHub Actions workflows locally before the repo exists (M0-14).
#   tools/ci_local.sh            actionlint + shellcheck, then ci.yml (pull_request) and nightly.yml
#                                (schedule + manual) with act on this machine, on a fresh clone of HEAD
#   tools/ci_local.sh lint       actionlint + shellcheck only
# Needs on PATH (or in $CI_TOOLS, default /workspace/tools/ci): actionlint, shellcheck, act; plus uv (for a
# real CPython 3.12 that actions/setup-python can use on a non-Ubuntu host) and git.
# act runs the steps directly on this host (-P ubuntu-latest=-self-hosted, no Docker). Local-only
# differences, printed below: (1) the clone gets upload-artifact@v4 because act's artifact server does not
# speak the v7 protocol; (2) Python 3.12 comes from uv instead of GitHub's tool cache. Only committed
# files are tested (like GitHub). Nothing is pushed anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="${CI_TOOLS:-/workspace/tools/ci}:$PATH"
what="${1:-all}"

echo "== actionlint $(actionlint -version | head -n 1) (+ shellcheck $(shellcheck --version | sed -n 2p | cut -d' ' -f2))"
actionlint -color=false
shellcheck tools/*.sh
echo "lint OK"
[ "$what" = "lint" ] && exit 0

work="$(mktemp -d /tmp/burnfold-ci.XXXXXX)"
trap 'rm -rf "$work"' EXIT
git clone -q . "$work/repo"
mkdir -p "$work/home" "$work/actcache/tool_cache/Python"
UV_PYTHON_INSTALL_DIR="$work/uvpy" uv python install 3.12 >/dev/null 2>&1
py="$(find "$work/uvpy" -maxdepth 1 -type d -name 'cpython-3.12.*-linux-x86_64-gnu' | head -n 1)"
ver="$(basename "$py" | cut -d- -f2)"
mkdir -p "$work/actcache/tool_cache/Python/$ver"
cp -a "$py" "$work/actcache/tool_cache/Python/$ver/x64"
touch "$work/actcache/tool_cache/Python/$ver/x64.complete"
find "$work/actcache/tool_cache" -name EXTERNALLY-MANAGED -delete
echo "local-only: Python $ver from uv; upload-artifact@v7 -> @v4 in the clone (act artifact server)"
sed -i 's/upload-artifact@v7/upload-artifact@v4/' "$work/repo/.github/workflows/"*.yml
echo '{"pull_request":{"number":1,"head":{"ref":"local"},"base":{"ref":"main"}}}' > "$work/pr.json"
echo '{"inputs":{"seeds":"20","force":"true"}}' > "$work/dispatch.json"

run_act() {  # event workflow [event-json]
  local log
  log="$work/act-$1-$(basename "$2" .yml).log"
  local args=("$1" -W "$2" -P ubuntu-latest=-self-hosted --artifact-server-path "$work/artifacts"
    --cache-server-path "$work/cache" --action-cache-path "$work/actcache")
  [ -n "${3:-}" ] && args+=(-e "$3")
  if (cd "$work/repo" && HOME="$work/home" act "${args[@]}" >"$log" 2>&1); then
    echo "== $2 ($1): OK"; grep -E '(✅|❌)' "$log" | sed 's/^/   /'
  else
    echo "== $2 ($1): FAILED"; tail -n 40 "$log"; return 1
  fi
}
run_act pull_request .github/workflows/ci.yml "$work/pr.json"
run_act schedule .github/workflows/nightly.yml
run_act workflow_dispatch .github/workflows/nightly.yml "$work/dispatch.json"
echo "artifacts (same run number locally, so the two nightly runs share one name): $(find "$work/artifacts" -name '*.zip' -exec basename {} \; | sort | tr '\n' ' ')"
echo "ALL WORKFLOWS PASSED LOCALLY"
