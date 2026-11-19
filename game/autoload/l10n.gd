extends Node
## Autoload `L10n`: current game language, saved in user://settings.cfg ([general] locale).
## First start uses the OS language if supported, else English. Logic: game/core/localization.gd.

signal locale_changed(locale: String)

const SETTINGS_SECTION: String = "general"
const SETTINGS_KEY: String = "locale"

var settings_path: String = "user://settings.cfg"
var loc: Localization = Localization.new()


func _ready() -> void:
	apply_saved_or_default()


## Reads the saved language (or the OS default) and applies it without saving.
func apply_saved_or_default() -> String:
	var cfg: ConfigFile = ConfigFile.new()
	var saved: String = ""
	if cfg.load(settings_path) == OK:
		saved = String(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY, ""))
	var target: String = Localization.match_supported(saved) if saved != "" else ""
	if target == "":
		target = Localization.default_for_os(OS.get_locale())
	return set_locale(target, false)


## Settings-menu entry point. Returns the applied locale or "" if unsupported.
func set_locale(locale: String, persist: bool = true) -> String:
	var applied: String = loc.set_locale(locale)
	if applied == "":
		return ""
	UiFonts.apply_to_theme(ThemeDB.get_project_theme(), applied)  # M0-12: per-language font
	if persist:
		var cfg: ConfigFile = ConfigFile.new()
		cfg.load(settings_path)  # keep other settings
		cfg.set_value(SETTINGS_SECTION, SETTINGS_KEY, applied)
		if cfg.save(settings_path) != OK:
			push_error("[L10n] cannot save %s" % settings_path)
	locale_changed.emit(applied)
	return applied


func text(key: String, params: Dictionary = {}) -> String:
	return loc.text(key, params)
