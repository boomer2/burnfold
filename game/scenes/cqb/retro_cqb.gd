class_name RetroCqb
extends RefCounted
## Orthogonal 3/4 CQB dressing from the retro pack. Walls, doors, consoles, lockers,
## pipes, crates and barrels keep the facing they were drawn with: nothing is rotated.
## Floor cells stay 16 px so the board's picking does not move. Visual only.

const CELL: int = 16
const VOID: Color = Color8(14, 16, 20)


static func cell_hash(c: Vector2i, salt: int) -> int:
	return absi((c.x * 73856093) ^ (c.y * 19349663) ^ (salt * 83492791)) & 65535


## Which wall picture a cell wears. `open_*` is true when that neighbour is inside the
## map and is not a wall. A south-facing room (floor to the south) gets wall_north or
## wall_pipes. A side opening gets wall_side. A corner that also opens south gets
## wall_corner. The south edge of the map keeps wall_north rather than a rotated panel.
static func wall_tile(open_n: bool, open_s: bool, open_e: bool, open_w: bool, h: int) -> String:
	var side: bool = open_e or open_w
	if open_s and side:
		return "wall_corner"
	if open_s:
		return "wall_pipes" if h % 4 == 0 else "wall_north"
	if side:
		return "wall_side"
	if open_n:
		return "wall_north"
	return "wall_north"


## Flip wall_side so its face points at the room on the west. Both sides open: leave it.
static func wall_flip(open_e: bool, open_w: bool) -> bool:
	return open_w and not open_e


static func role_for(u: CqbUnit, slot: int) -> String:
	if u == null or u.turret:
		return ""
	if u.side == CqbUnit.Side.ENEMY:
		if u.target:
			return "zealot"
		if u.enemy_type == "station_guard":
			return "sniper"
		if u.enemy_type.begins_with("turgan") or u.species == "turgan":
			return "breacher"
		return "zealot" if absi(u.id.hash()) % 3 == 0 else "raider"
	if u.captain or slot == 0:
		return "captain"
	if u.weapon.contains("carbine") or u.weapon.contains("rifle") or u.id.contains("gun"):
		return "gunner"
	if u.weapon.contains("med") or u.id.contains("doc") or u.id.contains("medic"):
		return "medic"
	return "engineer" if slot % 2 == 0 else "gunner"


static func bust_for(u: CqbUnit, slot: int, size: int) -> Image:
	var role: String = role_for(u, slot)
	if role == "":
		role = "breacher" if u != null and u.side == CqbUnit.Side.ENEMY else "captain"
	var dead: bool = u != null and (u.dead or u.downed)
	return RetroArt.bust(role, dead, size)


## The deck image (one 16 px stamp per cell) plus prop anchors that stand on it.
static func bake(g: CqbGrid, doors_open: Dictionary) -> Image:
	var img: Image = Image.create(g.width * CELL, g.height * CELL, false, Image.FORMAT_RGBA8)
	img.fill(VOID)
	for y: int in g.height:
		for x: int in g.width:
			_stamp(img, g, Vector2i(x, y), doors_open)
	return img


## Props in their authored orientation. `at` is the bottom-centre in board pixels.
static func props(g: CqbGrid) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			var kind: int = g.kind_at(c)
			var at: Vector2 = Vector2(c.x * CELL + CELL / 2, c.y * CELL + CELL)
			if kind == CqbGrid.Kind.COVER:
				var h: int = cell_hash(c, 3)
				if h % 5 == 0:
					out.append({"id": "prop_barrel", "at": at, "cell": c})
					out.append({"id": "hazard_fire", "at": at + Vector2(0, -2), "cell": c})
				elif h % 2 == 0:
					out.append({"id": "prop_crate_olive", "at": at, "cell": c})
				else:
					out.append({"id": "prop_crate_steel", "at": at, "cell": c})
			elif kind == CqbGrid.Kind.FLOOR:
				var north: Vector2i = c + Vector2i(0, -1)
				var west: Vector2i = c + Vector2i(-1, 0)
				var east: Vector2i = c + Vector2i(1, 0)
				if _is_wall(g, north) and cell_hash(c, 11) % 11 == 0:
					# Console faces the camera, sitting against the north bulkhead.
					out.append({"id": "prop_console", "at": at, "cell": c})
				elif (_is_wall(g, west) or _is_wall(g, east)) and cell_hash(c, 13) % 13 == 0:
					# Locker faces the camera. It is not turned to match the side wall.
					out.append({"id": "prop_locker", "at": at, "cell": c})
	return out


static func draw_shot(ci: CanvasItem, e: Dictionary) -> void:
	var a: Vector2 = e.get("from", Vector2.ZERO)
	var b: Vector2 = e.get("to", a)
	var hit: bool = bool(e.get("hit", false))
	_blit(ci, "fx_railgun_flash", a)
	_blit(ci, "fx_pdc_tracer", a.lerp(b, 0.55))
	if hit:
		_blit(ci, "fx_impact_sparks", b)
		_blit(ci, "fx_explosion_small", b)
	else:
		_blit(ci, "fx_impact_sparks", b)


static func _blit(ci: CanvasItem, id: String, at: Vector2) -> void:
	var tex: Texture2D = RetroArt.texture(id)
	if tex == null:
		return
	var s: Vector2 = tex.get_size()
	ci.draw_texture(tex, (at - s * 0.5).floor())


static func _stamp(img: Image, g: CqbGrid, c: Vector2i, doors_open: Dictionary) -> void:
	var kind: int = g.kind_at(c)
	var id: String = "floor_deck"
	var flip: bool = false
	if kind == CqbGrid.Kind.WALL:
		var open_n: bool = _open(g, c + Vector2i(0, -1))
		var open_s: bool = _open(g, c + Vector2i(0, 1))
		var open_e: bool = _open(g, c + Vector2i(1, 0))
		var open_w: bool = _open(g, c + Vector2i(-1, 0))
		id = wall_tile(open_n, open_s, open_e, open_w, cell_hash(c, 1))
		flip = id == "wall_side" and wall_flip(open_e, open_w)
	elif kind == CqbGrid.Kind.DOOR:
		_place(img, _floor_id(c), c, false)
		id = "door_airlock_open" if bool(doors_open.get(c, false)) else "door_airlock_closed"
	elif kind == CqbGrid.Kind.EXIT:
		id = "floor_elevator"
	else:
		id = _floor_id(c)
	_place(img, id, c, flip)


static func _floor_id(c: Vector2i) -> String:
	var h: int = cell_hash(c, 2)
	if h % 10 == 0:
		return "floor_scorch"
	if h % 8 == 0:
		return "floor_grate"
	return "floor_deck"


static func _place(img: Image, id: String, c: Vector2i, flip: bool) -> void:
	var src: Image = RetroArt.image(id, flip)
	if src == null:
		return
	var dx: int = int((float(CELL - src.get_width())) / 2.0)
	var dy: int = CELL - src.get_height()
	var dest: Vector2i = Vector2i(c.x * CELL, c.y * CELL)
	if src.get_width() != CELL or src.get_height() != CELL:
		dest = Vector2i(c.x * CELL + dx, c.y * CELL + dy)
	img.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), dest)


static func _open(g: CqbGrid, c: Vector2i) -> bool:
	return g.in_bounds(c) and g.kind_at(c) != CqbGrid.Kind.WALL


static func _is_wall(g: CqbGrid, c: Vector2i) -> bool:
	return g.in_bounds(c) and g.kind_at(c) == CqbGrid.Kind.WALL
