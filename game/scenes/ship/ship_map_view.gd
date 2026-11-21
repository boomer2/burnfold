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

## ISO-4b: roster selection (player crew id) for the board tag highlight.
var selected_crew: String = ""
var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false
var use_placeholder: bool = false
## A-12: both panels use the same cell size (the smaller fit) so ship sizes compare honestly.
var shared_cell: bool = true
## ISO-1: ships are isometric slab boards. `--topdown` (screenshots / comparison) and tests
## that check the A-06..A-12 top-down look set this false.
var iso: bool = true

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
	if _has_arg("--topdown"):
		iso = false  # ISO-1 before/after shots only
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
	if iso:
		_sync_turrets()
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
		if iso:
			_draw_attack_arrow()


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
	if iso:
		_draw_ship_hud_iso(ship, plan, origin, tile, is_enemy, cursor)
		return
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
	if iso:
		# Inverse projection on the deck plane, then the same plan lookup as top-down.
		if not area.has_point(pos):
			return ""
		var tall: String = _tall_hit(ship, plan, origin, tile, pos)
		if tall != "":
			return tall
		return str(ShipLayout.room_at(plan, Iso.cell_at(local, tile)).get("id", ""))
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
	return "%s:%s:%s:%s:%s" % [combat.player.ship_id, combat.enemy.ship_id if combat.enemy else "", "e" if focus_enemy else "p", _radiator_key(), "iso" if iso else "top"]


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
	_turret_nodes.clear()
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
	if iso:
		_build_ship_iso(ship, area, parent, is_enemy)
		return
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
	# Walls and hull edges are painted (A-10); only the 1-cell door stacks remain.
	var door_cells: Dictionary = _door_cells(plan)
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
		if src3.is_empty():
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


## ISO-1: one painted slab-board image per panel; crew stay sprites on top. No stacks, no lights.
func _build_ship_iso(ship: ShipState, area: Rect2, parent: Node2D, is_enemy: bool) -> void:
	var img: Image = paint_panel(ship, area, is_enemy)
	var painted: Sprite2D = Sprite2D.new()
	painted.name = "Painted"
	painted.centered = false
	painted.texture = ImageTexture.create_from_image(img)
	painted.position = area.position
	painted.z_index = -10
	parent.add_child(painted)
	# ISO-3b: room badges are repeated above the (now taller) crew and turrets so they stay readable.
	var badges: Sprite2D = Sprite2D.new()
	badges.name = "Badges"
	badges.centered = false
	badges.texture = ImageTexture.create_from_image(badge_panel(ship, area, is_enemy))
	badges.position = area.position
	badges.z_index = 5
	parent.add_child(badges)
	# ISO-3b: machines are repeated as y-sorted sprites (sorted at their back-corner cell), so a
	# crew member standing behind another room's machine is drawn behind it.
	var mplan: Dictionary = _plan(ship)
	var mm: Dictionary = view_metrics(ship, area)
	var mo: Vector2 = mm["origin"]
	var img_o: Vector2i = Vector2i(int(mo.x - area.position.x), int(mo.y - area.position.y))
	var mtile: int = int(mm["cell"])
	for rv: Variant in mplan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var layer: Dictionary = IsoShipPainter.machine_layer(room, mtile, img_o, Vector2i(int(area.size.x), int(area.size.y)), is_enemy)
		if layer["image"] == null:
			continue
		var used: Rect2i = layer["rect"]
		var sort_at: Vector2 = (mo + Iso.cell_center(ShipLayout.rect(room).position, mtile)).floor() + Vector2(0.0, float(Iso.half_h(mtile)) * 0.5).floor()
		var ms: Sprite2D = Sprite2D.new()
		ms.name = "Machine_" + str(room.get("id", ""))
		ms.centered = false
		ms.texture = ImageTexture.create_from_image(layer["image"])
		ms.position = sort_at
		ms.offset = area.position + Vector2(used.position) - sort_at
		ms.set_meta("machine_room", str(room.get("id", "")))
		parent.add_child(ms)
	# Fire / breach overlays sit on the deck, under the crew.
	var hz_layer: _IsoHazardLayer = _IsoHazardLayer.new()
	hz_layer.name = "Hazards"
	hz_layer.map = self
	hz_layer.enemy = is_enemy
	hz_layer.z_index = -5
	parent.add_child(hz_layer)
	# ISO-2: turrets are 8-direction sprites, y-sorted with the crew, aimed in _sync_turrets.
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area)
	var idx: int = 0
	for mv: Variant in ShipPainter.exterior_of(plan).get("modules", []):
		if typeof(mv) != TYPE_DICTIONARY or str((mv as Dictionary).get("kind", "")) != "turret":
			continue
		var md: Dictionary = mv
		var spr: Sprite2D = Sprite2D.new()
		spr.name = "Turret%d" % idx
		spr.centered = false
		spr.set_meta("module", md)
		spr.set_meta("dir8", -1)
		spr.position = ((m["origin"] as Vector2) + Iso.to_screen(Vector2(float(md.get("x", 0)), float(md.get("y", 0))), int(m["cell"]))).floor()
		parent.add_child(spr)
		_turret_nodes["%s:%d" % ["enemy" if is_enemy else "player", idx]] = spr
		idx += 1
	_sync_turrets()


var _turret_nodes: Dictionary = {}  # "player:0" -> Sprite2D
var _turret_tex: Dictionary = {}


## Point every turret at its target: player guns at the aimed enemy room, enemy guns at the
## selected player room. Visual only (the sim has no turret facing).
func _sync_turrets() -> void:
	if combat == null or combat.enemy == null:
		return
	var enemy_c: Dictionary = room_centers(combat.enemy, true)
	var player_c: Dictionary = room_centers(combat.player, false)
	for k: Variant in _turret_nodes.keys():
		var spr: Sprite2D = _turret_nodes[k] as Sprite2D
		if spr == null or not is_instance_valid(spr):
			continue
		var enemy_side: bool = str(k).begins_with("enemy")
		var md: Dictionary = spr.get_meta("module", {})
		var target: Vector2 = Vector2.ZERO
		var has_target: bool = false
		if not enemy_side and enemy_c.has(aim_cursor):
			target = enemy_c[aim_cursor]
			has_target = true
		elif enemy_side and player_c.has(player_cursor):
			target = player_c[player_cursor]
			has_target = true
		var d: int = IsoShipPainter.data_dir8(md)
		if has_target:
			d = IsoShipPainter.dir8(Iso.screen_dir_to_plan((target - spr.position).normalized()))
		if int(spr.get_meta("dir8", -1)) == d and spr.texture != null:
			continue
		var m: Dictionary = view_metrics(combat.enemy if enemy_side else combat.player, area_for(enemy_side))
		var tw: int = int(m["cell"])
		var tkey: String = "%s|%d|%d" % [JSON.stringify(md), d, tw]
		var t: Dictionary = IsoShipPainter.turret_image(md, d, tw, enemy_side)
		if not _turret_tex.has(tkey + str(enemy_side)):
			_turret_tex[tkey + str(enemy_side)] = ImageTexture.create_from_image(t["image"])
		spr.texture = _turret_tex[tkey + str(enemy_side)]
		spr.offset = -Vector2(t["anchor"])
		spr.set_meta("dir8", d)


## Clicks on tall things (crew bodies, machines and their badges) select that room.
func _tall_hit(ship: ShipState, plan: Dictionary, origin: Vector2, tw: int, pos: Vector2) -> String:
	var side: String = "enemy" if ship != combat.player else "player"
	# Crew bodies first (they stand in front of everything on their cell).
	var best_y: float = -INF
	var crew_room: String = ""
	for k: Variant in _crew_nodes.keys():
		if not str(k).begins_with(side + ":"):
			continue
		var spr: Node2D = _crew_nodes[k] as Node2D
		if spr == null or not is_instance_valid(spr) or not spr.visible:
			continue
		var body: Rect2
		if spr is IsoCrewSprite:
			body = (spr as IsoCrewSprite).body_rect()
		else:
			var sc: float = spr.scale.x
			body = Rect2(spr.position + Vector2(-6.0, -26.0) * sc, Vector2(12.0, 27.0) * sc)
		if body.has_point(pos) and spr.position.y > best_y:
			best_y = spr.position.y
			crew_room = str(spr.get_meta("room", ""))
	if crew_room != "":
		return crew_room
	# Front-most machine wins (larger depth is drawn later, i.e. on top).
	var best: String = ""
	var best_depth: int = -1
	for rid: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		if IsoShipPainter.machine_hit(src, tw, pos - origin, side == "enemy"):
			var d: int = Iso.depth(ShipLayout.rect(src).position)
			if d > best_depth:
				best_depth = d
				best = rid
	return best


## Fire (3-frame flicker) and breach holes drawn on room tiles, under the crew.
func draw_hazards_iso(node: CanvasItem, is_enemy: bool) -> void:
	var frame: int = int(Time.get_ticks_msec() / 160) % IsoShipPainter.HAZARD_FRAMES
	for it: Dictionary in hazard_draw_list(is_enemy, frame):
		var tw: int = int(it["tw"])
		var key: String = "%s|%d|%d" % [it["kind"], int(it["frame"]), tw]
		if not _turret_tex.has(key):
			_turret_tex[key] = ImageTexture.create_from_image(IsoShipPainter.hazard_image(str(it["kind"]), int(it["frame"]), tw))
		node.draw_texture(_turret_tex[key], it["pos"])


## What the hazard layer draws: [{kind, frame, tw, pos (top-left), room}] (tests read this too).
func hazard_draw_list(is_enemy: bool, frame: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if combat == null:
		return out
	var ship: ShipState = combat.enemy if is_enemy else combat.player
	var hz: ShipHazards = combat.enemy_hazards if is_enemy else combat.player_hazards
	if ship == null or hz == null:
		return out
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area_for(is_enemy))
	var tw: int = int(m["cell"])
	var origin: Vector2 = m["origin"]
	for rid: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var cells: Array[Vector2i] = hazard_cells(src)
		if cells.is_empty():
			continue
		var items: Array = []
		if hz.is_on_fire(rid):
			for i: int in mini(3, cells.size()):
				items.append(["fire", frame + i, cells[i]])
		if hz.is_breached(rid):
			items.append(["breach", frame, cells[cells.size() - 1]])
		for itv: Variant in items:
			var a: Array = itv
			var n: Vector2 = origin + Iso.to_screen(Vector2(a[2] as Vector2i), tw)
			out.append({"kind": a[0], "frame": posmod(int(a[1]), IsoShipPainter.HAZARD_FRAMES), "tw": tw, "room": rid,
				"pos": (n - Vector2(float(tw) * 0.5, float(tw) * 0.5)).floor()})
	return out


## Cells hazards use in a room: the open floor (not the machine corner), back to front.
func hazard_cells(src: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = _iso_slots(src)
	out.reverse()
	return out


class _IsoHazardLayer:
	extends Node2D
	var map: ShipMapView
	var enemy: bool = false

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if map != null:
			map.draw_hazards_iso(self, enemy)


## ISO-3b: crew slots: the open cells, but cells standing right behind another room's machine
## (the machine's cell is one step in front: +x, +y or both) go last, so the taller crew are not
## hidden behind it. Hazards keep _iso_slots.
func _crew_slots(src: Dictionary, plan: Dictionary) -> Array[Vector2i]:
	var machines: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) == TYPE_DICTIONARY and str((rv as Dictionary).get("id", "")) != str(src.get("id", "")):
			machines[ShipLayout.rect(rv).position] = true
	var open: Array[Vector2i] = []
	var hidden: Array[Vector2i] = []
	for c: Vector2i in _iso_slots(src):
		if machines.has(c + Vector2i(1, 0)) or machines.has(c + Vector2i(0, 1)) or machines.has(c + Vector2i(1, 1)):
			hidden.append(c)
		else:
			open.append(c)
	open.append_array(hidden)
	return open


## Cells a room's crew stand on, front-most last; the back corner holds the machine.
func _iso_slots(src: Dictionary) -> Array[Vector2i]:
	var rc: Rect2i = ShipLayout.rect(src)
	var out: Array[Vector2i] = []
	for y: int in range(rc.position.y, rc.end.y):
		for x: int in range(rc.position.x, rc.end.x):
			var c: Vector2i = Vector2i(x, y)
			if c != rc.position:
				out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Iso.depth(a) > Iso.depth(b))
	return out


## Screen-space corners of a room's footprint on the deck (N, E, S, W).
func iso_room_quad(origin: Vector2, tw: int, src: Dictionary) -> PackedVector2Array:
	var rc: Rect2i = ShipLayout.rect(src)
	var a: Vector2 = Vector2(rc.position)
	var b: Vector2 = Vector2(rc.end)
	return PackedVector2Array([origin + Iso.to_screen(a, tw), origin + Iso.to_screen(Vector2(b.x, a.y), tw),
		origin + Iso.to_screen(b, tw), origin + Iso.to_screen(Vector2(a.x, b.y), tw)])


## Room centres in screen space (arrow-key navigation follows the screen, so it is diagonal
## on the plan in iso). Top-down: the placeholder layout centres, as before.
func room_centers(ship: ShipState, is_enemy: bool) -> Dictionary:
	var out: Dictionary = {}
	if not iso or use_placeholder:
		var layout: Dictionary = _layout(ship, area_for(is_enemy))
		for rid: String in layout.keys():
			out[rid] = (layout[rid] as Rect2).get_center()
		return out
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area_for(is_enemy))
	for rid2: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid2)
		if src.is_empty():
			continue
		var rc: Rect2i = ShipLayout.rect(src)
		out[rid2] = (m["origin"] as Vector2) + Iso.to_screen(Vector2(rc.position) + Vector2(rc.size) * 0.5, int(m["cell"]))
	return out


const ISO_PLAYER_CURSOR: Color = Color(1.0, 0.82, 0.22)
const ISO_TARGET: Color = Color(0.92, 0.22, 0.16)


func _draw_ship_hud_iso(ship: ShipState, plan: Dictionary, origin: Vector2, tw: int, is_enemy: bool, cursor: String) -> void:
	var hz: ShipHazards = null
	if combat != null:
		hz = combat.enemy_hazards if is_enemy else combat.player_hazards
	var danger: Dictionary = {} if is_enemy else danger_rooms()
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var q: PackedVector2Array = iso_room_quad(origin, tw, src)
		if rid == cursor:
			if is_enemy:
				_draw_hatch(src, origin, tw, ISO_TARGET)
			else:
				_draw_cell_tiles(src, origin, tw, ISO_PLAYER_CURSOR)
		if not is_enemy and danger.has(rid):
			_draw_danger(q)
		if int(room["damaged"]) > 0:
			_draw_quad_outline(q, Color(0.85, 0.2, 0.12), 1.0)
		# Power pips just inside the room's front (S) corner, left to right.
		var cap: int = int(room["power_cap"])
		var pwr: int = int(room["power"])
		var s: Vector2 = q[2]
		var x0: float = floorf(s.x - float(cap) * 2.5)
		for i: int in cap:
			var col: Color = Color(1.0, 0.86, 0.24) if i < pwr else Color(0.18, 0.2, 0.24)
			draw_rect(Rect2(x0 + float(i) * 5.0, s.y - 6.0, 4.0, 3.0), Color(0.05, 0.06, 0.08))
			draw_rect(Rect2(x0 + float(i) * 5.0 + 1.0, s.y - 5.0, 2.0, 1.0), col)
		# ISO-2: fire and breach are drawn on the board by the hazard layer (under the crew).


## Yellow tile outlines on every cell of the room (the "your move / your room" tiles).
func _draw_cell_tiles(src: Dictionary, origin: Vector2, tw: int, col: Color) -> void:
	var rc: Rect2i = ShipLayout.rect(src)
	draw_colored_polygon(iso_room_quad(origin, tw, src), Color(col, 0.18))
	for y: int in range(rc.position.y, rc.end.y):
		for x: int in range(rc.position.x, rc.end.x):
			var a: Vector2 = Vector2(x, y)
			var inset: float = 0.12
			var pts: PackedVector2Array = PackedVector2Array([
				origin + Iso.to_screen(a + Vector2(inset, inset), tw), origin + Iso.to_screen(a + Vector2(1.0 - inset, inset), tw),
				origin + Iso.to_screen(a + Vector2(1.0 - inset, 1.0 - inset), tw), origin + Iso.to_screen(a + Vector2(inset, 1.0 - inset), tw)])
			_draw_quad_outline(pts, col, 1.0)


## Red hatched danger tiles on the targeted room.
func _draw_hatch(src: Dictionary, origin: Vector2, tw: int, col: Color) -> void:
	var rc: Rect2i = ShipLayout.rect(src)
	var q: PackedVector2Array = iso_room_quad(origin, tw, src)
	draw_colored_polygon(q, Color(col, 0.2))
	var step: float = 0.25
	var x: float = float(rc.position.x) + step * 0.5
	while x < float(rc.end.x):
		draw_line(origin + Iso.to_screen(Vector2(x, rc.position.y), tw), origin + Iso.to_screen(Vector2(x, rc.end.y), tw), Color(col, 0.85), 1.0)
		x += step * 2.0
	_draw_quad_outline(q, col, 1.0)


const ISO_DANGER: Color = Color(1.0, 0.5, 0.12)


## ISO-4: player rooms an enemy gun is locked on (or a shot is flying at). Read from the sim
## state only; nothing new is simulated.
func danger_rooms() -> Dictionary:
	var out: Dictionary = {}
	if combat == null or combat.enemy_weapons == null:
		return out
	var st: Dictionary = combat.enemy_weapons.state_dict()
	for mv: Variant in st.get("mounts", []):
		if typeof(mv) == TYPE_DICTIONARY and str((mv as Dictionary).get("target", "")) != "":
			out[str((mv as Dictionary)["target"])] = true
	for sv: Variant in st.get("shots", []):
		if typeof(sv) == TYPE_DICTIONARY and str((sv as Dictionary).get("target", "")) != "":
			out[str((sv as Dictionary)["target"])] = true
	return out


## Orange dashed room outline plus a small warning wedge on the room's back (N) corner.
func _draw_danger(q: PackedVector2Array) -> void:
	for i: int in q.size():
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % q.size()]
		var n: int = maxi(2, int(a.distance_to(b) / 4.0))
		for k: int in n:
			if k % 2 == 0:
				draw_line(a.lerp(b, float(k) / float(n)), a.lerp(b, float(k + 1) / float(n)), ISO_DANGER, 2.0)
	var t: Vector2 = q[0] + Vector2(0, -3)
	draw_colored_polygon(PackedVector2Array([t + Vector2(0, -7), t + Vector2(4, 0), t + Vector2(-4, 0)]), CqbHudStyle.INK)
	draw_colored_polygon(PackedVector2Array([t + Vector2(0, -6), t + Vector2(3, -1), t + Vector2(-3, -1)]), ISO_DANGER)


func _draw_quad_outline(q: PackedVector2Array, col: Color, w: float) -> void:
	for i: int in q.size():
		draw_line(q[i], q[(i + 1) % q.size()], col, w)


## Dotted ballistic arc from the firing mount to the targeted room, with an arrowhead.
func _draw_attack_arrow() -> void:
	if combat == null or combat.enemy == null or aim_cursor == "" or not combat.enemy.rooms.has(aim_cursor):
		return
	var from_id: String = ""
	if combat.player.rooms.has(player_cursor) and ["railgun_mount", "pdc"].has(str(combat.player.rooms[player_cursor].get("system", ""))):
		from_id = player_cursor
	else:
		var ids: Array = combat.player.rooms.keys()
		ids.sort()
		for rid: Variant in ids:
			if str(combat.player.rooms[rid].get("system", "")) == "railgun_mount":
				from_id = str(rid)
				break
	if from_id == "":
		return
	var a: Vector2 = room_centers(combat.player, false).get(from_id, Vector2.ZERO)
	var b: Vector2 = room_centers(combat.enemy, true).get(aim_cursor, Vector2.ZERO)
	a.y -= 6.0
	var lift: float = maxf(30.0, absf(b.x - a.x) * 0.3)
	var ctrl: Vector2 = (a + b) * 0.5 - Vector2(0.0, lift)
	var n: int = 22
	var prev: Vector2 = a
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		var p: Vector2 = a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
		if i % 2 == 0 and i < n:
			draw_rect(Rect2(p.floor() - Vector2(1, 1), Vector2(4, 4)), Color(0.06, 0.07, 0.09))
			draw_rect(Rect2(p.floor(), Vector2(2, 2)), ISO_PLAYER_CURSOR)
		if i == n:
			var d: Vector2 = (p - prev).normalized()
			var perp: Vector2 = Vector2(-d.y, d.x)
			var tri: PackedVector2Array = PackedVector2Array([p, p - d * 8.0 + perp * 4.5, p - d * 8.0 - perp * 4.5])
			draw_colored_polygon(tri, ISO_PLAYER_CURSOR)
			_draw_quad_outline(tri, Color(0.06, 0.07, 0.09), 1.0)
		prev = p


## The painted hull + floor image for one panel (cached in ShipPainter / IsoShipPainter).
func paint_panel(ship: ShipState, area: Rect2, is_enemy: bool) -> Image:
	var plan: Dictionary = _plan(ship)
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var img_origin: Vector2i = Vector2i(int(origin.x - area.position.x), int(origin.y - area.position.y))
	if iso:
		return IsoShipPainter.paint(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy, _radiators_out(is_enemy))
	return ShipPainter.paint(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy, _radiators_out(is_enemy))


## ISO-3b: the badge-only layer matching paint_panel (iso boards only).
func badge_panel(ship: ShipState, area: Rect2, is_enemy: bool) -> Image:
	var plan: Dictionary = _plan(ship)
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var img_origin: Vector2i = Vector2i(int(origin.x - area.position.x), int(origin.y - area.position.y))
	return IsoShipPainter.badge_layer(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy)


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
		if iso:
			_sync_iso_crew(md, key, side, plan, origin, tile, parent, slot_in_room)
			continue
		var spr: CharacterSprite = _crew_nodes.get(key, null) as CharacterSprite
		if spr == null:
			var stale: Node = _crew_nodes.get(key, null) as Node
			if stale != null and is_instance_valid(stale):
				stale.queue_free()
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
		spr.set_meta("room", room_id)
		var src: Dictionary = _room_src(plan, room_id)
		if src.is_empty():
			continue
		var n: int = int(slot_in_room.get(room_id, 0))
		slot_in_room[room_id] = n + 1
		if iso:
			var slots: Array[Vector2i] = _iso_slots(src)
			var cell: Vector2i = slots[n % slots.size()] if not slots.is_empty() else ShipLayout.rect(src).position
			var isc: float = float(tile) / 32.0
			spr.scale = Vector2(isc, isc)
			# Prow is plan +x for the player (screen down-right), plan -x for the mirrored enemy.
			spr.set_facing_yaw(315.0 if side == "enemy" else 135.0)
			spr.position = (origin + Iso.cell_center(cell, tile)).floor() + Vector2(0.0, float(Iso.half_h(tile)) * 0.3)
			continue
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


## ISO-3: crew are IsoCrewSprite nodes drawn at the board's tile width. They face the move while
## walking, the room's machine while repairing / fighting a fire / sealing, and otherwise the
## side's resting direction (player: toward the prow, screen down-right; enemy: toward us).
const ISO_CREW_REST_PLAYER: int = 1
const ISO_CREW_REST_ENEMY: int = 2
const ISO_WORK_TASKS: Array[String] = ["repair", "extinguish", "seal"]


func _sync_iso_crew(md: Dictionary, key: String, side: String, plan: Dictionary, origin: Vector2, tile: int, parent: Node2D, slot_in_room: Dictionary) -> void:
	var room_id: String = str(md.get("room", ""))
	var spr: IsoCrewSprite = _crew_nodes.get(key, null) as IsoCrewSprite
	if spr == null:
		var stale: Node = _crew_nodes.get(key, null) as Node
		if stale != null and is_instance_valid(stale):
			stale.queue_free()
		spr = IsoCrewSprite.new()
		spr.name = "Crew_" + key.replace(":", "_")
		parent.add_child(spr)
		_crew_nodes[key] = spr
	spr.is_enemy = side == "enemy"
	spr.tw = tile
	spr.set_meta("room", room_id)
	# ISO-4b: player crew carry a small number tag (roster order) over the helmet.
	if side == "player":
		var ids: Array[String] = crew_ids_of(side)
		spr.tag = ids.find(str(md.get("id", ""))) + 1
		spr.tag_selected = str(md.get("id", "")) == selected_crew
	else:
		spr.tag = 0
	var alive: bool = bool(md.get("alive", true))
	var src: Dictionary = _room_src(plan, room_id)
	if src.is_empty():
		return
	var n: int = int(slot_in_room.get(room_id, 0))
	slot_in_room[room_id] = n + 1
	var slots: Array[Vector2i] = _crew_slots(src, plan)
	var cell: Vector2i = slots[n % slots.size()] if not slots.is_empty() else ShipLayout.rect(src).position
	var feet: Vector2 = (origin + Iso.cell_center(cell, tile)).floor() + Vector2(0.0, float(Iso.half_h(tile)) * 0.3).floor()
	spr.go_to(feet)
	var task: String = str(md.get("task", "idle"))
	if not alive:
		# ISO-3b: the fallen pose stays on the deck (lying toward the side's resting direction).
		spr.dir8 = ISO_CREW_REST_ENEMY if side == "enemy" else ISO_CREW_REST_PLAYER
		spr.anim = "dead"
	elif ISO_WORK_TASKS.has(task) and str(md.get("target", room_id)) == room_id:
		# Face the machine in the room's back corner.
		var mc: Vector2 = Vector2(ShipLayout.rect(src).position) + Vector2(0.5, 0.5)
		spr.dir8 = IsoShipPainter.dir8(mc - (Vector2(cell) + Vector2(0.5, 0.5)))
		spr.anim = "work"
	else:
		spr.dir8 = ISO_CREW_REST_ENEMY if side == "enemy" else ISO_CREW_REST_PLAYER
		spr.anim = "idle"
	spr.refresh()


func crew_ids_of(side: String) -> Array[String]:
	var out: Array[String] = []
	if combat == null:
		return out
	var crew: ShipCrew = combat.player_crew if side == "player" else combat.enemy_crew
	if crew != null:
		out = crew.member_ids()
	return out


func _plan(ship: ShipState) -> Dictionary:
	if combat == null or combat.registry == null or ship == null:
		return {}
	return combat.registry.ship(ship.ship_id)


func _room_src(plan: Dictionary, rid: String) -> Dictionary:
	return ShipLayout.room(plan, rid)


func area_for(is_enemy: bool) -> Rect2:
	# Equal panels in the A-08 layout; ISO-4 gives the player board the big panel.
	return ShipHudLayout.ship_tile_area(is_enemy, iso_layout())


## ISO-4: the iso boards use their own layout; placeholder and top-down keep A-08.
func iso_layout() -> bool:
	return iso and not use_placeholder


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
	if iso:
		return _iso_metrics(ship, area)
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


## ISO-1: tile width (`cell`, a multiple of 4) is the largest that fits; with `shared_cell` both
## panels take the smaller fit so the size difference stays honest (A-12 rule 4 carried over).
func _iso_metrics(ship: ShipState, area: Rect2) -> Dictionary:
	var plan: Dictionary = _plan(ship)
	var avail: Vector2 = area.size - Vector2(4, 4)
	var tw: int = IsoShipPainter.fit_tw(plan, avail)
	# ISO-4: each iso board takes its own largest fit (player 28px, enemy 20px today).
	if shared_cell and not iso_layout() and combat != null and combat.enemy != null and combat.player != null:
		var other: ShipState = combat.enemy if ship == combat.player else combat.player
		if other != ship:
			tw = mini(tw, IsoShipPainter.fit_tw(_plan(other), avail))
	var e: Rect2 = IsoShipPainter.extent(plan, tw)
	var origin: Vector2 = (area.position + (area.size - e.size) * 0.5 - e.position).floor()
	return {"origin": origin, "cell": tw, "tw": tw, "th": tw / 2, "iso": true, "extent": e, "bounds": view_bounds(ship)}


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
