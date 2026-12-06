class_name BountyScreen
extends Control
## Bounty board + contract detail at 640x360 in the thin green UI style (proposed rules B1-B14).
## List view: 2-4 contracts with the wanted face, name, alias, crimes, last-known system, threat tier,
## reward and terms. Detail view: the full poster with Accept / Decline. An accepted contract drives the
## next CQB match (CqbPlay.begin_bounty). Everything is drawn in _draw; keys and mouse both work.
## Command line (after "--"): --seed=N --locale=ko --screenshot=/abs/path.png --screenshot-scale=N
##   --bounty-accept=I (accept offer I first)  --bounty-detail=I (open offer I's detail view)

const SCENE: String = "res://game/scenes/bounty/bounty_screen.tscn"
const SCREEN: Rect2 = Rect2(0, 0, 640, 360)
const TOP_R: Rect2 = Rect2(4, 4, 632, 22)
const FOOT_R: Rect2 = Rect2(4, 334, 632, 22)
const ROW_H: float = 68.0
const ROW_GAP: float = 3.0
const ROW_Y: float = 30.0

const PLATE: Color = Color8(8, 22, 18, 235)
const GREEN: Color = Color8(92, 222, 128)
const GREEN_DIM: Color = Color8(36, 104, 66)
const T_MAIN: Color = Color8(190, 244, 206)
const T_DIM: Color = Color8(112, 172, 132)
const T_AMBER: Color = Color8(240, 176, 56)
const T_RED: Color = Color8(236, 84, 72)
const GOLD: Color = Color8(214, 170, 52)
const BG: Color = Color8(6, 12, 14)

enum View { LIST, DETAIL }

var reg: DataRegistry
var career: BountyCareer
var view: View = View.LIST
var selected: int = 0
var note_key: String = ""
var _offers: Array[Dictionary] = []
var _tex: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var seed_arg: String = _arg("--seed=")
	if seed_arg != "" and get_node_or_null("/root/Rng") != null:
		get_node("/root/Rng").new_career(seed_arg.to_int())
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	var data: Node = get_node_or_null("/root/Data")
	if reg == null and data != null:
		reg = data.registry
	if career == null and reg != null:
		var rng: Node = get_node_or_null("/root/Rng")
		career = BountyCareer.ensure(reg, rng.rng.career_seed if rng != null else CqbPlay.seed_value)
	refresh()
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null:
		l10n.locale_changed.connect(func(_l: String) -> void: queue_redraw())
	if _arg("--bounty-accept=") != "":
		accept_index(_arg("--bounty-accept=").to_int())
	if _arg("--bounty-detail=") != "":
		open_detail(_arg("--bounty-detail=").to_int())
	var shot: String = _arg("--screenshot=")
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func refresh() -> void:
	_offers = career.board() if career != null else ([] as Array[Dictionary])
	selected = clampi(selected, 0, maxi(0, _offers.size() - 1))
	queue_redraw()


func offers() -> Array[Dictionary]:
	return _offers


func current_offer() -> Dictionary:
	return _offers[selected] if selected < _offers.size() else {}


## --- Actions (also used by keys, mouse and tests) ---

func open_detail(index: int) -> void:
	if index < 0 or index >= _offers.size():
		return
	selected = index
	view = View.DETAIL
	note_key = ""
	queue_redraw()


func close_detail() -> void:
	view = View.LIST
	note_key = ""
	queue_redraw()


func accept_index(index: int) -> bool:
	if index < 0 or index >= _offers.size():
		return false
	if not career.accept(str(_offers[index]["id"])):
		note_key = "UI_BOUNTY_BUSY"
		queue_redraw()
		return false
	note_key = ""
	refresh()
	return true


func decline_current() -> void:
	var c: Dictionary = current_offer()
	if c.is_empty():
		return
	career.decline(str(c["id"]))
	view = View.LIST
	note_key = ""
	refresh()


func start_hunt() -> void:
	if career == null or not career.has_accepted():
		return
	CqbPlay.begin_bounty(career.accepted)
	if is_inside_tree():
		get_tree().change_scene_to_file(CqbPlay.SCREEN)


func leave() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file(StationScreen.SCENE)


## --- Input ---

func _unhandled_key_input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_UP, KEY_W:
			if view == View.LIST:
				selected = maxi(0, selected - 1)
				queue_redraw()
		KEY_DOWN, KEY_S:
			if view == View.LIST:
				selected = mini(maxi(0, _offers.size() - 1), selected + 1)
				queue_redraw()
		KEY_ENTER, KEY_KP_ENTER:
			if view == View.LIST:
				open_detail(selected)
		KEY_A:
			if view == View.DETAIL:
				accept_index(selected)
		KEY_D:
			if view == View.DETAIL:
				decline_current()
		KEY_H:
			start_hunt()
		KEY_ESCAPE:
			if view == View.DETAIL:
				close_detail()
			else:
				leave()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var p: Vector2 = mb.position
	if view == View.LIST:
		for i: int in _offers.size():
			if row_rect(i).has_point(p):
				open_detail(i)
				return
		if hunt_rect().has_point(p):
			start_hunt()
		elif back_rect().has_point(p):
			leave()
	else:
		if accept_rect().has_point(p):
			accept_index(selected)
		elif decline_rect().has_point(p):
			decline_current()
		elif back_rect().has_point(p):
			close_detail()


## --- Layout ---

func row_rect(i: int) -> Rect2:
	return Rect2(4, ROW_Y + float(i) * (ROW_H + ROW_GAP), 632, ROW_H)


func back_rect() -> Rect2:
	return Rect2(FOOT_R.end.x - 84.0, FOOT_R.position.y + 3.0, 80, 16)


func hunt_rect() -> Rect2:
	return Rect2(FOOT_R.end.x - 188.0, FOOT_R.position.y + 3.0, 98, 16)


func accept_rect() -> Rect2:
	return Rect2(156, 304, 112, 22)


func decline_rect() -> Rect2:
	return Rect2(276, 304, 112, 22)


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


func _button(r: Rect2, key: String, glyph: String, accent: Color, enabled: bool = true) -> void:
	draw_rect(r, Color(PLATE, 0.9))
	draw_rect(r, Color(accent, 1.0 if enabled else 0.35), false)
	var ty: float = r.position.y + floorf((r.size.y - 13.0) * 0.5) - 1.0
	var gw: float = CqbHudStyle.text_width(self, "[%s]" % glyph)
	_text(Vector2(r.position.x + 4.0, ty), "[%s]" % glyph, T_AMBER if enabled else T_DIM)
	_text(Vector2(r.position.x + 7.0 + gw, ty), tr(key), accent if enabled else T_DIM, r.size.x - gw - 10.0)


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


func sys_name(c: Dictionary) -> String:
	return tr(str(c["system_key"]))


func terms_name(c: Dictionary) -> String:
	return tr(str(reg.contract(str(c["terms"])).get("name_key", "")))


func alias_text(c: Dictionary) -> String:
	return Localization.format(tr("UI_BOUNTY_AKA"), {"name": tr(str(c["alias_key"]))})


func crimes_text(c: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k: Variant in c["crimes"]:
		parts.append(tr(str(k)))
	return " / ".join(parts)


func threat_text(c: Dictionary) -> String:
	return Localization.format(tr("UI_BOUNTY_THREAT"), {"value": str(c["tier"])})


func reward_text(c: Dictionary) -> String:
	return Localization.format(tr("UI_BOUNTY_REWARD"), {"amount": int(c["reward_max"])})


func _draw() -> void:
	draw_rect(SCREEN, BG)
	if career == null:
		return
	_draw_top()
	if view == View.LIST:
		_draw_list()
	else:
		_draw_detail()
	_draw_foot()


func _draw_top() -> void:
	_plate(TOP_R, GREEN)
	_text(Vector2(12, 8), tr("UI_BOUNTY_TITLE"), T_AMBER, 150.0)
	var sys: Dictionary = career.stop_system()
	_text(Vector2(170, 8), Localization.format(tr("UI_BOUNTY_STOP"), {"count": career.stop + 1, "name": tr(str(sys["name_key"]))}), T_MAIN, 250.0)
	_text(Vector2(424, 8), Localization.format(tr("UI_BOUNTY_CREDITS"), {"amount": career.credits}), T_MAIN, 206.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_list() -> void:
	if _offers.is_empty():
		_text(Vector2(16, 48), tr("UI_BOUNTY_EMPTY"), T_DIM, 600.0)
		return
	for i: int in _offers.size():
		var c: Dictionary = _offers[i]
		var r: Rect2 = row_rect(i)
		var on: bool = i == selected
		var mine: bool = career.has_accepted() and str(career.accepted["id"]) == str(c["id"])
		_plate(r, T_AMBER if on else GREEN_DIM)
		_portrait(str(c["face"]), Rect2(r.position + Vector2(4, 2), Vector2(64, 64)))
		var x: float = r.position.x + 76.0
		var y: float = r.position.y + 3.0
		_text(Vector2(x, y), tr(str(c["name_key"])), T_AMBER if on else T_MAIN, 230.0)
		_text(Vector2(x + 236.0, y), alias_text(c), T_DIM, 170.0)
		_text(Vector2(r.end.x - 164.0, y), reward_text(c), T_AMBER, 156.0, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(x, y + 14.0), crimes_text(c), T_MAIN, 548.0)
		_text(Vector2(x, y + 28.0), Localization.format(tr("UI_BOUNTY_LAST_SEEN"), {"name": sys_name(c)}), T_DIM, 300.0)
		_text(Vector2(x + 306.0, y + 28.0), threat_text(c), _tier_color(str(c["tier"])), 120.0)
		_text(Vector2(x, y + 42.0), terms_name(c), T_DIM, 300.0)
		if mine:
			_text(Vector2(r.end.x - 164.0, y + 42.0), "[%s]" % tr("UI_BOUNTY_ACCEPTED"), GREEN, 156.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _tier_color(tier: String) -> Color:
	return {"C": T_DIM, "B": T_MAIN, "A": T_AMBER, "S": T_RED}.get(tier, T_MAIN)


func _draw_detail() -> void:
	var c: Dictionary = current_offer()
	if c.is_empty():
		return
	_plate(Rect2(4, 30, 140, 270), GREEN_DIM)
	_portrait(str(c["face"]), Rect2(14, 42, 120, 120))
	_text(Vector2(10, 170), tr(str(c["name_key"])), T_AMBER, 128.0, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(10, 184), alias_text(c), T_DIM, 128.0, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(10, 204), reward_text(c), T_AMBER, 128.0, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(10, 218), threat_text(c), _tier_color(str(c["tier"])), 128.0, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(10, 232), terms_name(c), T_MAIN, 128.0, HORIZONTAL_ALIGNMENT_CENTER)
	var r: Rect2 = Rect2(150, 30, 486, 270)
	_plate(r, T_AMBER)
	var x: float = r.position.x + 10.0
	var y: float = r.position.y + 8.0
	var w: float = r.size.x - 20.0
	_text(Vector2(x, y), tr("UI_BOUNTY_CRIMES"), T_AMBER, w)
	y += 15.0
	for k: Variant in c["crimes"]:
		_text(Vector2(x + 8.0, y), "- " + tr(str(k)), T_MAIN, w - 8.0)
		y += 14.0
	y += 8.0
	_text(Vector2(x, y), Localization.format(tr("UI_BOUNTY_LAST_SEEN"), {"name": sys_name(c)}), T_MAIN, w)
	y += 14.0
	_text(Vector2(x, y), Localization.format(tr("UI_BOUNTY_ISSUER"), {"name": tr(str(reg.faction(str(c["issuer"])).get("name_key", "")))}), T_DIM, w)
	y += 22.0
	var mults: Dictionary = reg.contract(str(c["terms"]))["outcome_multipliers"]
	_text(Vector2(x, y), terms_name(c), T_AMBER, w)
	y += 14.0
	if float(mults.get("capture", 0.0)) > 0.0:
		_text(Vector2(x + 8.0, y), Localization.format(tr("UI_BOUNTY_PAY_CAPTURE"), {"amount": int(BountyBoard.payout_for(reg, c, "captured")["payout"])}), T_MAIN, w - 8.0)
		y += 14.0
	if float(mults.get("kill", 0.0)) > 0.0 and int(BountyBoard.payout_for(reg, c, "killed")["payout"]) > 0:
		_text(Vector2(x + 8.0, y), Localization.format(tr("UI_BOUNTY_PAY_KILL"), {"amount": int(BountyBoard.payout_for(reg, c, "killed")["payout"])}), T_MAIN, w - 8.0)
	var busy: bool = career.has_accepted()
	var mine: bool = busy and str(career.accepted["id"]) == str(c["id"])
	if mine:
		_text(Vector2(156, 282), "[%s]" % tr("UI_BOUNTY_ACCEPTED"), GREEN, 300.0)
	else:
		_button(accept_rect(), "UI_BOUNTY_ACCEPT", "A", GREEN, not busy)
		_button(decline_rect(), "UI_BOUNTY_DECLINE", "D", T_RED)
	if note_key != "":
		_text(Vector2(156, 282), tr(note_key), T_RED, 470.0)


func _draw_foot() -> void:
	_plate(FOOT_R, GREEN_DIM)
	_text(Vector2(12, FOOT_R.position.y + 5.0), tr("UI_BOUNTY_HINT_BOARD") if view == View.LIST else tr("UI_BOUNTY_HINT_DETAIL"), T_DIM, 300.0)
	if career.has_accepted():
		_button(hunt_rect(), "UI_BOUNTY_START_HUNT", "H", T_AMBER)
	_button(back_rect(), "UI_BOUNTY_BACK", "Esc", GREEN)


func _take_screenshot(path: String, scale: int) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[bounty] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[bounty] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""
