class_name ShipMapView
extends Control
## A-09: draws both ships from A-05 floor-plan data with stacked warship tiles.
## One deck at a time, 16px cells (half the CQB 32px cell) so a 16×8 Sparrow deck
## fits a 256px panel. `--placeholder` keeps the M2 rectangle layout.

const TILE: int = 16
const ROOM_W: int = 48
const ROOM_H: int = 28
const PLAYER_AREA := Rect2(4, 20, 256, 200)
const MID_AREA := Rect2(264, 20, 112, 260)
const ENEMY_AREA := Rect2(380, 20, 256, 200)
const PLACEHOLDER_LEFT := Rect2(8, 28, 232, 260)
const PLACEHOLDER_MID := Rect2(248, 28, 144, 260)
const PLACEHOLDER_RIGHT := Rect2(400, 28, 232, 260)

var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false
var use_placeholder: bool = false

var _room_tex: Texture2D
var _sys_tex: Dictionary = {}
var _fire_tex: Texture2D
var _breach_tex: Texture2D
var font: Font

var _world: Node2D
var _player_world: Node2D
var _enemy_world: Node2D
var _crew_nodes: Dictionary = {}  # "player:id" / "enemy:id" -> CharacterSprite
var _built_key: String = ""
var _built: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _has_arg("--placeholder"):
		use_placeholder = true
	_room_tex = load("res://art/placeholder/ship_room.png") as Texture2D
	_fire_tex = load("res://art/placeholder/hazard_fire.png") as Texture2D
	_breach_tex = load("res://art/placeholder/hazard_breach.png") as Texture2D
	for id: String in [
		"bridge", "railgun", "pdc", "life", "brig", "drive", "reactor",
		"radiators", "fold", "pod", "armor", "ecm", "torpedo", "medbay",
		"sensors", "harpoon"]:
		var tex: Resource = load("res://art/placeholder/sys_%s.png" % id)
		if tex is Texture2D:
			_sys_tex[id] = tex
	set_process(true)


func _icon_for(system_id: String) -> Texture2D:
	var key: String = system_id
	if system_id == "railgun_mount":
		key = "railgun"
	elif system_id == "main_drive":
		key = "drive"
	elif system_id == "fold_drive":
		key = "fold"
	elif system_id == "life_support":
		key = "life"
	elif system_id == "escape_pod":
		key = "pod"
	elif system_id == "torpedo_bay":
		key = "torpedo"
	return _sys_tex.get(key, _sys_tex.get("bridge", null)) as Texture2D


func _process(_delta: float) -> void:
	if use_placeholder or combat == null:
		return
	_ensure_world()
	var key: String = _build_key()
	if key != _built_key:
		_rebuild()
	_sync_crew()
	queue_redraw()


func _draw() -> void:
	if combat == null or combat.player == null:
		return
	if use_placeholder:
		_draw_placeholder()
		return
	_ensure_world()
	if _build_key() != _built_key:
		_rebuild()
	_draw_gauges(MID_AREA)
	_draw_ship_hud(combat.player, PLAYER_AREA, false, player_cursor if not focus_enemy else "")
	if combat.enemy != null:
		_draw_ship_hud(combat.enemy, ENEMY_AREA, true, aim_cursor)


func _draw_placeholder() -> void:
	_draw_ship(combat.player, PLACEHOLDER_LEFT, false, player_cursor if not focus_enemy else "")
	_draw_gauges(PLACEHOLDER_MID)
	if combat.enemy != null:
		_draw_ship(combat.enemy, PLACEHOLDER_RIGHT, true, aim_cursor if focus_enemy else aim_cursor)


func _draw_ship(ship: ShipState, area: Rect2, is_enemy: bool, cursor: String) -> void:
	var layout: Dictionary = _layout(ship, area)
	for rid: String in layout.keys():
		var r: Rect2 = layout[rid]
		var room: Dictionary = ship.rooms[rid]
		if _room_tex != null:
			draw_texture_rect(_room_tex, r, false)
		else:
			draw_rect(r, Color(0.15, 0.18, 0.22))
		var icon: Texture2D = _icon_for(str(room["system"]))
		if icon != null:
			draw_texture_rect(icon, Rect2(r.position + Vector2(16, 6), Vector2(16, 16)), false)
		_draw_room_pips(r, room, is_enemy, rid, cursor)
	if font != null:
		var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
		draw_string(font, area.position + Vector2(2, 8), title, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 12, Color.WHITE)


func _draw_room_pips(r: Rect2, room: Dictionary, is_enemy: bool, rid: String, cursor: String) -> void:
	var cap: int = int(room["power_cap"])
	var pwr: int = int(room["power"])
	for i: int in cap:
		var col: Color = Color(0.95, 0.85, 0.2) if i < pwr else Color(0.25, 0.25, 0.25)
		draw_rect(Rect2(r.position + Vector2(2 + i * 5, r.size.y - 5), Vector2(4, 3)), col)
	var dmg: int = int(room["damaged"])
	if dmg > 0:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(0.8, 0.2, 0.1))
	if combat != null:
		var hazards: ShipHazards = combat.enemy_hazards if is_enemy else combat.player_hazards
		if hazards != null:
			if hazards.is_on_fire(rid) and _fire_tex != null:
				draw_texture_rect(_fire_tex, Rect2(r.position, Vector2(8, 8)), false)
			if hazards.is_breached(rid) and _breach_tex != null:
				draw_texture_rect(_breach_tex, Rect2(r.position + Vector2(r.size.x - 8, 0), Vector2(8, 8)), false)
	if rid == cursor:
		var col2: Color = Color(0.95, 0.4, 0.2) if is_enemy else Color(0.3, 0.85, 0.95)
		draw_rect(r, col2, false, 1.0)


func _draw_ship_hud(ship: ShipState, area: Rect2, is_enemy: bool, cursor: String) -> void:
	if font != null:
		var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
		var deck: int = _deck_of(ship, cursor if cursor != "" else _default_room(ship))
		draw_string(font, area.position + Vector2(2, 10), "%s  D%d" % [title, deck], HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 12, Color.WHITE)
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var origin: Vector2 = _deck_origin(ship, area, _deck_of(ship, cursor if cursor != "" else _default_room(ship)))
	# Power pips, hazards, cursor on top of the stacked tiles (screen space).
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if int(room.get("deck", 0)) != _deck_of(ship, cursor if cursor != "" else _default_room(ship)):
			continue
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var r: Rect2 = Rect2(origin + Vector2(float(src["x"]), float(src["y"])) * float(InGameArt.SHIP_TILE),
			Vector2(float(src["w"]), float(src["h"])) * float(InGameArt.SHIP_TILE))
		var icon: Texture2D = _icon_for(str(room["system"]))
		if icon != null:
			draw_texture_rect(icon, Rect2(r.position + Vector2(2, 2), Vector2(10, 10)), false)
		_draw_room_pips(r, room, is_enemy, rid, cursor)


func _draw_gauges(area: Rect2) -> void:
	draw_rect(area, Color(0.05, 0.06, 0.08))
	if combat == null or combat.pursuit == null or font == null:
		return
	var range_now: float = float(combat.pursuit.range_milli) / 1000.0
	var start: float = 40.0
	var y: float = area.position.y + 12
	var x: float = area.position.x + 8
	var w: float = area.size.x - 16
	draw_string(font, Vector2(x, y), tr("UI_SHIP_RANGE"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var fill: float = clampf(range_now / start, 0.0, 1.0)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * fill, 8), Color(0.4, 0.75, 0.95))
	y += 22
	draw_string(font, Vector2(x, y), tr("UI_SHIP_DV"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var dv: int = combat.pursuit.dv_milli(ShipPursuit.SIDE_PLAYER)
	var dv2: int = combat.pursuit.dv_milli(ShipPursuit.SIDE_ENEMY)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * clampf(float(dv) / 40000.0, 0.0, 1.0), 4), Color(0.3, 0.9, 0.5))
	draw_rect(Rect2(x, y + 4, w * clampf(float(dv2) / 40000.0, 0.0, 1.0), 4), Color(0.9, 0.4, 0.3))
	y += 22
	if combat.player_heat != null:
		draw_string(font, Vector2(x, y), tr("UI_SHIP_HEAT"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
		y += 6
		var hpct: float = float(combat.player_heat.heat_points()) / 100.0
		draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
		draw_rect(Rect2(x, y, w * clampf(hpct, 0.0, 1.0), 8), Color(0.9, 0.35, 0.15))
		y += 22
	if combat.pursuit.fold_ready(ShipPursuit.SIDE_ENEMY) or combat.pursuit.is_fold_charging(ShipPursuit.SIDE_ENEMY):
		pass
	draw_string(font, Vector2(x, y), tr("UI_SHIP_FOLD"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var fold_m: int = combat.pursuit.fold_charge_milli(ShipPursuit.SIDE_ENEMY)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * clampf(float(fold_m) / 1000.0, 0.0, 1.0), 8), Color(0.7, 0.5, 0.95))


func _layout(ship: ShipState, area: Rect2) -> Dictionary:
	var by_deck: Dictionary = {}
	for rid: String in ship.rooms.keys():
		var deck: int = int(ship.rooms[rid].get("deck", 0))
		if not by_deck.has(deck):
			by_deck[deck] = []
		(by_deck[deck] as Array).append(rid)
	var decks: Array = by_deck.keys()
	decks.sort()
	decks.reverse()
	var out: Dictionary = {}
	var rows: int = maxi(1, decks.size())
	var row_h: float = (area.size.y - 8) / float(rows)
	for i: int in decks.size():
		var ids: Array = by_deck[decks[i]]
		ids.sort()
		var n: int = maxi(1, ids.size())
		var cell_w: float = (area.size.x - 4) / float(n)
		for j: int in n:
			var rid: String = str(ids[j])
			var pos: Vector2 = area.position + Vector2(4 + cell_w * float(j), 14 + row_h * float(i))
			out[rid] = Rect2(pos, Vector2(mini(ROOM_W, int(cell_w) - 2), mini(ROOM_H, int(row_h) - 4)))
	return out


func room_at(pos: Vector2) -> Dictionary:
	if combat == null:
		return {}
	for pair: Array in [[combat.player, false], [combat.enemy, true]]:
		var ship: ShipState = pair[0]
		if ship == null:
			continue
		if use_placeholder:
			var area_p: Rect2 = PLACEHOLDER_LEFT if not pair[1] else PLACEHOLDER_RIGHT
			var layout: Dictionary = _layout(ship, area_p)
			for rid: String in layout.keys():
				var r: Rect2 = layout[rid]
				if r.has_point(pos):
					return {"ship": "enemy" if pair[1] else "player", "room": rid}
		else:
			var area: Rect2 = ENEMY_AREA if pair[1] else PLAYER_AREA
			var cursor: String = aim_cursor if pair[1] else player_cursor
			var hit: String = _room_at_plan(ship, area, cursor, pos)
			if hit != "":
				return {"ship": "enemy" if pair[1] else "player", "room": hit}
	return {}


func _room_at_plan(ship: ShipState, area: Rect2, cursor: String, pos: Vector2) -> String:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return ""
	var deck: int = _deck_of(ship, cursor if cursor != "" else _default_room(ship))
	var origin: Vector2 = _deck_origin(ship, area, deck)
	var tile: int = InGameArt.SHIP_TILE
	var local: Vector2 = pos - origin
	if local.x < 0.0 or local.y < 0.0:
		return ""
	var cell: Vector2i = Vector2i(int(local.x) / tile, int(local.y) / tile)
	return str(ShipLayout.room_at(plan, deck, cell).get("id", ""))


func _ensure_world() -> void:
	if _world != null:
		return
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	_player_world = Node2D.new()
	_player_world.y_sort_enabled = true
	_world.add_child(_player_world)
	_enemy_world = Node2D.new()
	_enemy_world.y_sort_enabled = true
	_world.add_child(_enemy_world)


func _build_key() -> String:
	if combat == null or combat.player == null:
		return ""
	var pd: int = _deck_of(combat.player, player_cursor if player_cursor != "" else _default_room(combat.player))
	var ed: int = -1
	if combat.enemy != null:
		ed = _deck_of(combat.enemy, aim_cursor if aim_cursor != "" else _default_room(combat.enemy))
	return "%s:%d:%s:%d" % [combat.player.ship_id, pd, combat.enemy.ship_id if combat.enemy else "", ed]


func _rebuild() -> void:
	_ensure_world()
	_clear_world(_player_world)
	_clear_world(_enemy_world)
	_crew_nodes.clear()
	if combat == null or combat.player == null:
		return
	_build_ship(combat.player, PLAYER_AREA, player_cursor, _player_world, false)
	if combat.enemy != null:
		_build_ship(combat.enemy, ENEMY_AREA, aim_cursor, _enemy_world, true)
	_sync_crew()
	_built_key = _build_key()
	_built = true


func _clear_world(node: Node2D) -> void:
	if node == null:
		return
	for c: Node in node.get_children():
		c.queue_free()


func _build_ship(ship: ShipState, area: Rect2, cursor: String, parent: Node2D, is_enemy: bool) -> void:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var deck: int = _deck_of(ship, cursor if cursor != "" else _default_room(ship))
	var origin: Vector2 = _deck_origin(ship, area, deck)
	parent.position = Vector2.ZERO
	var gs: Vector2i = ShipLayout.grid_size(plan)
	var occupied: Dictionary = {}
	var room_of: Dictionary = {}
	for rid: String in ship.rooms.keys():
		if int(ship.rooms[rid].get("deck", 0)) != deck:
			continue
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var rect: Rect2i = ShipLayout.rect(src)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var c: Vector2i = Vector2i(x, y)
				occupied[c] = true
				room_of[c] = rid
	# Floors
	for c: Variant in occupied.keys():
		var cell: Vector2i = c
		var pos: Vector2 = origin + InGameArt.cell_center(cell, InGameArt.SHIP_TILE)
		var hatch: bool = _is_hatch_cell(plan, room_of[cell], cell)
		var fid: String = "floor_hazard" if hatch else InGameArt.floor_id(cell, false)
		var floor: StackSprite = _stack(parent, fid, pos, false, false)
		# Stacks are authored at 32px; ship overview is 16px, so scale the piece.
		floor.scale = Vector2(0.5, 0.5)
		if fid != "floor_hazard":
			floor.set_yaw(InGameArt.floor_yaw(cell))
		floor.z_index = -1
	# Perimeter walls and doors
	var door_cells: Dictionary = _door_cells(plan, deck)
	for c2: Variant in occupied.keys():
		var cell2: Vector2i = c2
		var rid2: String = str(room_of[cell2])
		for dir: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell2 + dir
			var same: bool = occupied.has(n) and str(room_of.get(n, "")) == rid2
			if same:
				continue
			var mid: Vector2 = origin + InGameArt.cell_center(cell2, InGameArt.SHIP_TILE) + Vector2(dir) * float(InGameArt.SHIP_TILE) * 0.5
			var is_door: bool = door_cells.has(_edge_key(cell2, n)) or door_cells.has(_edge_key(n, cell2))
			var yaw: float = 0.0 if dir.y != 0 else 90.0
			if is_door:
				# Only place the door once (from the lexicographically first cell).
				if _edge_key(cell2, n) < _edge_key(n, cell2):
					var door: StackSprite = _stack(parent, "door_closed", mid, false, true)
					door.scale = Vector2(0.5, 0.5)
					door.set_yaw(yaw)
			else:
				var wall: StackSprite = _stack(parent, "wall_straight", mid, false, true)
				wall.scale = Vector2(0.5, 0.5)
				wall.set_yaw(yaw)
	# A stand-in console in each room (A-06 will replace this with system pieces).
	for rid3: String in ship.rooms.keys():
		if int(ship.rooms[rid3].get("deck", 0)) != deck:
			continue
		var src3: Dictionary = _room_src(plan, rid3)
		if src3.is_empty():
			continue
		var cx: float = float(int(src3["x"])) + float(int(src3["w"])) * 0.5
		var cy: float = float(int(src3["y"])) + 0.7
		var console: StackSprite = _stack(parent, "console_crt", origin + Vector2(cx, cy) * float(InGameArt.SHIP_TILE), true, false)
		console.scale = Vector2(0.5, 0.5)
	# Soft fill light so stacks read on the dark screen.
	var fill: PointLight2D = PointLight2D.new()
	fill.texture = load("res://art/stack/light_falloff.png") as Texture2D
	fill.position = origin + Vector2(float(gs.x), float(gs.y)) * float(InGameArt.SHIP_TILE) * 0.5
	fill.color = Color(0.85, 0.9, 1.0)
	fill.energy = 0.7
	fill.texture_scale = 3.0
	fill.range_item_cull_mask = 1 | InGameArt.UNIT_LIGHT_LAYER
	parent.add_child(fill)
	if is_enemy:
		fill.color = Color(1.0, 0.7, 0.45)
		fill.energy = 0.55


func _stack(parent: Node2D, id: String, pos: Vector2, with_shadow: bool, occluder: bool) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	var squash: float = StackSprite.DEFAULT_SQUASH
	var meta: Dictionary = StackSprite.sheet_meta(id)
	if meta.has("squash"):
		squash = float(meta["squash"])
	spr.setup(id, occluder, with_shadow, squash)
	spr.position = pos
	parent.add_child(spr)
	return spr


func _sync_crew() -> void:
	if combat == null:
		return
	_sync_crew_side(combat.player, combat.player_crew, PLAYER_AREA, player_cursor, _player_world, "player")
	if combat.enemy != null:
		_sync_crew_side(combat.enemy, combat.enemy_crew, ENEMY_AREA, aim_cursor, _enemy_world, "enemy")


func _sync_crew_side(ship: ShipState, crew: ShipCrew, area: Rect2, cursor: String, parent: Node2D, side: String) -> void:
	if ship == null or crew == null or parent == null:
		return
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var deck: int = _deck_of(ship, cursor if cursor != "" else _default_room(ship))
	var origin: Vector2 = _deck_origin(ship, area, deck)
	var st: Dictionary = crew.state_dict()
	var members: Array = st.get("members", [])
	var seen: Dictionary = {}
	var slot_in_room: Dictionary = {}
	for m: Variant in members:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = m
		var cid: String = str(md.get("id", ""))
		var room_id: String = str(md.get("room", ""))
		var key: String = "%s:%s" % [side, cid]
		seen[key] = true
		var room: Dictionary = ship.rooms.get(room_id, {})
		var on_deck: bool = int(room.get("deck", -1)) == deck
		var spr: CharacterSprite = _crew_nodes.get(key, null) as CharacterSprite
		if spr == null:
			spr = CharacterSprite.new()
			spr.setup("soldier", true)
			spr.scale = Vector2(0.5, 0.5)
			spr.light_mask = InGameArt.UNIT_LIGHT_LAYER
			spr.play("idle")
			if side == "enemy":
				spr.set_facing_yaw(270.0)
			else:
				spr.set_facing_yaw(90.0)
			parent.add_child(spr)
			_crew_nodes[key] = spr
		spr.visible = on_deck
		if not on_deck:
			continue
		var src: Dictionary = _room_src(plan, room_id)
		if src.is_empty():
			continue
		var n: int = int(slot_in_room.get(room_id, 0))
		slot_in_room[room_id] = n + 1
		var fx: float = 0.35 + 0.3 * float(n % 3)
		var fy: float = 0.55 + 0.2 * float(n / 3)
		var pos: Vector2 = origin + Vector2(float(src["x"]) + float(src["w"]) * fx, float(src["y"]) + float(src["h"]) * fy) * float(InGameArt.SHIP_TILE)
		spr.position = pos
	var gone: Array[String] = []
	for k: Variant in _crew_nodes.keys():
		if str(k).begins_with(side + ":") and not seen.has(str(k)):
			gone.append(str(k))
	for g: String in gone:
		var node: Node = _crew_nodes[g] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
		_crew_nodes.erase(g)


func _plan(ship: ShipState) -> Dictionary:
	if combat == null or combat.registry == null or ship == null:
		return {}
	return combat.registry.ship(ship.ship_id)


func _room_src(plan: Dictionary, rid: String) -> Dictionary:
	return ShipLayout.room(plan, rid)


func _deck_of(ship: ShipState, room_id: String) -> int:
	if ship != null and ship.rooms.has(room_id):
		return int(ship.rooms[room_id].get("deck", 0))
	return 0


func _default_room(ship: ShipState) -> String:
	if ship.rooms.has("bridge"):
		return "bridge"
	var ids: Array = ship.rooms.keys()
	ids.sort()
	return str(ids[0]) if not ids.is_empty() else ""


func _deck_origin(ship: ShipState, area: Rect2, _deck: int) -> Vector2:
	var plan: Dictionary = _plan(ship)
	var gs: Vector2i = ShipLayout.grid_size(plan)
	var tile: int = InGameArt.SHIP_TILE
	var w: float = float(gs.x * tile)
	var h: float = float(gs.y * tile)
	# Leave 14px for the title; centre the deck in the remaining panel.
	var top: float = area.position.y + 14.0
	var x: float = area.position.x + maxf(0.0, (area.size.x - w) * 0.5)
	var y: float = top + maxf(0.0, (area.size.y - 14.0 - h) * 0.15)
	return Vector2(x, y)


func _is_hatch_cell(plan: Dictionary, room_id: String, cell: Vector2i) -> bool:
	var room: Dictionary = ShipLayout.room(plan, room_id)
	for other: String in room.get("links", []):
		var anchor: Dictionary = ShipLayout.link_anchor(plan, room_id, str(other))
		if str(anchor.get("kind", "")) == "hatch" and anchor.get("cell", Vector2i(-1, -1)) == cell:
			return true
	return false


func _door_cells(plan: Dictionary, deck: int) -> Dictionary:
	var edges: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		if int(room.get("deck", 0)) != deck:
			continue
		var rid: String = str(room.get("id", ""))
		for other: String in room.get("links", []):
			var anchor: Dictionary = ShipLayout.link_anchor(plan, rid, other)
			if str(anchor.get("kind", "")) != "door":
				continue
			var a: Vector2i = anchor.get("a_cell", Vector2i.ZERO)
			var b: Vector2i = anchor.get("b_cell", Vector2i.ZERO)
			edges[_edge_key(a, b)] = true
	return edges


func _edge_key(a: Vector2i, b: Vector2i) -> String:
	return "%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]


func _has_arg(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false
