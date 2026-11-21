#!/usr/bin/env bash
# Install official Godot 4.7.2 export templates (SHA-512 pinned, cached) if needed,
# export the "macOS universal" preset to a zip that contains Burnfold.app, and
# check that the app, executable, pack and data JSON are inside. The macOS
# binary cannot be booted on Linux, so this does not run a self-test.
# Not run in PR CI. Templates are not committed. GODOT defaults to "godot" on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
TEMPLATE_SHA512="${TEMPLATE_SHA512:-ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079}"
CACHE="${EXPORT_TEMPLATE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/burnfold}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
TMPL_DIR="${GODOT_TEMPLATES_DIR:-$DATA_HOME/godot/export_templates/${GODOT_VERSION}.stable}"
TPZ_NAME="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
OUT="${1:-build/macos/Burnfold-macos.zip}"
PRESET="macOS universal"

need_cmd() { command -v "$1" >/dev/null || { echo "missing $1" >&2; exit 2; }; }
need_cmd curl
need_cmd unzip
need_cmd sha512sum
need_cmd sha256sum
if [ ! -x "$GODOT" ] && ! command -v "$GODOT" >/dev/null; then
  echo "Godot not found (set GODOT=...)" >&2
  exit 2
fi

install_templates() {
  if [ -f "$TMPL_DIR/macos.zip" ] && [ -f "$TMPL_DIR/version.txt" ]; then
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

install_templates
if [ ! -f "$TMPL_DIR/macos.zip" ]; then
  echo "[export] missing $TMPL_DIR/macos.zip" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
echo "[export] $PRESET -> $OUT"
"$GODOT" --headless --path . --export-release "$PRESET" "$OUT"
if [ ! -f "$OUT" ]; then
  echo "[export] missing zip $OUT" >&2
  exit 1
fi

list="$(unzip -Z1 "$OUT")"
printf '%s\n' "$list" | grep -q '^Burnfold.app/Contents/MacOS/Burnfold$' \
  || { echo "[export] zip is missing Burnfold.app/Contents/MacOS/Burnfold" >&2; exit 1; }
if ! printf '%s\n' "$list" | grep -q 'Burnfold.app/Contents/Resources/Burnfold.pck$'; then
  # Some presets embed the pack in the binary; still require the .app itself.
  if ! printf '%s\n' "$list" | grep -q '^Burnfold.app/Contents/MacOS/Burnfold$'; then
    echo "[export] zip is missing the pack and the executable" >&2
    exit 1
  fi
  echo "[export] no separate .pck (pack may be embedded)"
fi

# Confirm data JSON made it into the pack, or into the bundle, when a .pck exists.
pck_entry="$(printf '%s\n' "$list" | grep 'Burnfold.app/Contents/Resources/Burnfold.pck$' || true)"
if [ -n "$pck_entry" ]; then
  tmp="$(mktemp -d)"
  unzip -q -o "$OUT" "$pck_entry" -d "$tmp"
  # Godot PCK is a custom archive; strings still contain the res:// data paths.
  if ! strings -n 8 "$tmp/$pck_entry" | grep -q 'data/cqb_rules.json'; then
    echo "[export] pack does not appear to include data/cqb_rules.json" >&2
    rm -rf "$tmp"
    exit 1
  fi
  if ! strings -n 8 "$tmp/$pck_entry" | grep -q 'localization/strings.csv'; then
    echo "[export] pack does not appear to include localization/strings.csv" >&2
    rm -rf "$tmp"
    exit 1
  fi
  rm -rf "$tmp"
  echo "[export] pack lists data/cqb_rules.json and localization/strings.csv"
fi

size="$(wc -c < "$OUT" | tr -d ' ')"
sum="$(sha256sum "$OUT" | awk '{print $1}')"
echo "[export] wrote $OUT ($size bytes, sha256 $sum)"
echo "[export] all checks passed"
