extends Control
## CQB result screen (M1-11): outcome, turns, ship time, injuries, direct arrest, replay / new seed / boot.
## Command-line (after "--"): --screenshot=/path --screenshot-scale=N --screenshot-window --locale=ko

var report: Dictionary = {}
var _pay: Label

@onready var _title: Label = %Title
@onready var _outcome: Label = %OutcomeLabel
@onready var _turns: Label = %TurnsLabel
@onready var _time: Label = %TimeLabel
@onready var _injuries: Label = %InjuriesLabel
@onready var _arrest: Label = %ArrestLabel
@onready var _replay: Button = %ReplayButton
@onready var _new_seed: Button = %NewSeedButton
@onready var _back: Button = %BackButton


func _ready() -> void:
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	_pay = Label.new()   # bounty payout line (only used when a board contract was hunted)
	_pay.add_theme_color_override("font_color", Color8(240, 176, 56))
	_arrest.get_parent().add_child(_pay)
	_arrest.get_parent().move_child(_pay, _arrest.get_index() + 1)
	_replay.pressed.connect(replay_same_seed)
	_new_seed.pressed.connect(replay_new_seed)
	_back.pressed.connect(back_to_boot)
	if report.is_empty() and not CqbPlay.last.is_empty():
		show_result(CqbPlay.last)
	elif report.is_empty():
		show_result({
			"outcome": "captured", "turns": 9, "ship_seconds": 16, "seed": 89,
			"flags": {"direct_arrest": true}, "injuries": [], "contract": "dead_or_alive",
			"captain_alive": true,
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
	CqbPlay.last = data
	if data.has("seed"):
		CqbPlay.seed_value = int(data["seed"])
	if data.has("contract"):
		CqbPlay.contract = str(data["contract"])
	_title.text = tr("CQB_RESULT_TITLE")
	var outcome: String = str(data.get("outcome", "extracted"))
	var outcome_text: String = tr("CQB_OUTCOME_" + outcome.to_upper())
	if outcome == "captain_dead":
		_outcome.text = Localization.format(tr("CQB_GAME_OVER_LINE"), {
			"over": tr("CQB_GAME_OVER"), "outcome": outcome_text})
	else:
		_outcome.text = outcome_text
	_turns.text = Localization.format(tr("CQB_RESULT_TURNS"), {"turns": int(data.get("turns", 0)), "seed": int(data.get("seed", 0))})
	_time.text = Localization.format(tr("CQB_SHIP_TIME"), {"seconds": int(data.get("ship_seconds", 0))})
	var inj: Array = data.get("injuries", [])
	if inj.is_empty():
		_injuries.text = tr("CQB_RESULT_NO_INJURIES")
	else:
		var parts: PackedStringArray = PackedStringArray()
		for row: Variant in inj:
			var r: Dictionary = row as Dictionary
			parts.append("%s · %s · %s" % [tr(str(r.get("unit", "CQB_ROLE_CREW"))), tr(str(r.get("part", ""))), tr(str(r.get("kind", "")))])
		_injuries.text = Localization.format(tr("CQB_RESULT_INJURIES"), {"list": " / ".join(parts)})
	var flags: Dictionary = data.get("flags", {})
	_arrest.visible = bool(flags.get("direct_arrest", false))
	_arrest.text = tr("CQB_RESULT_DIRECT_ARREST")
	_replay.text = tr("CQB_RESULT_REPLAY")
	_new_seed.text = tr("CQB_RESULT_NEW_SEED")
	_settle_bounty(data)
	var paid: Dictionary = data.get("bounty", {})
	_pay.visible = not paid.is_empty()
	if not paid.is_empty():
		if bool(paid.get("breach", false)):
			_pay.text = tr("UI_BOUNTY_BREACH")
		elif bool(paid.get("paid", false)):
			_pay.text = Localization.format(tr("UI_BOUNTY_PAID"), {"amount": int(paid.get("payout", 0))})
		else:
			_pay.text = tr("UI_BOUNTY_UNPAID")
	_back.text = tr("UI_BOUNTY_TO_BOARD") if not paid.is_empty() else tr("CQB_RESULT_BACK")


## B9: the first time the result of a board hunt is shown, the accepted contract is settled and paid.
func _settle_bounty(data: Dictionary) -> void:
	if data.has("bounty") or CqbPlay.bounty.is_empty():
		return
	var career: BountyCareer = BountyCareer.current
	if career == null or not career.has_accepted() or str(career.accepted["id"]) != str(CqbPlay.bounty.get("id", "")):
		return
	var res: Dictionary = career.settle(str(data.get("outcome", "")))
	data["bounty"] = {"payout": int(res["payout"]), "paid": bool(res["paid"]), "breach": bool(res["breach"]), "id": str(res["contract"]["id"])}
	CqbPlay.bounty = {}


func replay_same_seed() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(CqbPlay.SCREEN)


func replay_new_seed() -> void:
	var rng: Node = get_node_or_null("/root/Rng")
	if rng != null:
		rng.new_career()
		CqbPlay.seed_value = rng.rng.career_seed
	else:
		CqbPlay.seed_value += 1
	if is_inside_tree():
		get_tree().change_scene_to_file(CqbPlay.SCREEN)


func back_to_boot() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(BountyScreen.SCENE if report.has("bounty") else CqbPlay.BOOT)


func _take_screenshot(path: String, scale: int, whole_window: bool) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image() if not whole_window else null
	if whole_window:
		var screen: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if screen != null and not screen.is_empty():
			img = screen.get_region(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	if img == null or img.is_empty():
		push_error("[cqb] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[cqb] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()
