class_name ShipMapView
extends Control
## A-06/A-08/A-11: dedicated room stacks, 1-cell doors and a hull silhouette.
## Both ships sit in equal panels; a ship is one deck, so zoom-to-fit is the
## whole ship plus a hull margin (16–32px). A SubViewport hosts the 2D lights.
## `--placeholder` keeps the M2 look (flat boxes) on the same floor plan.

const TILE: int = 16
const ROOM_W: int = 48
const ROOM_H: int = 28
## Equal ship panels (A-08). Aliases point at the tile area under the title strip.
const PLACEHOLDER_LEFT := Rect2(8, 28, 232, 260)
const PLACEHOLDER_MID := Rect2(248, 28, 144, 260)
const PLACEHOLDER_RIGHT := Rect2(400, 28, 232, 260)

var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false
var use_placeholder: bool = false
## A-12: both panels use the same cell size (the smaller fit) so ship sizes compare honestly.
var shared_cell: bool = true

var _room_tex: Texture2D
var _sys_tex: Dictionary = {}
var _fire_tex: Texture2D
var _breach_tex: Texture2D
var font: Font

var _viewport: SubViewport
var _world: Node2D
var _player_world: Node2D
var _enemy_world: Node2D
var _crew_nodes: Dictionary = {}  # "player:id" / "enemy:id" -> CharacterSprite
var _built_key: String = ""
var _built: bool = false
var _light_cache: Texture2D

## Painted hull/floor layer: lit only by the coloured system glows, not the white fill.
const PAINT_LIGHT_LAYER: int = 4
## Cells of hull around the rooms in zoom-to-fit (A-10: 2 so prow/engines show).
const HULL_PAD: int = 2
## A-12: margin (cells) around a painted exterior when fitting it to a panel.
const EXT_PAD: float = 0.25


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _has_arg("--placeholder"):
		use_placeholder = true
	if _has_arg("--per-panel-cell"):
		shared_cell = false  # A-12 comparison shots only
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
	if _viewport != null:
		var s: Vector2i = Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
		if _viewport.size != s:
			_viewport.size = s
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
	_draw_ship_hud(combat.player, area_for(false), false, player_cursor)
	if combat.enemy != null:
		_draw_ship_hud(combat.enemy, area_for(true), true, aim_cursor)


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
			var isz: float = minf(16.0, minf(r.size.x, r.size.y) - 8.0)
			if isz > 4.0:
				draw_texture_rect(icon, Rect2(r.position + Vector2((r.size.x - isz) * 0.5, 3.0), Vector2(isz, isz)), false)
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
		var col2: Color = Color(0.95, 0.55, 0.15) if is_enemy else Color(0.3, 0.85, 0.95)
		_draw_reticle(r, col2)


func _draw_reticle(r: Rect2, col: Color) -> void:
	var arm: float = minf(7.0, minf(r.size.x, r.size.y) * 0.35)
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	# Corner brackets, 1px, A-04 style. Meaning is not colour alone: the brackets sit on the aimed room.
	for pair: Array in [
			[Vector2(x0, y0), Vector2(x0 + arm, y0), Vector2(x0, y0 + arm)],
			[Vector2(x1, y0), Vector2(x1 - arm, y0), Vector2(x1, y0 + arm)],
			[Vector2(x0, y1), Vector2(x0 + arm, y1), Vector2(x0, y1 - arm)],
			[Vector2(x1, y1), Vector2(x1 - arm, y1), Vector2(x1, y1 - arm)]]:
		draw_line(pair[0], pair[1], col)
		draw_line(pair[0], pair[2], col)
	draw_rect(r, Color(col, 0.35), false)


func _draw_ship_hud(ship: ShipState, area: Rect2, is_enemy: bool, cursor: String) -> void:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	# Power pips, hazards, cursor on top of the stacked tiles (screen space).
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var r: Rect2 = Rect2(origin + Vector2(float(src["x"]), float(src["y"])) * float(tile),
			Vector2(float(src["w"]), float(src["h"])) * float(tile))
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


## Placeholder look: the real floor plan scaled into `area` (room rects, no stacks).
func _layout(ship: ShipState, area: Rect2) -> Dictionary:
	var plan: Dictionary = _plan(ship)
	var out: Dictionary = {}
	if plan.is_empty():
		return out
	var grid: Vector2i = ShipLayout.grid_size(plan)
	var top: float = 14.0
	var cell: float = floorf(minf((area.size.x - 4.0) / float(maxi(1, grid.x)), (area.size.y - top - 4.0) / float(maxi(1, grid.y))))
	cell = maxf(cell, 4.0)
	var org: Vector2 = area.position + Vector2(2.0 + maxf(0.0, (area.size.x - 4.0 - cell * float(grid.x)) * 0.5), top)
	for rid: String in ship.rooms.keys():
		var src: Dictionary = ShipLayout.room(plan, rid)
		if src.is_empty():
			continue
		var rc: Rect2i = ShipLayout.rect(src)
		out[rid] = Rect2(org + Vector2(rc.position) * cell + Vector2(1, 1), Vector2(rc.size) * cell - Vector2(2, 2))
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
			var area: Rect2 = area_for(bool(pair[1]))
			var hit: String = _room_at_plan(ship, area, pos)
			if hit != "":
				return {"ship": "enemy" if pair[1] else "player", "room": hit}
	return {}


func _room_at_plan(ship: ShipState, area: Rect2, pos: Vector2) -> String:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return ""
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var local: Vector2 = pos - origin
	if local.x < 0.0 or local.y < 0.0:
		return ""
	var cell: Vector2i = Vector2i(int(local.x) / tile, int(local.y) / tile)
	return str(ShipLayout.room_at(plan, cell).get("id", ""))


func _ensure_world() -> void:
	if _world != null:
		return
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	var host: SubViewportContainer = SubViewportContainer.new()
	host.name = "ViewportHost"
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.offset_left = 0.0
	host.offset_top = 0.0
	host.offset_right = 0.0
	host.offset_bottom = 0.0
	host.stretch = true
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A-10: the painted ship is opaque, so pips / reticles (this Control's _draw) go on top.
	host.show_behind_parent = true
	host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(host)
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.size = Vector2i(InGameArt.VIEW)
	host.add_child(_viewport)
	_world = Node2D.new()
	_world.name = "World"
	_world.y_sort_enabled = true
	_viewport.add_child(_world)
	_player_world = Node2D.new()
	_player_world.y_sort_enabled = true
	_world.add_child(_player_world)
	_enemy_world = Node2D.new()
	_enemy_world.y_sort_enabled = true
	_world.add_child(_enemy_world)


func _build_key() -> String:
	if combat == null or combat.player == null:
		return ""
	return "%s:%s:%s:%s" % [combat.player.ship_id, combat.enemy.ship_id if combat.enemy else "", "e" if focus_enemy else "p", _radiator_key()]


func _radiators_out(is_enemy: bool) -> bool:
	if combat == null:
		return false
	var heat: ShipHeat = combat.enemy_heat if is_enemy else combat.player_heat
	return heat != null and heat.radiators_deployed


func _radiator_key() -> String:
	return "%d%d" % [int(_radiators_out(false)), int(_radiators_out(true))]


func _rebuild() -> void:
	_ensure_world()
	_clear_world(_player_world)
	_clear_world(_enemy_world)
	_crew_nodes.clear()
	if combat == null or combat.player == null:
		return
	_build_ship(combat.player, area_for(false), _player_world, false)
	if combat.enemy != null:
		_build_ship(combat.enemy, area_for(true), _enemy_world, true)
	_sync_crew()
	_built_key = _build_key()
	_built = true


func _clear_world(node: Node2D) -> void:
	if node == null:
		return
	for c: Node in node.get_children():
		c.queue_free()


func _build_ship(ship: ShipState, area: Rect2, parent: Node2D, is_enemy: bool) -> void:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var sc: float = float(tile) / float(InGameArt.TILE)
	parent.position = Vector2.ZERO
	var occupied: Dictionary = {}
	for rid: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var rect: Rect2i = ShipLayout.rect(src)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				occupied[Vector2i(x, y)] = true
	var box_min: Vector2i = metrics["min_c"]
	var box_cols: int = int(metrics["cols"])
	var box_rows: int = int(metrics["rows"])
	# A-10: painted hull exterior + room floors (one screen-res image per panel).
	var img: Image = paint_panel(ship, area, is_enemy)
	var painted: Sprite2D = Sprite2D.new()
	painted.name = "Painted"
	painted.centered = false
	painted.texture = ImageTexture.create_from_image(img)
	painted.position = area.position
	painted.z_index = -10
	# The painted layer carries baked light (key, occlusion, system glows); scene lights skip it.
	painted.light_mask = PAINT_LIGHT_LAYER
	parent.add_child(painted)
	# FTL-1: ships with an exterior get the flat look; doors, machines and system glyphs
	# are painted into the panel image, so no door / machine / icon stacks are placed.
	var flat: bool = not ShipPainter.exterior_of(plan).is_empty()
	# Walls and hull edges are painted (A-10); only the 1-cell door stacks remain.
	var door_cells: Dictionary = {} if flat else _door_cells(plan)
	for c2: Variant in occupied.keys():
		var cell2: Vector2i = c2
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n: Vector2i = cell2 + dir
			if not (door_cells.has(_edge_key(cell2, n)) or door_cells.has(_edge_key(n, cell2))):
				continue
			var mid: Vector2 = origin + InGameArt.cell_center(cell2, tile) + Vector2(dir) * float(tile) * 0.5
			var door: StackSprite = _stack(parent, InGameArt.door_sheet(false, true), mid, false, true, sc)
			door.set_yaw(0.0 if dir.y != 0 else 90.0)
	# Dedicated room machines + 32px system-icon stacks.
	for rid3: String in ship.rooms.keys():
		var src3: Dictionary = _room_src(plan, rid3)
		if src3.is_empty() or flat:
			continue
		var sys: String = str(ship.rooms[rid3].get("system", ""))
		var prop_id: String = InGameArt.prop_for_system(sys)
		var cx: float = float(int(src3["x"])) + float(int(src3["w"])) * 0.5
		if prop_id != "":
			# A-12: the machine is scaled down until its footprint plus stack height fits inside
			# the room (minus the painted wall), then its visual box is centred in the room.
			var fit: Dictionary = prop_fit(prop_id, Vector2(float(int(src3["w"])), float(int(src3["h"]))), tile)
			var psc: float = float(fit["scale"])
			var cy: float = float(int(src3["y"])) + float(int(src3["h"])) * 0.5 + float(fit["lift"]) / float(tile)
			var prop: StackSprite = _stack(parent, prop_id, origin + Vector2(cx, cy) * float(tile), true, false, psc)
			if sys == "railgun_mount" and cx < float(ShipLayout.grid_size(plan).x) * 0.5:
				prop.set_yaw(180.0)
		var icon_id: String = InGameArt.icon_for_system(sys)
		var icon_pos: Vector2 = origin + Vector2(float(int(src3["x"])) + 0.35, float(int(src3["y"])) + 0.35) * float(tile)
		var icon: StackSprite = _stack(parent, icon_id, icon_pos, false, false, sc * 0.7)
		icon.z_index = 4
	# Soft fill light so stacks read; the painted layer carries its own baked key light.
	var fill: PointLight2D = PointLight2D.new()
	fill.texture = _light_tex()
	var mid_cell: Vector2i = box_min + Vector2i(box_cols, box_rows) / 2
	fill.position = origin + InGameArt.cell_center(mid_cell, tile) + Vector2(-float(tile), -float(tile))
	fill.color = Color(0.85, 0.9, 1.0)
	fill.energy = 0.9
	fill.texture_scale = 4.0
	fill.range_item_cull_mask = 1 | InGameArt.UNIT_LIGHT_LAYER
	parent.add_child(fill)
	if is_enemy:
		fill.color = Color(1.0, 0.8, 0.6)
		fill.energy = 0.75

## Largest scale (<= tile/32) at which a machine stack fits inside a room of `room_cells`,
## and how far below the room centre its anchor sits so the whole visual box is centred.
static func prop_fit(prop_id: String, room_cells: Vector2, tile: int) -> Dictionary:
	var meta: Dictionary = StackSprite.sheet_meta(prop_id)
	var sw: float = float(meta.get("slice_w", 32))
	var sh: float = float(meta.get("slice_h", 32))
	var stack_h: float = float(maxi(0, int(meta.get("slices", 1)) - 1)) * StackSprite.SLICE_GAP * float(meta.get("squash", StackSprite.DEFAULT_SQUASH))
	var margin: float = maxf(2.0, float(tile) * 0.22)
	var room_px: Vector2 = room_cells * float(tile) - Vector2(margin, margin) * 2.0
	var sc: float = float(tile) / float(InGameArt.TILE)
	sc = minf(sc, minf(room_px.x / sw, room_px.y / (sh + stack_h)))
	sc = maxf(sc, 0.2)
	return {"scale": sc, "lift": stack_h * sc * 0.5, "size": Vector2(sw, sh + stack_h) * sc}


## The painted hull + floor image for one panel (cached in ShipPainter).
func paint_panel(ship: ShipState, area: Rect2, is_enemy: bool) -> Image:
	var plan: Dictionary = _plan(ship)
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var img_origin: Vector2i = Vector2i(int(origin.x - area.position.x), int(origin.y - area.position.y))
	return ShipPainter.paint(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy, _radiators_out(is_enemy))


func _light_tex() -> Texture2D:
	if _light_cache == null:
		_light_cache = load("res://art/stack/light_falloff.png") as Texture2D
	return _light_cache


func _stack(parent: Node2D, id: String, pos: Vector2, with_shadow: bool, occluder: bool, sc: float = 1.0) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	var squash: float = StackSprite.DEFAULT_SQUASH
	var meta: Dictionary = StackSprite.sheet_meta(id)
	if meta.has("squash"):
		squash = float(meta["squash"])
	spr.setup(id, occluder, with_shadow, squash)
	spr.position = pos
	spr.scale = Vector2(sc, sc)
	parent.add_child(spr)
	return spr


func _sync_crew() -> void:
	if combat == null:
		return
	_sync_crew_side(combat.player, combat.player_crew, area_for(false), _player_world, "player")
	if combat.enemy != null:
		_sync_crew_side(combat.enemy, combat.enemy_crew, area_for(true), _enemy_world, "enemy")


func _sync_crew_side(ship: ShipState, crew: ShipCrew, area: Rect2, parent: Node2D, side: String) -> void:
	if ship == null or crew == null or parent == null:
		return
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var sc: float = float(tile) / float(InGameArt.TILE)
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
		var spr: CharacterSprite = _crew_nodes.get(key, null) as CharacterSprite
		if spr == null:
			spr = CharacterSprite.new()
			spr.setup("soldier", true)
			spr.scale = Vector2(1.0, 1.0)
			spr.light_mask = InGameArt.UNIT_LIGHT_LAYER
			spr.play("idle")
			if side == "enemy":
				spr.set_facing_yaw(270.0)
			else:
				spr.set_facing_yaw(90.0)
			parent.add_child(spr)
			_crew_nodes[key] = spr
		var src: Dictionary = _room_src(plan, room_id)
		if src.is_empty():
			continue
		var n: int = int(slot_in_room.get(room_id, 0))
		slot_in_room[room_id] = n + 1
		spr.scale = Vector2(sc, sc)
		var fx: float = 0.28 + 0.22 * float(n % 3)
		var fy: float = 0.70 + 0.12 * float(n / 3)
		var pos: Vector2 = origin + Vector2(float(src["x"]) + float(src["w"]) * fx, float(src["y"]) + float(src["h"]) * fy) * float(tile)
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


func area_for(is_enemy: bool) -> Rect2:
	# Equal panels. focus_enemy is a highlight, not a size swap.
	return ShipHudLayout.ship_tile_area(is_enemy)


## Area of the plan (in cells) a panel must show: the painted exterior (A-12, radiators counted
## fully deployed so the zoom never jumps) or, without one, all rooms plus a HULL_PAD-cell margin.
func view_bounds(ship: ShipState) -> Rect2:
	var plan: Dictionary = _plan(ship)
	var ext_r: Rect2 = ShipPainter.exterior_bounds(plan)
	if ext_r.size != Vector2.ZERO:
		return ext_r.grow(EXT_PAD)
	var min_x: int = 99
	var min_y: int = 99
	var max_x: int = -99
	var max_y: int = -99
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = rv
		var x0: int = int(src.get("x", 0))
		var y0: int = int(src.get("y", 0))
		min_x = mini(min_x, x0)
		min_y = mini(min_y, y0)
		max_x = maxi(max_x, x0 + int(src.get("w", 1)) - 1)
		max_y = maxi(max_y, y0 + int(src.get("h", 1)) - 1)
	if max_x < min_x:
		min_x = 0
		min_y = 0
		max_x = 0
		max_y = 0
	return Rect2(min_x - HULL_PAD, min_y - HULL_PAD, max_x - min_x + 1 + 2 * HULL_PAD, max_y - min_y + 1 + 2 * HULL_PAD)


func _fit_cell(b: Rect2, area: Rect2) -> int:
	var fx: int = int(floorf(area.size.x / maxf(1.0, b.size.x)))
	var fy: int = int(floorf(area.size.y / maxf(1.0, b.size.y)))
	return clampi(mini(fx, fy), InGameArt.SHIP_CELL_MIN, InGameArt.SHIP_CELL_MAX)


## Zoom-to-fit the whole ship into `area`. With `shared_cell`, both panels take the smaller fit.
func view_metrics(ship: ShipState, area: Rect2) -> Dictionary:
	var b: Rect2 = view_bounds(ship)
	var tile: int = _fit_cell(b, area)
	if shared_cell and combat != null and combat.enemy != null and combat.player != null:
		var other_enemy: bool = ship == combat.player
		var other: ShipState = combat.enemy if other_enemy else combat.player
		if other != ship:
			tile = mini(tile, _fit_cell(view_bounds(other), area_for(other_enemy)))
	var x: float = floorf(area.position.x + maxf(0.0, (area.size.x - b.size.x * float(tile)) * 0.5) - b.position.x * float(tile))
	var y: float = floorf(area.position.y + maxf(0.0, (area.size.y - b.size.y * float(tile)) * 0.5) - b.position.y * float(tile))
	var min_c: Vector2i = Vector2i(floori(b.position.x), floori(b.position.y))
	var cols: int = ceili(b.end.x) - min_c.x
	var rows: int = ceili(b.end.y) - min_c.y
	return {"origin": Vector2(x, y), "cell": tile, "min_c": min_c, "cols": cols, "rows": rows, "bounds": b}


func _door_cells(plan: Dictionary) -> Dictionary:
	var edges: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var rid: String = str(room.get("id", ""))
		for other: String in room.get("links", []):
			var anchor: Dictionary = ShipLayout.link_anchor(plan, rid, other)
			if anchor.is_empty():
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
