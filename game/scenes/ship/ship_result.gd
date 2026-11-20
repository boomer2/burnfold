extends Control
## Ship-combat result screen (M2-11): escaped / destroyed / disabled / defeated / timeout.

var report: Dictionary = {}

@onready var _title: Label = %Title
@onready var _outcome: Label = %OutcomeLabel
@onready var _time: Label = %TimeLabel
@onready var _hull: Label = %HullLabel
@onready var _replay: Button = %ReplayButton
@onready var _new_seed: Button = %NewSeedButton
@onready var _back: Button = %BackButton


func _ready() -> void:
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	_replay.pressed.connect(replay_same_seed)
	_new_seed.pressed.connect(replay_new_seed)
	_back.pressed.connect(back_to_boot)
	if report.is_empty() and not ShipPlay.last.is_empty():
		show_result(ShipPlay.last)
	elif report.is_empty():
		show_result({
			"outcome": "disabled", "seed": 5, "ticks": 250, "duration_ms": 25000,
			"player_hull": 18, "enemy_hull": 16, "player_defeated": 0,
		})
	else:
		show_result(report)
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null:
		l10n.locale_changed.connect(func(_l: String) -> void: show_result(report))
	var shot: String = _arg("--screenshot=")
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()), _has_arg("--screenshot-window"))


func show_result(data: Dictionary) -> void:
	report = data
	ShipPlay.last = data
	if data.has("seed"):
		ShipPlay.seed_value = int(data["seed"])
	_title.text = tr("UI_SHIP_RESULT_TITLE")
	_outcome.text = tr(ShipPlay.outcome_key(str(data.get("outcome", "timeout"))))
	_time.text = tr("UI_SHIP_RESULT_TIME").format({
		"seconds": str(int(data.get("duration_ms", 0)) / 1000),
		"seed": str(int(data.get("seed", 0))),
	})
	_hull.text = tr("UI_SHIP_RESULT_HULL").format({
		"hp": str(int(data.get("player_hull", 0))),
		"max_hp": str(int(data.get("enemy_hull", 0))),
	})
	_replay.text = tr("UI_SHIP_RESULT_REPLAY")
	_new_seed.text = tr("UI_SHIP_RESULT_NEW_SEED")
	_back.text = tr("UI_SHIP_RESULT_BOOT")


func replay_same_seed() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(ShipPlay.SCREEN)


func replay_new_seed() -> void:
	ShipPlay.seed_value = ShipPlay.seed_value * 1103515245 + 12345
	if ShipPlay.seed_value < 0:
		ShipPlay.seed_value = -ShipPlay.seed_value
	ShipPlay.seed_value = (ShipPlay.seed_value % 99991) + 1
	if is_inside_tree():
		get_tree().change_scene_to_file(ShipPlay.SCREEN)


func back_to_boot() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(ShipPlay.BOOT)


func _take_screenshot(path: String, scale: int, whole_window: bool) -> void:
	for _i: int in 3:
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
		push_error("[ship] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[ship] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()
