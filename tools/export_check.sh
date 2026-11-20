#!/usr/bin/env bash
# M1-12: install official Godot 4.7.2 export templates (SHA-512 pinned, cached), export the Linux
# x86_64 preset, and boot the binary headless. The boot screen --self-test flag must print
# "data ok" and exit 0 (data, translations, fonts all readable). A second export that omits
# data/cqb_rules.json must fail that check. Not run in PR CI (saves minutes). Templates are not
# committed. GODOT defaults to "godot" on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
TEMPLATE_SHA512="${TEMPLATE_SHA512:-ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079}"
CACHE="${EXPORT_TEMPLATE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/burnfold}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
TMPL_DIR="${GODOT_TEMPLATES_DIR:-$DATA_HOME/godot/export_templates/${GODOT_VERSION}.stable}"
TPZ_NAME="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
OUT_OK="build/linux/burnfold.x86_64"
OUT_BAD="build/linux-omit/burnfold.x86_64"

need_cmd() { command -v "$1" >/dev/null || { echo "missing $1" >&2; exit 2; }; }
need_cmd curl
need_cmd unzip
need_cmd sha512sum
if [ ! -x "$GODOT" ] && ! command -v "$GODOT" >/dev/null; then
  echo "Godot not found (set GODOT=...)" >&2
  exit 2
fi

install_templates() {
  if [ -f "$TMPL_DIR/version.txt" ]; then
    echo "[export] templates already at $TMPL_DIR"
    return
  fi
  mkdir -p "$CACHE" "$TMPL_DIR"
  local tpz="$CACHE/$TPZ_NAME"
  if [ ! -f "$tpz" ]; then
    echo "[export] downloading $TPZ_NAME"
    curl -fsSL --retry 3 -o "$tpz" \
      "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${TPZ_NAME}"
  fi
  echo "${TEMPLATE_SHA512}  $tpz" | sha512sum -c --quiet
  local tmp
  tmp="$(mktemp -d)"
  unzip -q -o "$tpz" -d "$tmp"
  if [ -d "$tmp/templates" ]; then
    cp -a "$tmp/templates/." "$TMPL_DIR/"
  else
    echo "unexpected template archive layout" >&2
    rm -rf "$tmp"
    exit 1
  fi
  rm -rf "$tmp"
  echo "[export] installed templates in $TMPL_DIR"
}

export_preset() {
  local name="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  rm -f "$dest"
  echo "[export] $name -> $dest"
  "$GODOT" --headless --path . --export-release "$name" "$dest"
  if [ ! -x "$dest" ] && [ ! -f "$dest" ]; then
    echo "[export] missing binary $dest" >&2
    exit 1
  fi
  chmod +x "$dest" || true
}

run_self_test() {
  local bin="$1"
  # The exported main scene is the boot screen. --self-test loads data/translations/fonts and quits.
  "$bin" --headless -- --self-test
}

install_templates
export_preset "Linux x86_64" "$OUT_OK"
echo "[export] running self-test on a full build"
if ! out="$(run_self_test "$OUT_OK" 2>&1)"; then
  printf '%s\n' "$out" >&2
  echo "[export] full build self-test failed" >&2
  exit 1
fi
printf '%s\n' "$out" | tail -n 20
if ! printf '%s\n' "$out" | grep -q '\[self-test\] data ok'; then
  echo "[export] self-test did not print data ok" >&2
  exit 1
fi
echo "[export] full build OK"

# A build that omits one data file must fail the self-test (acceptance).
preset="export_presets.cfg"
backup="$(mktemp)"
cp "$preset" "$backup"
cleanup() { cp "$backup" "$preset"; rm -f "$backup"; }
trap cleanup EXIT
python3 - "$preset" <<'PY'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
text = p.read_text()
# Only the Linux preset (preset.0) is re-exported for this check.
text2, n = re.subn(
    r'(?m)^(\[preset\.0\][\s\S]*?^exclude_filter=)".*"',
    r'\1"data/cqb_rules.json"',
    text,
    count=1,
)
if n != 1:
    raise SystemExit("could not set preset.0 exclude_filter")
p.write_text(text2)
PY
export_preset "Linux x86_64" "$OUT_BAD"
echo "[export] running self-test on a build without data/cqb_rules.json (must fail)"
if out="$(run_self_test "$OUT_BAD" 2>&1)"; then
  printf '%s\n' "$out" >&2
  echo "[export] omit-data build unexpectedly passed" >&2
  exit 1
fi
printf '%s\n' "$out" | tail -n 20
echo "[export] omit-data build failed as expected"
echo "[export] all checks passed"
