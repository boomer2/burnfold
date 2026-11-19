# Fonts

## Fusion Pixel 12px (proportional) — UI font for all 4 languages

| | |
|---|---|
| Source | Official GitHub release only: https://github.com/TakWolf/fusion-pixel-font/releases/tag/2026.11.10 |
| Release asset | `fusion-pixel-font-12px-proportional-otf-v2026.11.10.zip` (sha256 `287f40992540e25f11fea7498e7ffff1f4c1da745695be2a584a4575598c6c5b`, matches the release page digest) |
| Downloaded | 2026-11-19 |
| License | SIL Open Font License 1.1 — `OFL.txt` (Fusion Pixel, © 2022 TakWolf). Upstream component licenses in `LICENSES/` (Ark Pixel: OFL 1.1; Galmuri: OFL 1.1; Cubic 11 / JF Dot M+H 12 / M+ Bitmap: free license + OFL 1.1, see file) |
| Modified? | **No.** Files are byte-identical to the release zip; font names (`Fusion Pixel 12px Prop …`) are unchanged. |

| Language | File | sha256 |
|---|---|---|
| en | `fusion-pixel-12px-proportional-latin.otf` | `f7b5abf20da32ca0f20dfbfaca11e90b38580b92468822297f7dc30d1ee47b5f` |
| ko | `fusion-pixel-12px-proportional-ko.otf` | `248662b1e69f6e686bd49dc03c778519648ffb23ace35d64f4ff185aa4195bd8` |
| ja | `fusion-pixel-12px-proportional-ja.otf` | `4c44af22e7cd68bd82789f28ecab1edba101edb76eacfaff05d96376d4110453` |
| zh_Hans | `fusion-pixel-12px-proportional-zh_hans.otf` | `61238f5225e9625110e253ec901133d48b945ff30529b4af98b2f0e320ede4fe` |

All four files have the same character set (38,213 code points); they differ in regional glyph
forms (e.g. Han characters), so each language uses its own file (`game/core/ui_fonts.gd`).
The `L10n` autoload swaps the project theme's default font when the language changes.

### Rules (OFL 1.1)
- Ship `OFL.txt` and `LICENSES/` with the game (keep this folder in exports).
- **Do not modify these files under the same name.** "Fusion Pixel" is a Reserved Font Name: a
  subset or edited version must get a different name (e.g. `Burnfold Pixel`) and keep the OFL.
  Subsetting for size counts as modification.
- The font may be bundled with the commercial game; it may not be sold on its own.

### Godot import settings (`*.otf.import`)
antialiasing 0 (none), hinting 0 (none), subpixel positioning 0 (disabled), system fallback off
(so a missing character shows up as missing instead of borrowing an OS font), 12 px at 640×360,
texture filter Nearest (project default). Tested by `tests/unit/test_fonts.gd`.
