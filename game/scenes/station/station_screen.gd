class_name StationScreen
extends Control
## Stop hub at 640x360 in the thin green UI style: station name and real star system, wallet,
## notoriety, license and the accepted contract, with Bounty Board, Depart, Save, Load and (greyed) Shipyard
## and Medbay. Depart starts the hunt for the accepted contract, or moves to the next stop with none.
## Command line (after "--"): --seed=N --locale=ko --screenshot=/abs/path.png --screenshot-scale=N
##   --station-accept=I (accept board offer I first, to show the active contract)

const SCENE: String = "res://game/scenes/station/station_screen.tscn"
const SAVE_SLOT: int = 2
const SCREEN: Rect2 = Rect2(0, 0, 640, 360)
const TOP_R: Rect2 = Rect2(4, 4, 632, 22)
const FOOT_R: Rect2 = Rect2(4, 334, 632, 22)
const INFO_R: Rect2 = Rect2(4, 30, 304, 300)
const MENU_X: float = 316.0
const MENU_W: float = 320.0
const MENU_H: float = 34.0
const MENU_GAP: float = 6.0

const PLATE: Color = Color8(8, 22, 18, 235)
const GREEN: Color = Color8(92, 222, 128)
const GREEN_DIM: Color = Color8(36, 104, 66)
const T_MAIN: Color = Color8(190, 244, 206)
const T_DIM: Color = Color8(112, 172, 132)
const T_AMBER: Color = Color8(240, 176, 56)
const T_RED: Color = Color8(236, 84, 72)
const GOLD: Color = Color8(214, 170, 52)
const BG: Color = Color8(6, 12, 14)

enum Entry { BOARD, DEPART, SAVE, LOAD, SHIPYARD, MEDBAY }

const ENTRY_KEYS: Array[String] = ["UI_STATION_BOARD", "UI_STATION_DEPART", "UI_STATION_SAVE", "UI_STATION_LOAD",
	"UI_STATION_SHIPYARD", "UI_STATION_MEDBAY"]
const PLACEHOLDERS: Array[int] = [Entry.SHIPYARD, Entry.MEDBAY]

var reg: DataRegistry
var career: BountyCareer
var selected: int = Entry.BOARD
var note_key: String = ""
var note_params: Dictionary = {}
var saves: Node
var navigate: bool = true      # tests turn scene changes off
var last_scene: String = ""
var _tex: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var seed_arg: String = _arg("--seed=")
	if seed_arg != "" and get_node_or_null("/root/Rng") != null:
		get_node("/root/Rng").new_career(seed_arg.to_int())
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	var data: Node = get_node_or_null("/root/Data")
	if reg == null and data != null:
		reg = data.registry
	if saves == null:
		saves = get_node_or_null("/root/Saves")
	if career == null and reg != null:
		var rng: Node = get_node_or_null("/root/Rng")
		career = BountyCareer.ensure(reg, rng.rng.career_seed if rng != null else CqbPlay.seed_value)
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null:
		l10n.locale_changed.connect(func(_l: String) -> void: queue_redraw())
	if _arg("--station-accept=") != "" and career != null:
		var offers: Array[Dictionary] = career.board()
		var i: int = _arg("--station-accept=").to_int()
		if i >= 0 and i < offers.size():
			career.accept(str(offers[i]["id"]))
	queue_redraw()
	var shot: String = _arg("--screenshot=")
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func is_placeholder(e: int) -> bool:
	return e in PLACEHOLDERS


func menu_rect(e: int) -> Rect2:
	return Rect2(MENU_X, 34.0 + float(e) * (MENU_H + MENU_GAP), MENU_W, MENU_H)


func back_rect() -> Rect2:
	return Rect2(FOOT_R.end.x - 104.0, FOOT_R.position.y + 3.0, 100, 16)


## --- Actions ---

func activate(e: int) -> void:
	note_key = ""
	match e:
		Entry.BOARD:
			_goto(BountyScreen.SCENE)
		Entry.DEPART:
			depart()
		Entry.SAVE:
			save_game()
		Entry.LOAD:
			load_game()
	queue_redraw()


## S1/S2: with an accepted contract Depart starts that hunt; with none it moves to the next stop.
func depart() -> void:
	if career == null:
		return
	if career.has_accepted():
		CqbPlay.begin_bounty(career.accepted)
		_goto(CqbPlay.SCREEN)
	else:
		career.next_stop()
		queue_redraw()


func save_game() -> void:
	var res: Dictionary = saves.save_career(SAVE_SLOT) if saves != null else {"ok": false, "error_key": "UI_STATION_SAVE_BLOCKED"}
	note_key = "UI_STATION_SAVED" if res["ok"] else "UI_STATION_SAVE_BLOCKED"
	note_params = {"slot": SAVE_SLOT}


func load_game() -> void:
	var res: Dictionary = saves.load_career(SAVE_SLOT, reg) if saves != null else {"ok": false}
	if res["ok"]:
		career = BountyCareer.current
		note_key = "UI_STATION_LOADED"
	else:
		note_key = "UI_STATION_LOAD_FAILED"
	note_params = {"slot": SAVE_SLOT}


func leave() -> void:
	_goto(CqbPlay.BOOT)


func _goto(path: String) -> void:
	last_scene = path
	if navigate and is_inside_tree():
		get_tree().change_scene_to_file(path)


func _next_enabled(from: int, step: int) -> int:
	var e: int = from
	for i: int in ENTRY_KEYS.size():
		e = posmod(e + step, ENTRY_KEYS.size())
		if not is_placeholder(e):
			return e
	return from


func _unhandled_key_input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_UP, KEY_W:
			selected = _next_enabled(selected, -1)
			queue_redraw()
		KEY_DOWN, KEY_S:
			selected = _next_enabled(selected, 1)
			queue_redraw()
		KEY_ENTER, KEY_KP_ENTER:
			activate(selected)
		KEY_ESCAPE:
			leave()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	for e: int in ENTRY_KEYS.size():
		if menu_rect(e).has_point(mb.position) and not is_placeholder(e):
			selected = e
			activate(e)
			return
	if back_rect().has_point(mb.position):
		leave()


## --- Drawing ---

func _text(pos: Vector2, s: String, col: Color = T_MAIN, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	CqbHudStyle.text(self, pos, CqbHudStyle.elide(self, s, width), col, width, align)


func _plate(r: Rect2, accent: Color = GREEN) -> void:
	draw_rect(r, PLATE)
	var line: Color = Color(accent, 0.8)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), line)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), line)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), line)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), line)
	for c: Vector2 in [r.position, r.position + Vector2(r.size.x - 3, 0), r.position + Vector2(0, r.size.y - 3), r.end - Vector2(3, 3)]:
		draw_rect(Rect2(c, Vector2(3, 3)), accent)


func station_name() -> String:
	var sys: Dictionary = career.stop_system()
	return tr(str(sys["station_key"]))


func depart_label() -> String:
	if career.has_accepted():
		return Localization.format(tr("UI_STATION_DEPART_HUNT"), {"name": tr(str(career.accepted["name_key"]))})
	return tr("UI_STATION_DEPART_SKIP")


func _draw() -> void:
	draw_rect(SCREEN, BG)
	if career == null:
		return
	_plate(TOP_R, GREEN)
	_text(Vector2(12, 8), tr("UI_STATION_TITLE"), T_AMBER, 140.0)
	_text(Vector2(170, 8), Localization.format(tr("UI_BOUNTY_STOP"), {"count": career.stop + 1, "name": tr(str(career.stop_system()["name_key"]))}), T_MAIN, 250.0)
	_text(Vector2(424, 8), Localization.format(tr("UI_BOUNTY_CREDITS"), {"amount": career.credits}), T_MAIN, 206.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_info()
	for e: int in ENTRY_KEYS.size():
		_draw_entry(e)
	_plate(FOOT_R, GREEN_DIM)
	_text(Vector2(12, FOOT_R.position.y + 5.0), tr("UI_STATION_HINT"), T_DIM, 480.0)
	draw_rect(back_rect(), Color(PLATE, 0.9))
	draw_rect(back_rect(), GREEN, false)
	_text(back_rect().position + Vector2(4, 1), "[Esc] " + tr("UI_BOUNTY_BACK"), GREEN, 92.0)


func _draw_info() -> void:
	_plate(INFO_R, GREEN_DIM)
	var x: float = INFO_R.position.x + 10.0
	var w: float = INFO_R.size.x - 20.0
	var y: float = INFO_R.position.y + 8.0
	_text(Vector2(x, y), station_name(), T_AMBER, w)
	y += 15.0
	_text(Vector2(x, y), Localization.format(tr("UI_STATION_SYSTEM"), {"name": tr(str(career.stop_system()["name_key"]))}), T_MAIN, w)
	y += 22.0
	_text(Vector2(x, y), Localization.format(tr("UI_BOUNTY_CREDITS"), {"amount": career.credits}), T_MAIN, w)
	y += 14.0
	_text(Vector2(x, y), Localization.format(tr("UI_STATION_NOTORIETY"), {"value": career.notoriety}), T_RED if career.notoriety >= 50 else T_MAIN, w)
	y += 14.0
	_text(Vector2(x, y), Localization.format(tr("UI_STATION_LICENSE"), {"value": career.license()}), T_MAIN, w)
	y += 24.0
	_text(Vector2(x, y), tr("UI_STATION_ACTIVE"), T_AMBER, w)
	y += 16.0
	if career.has_accepted():
		var c: Dictionary = career.accepted
		_portrait(str(c["face"]), Rect2(x, y, 64, 64))
		_text(Vector2(x + 72.0, y), tr(str(c["name_key"])), T_MAIN, w - 72.0)
		_text(Vector2(x + 72.0, y + 14.0), Localization.format(tr("UI_BOUNTY_AKA"), {"name": tr(str(c["alias_key"]))}), T_DIM, w - 72.0)
		_text(Vector2(x + 72.0, y + 28.0), Localization.format(tr("UI_BOUNTY_LAST_SEEN"), {"name": tr(str(c["system_key"]))}), T_DIM, w - 72.0)
		_text(Vector2(x + 72.0, y + 42.0), tr(str(reg.contract(str(c["terms"])).get("name_key", ""))), T_MAIN, w - 72.0)
		_text(Vector2(x + 72.0, y + 56.0) , Localization.format(tr("UI_BOUNTY_REWARD"), {"amount": int(c["reward_max"])}), T_AMBER, w - 72.0)
	else:
		_text(Vector2(x, y), tr("UI_STATION_NO_CONTRACT"), T_DIM, w)
	if note_key != "":
		_text(Vector2(x, INFO_R.end.y - 20.0), Localization.format(tr(note_key), note_params), T_AMBER, w)


func _portrait(face: String, box: Rect2) -> void:
	var tex: Texture2D = _tex.get(face)
	if tex == null:
		var img: Image = AsfPortrait.load_look(face)
		if img == null:
			return
		tex = ImageTexture.create_from_image(img)
		_tex[face] = tex
	draw_rect(box, CqbHudStyle.INK)
	draw_texture_rect(tex, box, false)
	draw_rect(box, GOLD, false)


func _draw_entry(e: int) -> void:
	var r: Rect2 = menu_rect(e)
	var grey: bool = is_placeholder(e)
	var on: bool = e == selected and not grey
	var accent: Color = T_AMBER if on else (GREEN_DIM if grey else GREEN)
	draw_rect(r, Color(PLATE, 0.9))
	draw_rect(r, Color(accent, 0.55 if grey else 1.0), false)
	var ty: float = r.position.y + 10.0
	_text(Vector2(r.position.x + 10.0, ty), tr(ENTRY_KEYS[e]), T_DIM if grey else (T_AMBER if on else T_MAIN), 150.0)
	if grey:
		_text(Vector2(r.end.x - 110.0, ty), tr("UI_STATION_SOON"), T_DIM, 100.0, HORIZONTAL_ALIGNMENT_RIGHT)
	elif e == Entry.DEPART:
		_text(Vector2(r.position.x + 130.0, ty), depart_label(), T_DIM, r.size.x - 140.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _take_screenshot(path: String, scale: int) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[station] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[station] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""
