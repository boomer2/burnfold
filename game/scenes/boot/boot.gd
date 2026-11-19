extends Control
## Minimal debug boot scene (M0-01). Full debug boot screen is M0-16.
## M0-12: shows one line per language, each in its own Fusion Pixel 12px font, to check all 4 render.
## Screenshot (needs a display, e.g. xvfb-run): godot --path . -- --screenshot=/abs/path.png [--screenshot-scale=3]

const ENGINE_PIN: String = "4.7.2"
const SAMPLE_KEYS: Array[String] = ["UI_GAME_TITLE", "UI_MENU_NEW_CAREER", "UI_SAVE_BLOCKED_COMBAT"]

@onready var _title: Label = $Title
@onready var _languages: VBoxContainer = $Languages


func _ready() -> void:
	var info: Dictionary = Engine.get_version_info()
	var ver: String = "%d.%d.%d" % [info["major"], info["minor"], info["patch"]]
	_title.text = tr("UI_GAME_TITLE")
	_build_language_rows()
	print("[boot] Burnfold M0 boot OK | Godot %s (pin %s) | viewport %s | locale %s" % [
		ver, ENGINE_PIN, get_viewport_rect().size, TranslationServer.get_locale()])
	if ver != ENGINE_PIN:
		push_warning("[boot] Godot version %s differs from pinned %s" % [ver, ENGINE_PIN])
	var shot: String = _arg("--screenshot=")
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func _build_language_rows() -> void:
	for locale: String in Localization.SUPPORTED:
		var row: Label = Label.new()
		row.name = "Lang_" + locale
		var parts: PackedStringArray = [locale + ":"]
		for key: String in SAMPLE_KEYS:
			parts.append(Localization.text_in(key, locale))
		row.text = "  ".join(parts)
		row.add_theme_font_override("font", UiFonts.load_font(locale))
		row.add_theme_font_size_override("font_size", UiFonts.SIZE)
		_languages.add_child(row)


func _take_screenshot(path: String, scale: int) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[boot] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[boot] screenshot %s -> %s" % [error_string(err), path])
	get_tree().quit(0 if err == OK else 1)


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""
