class_name Localization
extends RefCounted
## Localization helpers (M0-09). Strings live in localization/strings.csv (keys,en,ko,ja,zh_Hans);
## Godot's CSV importer turns each column into a Translation registered in project.godot.
## Code and scenes use keys only (UI_..., SYS_...), never display text. Fallback language: en.
## Uses TranslationServer only (no Node dependencies).

const SUPPORTED: PackedStringArray = ["en", "ko", "ja", "zh_Hans"]
const FALLBACK: String = "en"
const STRINGS_CSV: String = "res://localization/strings.csv"

## Keys that were asked for but have no text in any language (key -> times asked).
var missing_keys: Dictionary = {}


## Best supported locale for any OS/user locale ("ko_KR" -> "ko", "zh_CN" -> "zh_Hans"); "" if none.
static func match_supported(locale: String) -> String:
	var best: String = ""
	var best_score: int = 0
	for s: String in SUPPORTED:
		var score: int = TranslationServer.compare_locales(locale, s)
		if score > best_score:
			best_score = score
			best = s
	return best


## Locale to use on first start: the OS language if supported, otherwise English.
static func default_for_os(os_locale: String) -> String:
	var m: String = match_supported(os_locale)
	return m if m != "" else FALLBACK


## Switches the game language. Returns the applied locale, or "" (and push_error) if unsupported.
func set_locale(locale: String) -> String:
	var m: String = match_supported(locale)
	if m == "":
		push_error("Localization: unsupported locale '%s' (supported: %s)" % [locale, ", ".join(SUPPORTED)])
		return ""
	TranslationServer.set_locale(m)
	return m


func current_locale() -> String:
	return match_supported(TranslationServer.get_locale())


## Translates `key` and fills {placeholders} from `params`. A missing key is recorded in
## missing_keys, reported once with push_warning, and returned as-is so it is visible on screen.
func text(key: String, params: Dictionary = {}) -> String:
	var s: String = String(TranslationServer.translate(key))
	if s == key and not has_key(key, FALLBACK):
		if not missing_keys.has(key):
			push_warning("Localization: missing key '%s'" % key)
		missing_keys[key] = int(missing_keys.get(key, 0)) + 1
	return format(s, params)


## Text for `key` in exactly `locale` (not the current one), falling back to English, then the key.
## Used where several languages are shown at once (boot language check).
static func text_in(key: String, locale: String) -> String:
	for l: String in [locale, FALLBACK]:
		for t: Translation in TranslationServer.find_translations(l, true):
			if t.locale == l:
				var m: String = String(t.get_message(key))
				if m != "":
					return m
	return key


## Replaces {name}-style placeholders. Unknown placeholders stay as they are.
static func format(template: String, params: Dictionary) -> String:
	return template.format(params) if not params.is_empty() else template


## True if the registered translation for exactly `locale` has text for `key` (no fallback).
static func has_key(key: String, locale: String) -> bool:
	for t: Translation in TranslationServer.find_translations(locale, true):
		if t.locale == locale and String(t.get_message(key)) != "":
			return true
	return false


## Keys from `keys` that have no text in `locale` (exact locale, no fallback).
static func missing_in(locale: String, keys: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for k: String in keys:
		if not has_key(k, locale):
			out.append(k)
	return out


## All keys in strings.csv (first column, header skipped).
static func csv_keys(path: String = STRINGS_CSV) -> PackedStringArray:
	var out: PackedStringArray = []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Localization: cannot open %s" % path)
		return out
	f.get_csv_line()  # header
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() > 1 and row[0] != "":
			out.append(row[0])
	return out


## Every supported locale -> keys with no text there. Empty arrays mean complete.
static func audit(keys: PackedStringArray) -> Dictionary:
	var report: Dictionary = {}
	for l: String in SUPPORTED:
		report[l] = missing_in(l, keys)
	return report
