extends Control
## Debug boot screen (M0-16). Shows: build/version, window -> viewport integer scale, data load status,
## career seed (+ new seed), save slot status (+ save/load test), language switch, 4-language font preview.
## All text comes from strings.csv keys (UI_DEBUG_*). Logic it calls lives in game/core/ and the autoloads.
## Command-line options (after "--"):
##   --seed=N                       start with career seed N (reproducible screenshots)
##   --locale=ko                    show this language for this run (not saved)
##   --screenshot=/abs/path.png     save a screenshot after 3 frames and quit (needs a display, e.g. xvfb-run)
##   --screenshot-scale=N           enlarge the 640x360 viewport image N times (nearest)
##   --bounty-board / --station     open the bounty board / the station hub instead (dev previews; they take the same --seed/--locale/--screenshot flags)
##   --screenshot-window            capture the real window instead (shows integer scaling + letterbox)

const ENGINE_PIN: String = "4.7.2"
const SAMPLE_KEYS: Array[String] = ["UI_GAME_TITLE", "UI_MENU_NEW_CAREER", "UI_SAVE_BLOCKED_COMBAT"]

## Save slot used by the save/load test buttons (tests point it at a scratch slot).
var debug_slot: int = 1

var _bounty_btn: Button
var _status_key: String = ""
var _status_params: Dictionary = {}

@onready var _title: Label = %Title
@onready var _build: Label = %Build
@onready var _display: Label = %Display
@onready var _data: Label = %Data
@onready var _seed_label: Label = %SeedLabel
@onready var _new_seed: Button = %NewSeed
@onready var _slot_label: Label = %SlotLabel
@onready var _save_button: Button = %SaveButton
@onready var _load_button: Button = %LoadButton
@onready var _save_status: Label = %SaveStatus
@onready var _lang_label: Label = %LangLabel
@onready var _lang_buttons: HBoxContainer = %LangButtons
@onready var _font_header: Label = %FontHeader
@onready var _languages: VBoxContainer = %Languages
@onready var _cqb_trial: Button = %CqbTrialButton
@onready var _contract_btn: Button = %ContractButton
@onready var _ship_trial: Button = %ShipTrialButton


func _ready() -> void:
	var seed_arg: String = _arg("--seed=")
	if seed_arg != "" and _rng_node() != null:
		_rng_node().new_career(seed_arg.to_int())
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	_build_language_rows()
	_build_language_buttons()
	_new_seed.pressed.connect(_on_new_seed)
	_save_button.pressed.connect(_on_save)
	_load_button.pressed.connect(_on_load)
	_cqb_trial.pressed.connect(_on_cqb_trial)
	_ship_trial.pressed.connect(_on_ship_trial)
	_contract_btn.pressed.connect(_on_contract)
	_bounty_btn = Button.new()   # entry point to the run flow: the station hub
	_bounty_btn.pressed.connect(_on_bounty)
	_cqb_trial.get_parent().add_child(_bounty_btn)
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null:
		l10n.locale_changed.connect(func(_l: String) -> void: refresh())
	get_viewport().size_changed.connect(refresh)
	refresh()
	print("[boot] Burnfold M0 boot OK | Godot %s (pin %s) | viewport %s | locale %s" % [
		_godot_version(), ENGINE_PIN, get_viewport_rect().size, TranslationServer.get_locale()])
	if _godot_version() != ENGINE_PIN:
		push_warning("[boot] Godot version %s differs from pinned %s" % [_godot_version(), ENGINE_PIN])
	if _has_arg("--self-test"):
		_self_test()
		return
	if _has_arg("--bounty-board"):   # dev preview: jump straight to the board
		_on_board_preview.call_deferred()
		return
	if _has_arg("--station"):   # dev preview: jump straight to the station
		_on_bounty.call_deferred()
		return
	var shot: String = _arg("--screenshot=")
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()), _has_arg("--screenshot-window"))


## Re-renders every text (called on start, language change, window resize, button results).
func refresh() -> void:
	_title.text = "%s · %s" % [tr("UI_GAME_TITLE"), tr("UI_DEBUG_TITLE")]
	_build.text = Localization.format(tr("UI_DEBUG_BUILD"), {
		"version": str(ProjectSettings.get_setting("application/config/version", "dev")),
		"godot": _godot_version(),
		"renderer": RenderingServer.get_current_rendering_driver_name(),
	})
	var win: Vector2i = DisplayServer.window_get_size()
	var vp: Vector2i = Vector2i(get_viewport_rect().size)
	_display.text = Localization.format(tr("UI_DEBUG_DISPLAY"), {
		"window": "%dx%d" % [win.x, win.y], "viewport": "%dx%d" % [vp.x, vp.y],
		"scale": DisplayScale.integer_scale(win),
	})
	var data: Node = get_node_or_null("/root/Data")
	if data != null and data.registry.is_valid():
		_data.text = Localization.format(tr("UI_DEBUG_DATA_OK"), {"files": data.registry.file_count(), "items": data.registry.item_count()})
	else:
		_data.text = Localization.format(tr("UI_DEBUG_DATA_ERRORS"), {"count": data.registry.errors.size() if data != null else -1})
	_seed_label.text = Localization.format(tr("UI_DEBUG_SEED"), {"seed": current_seed()})
	_new_seed.text = tr("UI_DEBUG_NEW_SEED")
	_slot_label.text = _slot_text()
	_save_button.text = tr("UI_DEBUG_SAVE")
	_load_button.text = tr("UI_DEBUG_LOAD")
	_save_status.text = Localization.format(tr(_status_key), _status_params) if _status_key != "" else ""
	_lang_label.text = tr("UI_LANGUAGE")
	_font_header.text = tr("UI_DEBUG_FONT_PREVIEW")
	_cqb_trial.text = tr("UI_DEBUG_CQB_TRIAL")
	_ship_trial.text = tr("UI_DEBUG_SHIP_TRIAL")
	_contract_btn.text = tr(CqbPlay.contract_key())
	_bounty_btn.text = tr("UI_DEBUG_STATION")
	var current: String = Localization.match_supported(TranslationServer.get_locale())
	for b: Button in _lang_buttons.get_children():
		b.set_pressed_no_signal(b.name == "Lang_" + current)


func current_seed() -> int:
	return _rng_node().rng.career_seed if _rng_node() != null else 0


func _slot_text() -> String:
	var saves: Node = get_node_or_null("/root/Saves")
	var info: Dictionary = saves.peek_slot(debug_slot) if saves != null else {"exists": false}
	if not info.get("exists", false):
		return Localization.format(tr("UI_DEBUG_SLOT_EMPTY"), {"slot": debug_slot})
	return Localization.format(tr("UI_DEBUG_SLOT_INFO"), {
		"slot": debug_slot, "date": str(info.get("saved_at", "?")).replace("T", " ").left(16),
		"seed": info.get("career_seed", "?")})


func _on_cqb_trial() -> void:
	CqbPlay.seed_value = current_seed()
	if is_inside_tree():
		get_tree().change_scene_to_file(CqbPlay.SCREEN)


func _on_bounty() -> void:   # the station hub (it opens the board)
	if is_inside_tree():
		get_tree().change_scene_to_file(StationScreen.SCENE)


func _on_board_preview() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(BountyScreen.SCENE)


func _on_ship_trial() -> void:
	ShipPlay.seed_value = current_seed()
	if is_inside_tree():
		get_tree().change_scene_to_file(ShipPlay.SCREEN)


func _on_contract() -> void:
	CqbPlay.cycle_contract()
	refresh()


func _on_new_seed() -> void:
	if _rng_node() != null:
		_rng_node().new_career()
	refresh()


func _on_save() -> void:
	var res: Dictionary = get_node("/root/Saves").save_slot(debug_slot, {"debug_boot": true})
	_set_status(res)
	if res["ok"]:
		_status_key = "UI_DEBUG_SAVE_OK"
	refresh()


func _on_load() -> void:
	var res: Dictionary = get_node("/root/Saves").load_slot(debug_slot)
	_set_status(res)
	if res["ok"]:
		_status_key = "UI_DEBUG_LOAD_OK"
	refresh()


func _set_status(res: Dictionary) -> void:
	_status_key = "UI_DEBUG_FAILED"
	_status_params = {"error": res.get("error_key", "?")}


func _build_language_buttons() -> void:
	var l10n: Node = get_node_or_null("/root/L10n")
	for locale: String in Localization.SUPPORTED:
		var b: Button = Button.new()
		b.name = "Lang_" + locale
		b.toggle_mode = true
		b.text = Localization.text_in("UI_LANGUAGE_NAME", locale)  # each name in its own language
		b.add_theme_font_override("font", UiFonts.load_font(locale))
		if l10n != null:
			b.pressed.connect(func() -> void: l10n.set_locale(locale))
		_lang_buttons.add_child(b)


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


func _self_test() -> void:
	var data: Node = get_node_or_null("/root/Data")
	var ok: bool = data != null and data.registry.is_valid() and data.registry.file_count() >= 11
	var err_n: int = data.registry.errors.size() if data != null else -1
	var files: int = data.registry.file_count() if data != null else 0
	var items: int = data.registry.item_count() if data != null else 0
	if ok:
		print("[self-test] data ok files=%d items=%d errors=0" % [files, items])
		get_tree().quit(0)
	else:
		print("[self-test] data failed files=%d items=%d errors=%d" % [files, items, err_n])
		get_tree().quit(1)


func _take_screenshot(path: String, scale: int, whole_window: bool) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = null
	if whole_window:
		var screen: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if screen != null and not screen.is_empty():
			img = screen.get_region(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	else:
		img = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[boot] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[boot] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _rng_node() -> Node:
	return get_node_or_null("/root/Rng")


func _godot_version() -> String:
	var info: Dictionary = Engine.get_version_info()
	return "%d.%d.%d" % [info["major"], info["minor"], info["patch"]]


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()
