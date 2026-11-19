class_name UiFonts
extends RefCounted
## UI fonts (M0-12): Fusion Pixel 12px proportional, official release 2026.11.10, files unmodified
## (OFL 1.1: a modified version must not use the reserved name "Fusion Pixel"). See fonts/README.md.
## One file per language so Han characters use the right regional glyph forms.
## Import settings (fonts/*.otf.import): no antialiasing, no hinting, no subpixel positioning, no system fallback.

const SIZE: int = 12
const FONT_BY_LOCALE: Dictionary = {
	"en": "res://fonts/fusion-pixel-12px-proportional-latin.otf",
	"ko": "res://fonts/fusion-pixel-12px-proportional-ko.otf",
	"ja": "res://fonts/fusion-pixel-12px-proportional-ja.otf",
	"zh_Hans": "res://fonts/fusion-pixel-12px-proportional-zh_hans.otf",
}


static func font_path(locale: String) -> String:
	return String(FONT_BY_LOCALE.get(locale, FONT_BY_LOCALE["en"]))


static func load_font(locale: String) -> FontFile:
	return load(font_path(locale)) as FontFile


## Points the theme's default font at the font for `locale`. Controls using the theme update automatically.
static func apply_to_theme(theme: Theme, locale: String) -> bool:
	if theme == null:
		push_error("UiFonts: no project theme (gui/theme/custom)")
		return false
	var f: FontFile = load_font(locale)
	if f == null:
		push_error("UiFonts: cannot load %s" % font_path(locale))
		return false
	if theme.default_font != f:
		theme.default_font = f
	theme.default_font_size = SIZE
	return true
