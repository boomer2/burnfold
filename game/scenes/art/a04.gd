extends "res://game/scenes/art/a03.gd"
## Art-04 CQB HUD, first slice, over the A-03c warship room (not wired to boot or the playable
## CQB screen; that swap is A-09). Flat pixel UI, Fusion Pixel 12px.
##   godot --path . res://game/scenes/art/a04.tscn -- --hud=attack|move  --screenshot=/abs.png
##   --screenshot-scale=N  --zoom=1|0.5
##   A-04b: --locale=en|ko|ja|zh_Hans  --alarm=0..3  --wheel=open  --hover=x,y (screen px)
## Input follows the project InputMap (same as the playable CQB screen): cursor = arrows/WASD/
## d-pad, confirm = Enter/J/A, cancel = Esc/K/B, action wheel = Tab/I/Y, next/prev unit = E/Q
## RB/LB, end turn = Space/T/Back. Number keys 1-5 pick action-bar slots; stance changes from the
## unit panel chips (mouse) or the pad stance buttons, refused once the unit acted this turn.
## Mouse: hover moves the cursor and lights slots / buttons / kit; left click selects crew,
## targets, slots, chips and buttons; clicking the cursor cell again confirms.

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

# A-04b
const RIGHT_X: float = 500.0      # right HUD column (the room ends at x 496 at 1x)
const RIGHT_W: float = 136.0
const BUTTON_W: float = 96.0      # End turn / Next sit right of the action bar, bottom-right
var portrait: CqbPortrait
var log_panel: CqbLogPanel
var inventory: CqbInventoryGrid
var next_button: CqbHudButton
var end_button: CqbHudButton
var wheel: CqbActionWheel
var alarm_fx: CqbAlarmOverlay
var cursor_ghost: CqbCellCursor
var turn: int = 4
var alarm_level: int = 2
var kits: Array = []
var _last_cursor: Vector2i = Vector2i(-1, -1)   # per crew: Array[Dictionary] {id, label_key, count}


func _build_ui() -> void:
	var locale_arg: String = _arg("--locale=")
	if locale_arg != "" and get_node_or_null("/root/L10n") != null:
		get_node("/root/L10n").set_locale(locale_arg, false)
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
	# A-07: hostiles use their own sheets instead of the EVA trooper + amber marker only.
	_rebind_hostile(_firers[1], "station_guard", 270.0, "fire")
	_rebind_hostile(_walker, "bounty_target_c", 0.0, "walk")
	if _flashes.size() >= 2:
		_flashes[1].position = _firers[1].position + _firers[1].muzzle_offset()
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

	# A-04b: the cursor and path are floor decals. Floor stacks drop to z -1; path and cursor
	# sit at z 0 inside the y-sorted world, so walls, cover and troopers in front of the cell
	# hide them (A-04 drew them at z 2, over the walls). A faint ghost cursor at z 3 keeps the
	# cell findable when a wall covers it.
	_world.z_index = 2   # keep the lowered floor (relative z -1) above the backdrop ColorRect
	for n: Node in _world.get_children():
		if n is StackSprite and (n as StackSprite).sheet_id.begins_with("floor_"):
			(n as StackSprite).z_index = -1
	path = CqbPathPreview.new()
	path.origin = ROOM_ORIGIN
	path.z_index = 0
	_world.add_child(path)
	cursor = CqbCellCursor.new()
	cursor.z_index = 0
	_world.add_child(cursor)
	cursor_ghost = CqbCellCursor.new()
	cursor_ghost.z_index = 3
	cursor_ghost.modulate = Color(1, 1, 1, 0.3)
	_world.add_child(cursor_ghost)
	_build_kits()
	_build_hud()
	if hud_mode == "move":
		cursor_cell = Vector2i(11, 6)
	var cur: String = _arg("--cursor=")
	if cur != "" and cur.split(",").size() == 2:
		cursor_cell = Vector2i(cur.split(",")[0].to_int(), cur.split(",")[1].to_int())
	_world.position.y += HUD_SHIFT_Y
	_seed_log()
	_refresh()
	if _arg("--wheel=") == "open":
		open_wheel()
	var hv: String = _arg("--hover=")
	if hv != "":
		var parts: PackedStringArray = hv.split(",")
		if parts.size() == 2:
			hover_at(Vector2(parts[0].to_float(), parts[1].to_float()))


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
		# A-04b: re-place screen-space widgets (tooltip, wheel) for the new world transform;
		# A-04 placed them once at 1x, which left the 0.5x tooltip offset from its target.
		if tooltip != null:
			_refresh()
			if wheel.is_open:
				open_wheel()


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


func _rebind_hostile(spr: CharacterSprite, sheet: String, yaw: float, anim: String) -> void:
	spr.setup(sheet, true)
	spr.light_mask = UNIT_LIGHT_LAYER
	spr.set_facing_yaw(yaw)
	spr.play(anim, true)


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
	var title: Label = _label(Vector2(8, 22), "UI_A04B_TITLE")
	title.modulate = Color(0.3, 0.85, 0.9)
	hud.add_child(title)
	# A-04b widgets
	alarm_level = clampi(_arg("--alarm=").to_int() if _arg("--alarm=") != "" else 2, 0, 3)
	top_bar.set_state(turn, true, 8.0, alarm_level)
	alarm_fx = CqbAlarmOverlay.new()
	alarm_fx.position = Vector2.ZERO
	alarm_fx.size = Vector2(640, 360)
	alarm_fx.top_y = 21.0
	alarm_fx.set_level(alarm_level)
	hud.add_child(alarm_fx)
	hud.move_child(alarm_fx, 0)   # under every panel
	portrait = CqbPortrait.new()
	portrait.position = Vector2(4, 360 - CqbUnitPanel.H - 4 - 4 - CqbPortrait.H)
	hud.add_child(portrait)
	log_panel = CqbLogPanel.new()
	log_panel.position = Vector2(RIGHT_X, 40)
	log_panel.size = Vector2(RIGHT_W, 130)
	hud.add_child(log_panel)
	inventory = CqbInventoryGrid.new()
	inventory.size = Vector2(RIGHT_W, CqbInventoryGrid.preferred_size().y)
	inventory.position = Vector2(RIGHT_X, 174)
	hud.add_child(inventory)
	next_button = CqbHudButton.new()
	next_button.setup("CQB_NEXT_UNIT", "E", "", CqbHudStyle.CYAN, Vector2(BUTTON_W, 18))
	next_button.pressed.connect(func() -> void: next_unit(1))
	hud.add_child(next_button)
	end_button = CqbHudButton.new()
	end_button.setup("CQB_END_TURN", "T", "", CqbHudStyle.AMBER, Vector2(BUTTON_W, 22))
	end_button.pressed.connect(end_turn)
	hud.add_child(end_button)
	wheel = CqbActionWheel.new()
	wheel.position = Vector2.ZERO
	wheel.size = Vector2(640, 360)
	hud.add_child(wheel)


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
		if cursor_cell != _last_cursor:
			action_i = 0   # moving onto a hostile arms Shoot; a picked action survives refreshes
	elif cursor_cell == u.cell:
		cursor.set_mode(CqbCellCursor.Mode.INTERACT)
	else:
		var cells: Array[Vector2i] = CqbPathPreview.line_cells(u.cell, cursor_cell)
		var per_ap: int = int(sdef.get("cells_per_ap", 2))
		path.set_path(u.cell, cells, per_ap, u.ap)
		cursor.set_mode(CqbCellCursor.Mode.MOVE if path.reachable() == cells.size() else CqbCellCursor.Mode.INVALID)
		unit_panel.set_preview_ap(mini(u.ap, path.ap_cost()))
	_last_cursor = cursor_cell
	action_bar.set_items(items, action_i)
	action_bar.position = Vector2(4 + CqbUnitPanel.W + 6, 360 - action_bar.size.y - 4)
	if end_button != null:
		end_button.position = Vector2(640 - 4 - BUTTON_W, 360 - 4 - end_button.size.y)
		next_button.position = Vector2(end_button.position.x, end_button.position.y - 2 - next_button.size.y)
	cursor_ghost.position = cursor.position
	cursor_ghost.set_mode(cursor.mode)
	if portrait != null:
		portrait.bind(u, selected_i + 1)
		inventory.set_items(kits[selected_i] as Array[Dictionary])
		top_bar.set_state(turn, true, 8.0, alarm_level)
		alarm_fx.set_level(alarm_level)
		if wheel.is_open:
			wheel.items = items
			wheel.queue_redraw()
			tooltip.visible = false   # the wheel owns the screen while open


## Screen position of a cell centre (HUD space, 640x360).
func screen_of_cell(c: Vector2i) -> Vector2:
	return _world.get_global_transform() * cell_center(c)


## Screen position -> room cell, or (-1, -1) outside the room.
func cell_at_screen(p: Vector2) -> Vector2i:
	var w: Vector2 = _world.get_global_transform().affine_inverse() * p
	var c: Vector2 = ((w - ROOM_ORIGIN) / float(TILE)).floor()
	if c.x < 0 or c.y < 0 or c.x >= ROOM_CELLS.x or c.y >= ROOM_CELLS.y:
		return Vector2i(-1, -1)
	return Vector2i(int(c.x), int(c.y))


## A-04b: the tooltip is placed in screen pixels beside the cursor's on-screen cell, so it
## keeps the same gap at 0.5x (A-04 offset the anchor in world units, which halved the gap
## and put the box on top of the target). Flips left if the room's right edge is in the way.
const TOOLTIP_GAP: float = 6.0


func _place_tooltip() -> void:
	var z: float = _world.get_global_transform().get_scale().x
	var half: float = float(TILE) * z * 0.5
	var sc: Vector2 = screen_of_cell(cursor_cell)
	var right_limit: float = RIGHT_X - 4.0
	var x: float = sc.x + half + TOOLTIP_GAP
	if x + tooltip.size.x > right_limit:
		x = sc.x - half - TOOLTIP_GAP - tooltip.size.x
	var y: float = sc.y - half - 8.0 * z - tooltip.size.y * 0.5
	x = clampf(x, 4.0, right_limit - tooltip.size.x)
	y = clampf(y, 24.0, 360.0 - CqbUnitPanel.H - 8.0 - tooltip.size.y)
	tooltip.position = Vector2(x, y).floor()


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


func crew_name(i: int) -> String:
	return "%s %d" % [tr("CQB_ROLE_CREW"), i + 1]


func _build_kits() -> void:
	var base: Array = [
		[["mag", "CQB_ITEM_MAG", 3], ["medkit", "CQB_ITEM_MEDKIT", 1], ["frag", "CQB_ITEM_FRAG", 2],
			["breach", "CQB_ITEM_BREACH", 1], ["cuffs", "CQB_ITEM_CUFFS", 2], ["sealant", "CQB_ITEM_SEALANT", 1]],
		[["mag", "CQB_ITEM_MAG", 4], ["flare", "CQB_ITEM_FLARE", 2], ["cuffs", "CQB_ITEM_CUFFS", 1]],
		[["mag", "CQB_ITEM_MAG", 1], ["medkit", "CQB_ITEM_MEDKIT", 2], ["sealant", "CQB_ITEM_SEALANT", 2]],
		[["mag", "CQB_ITEM_MAG", 3], ["frag", "CQB_ITEM_FRAG", 1]],
	]
	kits.clear()
	for i: int in crew.size():
		var list: Array[Dictionary] = []
		for row: Array in base[i % base.size()]:
			list.append({"id": row[0], "label_key": row[1], "count": row[2]})
		kits.append(list)


func _seed_log() -> void:
	var guard: String = tr("CQB_ENEMY_GUARD_NAME")
	log_panel.add_line(tr("CQB_LOG_END_TURN"), "turn")
	log_panel.add_line(Localization.format(tr("CQB_LOG_MOVE"), {"name": crew_name(1)}), "move")
	log_panel.add_line(Localization.format(tr("CQB_LOG_SHOT_MISS"), {"name": crew_name(2), "target": guard}), "miss")
	log_panel.add_line(Localization.format(tr("CQB_LOG_ALARM"), {"count": alarm_level}), "alarm")
	log_panel.add_line(Localization.format(tr("CQB_LOG_SHOT_HIT"), {"name": crew_name(0), "target": guard, "damage": 3}), "hit")


# ------------------------------------------------------------------ A-04b actions
func next_unit(step: int) -> void:
	selected_i = posmod(selected_i + step, crew.size())
	cursor_cell = selected_unit().cell
	_refresh()


func end_turn() -> void:
	log_panel.add_line(tr("CQB_LOG_END_TURN"), "turn")
	turn += 1
	for u: CqbUnit in crew:
		u.ap = int(stance_def(u.stance).get("ap_per_turn", 3))
		u.acted_this_turn = false
	close_wheel()
	_refresh()


func open_wheel() -> void:
	var u: CqbUnit = selected_unit()
	wheel.selected = action_i
	wheel.open(action_items(), screen_of_cell(u.cell) + Vector2(0, -12))
	_refresh()


func close_wheel() -> void:
	if wheel != null:
		wheel.close()


## Pick an action (wheel A, bar click, number key). Immediate actions run now; Shoot arms the
## attack cursor and jumps it to the nearest hostile when the cursor is not on one.
func pick_action(i: int) -> bool:
	var items: Array[Dictionary] = action_items()
	if i < 0 or i >= items.size():
		return false
	action_i = i
	var it: Dictionary = items[i]
	if not bool(it["enabled"]):
		_refresh()
		return false
	match str(it["id"]):
		"shoot":
			if not hostile_cells.has(cursor_cell):
				var best: Vector2i = cursor_cell
				var bd: int = 1 << 20
				for c: Vector2i in hostile_cells:
					var d: int = maxi(absi(c.x - selected_unit().cell.x), absi(c.y - selected_unit().cell.y))
					if d < bd:
						bd = d
						best = c
				cursor_cell = best
		"reload":
			var u: CqbUnit = selected_unit()
			u.ammo = int(_weapon.get("mag", 20))
			u.ap -= int(it["ap"])
			u.acted_this_turn = true
			log_panel.add_line(Localization.format(tr("CQB_LOG_RELOAD"), {"name": crew_name(selected_i)}), "info")
		"first_aid":
			var u2: CqbUnit = selected_unit()
			for inj: Dictionary in u2.injuries:
				inj["stabilized"] = true
			u2.ap -= int(it["ap"])
			u2.acted_this_turn = true
			log_panel.add_line(Localization.format(tr("CQB_LOG_FIRST_AID"), {"name": crew_name(selected_i)}), "aid")
	_refresh()
	return true


## Confirm on the cursor cell: shoot a hostile, or walk the previewed path (demo numbers).
func confirm() -> bool:
	var u: CqbUnit = selected_unit()
	var items: Array[Dictionary] = action_items()
	if hostile_cells.has(cursor_cell):
		if not bool(items[0]["enabled"]):
			return false
		var info: Dictionary = hostile_cells[cursor_cell]
		var shot: Dictionary = shot_preview(u.cell, cursor_cell, bool(info["cover"]))
		var target: String = tr("CQB_ENEMY_GUARD_NAME")
		u.ap -= int(items[0]["ap"])
		u.ammo = maxi(0, u.ammo - 1)
		u.acted_this_turn = true
		if int(shot["pct"]) >= 50:
			log_panel.add_line(Localization.format(tr("CQB_LOG_SHOT_HIT"), {"name": crew_name(selected_i), "target": target, "damage": 3}), "hit")
		else:
			log_panel.add_line(Localization.format(tr("CQB_LOG_SHOT_MISS"), {"name": crew_name(selected_i), "target": target}), "miss")
		_refresh()
		return true
	if cursor_cell == u.cell or cursor.mode != CqbCellCursor.Mode.MOVE:
		return false
	u.ap -= path.ap_cost()
	u.cell = cursor_cell
	u.acted_this_turn = true
	crew_sprites[selected_i].position = cell_center(u.cell) + Vector2(0, FEET_DY)
	markers[selected_i].position = crew_sprites[selected_i].position
	log_panel.add_line(Localization.format(tr("CQB_LOG_MOVE"), {"name": crew_name(selected_i)}), "move")
	_refresh()
	return true


# ------------------------------------------------------------------ A-04b mouse
func _local(c: Control, p: Vector2) -> Vector2:
	return p - c.position


## Mouse hover in HUD/screen pixels: lights the widget under it; over the room it moves the cursor.
func hover_at(p: Vector2) -> void:
	action_bar.set_hover(action_bar.slot_at(_local(action_bar, p)) if Rect2(action_bar.position, action_bar.size).has_point(p) else -1)
	next_button.set_hover(Rect2(next_button.position, next_button.size).has_point(p))
	end_button.set_hover(Rect2(end_button.position, end_button.size).has_point(p))
	inventory.set_hover(inventory.slot_at(_local(inventory, p)) if Rect2(inventory.position, inventory.size).has_point(p) else -1)
	if wheel.is_open:
		var sgi: int = wheel.seg_at(p)
		if sgi >= 0:
			wheel.selected = sgi
			wheel.queue_redraw()
		return
	if _over_hud(p):
		return
	var c: Vector2i = cell_at_screen(p)
	if c.x >= 0 and c != cursor_cell:
		cursor_cell = c
		_refresh()


func _over_hud(p: Vector2) -> bool:
	for c: Control in [unit_panel, action_bar, portrait, log_panel, inventory, next_button, end_button, top_bar, tooltip]:
		if c.visible and Rect2(c.position, c.size).has_point(p):
			return true
	return false


## Left click in screen pixels. Returns what it hit (for tests / logs).
func click_at(p: Vector2) -> String:
	if wheel.is_open:
		var sgi: int = wheel.seg_at(p)
		close_wheel()
		if sgi >= 0:
			pick_action(sgi)
			return "wheel"
		_refresh()
		return "wheel_close"
	if Rect2(end_button.position, end_button.size).has_point(p):
		end_button.press()
		return "end_turn"
	if Rect2(next_button.position, next_button.size).has_point(p):
		next_button.press()
		return "next_unit"
	if Rect2(action_bar.position, action_bar.size).has_point(p):
		var si: int = action_bar.slot_at(_local(action_bar, p))
		if si >= 0:
			pick_action(si)
			return "slot"
		return "bar"
	if Rect2(unit_panel.position, unit_panel.size).has_point(p):
		var sid: String = unit_panel.stance_at(_local(unit_panel, p))
		if sid != "":
			var ids: Array[String] = []
			for st: Dictionary in _stances:
				ids.append(str(st["id"]))
			change_stance(ids.find(sid) - ids.find(selected_unit().stance))
			return "stance"
		return "panel"
	if _over_hud(p):
		return "hud"
	var c: Vector2i = cell_at_screen(p)
	if c.x < 0:
		return "none"
	for i: int in crew.size():
		if crew[i].cell == c:
			selected_i = i
			cursor_cell = c
			_refresh()
			return "select"
	if c == cursor_cell:
		return "confirm" if confirm() else "refused"
	cursor_cell = c
	_refresh()
	return "cursor"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_at((event as InputEventMouseMotion).position)
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			click_at(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			close_wheel()
			_refresh()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion and wheel.is_open:
		var v: Vector2 = Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		wheel.pick_dir(v)
		return
	if not event.is_pressed() or event.is_echo():
		return
	# Number keys pick action-bar slots (they also map to stance actions in the InputMap; the
	# bar shows 1-5, so on this screen the keyboard digits belong to the bar).
	if event is InputEventKey:
		var k: int = (event as InputEventKey).physical_keycode
		if k >= KEY_1 and k <= KEY_5:
			pick_action(k - KEY_1)
			get_viewport().set_input_as_handled()
			return
	var dirs: Dictionary = {"cqb_cursor_up": Vector2i.UP, "cqb_cursor_down": Vector2i.DOWN,
			"cqb_cursor_left": Vector2i.LEFT, "cqb_cursor_right": Vector2i.RIGHT}
	for a: String in dirs:
		if event.is_action_pressed(a):
			var d: Vector2i = dirs[a]
			if wheel.is_open:
				wheel.pick_dir(Vector2(d))
			else:
				cursor_cell = Vector2i(clampi(cursor_cell.x + d.x, 0, ROOM_CELLS.x - 1), clampi(cursor_cell.y + d.y, 0, ROOM_CELLS.y - 1))
				_refresh()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("cqb_action_menu"):
		if wheel.is_open:
			close_wheel()
			_refresh()
		else:
			open_wheel()
	elif event.is_action_pressed("cqb_confirm"):
		if wheel.is_open:
			var sel: int = wheel.selected
			close_wheel()
			pick_action(sel)
		else:
			confirm()
	elif event.is_action_pressed("cqb_cancel"):
		close_wheel()
		_refresh()
	elif event.is_action_pressed("cqb_next_unit"):
		next_unit(1)
	elif event.is_action_pressed("cqb_prev_unit"):
		next_unit(-1)
	elif event.is_action_pressed("cqb_end_turn"):
		end_turn()
	elif event is InputEventJoypadButton:
		for st: String in ["stealth", "normal", "sprint"]:
			if event.is_action_pressed("cqb_stance_" + st):
				var ids: Array[String] = []
				for sd: Dictionary in _stances:
					ids.append(str(sd["id"]))
				change_stance(ids.find(st) - ids.find(selected_unit().stance))
	else:
		return
	get_viewport().set_input_as_handled()
