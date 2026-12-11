extends Control
## CQB play screen (M1-09 / A-09). 640×360: iso board (ISO-5/6) with path and AP preview and the
## ISO-6 HUD (CqbIsoHud); `--placeholder` keeps the 16px map and the A-04 HUD.
## Calls only CqbBattle.apply / previews and CqbAi (T1). Keyboard, mouse and gamepad share one input map.
## Command-line (after "--"), same pattern as the boot screen:
##   --seed=N  --locale=ko  --screenshot=/abs/path.png  --screenshot-scale=N  --screenshot-window
##   --contract=capture_only|dead_or_alive|kill_only   --cqb-demo  (open a door before a screenshot)
##   --placeholder (16px fallback)
##   --cqb-preview (ISO-5 preview squad)  --cqb-cursor=X,Y|enemy
##   --cqb-hull=own|foe (ISO-6 deck palette)  --cqb-sector=<palette id> (Art-QM-5 preview)  --cqb-fx=hit|miss (ISO-6 frozen shot effect)
##   --cqb-preview=poses (ISO-6: surrendered / restrained / reloading poses)
##   --cqb-preview=wanted (the bounty target stands behind cover; its wanted face follows --seed)

const MAP_ID: String = "m1_three_rooms"
const ACTIONS: Array[String] = [
	"cqb_cursor_up", "cqb_cursor_down", "cqb_cursor_left", "cqb_cursor_right",
	"cqb_confirm", "cqb_cancel", "cqb_action_menu", "cqb_next_unit", "cqb_prev_unit",
	"cqb_end_turn", "cqb_stance_stealth", "cqb_stance_normal", "cqb_stance_sprint", "pause",
]
## Shift+arrow / Shift+WASD hand-pan step (screen px per key press).
const PAN_STEP: float = 24.0
const CURSOR_DIR: Dictionary = {
	"cqb_cursor_up": Vector2i(0, -1), "cqb_cursor_down": Vector2i(0, 1),
	"cqb_cursor_left": Vector2i(-1, 0), "cqb_cursor_right": Vector2i(1, 0),
}
const STANCE_BY_ACTION: Dictionary = {
	"cqb_stance_stealth": "stealth", "cqb_stance_normal": "normal", "cqb_stance_sprint": "sprint",
}

## `--cqb-preview` (ISO-5 art previews only; never used by play or tests of the sim).
const PREVIEW_SQUAD: Array = [
	{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
	{"id": "gun", "species": "human", "weapon": "carbine"},
	{"id": "doc", "species": "human", "weapon": "pistol"},
]
const PREVIEW_ENEMIES: Array = [
	{"enemy": "syndicate_thug", "cell": [5, 3]},
	{"enemy": "turgan_bruiser", "cell": [7, 5]},
]
## `--cqb-turret-demo` (dev only, with `--cqb-preview`): a sentry turret and a thug in the airlock.
const PREVIEW_ENEMIES_TURRET: Array = [
	{"enemy": "turret_sentry", "cell": [8, 2], "facing": 8},
	{"enemy": "syndicate_thug", "cell": [6, 5]},
]
const PREVIEW_ENEMIES_WANTED: Array = [
	{"enemy": "bounty_target_c", "cell": [5, 3]},
	{"enemy": "turgan_bruiser", "cell": [7, 5]},
]

const MODE_CURSOR: String = "cursor"
const MODE_MENU: String = "menu"
const MODE_AIM: String = "aim"

var battle: CqbBattle
var selected_id: String = ""
var cursor: Vector2i = Vector2i.ZERO
var mode: String = MODE_CURSOR
var seen_cells: Dictionary = {}
var log_lines: Array[String] = []
## ISO-6: kind of each log line (move / hit / miss / aid / turn / info) for the log glyphs.
var log_kinds: Array[String] = []
var menu_index: int = 0
var paused: bool = false
var last_shot_preview: Dictionary = {}
var auto_transition: bool = true

var _reg: DataRegistry
var _stick_held: Vector2i = Vector2i.ZERO
var _stick_dead: float = 0.55

@onready var _map: Control = %MapView
@onready var _title: Label = %Title
@onready var _turn: Label = %TurnLabel
@onready var _time: Label = %TimeLabel
@onready var _side: Label = %SideLabel
@onready var _unit: Label = %UnitLabel
@onready var _stats: Label = %StatsLabel
@onready var _preview: Label = %PreviewLabel
@onready var _warning: Label = %WarningLabel
@onready var _menu: Label = %MenuLabel
@onready var _log: Label = %LogLabel
@onready var _hint: Label = %HintLabel
@onready var _end_btn: Button = %EndTurnButton
@onready var _next_btn: Button = %NextUnitButton
@onready var _prev_btn: Button = %PrevUnitButton
@onready var _menu_btn: Button = %ActionMenuButton
@onready var _margin: Control = $Margin

var _hud: CanvasLayer
var _top_bar: CqbTopBar
var _unit_panel: CqbUnitPanel
var _action_bar: CqbActionBar
var _tooltip: CqbShotTooltip
var _log_panel: CqbLogPanel
var _end_hud_btn: CqbHudButton
var _next_hud_btn: CqbHudButton
var _art_laid_out: bool = false
var _iso_hud: CqbIsoHud


func _ready() -> void:
	_map.cell_hovered.connect(_on_cell_hovered)
	_map.cell_clicked.connect(_on_cell_clicked)
	_end_btn.pressed.connect(func() -> void: handle_action("cqb_end_turn"))
	_next_btn.pressed.connect(func() -> void: handle_action("cqb_next_unit"))
	_prev_btn.pressed.connect(func() -> void: handle_action("cqb_prev_unit"))
	_menu_btn.pressed.connect(func() -> void: handle_action("cqb_action_menu"))
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
	if battle == null:
		var data: Node = get_node_or_null("/root/Data")
		if data != null:
			var seed_arg: String = _arg("--seed=")
			var seed_value: int = seed_arg.to_int() if seed_arg != "" else CqbPlay.seed_value
			var contract: String = _arg("--contract=")
			if contract == "":
				contract = CqbPlay.contract
			var opts: Dictionary = {"contract": contract}
			if _has_arg("--cqb-part-hp"):
				opts["part_hp"] = true   # R1 dev flag: per-part HP and implants on for this battle
			elif _has_arg("--cqb-no-part-hp"):
				opts["part_hp"] = false   # before/after shots: the M1 state readout
			if _has_arg("--cqb-preview") or _arg("--cqb-preview=") != "":
				# ISO-5 art previews: a three-man squad in the airlock, two hostiles behind cover.
				opts["enemies"] = PREVIEW_ENEMIES_WANTED if _arg("--cqb-preview=") == "wanted" else PREVIEW_ENEMIES
				if _has_arg("--cqb-turret-demo") or _has_arg("--cqb-turret-wreck"):
					opts["enemies"] = PREVIEW_ENEMIES_TURRET
					opts["turrets"] = true   # T2 dev switch: the data flag stays off
				var psq: Array = PREVIEW_SQUAD.duplicate(true)
				if bool(opts.get("part_hp", true)):   # R18 preview: the captain wears two implants
					psq[0]["implants"] = {"head": "retinal_ir_overlay", "arms": "servo_tendon_sleeve"}
				start_battle(data.registry, MAP_ID, seed_value, psq, opts)
				if _arg("--cqb-preview=") == "cutaway":
					_preview_cutaway()
				elif _arg("--cqb-preview=") == "poses":
					_preview_poses()
			else:
				start_battle(data.registry, MAP_ID, seed_value, CqbPlay.default_squad(), opts)
			if _has_arg("--cqb-demo"):
				_run_demo()
			_apply_cursor_arg(_arg("--cqb-cursor="))
			if _has_arg("--cqb-turret-demo"):
				_preview_turret()
			if _has_arg("--cqb-turret-wreck"):
				_preview_turret_wreck()
			if _arg("--cqb-fx=") != "":
				_preview_fx(_arg("--cqb-fx=") == "hit")
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n != null:
		l10n.locale_changed.connect(func(_l: String) -> void: refresh())
	refresh()
	if _has_arg("--cqb-stack-props"):
		_preview_stack_props()
	if _has_arg("--retro-showcase"):
		_retro_showcase()
	var shot: String = _arg("--screenshot=")
	if DevScript.attach(self):  # SR-10 dev tools: --dump-state / --script=; no auto-transition
		auto_transition = false
	if shot != "":
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()), _has_arg("--screenshot-window"))


## Captain only, stun pistol: the M1 playable match loadout (M1-11 uses the same default).
static func default_squad() -> Array:
	return [{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}]


func start_battle(reg: DataRegistry, map_id: String, seed_value: int, squad: Array, options: Dictionary = {}) -> void:
	_reg = reg
	battle = CqbBattle.create(reg, map_id, seed_value, squad, options)
	if battle == null:
		push_error("CqbScreen: could not start battle")
		return
	log_lines.clear()
	log_kinds.clear()
	seen_cells.clear()
	mode = MODE_CURSOR
	paused = false
	_select_next(1)
	_reveal()
	_map.battle = battle
	_map.icon_for = unit_icon
	_map.font = UiFonts.load_font(Localization.match_supported(TranslationServer.get_locale()))
	_layout_playable_art()
	_map.sync_size()
	refresh()


func selected() -> CqbUnit:
	return battle.unit(selected_id) if battle != null else null


func path_preview() -> Dictionary:
	if battle == null or selected() == null:
		return {}
	return battle.preview_move(selected_id, cursor)


func shot_preview_at_cursor() -> Dictionary:
	var t: CqbUnit = _enemy_at(cursor)
	if t == null or selected() == null:
		return {}
	return battle.preview_shot(selected_id, t.id)


func menu_items() -> Array[Dictionary]:
	return _menu_items()


func is_seen(c: Vector2i) -> bool:
	return seen_cells.get(c, false)


func is_visible_now(c: Vector2i) -> bool:
	return _visible_now().get(c, false)


func handle_action(action: String) -> void:
	if battle == null:
		return
	if action == "pause":
		paused = not paused
		refresh()
		return
	if paused or battle.over:
		return
	if CURSOR_DIR.has(action):
		_move_cursor(CURSOR_DIR[action])
		if mode != MODE_MENU and _map != null and _map.has_method("ensure_cursor_visible"):
			_map.ensure_cursor_visible()  # keep a key-moved cursor in view
		return
	match action:
		"cqb_confirm":
			_confirm()
		"cqb_cancel":
			mode = MODE_CURSOR
			refresh()
		"cqb_action_menu":
			if mode == MODE_MENU:
				mode = MODE_CURSOR
			else:
				mode = MODE_MENU
				menu_index = 0
			refresh()
		"cqb_next_unit":
			_select_next(1)
		"cqb_prev_unit":
			_select_next(-1)
		"cqb_end_turn":
			_end_turn()
		_:
			if STANCE_BY_ACTION.has(action):
				_apply(CqbAction.stance(selected_id, str(STANCE_BY_ACTION[action])))


func _unhandled_input(event: InputEvent) -> void:
	if camera_event(event):
		get_viewport().set_input_as_handled()
		return
	if handle_event(event):
		get_viewport().set_input_as_handled()


## Art-QM zoom/camera keys on the top-down board: + / - zoom, Shift+arrows or Shift+WASD pan by
## hand. True when the event was used. (Other keys re-centre in `handle_event`.)
func camera_event(event: InputEvent) -> bool:
	if _map == null or not _map.is_top() or not (event is InputEventKey):
		return false
	var k: InputEventKey = event as InputEventKey
	if not k.pressed:
		return false
	match k.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			if not k.echo:
				_map.zoom_by(1)
			return true
		KEY_MINUS, KEY_KP_SUBTRACT:
			if not k.echo:
				_map.zoom_by(-1)
			return true
	if not k.shift_pressed:
		return false
	var d: Vector2 = Vector2.ZERO
	match k.keycode:
		KEY_LEFT, KEY_A:
			d = Vector2(PAN_STEP, 0.0)
		KEY_RIGHT, KEY_D:
			d = Vector2(-PAN_STEP, 0.0)
		KEY_UP, KEY_W:
			d = Vector2(0.0, PAN_STEP)
		KEY_DOWN, KEY_S:
			d = Vector2(0.0, -PAN_STEP)
		_:
			return false
	_map.pan_by(d)
	return true


## Shared by the live input map and tests (injected keyboard or gamepad events).
func handle_event(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return _stick(event as InputEventJoypadMotion)
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		return false
	if not event.is_pressed() or event.is_echo():
		return false
	for action: String in ACTIONS:
		if event.is_action(action):
			if _map != null and _map.has_method("recentre") and not paused:
				_map.recentre()  # any game key brings the camera back to the squad
			handle_action(action)
			return true
	return false


func refresh() -> void:
	if battle == null:
		return
	var u: CqbUnit = selected()
	_title.text = Localization.format(tr("CQB_SCREEN_TITLE"), {
		"game": tr("UI_GAME_TITLE"),
		"map": tr(str(_reg.cqb_map(str(battle.setup["map"])).get("name_key", "CQB_MAP_M1_THREE_ROOMS_NAME"))),
	})
	_turn.text = Localization.format(tr("CQB_TURN"), {"turn": battle.turn})
	var secs: int = int((battle.turn - 1) * float(battle.rules["time"]["ship_seconds_per_cqb_turn"]))
	_time.text = Localization.format(tr("CQB_SHIP_TIME"), {"seconds": secs})
	if battle.over:
		_side.text = tr("CQB_OUTCOME_" + battle.result.to_upper())
	elif paused:
		_side.text = tr("CQB_PAUSED")
	else:
		_side.text = tr("CQB_SIDE_PLAYER") if battle.side_to_act == CqbUnit.Side.PLAYER else tr("CQB_SIDE_ENEMY")
	if u != null:
		var w: Dictionary = battle.weapon_def(u)
		_unit.text = "%s  %s   %s   %s   %s" % [
			unit_name(u), tr(str(battle.stance_def(u.stance)["name_key"])),
			Localization.format(tr("CQB_HP"), {"hp": u.hp, "max_hp": u.max_hp}),
			Localization.format(tr("CQB_AP"), {"ap": u.ap}),
			Localization.format(tr("CQB_AMMO"), {"ammo": u.ammo, "mag": int(w["mag"])}),
		]
	else:
		_unit.text = ""
	_stats.visible = false
	_stats.text = ""
	_preview.text = _preview_text()
	_preview.visible = _preview.text != ""
	var warn: Dictionary = shot_preview_at_cursor()
	_warning.text = tr("CQB_CAPTURE_WARNING") if warn.get("capture_warning", false) else ""
	_warning.visible = _warning.text != ""
	_menu.text = _menu_text()
	_menu.visible = _menu.text != ""
	var start: int = maxi(0, log_lines.size() - 4)
	var shown: PackedStringArray = PackedStringArray()
	for i: int in range(start, log_lines.size()):
		shown.append(log_lines[i])
	_log.text = "\n".join(shown)
	_hint.text = tr("CQB_HINT")
	_end_btn.text = tr("CQB_END_TURN")
	_next_btn.text = tr("CQB_NEXT_UNIT")
	_prev_btn.text = tr("CQB_PREV_UNIT")
	_menu_btn.text = tr("CQB_ACTION_MENU")
	var loc: String = Localization.match_supported(TranslationServer.get_locale())
	_map.font = UiFonts.load_font(loc)
	_map.cursor = cursor
	var path: Array[Vector2i] = []
	if mode == MODE_CURSOR:
		for c: Variant in path_preview().get("path", []):
			path.append(c as Vector2i)
	_map.path = path
	_map.seen = seen_cells
	_map.visible_now = _visible_now()
	if _map.has_method("set_selected"):
		_map.set_selected(selected_id)
	if _map.has_method("sync_view"):
		_map.sync_view()
	else:
		_map.queue_redraw()
	_refresh_a04_hud()
	last_shot_preview = shot_preview_at_cursor()


func unit_name(u: CqbUnit) -> String:
	if u.side == CqbUnit.Side.PLAYER:
		return tr("CQB_ROLE_CAPTAIN") if u.captain else tr("CQB_ROLE_CREW")
	if u.target and not CqbPlay.bounty.is_empty():
		return tr(str(CqbPlay.bounty["name_key"]))
	if _reg != null and u.enemy_type != "":
		var def: Dictionary = _reg.cqb_enemy(u.enemy_type)
		if not def.is_empty():
			return tr(str(def["name_key"]))
	return u.id


func unit_icon(u: CqbUnit) -> String:
	if u.side == CqbUnit.Side.PLAYER:
		return tr("CQB_ICON_CAPTAIN") if u.captain else tr("CQB_ICON_CREW")
	return tr("CQB_ICON_TARGET") if u.target else tr("CQB_ICON_ENEMY")


func _preview_text() -> String:
	if mode == MODE_AIM:
		var shot: Dictionary = shot_preview_at_cursor()
		return _shot_text(shot)
	var move: Dictionary = path_preview()
	if move.get("ok", false):
		return Localization.format(tr("CQB_MOVE_COST"), {"cells": int(move["cells"]), "ap": int(move["ap_cost"])})
	var shot2: Dictionary = shot_preview_at_cursor()
	if shot2.get("ok", false) or shot2.get("pct", 0) != 0:
		return _shot_text(shot2)
	return ""


func _shot_text(shot: Dictionary) -> String:
	if shot.is_empty() or not shot.has("pct"):
		return ""
	var bits: Array[String] = [Localization.format(tr("CQB_HIT_PCT"), {"pct": int(shot["pct"])})]
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() >= 2 and int(row[1]) != 0:
			bits.append("%s %+d" % [tr(str(row[0])), int(row[1])])
	return "  ".join(bits)


func _menu_text() -> String:
	if mode != MODE_MENU and mode != MODE_AIM:
		return ""
	if mode == MODE_AIM:
		return tr("CQB_AIM")
	var lines: Array[String] = []
	var items: Array[Dictionary] = _menu_items()
	for i: int in items.size():
		var mark: String = ">" if i == menu_index else " "
		lines.append("%s %s" % [mark, tr(str(items[i]["key"]))])
	return "\n".join(lines)


func _menu_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var u: CqbUnit = selected()
	if u == null or not u.can_act():
		return out
	for s: Dictionary in battle.rules["stances"]["items"]:
		var sid: String = str(s["id"])
		if sid != u.stance and battle.stance_allowed(u, sid):
			out.append({"key": s["name_key"], "kind": "stance", "stance": sid})
	out.append({"key": "CQB_ACTION_SHOOT", "kind": "aim"})
	if u.ammo < int(battle.weapon_def(u)["mag"]):
		out.append({"key": "CQB_ACTION_RELOAD", "kind": "reload"})
	for e: CqbUnit in battle.units:
		if e.side == CqbUnit.Side.ENEMY and (e.knocked_out or e.surrendered or (e.restrained and e.escorted_by == "")) \
				and CqbVision.distance(u.cell, e.cell) == 1:
			out.append({"key": "CQB_ACTION_RESTRAIN", "kind": "restrain", "target": e.id})
			break
	for m: CqbUnit in battle.units:
		if m.side == CqbUnit.Side.PLAYER and (m.downed or CqbInjuries.has_untreated(m.injuries)) \
				and CqbVision.distance(u.cell, m.cell) <= 1:
			out.append({"key": "CQB_ACTION_FIRST_AID", "kind": "first_aid", "target": m.id})
			break
	for d: Vector2i in battle.grid.door_cells():
		if CqbVision.distance(u.cell, d) == 1:
			var open: bool = battle.grid.door_state(d) == CqbGrid.DoorState.OPEN
			out.append({"key": "CQB_ACTION_DOOR_CLOSE" if open else "CQB_ACTION_DOOR_OPEN",
				"kind": "door", "cell": d, "open": not open})
			break
	if battle.grid.is_exit(u.cell):
		out.append({"key": "CQB_ACTION_EXTRACT", "kind": "extract"})
	return out


func _move_cursor(d: Vector2i) -> void:
	if mode == MODE_MENU:
		var n: int = _menu_items().size()
		if n > 0:
			menu_index = (menu_index + d.y + d.x + n) % n
		refresh()
		return
	# ISO-5: on the iso board the keys follow the screen (see CqbIsoBoard.key_step).
	var step: Vector2i = _map.plan_step(cursor, d) if _map.has_method("plan_step") else d
	var ncell: Vector2i = cursor + step
	if battle.grid.in_bounds(ncell):
		cursor = ncell
		refresh()


func _confirm() -> void:
	if mode == MODE_MENU:
		var items: Array[Dictionary] = _menu_items()
		if items.is_empty():
			mode = MODE_CURSOR
			refresh()
			return
		_run_menu_item(items[clampi(menu_index, 0, items.size() - 1)])
		return
	if mode == MODE_AIM:
		var t: CqbUnit = _enemy_at(cursor)
		if t != null:
			_apply(CqbAction.shoot(selected_id, t.id))
		mode = MODE_CURSOR
		refresh()
		return
	var foe: CqbUnit = _enemy_at(cursor)
	if foe != null and battle.preview_shot(selected_id, foe.id).get("ok", false):
		_apply(CqbAction.shoot(selected_id, foe.id))
		return
	var mate: CqbUnit = _crew_at(cursor)
	if mate != null and mate.id != selected_id:
		_select(mate.id)
		return
	var mv: Dictionary = path_preview()
	if mv.get("ok", false):
		_apply(CqbAction.move(selected_id, cursor))


func _run_menu_item(item: Dictionary) -> void:
	match str(item["kind"]):
		"stance":
			_apply(CqbAction.stance(selected_id, str(item["stance"])))
			mode = MODE_CURSOR
		"aim":
			mode = MODE_AIM
		"reload":
			_apply(CqbAction.reload_weapon(selected_id))
			mode = MODE_CURSOR
		"restrain":
			_apply(CqbAction.restrain(selected_id, str(item["target"])))
			mode = MODE_CURSOR
		"first_aid":
			_apply(CqbAction.first_aid(selected_id, str(item["target"])))
			mode = MODE_CURSOR
		"door":
			_apply(CqbAction.door(selected_id, item["cell"], bool(item["open"])))
			mode = MODE_CURSOR
		"extract":
			_apply(CqbAction.extract(selected_id))
			mode = MODE_CURSOR
	refresh()


## The enemy that acted last and stands in view now ("" when none is seen).
func _last_visible_enemy_actor(log: Array[Dictionary]) -> String:
	var vis: Dictionary = _visible_now()
	for i: int in range(log.size() - 1, -1, -1):
		var uid: String = str((log[i]["action"] as Dictionary).get("unit", ""))
		var u: CqbUnit = battle.unit(uid)
		if u != null and u.side == CqbUnit.Side.ENEMY and not u.dead and vis.get(u.cell, false):
			return uid
	return ""


func _end_turn() -> void:
	var look_id: String = ""
	mode = MODE_CURSOR
	_apply(CqbAction.end_turn())
	if battle != null and not battle.over and battle.side_to_act == CqbUnit.Side.ENEMY:
		var ai: CqbAi = CqbAi.new(battle)
		var log: Array[Dictionary] = ai.take_enemy_turn()
		for e: Dictionary in log:
			_log_result(str(e["action"].get("unit", "")), e["action"] as Dictionary, e["result"] as Dictionary)
			if _map.has_method("record_combat"):
				_map.record_combat(str(e["action"].get("unit", "")), e["action"] as Dictionary, e["result"] as Dictionary)
		_reveal()
		look_id = _last_visible_enemy_actor(log)
	if not battle.over:
		_select_next(0)
	refresh()
	if look_id != "" and _map.has_method("look_at_unit"):
		_map.look_at_unit(look_id)  # pan to the last enemy action we can see, then back to the squad
	_maybe_finish()


func _apply(action: Dictionary) -> Dictionary:
	var res: Dictionary = battle.apply(action)
	_log_result(selected_id, action, res)
	_reveal()
	if _map.has_method("play_action"):
		_map.play_action(str(action.get("unit", selected_id)), action, res)
	var u: CqbUnit = selected()
	if u != null:
		cursor = u.cell
	refresh()
	_maybe_finish()
	return res


func _log_result(unit_id: String, action: Dictionary, res: Dictionary) -> void:
	var u: CqbUnit = battle.unit(unit_id)
	var who: String = unit_name(u) if u != null else unit_id
	if not res.get("ok", false):
		if str(res.get("reason", "")) != "":
			_append_log(Localization.format(tr("CQB_LOG_REFUSED"), {"name": who, "reason": str(res["reason"])}))
		return
	match str(action.get("kind", "")):
		CqbAction.MOVE:
			_append_log(Localization.format(tr("CQB_LOG_MOVE"), {"name": who}), "move")
		CqbAction.SHOOT:
			var t: CqbUnit = battle.unit(str(action.get("target", "")))
			var tname: String = unit_name(t) if t != null else str(action.get("target", ""))
			if res.get("hit", false):
				_append_log(Localization.format(tr("CQB_LOG_SHOT_HIT"), {
					"name": who, "target": tname, "damage": int(res.get("damage", 0))}),
					"damage" if t != null and t.side == CqbUnit.Side.PLAYER else "hit")
			else:
				_append_log(Localization.format(tr("CQB_LOG_SHOT_MISS"), {"name": who, "target": tname}), "miss")
		CqbAction.RELOAD:
			_append_log(Localization.format(tr("CQB_LOG_RELOAD"), {"name": who}))
		CqbAction.DOOR:
			_append_log(Localization.format(tr("CQB_LOG_DOOR"), {"name": who}))
		CqbAction.RESTRAIN:
			_append_log(Localization.format(tr("CQB_LOG_RESTRAIN"), {"name": who}))
		CqbAction.FIRST_AID:
			_append_log(Localization.format(tr("CQB_LOG_FIRST_AID"), {"name": who}), "aid")
		CqbAction.END_TURN:
			_append_log(tr("CQB_LOG_END_TURN"), "turn")
		CqbAction.EXTRACT:
			_append_log(Localization.format(tr("CQB_LOG_EXTRACT"), {"name": who}))
	if battle.over:
		_append_log(tr("CQB_OUTCOME_" + battle.result.to_upper()))


func _append_log(line: String, kind: String = "info") -> void:
	log_lines.append(line)
	log_kinds.append(kind)
	while log_lines.size() > 8:
		log_lines.pop_front()
	while log_kinds.size() > log_lines.size():
		log_kinds.pop_front()


func _select_next(step: int) -> void:
	if battle == null:
		return
	var ids: Array[String] = []
	for u: CqbUnit in battle.units_of(CqbUnit.Side.PLAYER):
		if u.can_act():
			ids.append(u.id)
	if ids.is_empty():
		for u2: CqbUnit in battle.units_of(CqbUnit.Side.PLAYER):
			if not u2.dead:
				ids.append(u2.id)
	if ids.is_empty():
		return
	var i: int = ids.find(selected_id)
	if step == 0:
		if i < 0:
			_select(ids[0])
		return
	if i < 0:
		_select(ids[0])
	else:
		_select(ids[(i + step + ids.size()) % ids.size()])


func _select(id: String) -> void:
	selected_id = id
	var u: CqbUnit = battle.unit(id)
	if u != null:
		cursor = u.cell
	mode = MODE_CURSOR
	refresh()


func _enemy_at(c: Vector2i) -> CqbUnit:
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY and not u.dead and u.cell == c:
			return u
	return null


func _crew_at(c: Vector2i) -> CqbUnit:
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.PLAYER and not u.dead and u.cell == c:
			return u
	return null


func _visible_now() -> Dictionary:
	var out: Dictionary = {}
	if battle == null:
		return out
	for u: CqbUnit in battle.units_of(CqbUnit.Side.PLAYER):
		if u.dead:
			continue
		for c: Vector2i in battle.visible_cells(u.id):
			out[c] = true
	return out


func _reveal() -> void:
	for c: Vector2i in _visible_now():
		seen_cells[c] = true


func _on_cell_hovered(c: Vector2i) -> void:
	if paused or mode == MODE_MENU:
		return
	cursor = c
	refresh()


func _on_cell_clicked(c: Vector2i) -> void:
	if paused or battle == null or battle.over:
		return
	cursor = c
	if mode == MODE_MENU:
		mode = MODE_CURSOR
	_confirm()


func _stick(ev: InputEventJoypadMotion) -> bool:
	var axis: int = ev.axis
	if axis != JOY_AXIS_LEFT_X and axis != JOY_AXIS_LEFT_Y:
		return false
	var v: Vector2 = Vector2(
		Input.get_joy_axis(ev.device, JOY_AXIS_LEFT_X) if ev.device >= 0 else (ev.axis_value if axis == JOY_AXIS_LEFT_X else 0.0),
		Input.get_joy_axis(ev.device, JOY_AXIS_LEFT_Y) if ev.device >= 0 else (ev.axis_value if axis == JOY_AXIS_LEFT_Y else 0.0))
	if ev.device < 0:
		# Injected events: use this sample only.
		v = Vector2(ev.axis_value if axis == JOY_AXIS_LEFT_X else 0.0, ev.axis_value if axis == JOY_AXIS_LEFT_Y else 0.0)
	var dir: Vector2i = Vector2i.ZERO
	if absf(v.x) >= _stick_dead and absf(v.x) >= absf(v.y):
		dir = Vector2i(1 if v.x > 0.0 else -1, 0)
	elif absf(v.y) >= _stick_dead:
		dir = Vector2i(0, 1 if v.y > 0.0 else -1)
	if dir == Vector2i.ZERO:
		_stick_held = Vector2i.ZERO
		return false
	if dir == _stick_held:
		return true
	_stick_held = dir
	_move_cursor(dir)
	return true


func _run_demo() -> void:
	var dest: Vector2i = Vector2i(8, 3)
	var p: Dictionary = battle.preview_move("cap", dest)
	if p.get("ok", false):
		_apply(CqbAction.move("cap", dest))
	_end_turn()
	if battle.over:
		return
	var door: Vector2i = Vector2i(9, 3)
	if CqbVision.distance(battle.unit("cap").cell, door) == 1:
		_apply(CqbAction.door("cap", door, true))
		var step: Vector2i = Vector2i(11, 3)
		var p2: Dictionary = battle.preview_move("cap", step)
		if p2.get("ok", false):
			_apply(CqbAction.move("cap", step))


## Screenshot dressing: the whole deck, open airlocks, and a frozen shot so the retro
## tiles, both facings and the muzzle flash are in frame. Visual only.
func _retro_showcase() -> void:
	if battle == null or _map == null:
		return
	var g: CqbGrid = battle.grid
	for c: Vector2i in g.door_cells():
		g.set_door_open(c, true)
	var all: Dictionary = {}
	for y: int in g.height:
		for x: int in g.width:
			all[Vector2i(x, y)] = true
	seen_cells = all
	refresh()
	_map.seen = all
	_map.visible_now = all
	var board: CqbTopBoard = _map.board() as CqbTopBoard
	if board != null:
		board.sync(all, all, cursor, [] as Array[Vector2i], selected_id)
		board.preview_shot_fx(Vector2i(6, 6), Vector2i(12, 2), true, 0.35)
		var gun: QmCrewSprite = board.unit_sprite("gun")
		if gun != null:
			gun.dir8 = 0
			gun.retro_fire = 8.0
			gun.refresh()
		for foe_id: String in ["syndicate_thug_0", "turgan_bruiser_0"]:
			var foe: QmCrewSprite = board.unit_sprite(foe_id)
			if foe != null:
				foe.dir8 = 4
				foe.refresh()
		var bru: QmCrewSprite = board.unit_sprite("turgan_bruiser_0")
		if bru != null:
			bru.retro_fire = 8.0
			bru.refresh()


## ISO-5 cutaway preview: crew against the closed door and the front sill (positions only).
func _preview_cutaway() -> void:
	var spots: Dictionary = {"cap": Vector2i(8, 3), "gun": Vector2i(6, 6), "doc": Vector2i(7, 1),
			"syndicate_thug_0": Vector2i(12, 2), "turgan_bruiser_0": Vector2i(13, 5)}
	for id: Variant in spots.keys():
		var u: CqbUnit = battle.unit(str(id))
		if u != null:
			u.cell = spots[id]
	seen_cells.clear()
	_reveal()
	cursor = battle.unit("cap").cell


## Sprite-stacking pilot (`--cqb-stack-props`, dev only; with `--cqb-preview`): a turret that turns
## toward the nearest visible hostile plus a crate, two barrels and a console in the airlock.
## Visual only; none of it exists in the sim.
func _preview_stack_props() -> void:
	var b: Variant = _map.board() if _map != null and _map.has_method("board") else null
	if b == null or not b.has_method("add_stack_prop"):
		return
	b.add_stack_prop("turret", Vector2i(2, 6), true)
	b.add_stack_prop("crate", Vector2i(6, 1), false, 1)
	b.add_stack_prop("barrel", Vector2i(7, 1))
	b.add_stack_prop("barrel", Vector2i(8, 2))
	b.add_stack_prop("console", Vector2i(4, 1), false, 4)
	refresh()


## ISO-5 previews: `--cqb-cursor=X,Y` or `--cqb-cursor=enemy` (first seen hostile). Visual only.
## ISO-6 previews: a hostile who gave up, one in restraints, and a crew member mid-reload.
func _preview_poses() -> void:
	var thug: CqbUnit = battle.unit("syndicate_thug_0")
	if thug != null:
		thug.surrendered = true
	var tg: CqbUnit = battle.unit("turgan_bruiser_0")
	if tg != null:
		tg.surrendered = true
		tg.restrained = true
	_reveal()
	refresh()
	var gun: CqbUnit = battle.unit("gun")
	if gun != null and _map.has_method("board") and _map.board() != null:
		_map.board().play_action("gun", {"kind": CqbAction.RELOAD}, {"ok": true}, [] as Array[Vector2i])
		_map.board().set_reload_hold("gun")


## ISO-6 previews: a frozen shot from the captain at the first hostile (hit or miss).
func _preview_fx(hit: bool) -> void:
	var cap: CqbUnit = battle.unit("cap")
	var foe: CqbUnit = null
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY and not u.dead:
			foe = u
			break
	if cap == null or foe == null or not _map.has_method("board") or _map.board() == null:
		return
	_map.board().preview_shot_fx(cap.cell, foe.cell, hit)


## `--cqb-turret-demo`: end the turn so the turret acts for real (T4), then freeze a tracer from it
## to its nearest crew target and put the cursor on it so the shot tooltip shows its bust. Dev only.
func _preview_turret() -> void:
	_end_turn()
	var tur: CqbUnit = null
	for u: CqbUnit in battle.units:
		if u.turret and not u.dead:
			tur = u
			break
	if tur == null:
		return
	var best: CqbUnit = null
	for m: CqbUnit in battle.units_of(CqbUnit.Side.PLAYER):
		if not m.dead and (best == null or CqbVision.distance(tur.cell, m.cell) < CqbVision.distance(tur.cell, best.cell)):
			best = m
	if best != null and _map.has_method("board") and _map.board() != null:
		_map.board().preview_shot_fx(tur.cell, best.cell, true)
		if _map.board().has_method("kick_turret"):
			_map.board().kick_turret(tur.id, true)
	cursor = tur.cell
	refresh()


## `--cqb-turret-wreck` (dev only, with `--cqb-preview --cqb-turret-demo` or on its own): destroy the
## sentry and freeze a death puff on the wreck. Visual only.
func _preview_turret_wreck() -> void:
	if _has_arg("--cqb-turret-demo") == false:
		# Standalone: the same airlock set-up as the firing demo, then wreck it.
		if battle == null:
			return
	var tur: CqbUnit = null
	for u: CqbUnit in battle.units:
		if u.turret and not u.dead:
			tur = u
			break
	if tur == null:
		# Flag used without a turret already in the battle: spawn the demo set first.
		return
	var res: Dictionary = {"ok": true, "dead_units": [] as Array[String]}
	battle._kill(tur, res)
	if _map.has_method("board") and _map.board() != null:
		var b: Variant = _map.board()
		if b.has_method("wreck_puff"):
			var puff: Dictionary = b.wreck_puff(tur.cell)
			puff["t"] = CqbTopBoard.WRECK_PUFF_SEC * 0.75
			puff["frozen"] = true
			b._effects.append(puff)
		b.sync(b.seen, b.visible_now, b.cursor, b.path, b.selected_id)
	cursor = tur.cell
	refresh()


func _apply_cursor_arg(v: String) -> void:
	if v == "" or battle == null:
		return
	if v == "enemy":
		for u: CqbUnit in battle.units:
			if u.side == CqbUnit.Side.ENEMY and not u.dead and is_seen(u.cell):
				cursor = u.cell
				return
		return
	var parts: PackedStringArray = v.split(",")
	if parts.size() == 2:
		var c: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
		if battle.grid.in_bounds(c):
			cursor = c


func _take_screenshot(path: String, scale: int, whole_window: bool) -> void:
	for i: int in 3:
		await get_tree().process_frame
	if _map.has_method("settle"):
		_map.settle()
	await RenderingServer.frame_post_draw
	var img: Image = null
	if whole_window:
		var screen: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if screen != null and not screen.is_empty():
			img = screen.get_region(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	else:
		img = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[cqb] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[cqb] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func play_bot_match(max_turns: int = 40) -> Dictionary:
	if battle == null:
		return {}
	var bot: CqbBot = CqbBot.new(battle)
	var ai: CqbAi = CqbAi.new(battle)
	var n: int = 0
	while not battle.over and n < max_turns:
		var plog: Array[Dictionary] = bot.take_player_turn()
		for e: Dictionary in plog:
			_log_result(str(e["action"].get("unit", selected_id)), e["action"] as Dictionary, e["result"] as Dictionary)
		_reveal()
		if not battle.over:
			var elog: Array[Dictionary] = ai.take_enemy_turn()
			for e2: Dictionary in elog:
				_log_result(str(e2["action"].get("unit", "")), e2["action"] as Dictionary, e2["result"] as Dictionary)
			_reveal()
		if not battle.over:
			_select_next(0)
		n += 1
	refresh()
	return CqbPlay.pack(battle)


func present_result() -> Control:
	if battle != null:
		CqbPlay.pack(battle)
	var r: Control = load(CqbPlay.RESULT).instantiate()
	add_child(r)
	return r


func _maybe_finish() -> void:
	if battle == null or not battle.over:
		return
	CqbPlay.pack(battle)
	if not auto_transition or _arg("--screenshot=") != "":
		return
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().change_scene_to_file(CqbPlay.RESULT)


## SR-10 dev tools (see DevScript, docs/DEV_TOOLS.md): read-only state for agents, plus a few script commands.
func dev_kind() -> String:
	return "cqb"


func dev_settle() -> void:
	if _map != null and _map.has_method("settle"):
		_map.call("settle")


func dev_state() -> Dictionary:
	if battle == null:
		return {"summary": "cqb (no battle)"}
	var units: Array[Dictionary] = []
	for u: CqbUnit in battle.units:
		units.append({"id": u.id, "side": u.side, "cell": [u.cell.x, u.cell.y], "hp": u.hp, "ap": u.ap,
			"dead": u.dead, "downed": u.downed, "seen": is_seen(u.cell)})
	var menu: Array[String] = []
	for it: Dictionary in menu_items():
		menu.append("%s (%s)" % [tr(str(it.get("key", ""))), str(it.get("kind", ""))])
	var hud: Array[String] = []
	for t: String in [_turn.text, _time.text, _side.text, _unit.text, _preview.text, _warning.text, _hint.text]:
		if t != "":
			hud.append(t)
	return {
		"summary": "cqb turn=%d seed=%d side=%d unit=%s cursor=(%d,%d) mode=%s paused=%s over=%s result=%s" % [
			battle.turn, int(battle.setup.get("seed", 0)), battle.side_to_act, selected_id, cursor.x, cursor.y,
			mode, str(paused), str(battle.over), battle.result],
		"turn": battle.turn, "seed": int(battle.setup.get("seed", 0)), "selected_unit": selected_id,
		"cursor": [cursor.x, cursor.y], "mode": mode, "paused": paused, "over": battle.over, "result": battle.result,
		"menu": menu, "units": units, "hud": hud, "log": log_lines.duplicate(), "log_kinds": log_kinds.duplicate(),
		"state": battle.state_dict(),
		# Art-QM-1: which board draws, and where cell (0, 0)'s corner sits in viewport px.
		"board": _board_kind(),
		"board_origin": _board_origin(),
		"board_zoom": _map.zoom_level() if _map != null and _map.has_method("zoom_level") else 1,
		"camera": _camera_state(),
	}


func _board_kind() -> String:
	if _map == null or not _map.has_method("has_board") or not _map.has_board():
		return "placeholder"
	return "iso" if _map.is_iso() else "top"


func _camera_state() -> Dictionary:
	var tb: CqbTopBoard = _map.top_board() if _map != null and _map.has_method("top_board") else null
	if tb == null:
		return {}
	return {"manual": tb.is_manual(), "look": tb._look_left, "fast": tb._fast, "cam": [tb._cam_pos.x, tb._cam_pos.y]}


func _board_origin() -> Array:
	if _map == null or not _map.has_method("board") or _map.board() == null:
		return [0, 0]
	var o: Vector2 = _map.position + (_map.board() as Node2D).position
	return [o.x, o.y]


## "" = ok, else an error. select_unit <id> | cursor <x> <y> | click_cell <x> <y> | demo
func dev_command(cmd: String, args: PackedStringArray) -> String:
	if battle == null:
		return "no battle running"
	match cmd:
		"select_unit":
			if args.size() < 1 or battle.unit(args[0]) == null:
				return "no such unit"
			selected_id = args[0]
			refresh()
			return ""
		"cursor", "click_cell":
			if args.size() < 2:
				return "usage: %s <x> <y>" % cmd
			var c: Vector2i = Vector2i(args[0].to_int(), args[1].to_int())
			if not battle.grid.in_bounds(c):
				return "cell out of bounds"
			if cmd == "cursor":
				cursor = c
				refresh()
			else:
				_on_cell_clicked(c)
			return ""
		"demo":
			_run_demo()
			return ""
		"wheel", "drag":
			return _dev_pointer(cmd, args)
		"zoom":
			if args.size() < 1:
				return "usage: zoom <1|2|3>"
			_map.set_zoom_level(args[0].to_int())
			return ""
		"pankey":
			if args.size() < 1:
				return "usage: pankey <left|right|up|down>"
			var pk: InputEventKey = InputEventKey.new()
			pk.keycode = {"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN}.get(args[0], KEY_NONE)
			pk.shift_pressed = true
			pk.pressed = true
			get_viewport().push_input(pk)
			return ""
		"part_hit":
			# Dev (R3): part_hit <unit> <part> <damage>, lethal, no roll for the hit itself.
			if args.size() < 3 or battle.unit(args[0]) == null:
				return "usage: part_hit <unit> <part> <damage>"
			var hr: Dictionary = {"damage": args[2].to_int(), "nonlethal": false, "part": args[1], "dead_units": [] as Array[String]}
			battle._apply_hit(battle.unit(args[0]), hr)
			refresh()
			return ""
	return "unknown command '%s'" % cmd


## Dev: real mouse events through the viewport. wheel <x> <y> <up|down> | drag <x1> <y1> <x2> <y2>
## (middle button held, moved in a few steps).
func _dev_pointer(cmd: String, args: PackedStringArray) -> String:
	var vp: Viewport = get_viewport()
	if cmd == "wheel":
		if args.size() < 3:
			return "usage: wheel <x> <y> <up|down>"
		var pos: Vector2 = Vector2(args[0].to_float(), args[1].to_float())
		var mv: InputEventMouseMotion = InputEventMouseMotion.new()
		mv.position = pos
		mv.global_position = pos
		vp.push_input(mv, true)
		var wb: InputEventMouseButton = InputEventMouseButton.new()
		wb.position = pos
		wb.global_position = pos
		wb.button_index = MOUSE_BUTTON_WHEEL_UP if args[2] == "up" else MOUSE_BUTTON_WHEEL_DOWN
		wb.pressed = true
		vp.push_input(wb, true)
		var wr: InputEventMouseButton = wb.duplicate() as InputEventMouseButton  # a real wheel releases at once
		wr.pressed = false
		vp.push_input(wr, true)
		return ""
	if args.size() < 4:
		return "usage: drag <x1> <y1> <x2> <y2>"
	var a: Vector2 = Vector2(args[0].to_float(), args[1].to_float())
	var b: Vector2 = Vector2(args[2].to_float(), args[3].to_float())
	var m0: InputEventMouseMotion = InputEventMouseMotion.new()
	m0.position = a
	m0.global_position = a
	vp.push_input(m0, true)
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.position = a
	down.global_position = a
	down.button_index = MOUSE_BUTTON_MIDDLE
	down.pressed = true
	vp.push_input(down, true)
	var last: Vector2 = a
	for i: int in range(1, 5):
		var p: Vector2 = a.lerp(b, float(i) / 4.0)
		var m: InputEventMouseMotion = InputEventMouseMotion.new()
		m.position = p
		m.global_position = p
		m.relative = p - last
		m.button_mask = MOUSE_BUTTON_MASK_MIDDLE
		vp.push_input(m, true)
		last = p
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.position = b
	up.global_position = b
	up.button_index = MOUSE_BUTTON_MIDDLE
	up.pressed = false
	vp.push_input(up, true)
	return ""


func _arg(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _has_arg(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args()


func _layout_playable_art() -> void:
	if _art_laid_out:
		return
	_art_laid_out = true
	# Map fills the 640×360 screen; the old text HUD stays in the tree (tests read it)
	# but is hidden under the A-04 overlay.
	if _map.get_parent() != self:
		_map.reparent(self)
		var bg: Node = get_node_or_null("Bg")
		if bg != null:
			move_child(_map, bg.get_index() + 1)
		else:
			move_child(_map, 0)
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.offset_left = 0.0
	_map.offset_top = 0.0
	_map.offset_right = 0.0
	_map.offset_bottom = 0.0
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	if _margin != null:
		_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_margin.visible = false
	# Keep label/button text updates for tests; they stay in the hidden margin.
	_build_a04_hud()


func _build_a04_hud() -> void:
	if _hud != null:
		return
	_hud = CanvasLayer.new()
	_hud.layer = 5
	_hud.name = "A04Hud"
	add_child(_hud)
	_top_bar = CqbTopBar.new()
	_top_bar.position = Vector2(4, 3)
	_top_bar.size = Vector2(632, 17)
	_hud.add_child(_top_bar)
	_unit_panel = CqbUnitPanel.new()
	_unit_panel.position = Vector2(4, 360 - CqbUnitPanel.H - 4)
	_hud.add_child(_unit_panel)
	_action_bar = CqbActionBar.new()
	_hud.add_child(_action_bar)
	_tooltip = CqbShotTooltip.new()
	_hud.add_child(_tooltip)
	_log_panel = CqbLogPanel.new()
	_log_panel.position = Vector2(500, 24)
	_log_panel.size = Vector2(136, 120)
	_hud.add_child(_log_panel)
	_next_hud_btn = CqbHudButton.new()
	_next_hud_btn.setup("CQB_NEXT_UNIT", "E", "", CqbHudStyle.CYAN, Vector2(88, 18))
	_next_hud_btn.position = Vector2(500, 148)
	_next_hud_btn.pressed.connect(func() -> void: handle_action("cqb_next_unit"))
	_hud.add_child(_next_hud_btn)
	_end_hud_btn = CqbHudButton.new()
	_end_hud_btn.setup("CQB_END_TURN", "T", "", CqbHudStyle.AMBER, Vector2(88, 22))
	_end_hud_btn.position = Vector2(500, 170)
	_end_hud_btn.pressed.connect(func() -> void: handle_action("cqb_end_turn"))
	_hud.add_child(_end_hud_btn)
	# Art-QM-8: the thin green HUD goes with the top-down board; the iso fallback keeps ISO-6.
	_iso_hud = CqbIsoHud.new() if _map.is_iso() else CqbThinHud.new()
	_iso_hud.screen = self
	_iso_hud.visible = false
	_hud.add_child(_iso_hud)


func _refresh_a04_hud() -> void:
	if _hud == null or battle == null:
		return
	var u: CqbUnit = selected()
	var secs: float = float((battle.turn - 1) * float(battle.rules["time"]["ship_seconds_per_cqb_turn"]))
	_top_bar.set_state(battle.turn, battle.side_to_act == CqbUnit.Side.PLAYER and not battle.over, secs, 0)
	if u != null and _reg != null:
		var stances: Array = []
		for sid: String in ["stealth", "normal", "sprint"]:
			var defn: Dictionary = battle.stance_def(sid)
			stances.append({"id": sid, "name_key": str(defn.get("name_key", "CQB_STANCE_" + sid.to_upper()))})
		var max_ap: int = 3
		if battle.rules.get("unit", {}) is Dictionary:
			max_ap = int((battle.rules["unit"] as Dictionary).get("ap", 3))
		_unit_panel.bind(u, unit_name(u), battle.weapon_def(u), stances, max_ap)
		var move: Dictionary = path_preview()
		if move.get("ok", false):
			_unit_panel.set_preview_ap(int(move.get("ap_cost", 0)))
		else:
			_unit_panel.set_preview_ap(0)
	var items: Array[Dictionary] = _a04_action_items()
	var hi: int = menu_index if mode == MODE_MENU else 0
	_action_bar.set_items(items, hi)
	_action_bar.position = Vector2(4 + CqbUnitPanel.W + 6, 360 - _action_bar.size.y - 4)
	var shot: Dictionary = shot_preview_at_cursor()
	if shot.get("ok", false) and mode != MODE_MENU:
		_tooltip.show_preview(shot, int(shot.get("ap_cost", 0)), bool(shot.get("capture_warning", false)))
		_tooltip.visible = true
		_place_tooltip()
	else:
		_tooltip.visible = false
	if _log_panel.lines.size() != log_lines.size():
		_log_panel.clear()
		for line: String in log_lines:
			_log_panel.add_line(line, "info")
	_apply_hud_mode()


## ISO-6: the iso board gets the iso HUD; top-down and the placeholder keep the A-04 HUD.
func _apply_hud_mode() -> void:
	if _iso_hud == null:
		return
	var iso_on: bool = uses_iso_hud()
	for w: CanvasItem in [_top_bar, _unit_panel, _action_bar, _log_panel, _next_hud_btn, _end_hud_btn]:
		if w != null:
			w.visible = not iso_on
	if iso_on and _tooltip != null:
		_tooltip.visible = false
	_iso_hud.visible = iso_on
	if iso_on:
		_iso_hud.queue_redraw()


func uses_iso_hud() -> bool:
	return _map != null and _map.has_board()


func iso_hud() -> CqbIsoHud:
	return _iso_hud


## A cell's centre in screen space (the map control fills the screen at the origin).
func cell_anchor(c: Vector2i) -> Vector2:
	return _map.position + _map.cell_to_view(c)


## ISO-6 HUD clicks: the same paths the keys use.
func hud_command(h: String) -> void:
	if battle == null:
		return
	if h.begins_with("action:"):
		var items: Array[Dictionary] = _menu_items()
		var i: int = h.substr(7).to_int()
		if i >= 0 and i < items.size() and not paused and not battle.over:
			mode = MODE_MENU
			menu_index = i
			_confirm()
	elif h.begins_with("unit:"):
		var u: CqbUnit = battle.unit(h.substr(5))
		if u != null and not u.dead:
			_select(u.id)
	elif h.begins_with("stance:"):
		handle_action("cqb_stance_" + h.substr(7))
	elif h == "next":
		handle_action("cqb_next_unit")
	elif h == "end":
		handle_action("cqb_end_turn")


func _a04_action_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var i: int = 1
	for item: Dictionary in _menu_items():
		out.append({
			"id": str(item.get("kind", "")),
			"label_key": str(item.get("key", "")),
			"ap": int(item.get("ap", 1)),
			"hotkey": str(i),
			"enabled": true,
		})
		i += 1
	return out


func _place_tooltip() -> void:
	if _tooltip == null or not _tooltip.visible:
		return
	var cell_center: Vector2 = _map.cell_to_view(cursor)
	var pos: Vector2 = cell_center + Vector2(18, -36)
	if _map.has_board():
		pos = cell_center + Vector2(26, -44)  # ISO-5: clear of the target's body and line of fire
	pos.x = clampf(pos.x, 8.0, 640.0 - _tooltip.size.x - 140.0)
	pos.y = clampf(pos.y, 24.0, 360.0 - CqbUnitPanel.H - 8.0 - _tooltip.size.y)
	_tooltip.position = pos
