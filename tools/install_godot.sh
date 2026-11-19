#!/usr/bin/env bash
# Install the pinned Godot (official Linux x86_64 build) into $GODOT_DIR (default ~/godot) and check its
# SHA-512 against the official SHA512-SUMS.txt value pinned below. Used by ci.yml and nightly.yml (M0-14);
# a cache hit (actions/cache on $GODOT_DIR) skips the download. Prints the binary path on success.
# Bump GODOT_VERSION and GODOT_SHA512 together, in their own PR approved by Stefan.
set -euo pipefail
GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
GODOT_SHA512="${GODOT_SHA512:-9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65}"
GODOT_DIR="${GODOT_DIR:-$HOME/godot}"
name="Godot_v${GODOT_VERSION}-stable_linux.x86_64"
mkdir -p "$GODOT_DIR"
if [ ! -x "$GODOT_DIR/godot" ]; then
  tmp="$(mktemp -d)"
  curl -fsSL --retry 3 -o "$tmp/godot.zip" \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${name}.zip"
  echo "${GODOT_SHA512}  $tmp/godot.zip" | sha512sum -c --quiet
  unzip -q "$tmp/godot.zip" -d "$tmp"
  mv "$tmp/$name" "$GODOT_DIR/godot"
  chmod +x "$GODOT_DIR/godot"
  rm -rf "$tmp"
fi
v="$("$GODOT_DIR/godot" --headless --version | tail -n 1)"
case "$v" in
  "${GODOT_VERSION}.stable.official."*) echo "Godot $v at $GODOT_DIR/godot" ;;
  *) echo "expected Godot ${GODOT_VERSION}.stable.official, got '$v'" >&2; exit 1 ;;
esac
