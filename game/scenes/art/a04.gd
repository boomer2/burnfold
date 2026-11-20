extends "res://game/scenes/art/a03.gd"
## Art-04 CQB HUD, first slice, over the A-03c warship room (not wired to boot or the playable
## CQB screen; that swap is A-09). Flat pixel UI, Fusion Pixel 12px.
##   godot --path . res://game/scenes/art/a04.tscn -- --hud=attack|move  --screenshot=/abs.png
##   --screenshot-scale=N  --zoom=1|0.5
## Keys: arrows move the cursor, 1-5 pick an action, Tab cycles crew, Q/E change stance
## (refused once the unit acted this turn, per cqb_rules stances.change_only_at_turn_start).

const ROOM_ORIGIN: Vector2 = Vector2(48, 120)
const ROOM_CELLS: Vector2i = Vector2i(14, 7)
const HUD_SHIFT_Y: float = -34.0   # lift the room so the bottom HUD covers less of it at 1x

var hud: CanvasLayer
var cursor: CqbCellCursor
var path: CqbPathPreview
var unit_panel: CqbUnitPanel
var action_bar: CqbActionBar
var tooltip: CqbShotTooltip
var top_bar: CqbTopBar
var markers: Array[CqbUnitMarker] = []
var crew: Array[CqbUnit] = []
var crew_sprites: Array[CharacterSprite] = []
var hostile_cells: Dictionary = {}   # Vector2i -> {"kind", "cover"}
var selected_i: int = 0
var cursor_cell: Vector2i = Vector2i(10, 3)
var hud_mode: String = "attack"
var action_i: int = 0

var _stances: Array = []
var _weapon: Dictionary = {}


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.90, 0.92, 0.95)
	add_child(dim)


func _build_diorama() -> void:
	super._build_diorama()
	_load_rules()
	_snap_units_to_cells()
	hud_mode = _arg("--hud=") if _arg("--hud=") != "" else "attack"
	# Crew: the two firers' west one, the reloader, the sentry and the hidden one.
	# Hostiles (markers only; enemy sprites come later): the east firer and the walker.
	var crew_nodes: Array[CharacterSprite] = [_firers[0], _reloader, _hidden]
	for n: CharacterSprite in _units:
		if not (n in crew_nodes) and n != _firers[1] and n != _walker and n != _downed:
			crew_nodes.append(n)   # the idle sentry
	for i: int in crew_nodes.size():
		var u: CqbUnit = CqbUnit.new()
		u.id = "crew_%d" % (i + 1)
		u.weapon = str(_weapon.get("id", "carbine"))
		u.max_hp = 10
		u.hp = [8, 10, 6, 10][i % 4]
		u.stance = "normal"
		u.ap = 3
		u.ammo = [14, 20, 3, 20][i % 4]
		u.cell = cell_of(crew_nodes[i].position)
		crew.append(u)
		crew_sprites.append(crew_nodes[i])
	crew[0].injuries = [
		{"part": "left_arm", "type": "bleed", "stabilized": false},
		{"part": "right_leg", "type": "fracture", "stabilized": true},
	]
	hostile_cells[cell_of(_firers[1].position)] = {"kind": CqbUnitMarker.Kind.HOSTILE, "cover": true}
	hostile_cells[cell_of(_walker.position)] = {"kind": CqbUnitMarker.Kind.TARGET, "cover": false}
	for i: int in crew_sprites.size():
		markers.append(_marker(crew_sprites[i], CqbUnitMarker.Kind.CREW))
	_marker(_firers[1], CqbUnitMarker.Kind.HOSTILE)
	_marker(_walker, CqbUnitMarker.Kind.TARGET)
	# Downed trooper: no marker, its distress lamp + ring already mark it.

	path = CqbPathPreview.new()
	path.origin = ROOM_ORIGIN
	path.z_index = 2
	_world.add_child(path)
	cursor = CqbCellCursor.new()
	cursor.z_index = 2
	_world.add_child(cursor)
	_build_hud()
	if hud_mode == "move":
		cursor_cell = Vector2i(11, 6)
	_world.position.y += HUD_SHIFT_Y
	_refresh()


## The A-03 diorama places troopers freely; the HUD needs them on cells. Feet sit FEET_DY
## below the cell centre (the camera looks down at an angle, so the body rises into the cell).
const FEET_DY: float = 8.0


func _snap_units_to_cells() -> void:
	for u: CharacterSprite in _units:
		if u == _downed:
			continue
		u.position = cell_center(cell_of(u.position)) + Vector2(0, FEET_DY)
	for i: int in mini(_firers.size(), _flashes.size()):
		_flashes[i].position = _firers[i].position + _firers[i].muzzle_offset()


func _apply_zoom(z: float) -> void:
	super._apply_zoom(z)
	if z > 0.0 and not is_equal_approx(z, 1.0):
		_world.position.y += HUD_SHIFT_Y * 0.5


func _load_rules() -> void:
	var rules: Variant = _read_json("res://data/cqb_rules.json")
	if rules is Dictionary:
		_stances = ((rules as Dictionary)["stances"] as Dictionary)["items"] as Array
	var weapons: Variant = _read_json("res://data/cqb_weapons.json")
	if weapons is Dictionary:
		for w: Dictionary in (weapons as Dictionary)["items"]:
			if str(w["id"]) == "carbine":
				_weapon = w


static func _read_json(p: String) -> Variant:
	var f: FileAccess = FileAccess.open(p, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


func stance_def(id: String) -> Dictionary:
	for s: Dictionary in _stances:
		if str(s["id"]) == id:
			return s
	return {}


func cell_of(world_pos: Vector2) -> Vector2i:
	var c: Vector2 = ((world_pos - ROOM_ORIGIN) / float(TILE)).floor()
	return Vector2i(clampi(int(c.x), 0, ROOM_CELLS.x - 1), clampi(int(c.y), 0, ROOM_CELLS.y - 1))


func cell_center(c: Vector2i) -> Vector2:
	return ROOM_ORIGIN + (Vector2(c) + Vector2(0.5, 0.5)) * float(TILE)


func _marker(spr: CharacterSprite, kind: int) -> CqbUnitMarker:
	var m: CqbUnitMarker = CqbUnitMarker.new()
	m.setup(kind)
	m.position = spr.position
	m.z_index = 3
	_world.add_child(m)
	return m


func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	top_bar = CqbTopBar.new()
	top_bar.position = Vector2(4, 3)
	top_bar.size = Vector2(632, 17)
	top_bar.set_state(4, true, 8.0, 2)
	hud.add_child(top_bar)
	unit_panel = CqbUnitPanel.new()
	unit_panel.position = Vector2(4, 360 - CqbUnitPanel.H - 4)
	hud.add_child(unit_panel)
	action_bar = CqbActionBar.new()
	hud.add_child(action_bar)
	tooltip = CqbShotTooltip.new()
	hud.add_child(tooltip)
	var title: Label = _label(Vector2(8, 22), "UI_A04_TITLE")
	title.modulate = Color(0.3, 0.85, 0.9)
	hud.add_child(title)


func selected_unit() -> CqbUnit:
	return crew[selected_i]


func action_items() -> Array[Dictionary]:
	var u: CqbUnit = selected_unit()
	var shoot_ap: int = int(_weapon.get("ap_cost", 2))
	var mag: int = int(_weapon.get("mag", 20))
	var adjacent_hostile: bool = false
	for c: Vector2i in hostile_cells:
		if maxi(absi(c.x - u.cell.x), absi(c.y - u.cell.y)) <= 1:
			adjacent_hostile = true
	var items: Array[Dictionary] = [
		{"id": "shoot", "label_key": "CQB_ACTION_SHOOT", "ap": shoot_ap, "hotkey": "1",
			"enabled": u.ap >= shoot_ap and u.ammo > 0},
		{"id": "reload", "label_key": "CQB_ACTION_RELOAD", "ap": 1, "hotkey": "2",
			"enabled": u.ap >= 1 and u.ammo < mag},
		{"id": "restrain", "label_key": "CQB_ACTION_RESTRAIN", "ap": 2, "hotkey": "3",
			"enabled": u.ap >= 2 and adjacent_hostile},
		{"id": "first_aid", "label_key": "CQB_ACTION_FIRST_AID", "ap": 1, "hotkey": "4",
			"enabled": u.ap >= 1 and CqbInjuries.has_untreated(u.injuries)},
		{"id": "door", "label_key": "CQB_ACTION_DOOR_OPEN", "ap": 1, "hotkey": "5", "enabled": false},
	]
	return items


## Same shape as CqbBattle.shot_preview (pct + parts rows). Demo numbers: the real values come
## from the sim when the HUD is wired to the playable screen (A-09).
func shot_preview(from: Vector2i, to: Vector2i, cover: bool) -> Dictionary:
	var dist: int = maxi(absi(to.x - from.x), absi(to.y - from.y))
	var base: int = int(_weapon.get("accuracy_pct", 75))
	var opt: int = int(_weapon.get("optimal_range", 6))
	var rng: int = -5 * maxi(0, dist - opt)
	var cov: int = -25 if cover else 0
	var st: int = int(stance_def(selected_unit().stance).get("accuracy_pct", 0))
	var inj: int = 0
	for inj_d: Dictionary in selected_unit().injuries:
		if str(inj_d["part"]).ends_with("arm"):
			inj = -15
	var pct: int = clampi(base + rng + cov + st + inj, 5, 95)
	return {"ok": true, "pct": pct, "parts": [["CQB_HIT_WEAPON", base], ["CQB_HIT_RANGE", rng],
			["CQB_HIT_COVER", cov], ["CQB_HIT_STANCE", st], ["CQB_HIT_INJURY", inj]]}


func _refresh() -> void:
	var u: CqbUnit = selected_unit()
	var sdef: Dictionary = stance_def(u.stance)
	var max_ap: int = int(sdef.get("ap_per_turn", 3))
	unit_panel.bind(u, "%s %d" % [tr("CQB_ROLE_CREW"), selected_i + 1], _weapon, _stances, max_ap)
	for i: int in markers.size():
		markers[i].setup(CqbUnitMarker.Kind.CREW, i == selected_i)
	cursor.position = cell_center(cursor_cell)
	var hostile: bool = hostile_cells.has(cursor_cell)
	var items: Array[Dictionary] = action_items()
	tooltip.visible = false
	path.set_path(u.cell, [] as Array[Vector2i], 1, u.ap)
	unit_panel.set_preview_ap(0)
	if hostile:
		cursor.set_mode(CqbCellCursor.Mode.ATTACK if bool(items[0]["enabled"]) else CqbCellCursor.Mode.INVALID)
		var info: Dictionary = hostile_cells[cursor_cell]
		var shot: Dictionary = shot_preview(u.cell, cursor_cell, bool(info["cover"]))
		var warn: bool = int(info["kind"]) == CqbUnitMarker.Kind.TARGET
		tooltip.show_preview(shot, int(items[0]["ap"]), warn)
		tooltip.visible = true
		_place_tooltip()
		unit_panel.set_preview_ap(int(items[0]["ap"]))
		action_i = 0
	elif cursor_cell == u.cell:
		cursor.set_mode(CqbCellCursor.Mode.INTERACT)
	else:
		var cells: Array[Vector2i] = CqbPathPreview.line_cells(u.cell, cursor_cell)
		var per_ap: int = int(sdef.get("cells_per_ap", 2))
		path.set_path(u.cell, cells, per_ap, u.ap)
		cursor.set_mode(CqbCellCursor.Mode.MOVE if path.reachable() == cells.size() else CqbCellCursor.Mode.INVALID)
		unit_panel.set_preview_ap(mini(u.ap, path.ap_cost()))
	action_bar.set_items(items, action_i)
	action_bar.position = Vector2(4 + CqbUnitPanel.W + 6, 360 - action_bar.size.y - 4)


func _place_tooltip() -> void:
	var p: Vector2 = _world.get_global_transform() * (cell_center(cursor_cell) + Vector2(20, -40))
	p.x = clampf(p.x, 4.0, 640.0 - tooltip.size.x - 4.0)
	p.y = clampf(p.y, 24.0, 360.0 - CqbUnitPanel.H - 8.0 - tooltip.size.y)
	tooltip.position = p.floor()


func change_stance(step: int) -> bool:
	var u: CqbUnit = selected_unit()
	if u.acted_this_turn:
		return false
	var ids: Array[String] = []
	for s: Dictionary in _stances:
		ids.append(str(s["id"]))
	var i: int = clampi(ids.find(u.stance) + step, 0, ids.size() - 1)
	if ids[i] == u.stance:
		return false
	u.stance = ids[i]
	u.ap = int(stance_def(u.stance).get("ap_per_turn", 3))
	_refresh()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var k: int = (event as InputEventKey).keycode
	var d: Vector2i = Vector2i.ZERO
	match k:
		KEY_LEFT: d = Vector2i.LEFT
		KEY_RIGHT: d = Vector2i.RIGHT
		KEY_UP: d = Vector2i.UP
		KEY_DOWN: d = Vector2i.DOWN
		KEY_TAB:
			selected_i = (selected_i + 1) % crew.size()
			cursor_cell = selected_unit().cell
		KEY_Q: change_stance(-1)
		KEY_E: change_stance(1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			action_i = k - KEY_1
	if d != Vector2i.ZERO:
		cursor_cell = Vector2i(clampi(cursor_cell.x + d.x, 0, ROOM_CELLS.x - 1), clampi(cursor_cell.y + d.y, 0, ROOM_CELLS.y - 1))
	_refresh()
	get_viewport().set_input_as_handled()
