class_name ShipLayout
extends RefCounted
## A-05/A-11: reads the top-down floor plan in data/ships/*.json (room x,y,w,h in 32px ship cells).
## A ship is one deck. Pure logic with no scene dependencies, so DataRegistry, tests and the ship view share it.
## Geometry rules mirror tools/data_rules.py `_check_ship_layout`.


## Room footprint in cells.
static func rect(room: Dictionary) -> Rect2i:
	return Rect2i(int(room.get("x", 0)), int(room.get("y", 0)), int(room.get("w", 0)), int(room.get("h", 0)))


## True when the rects share an area (touching edges do not count).
static func overlaps(a: Rect2i, b: Rect2i) -> bool:
	return a.intersects(b)


## True when the rects share a wall of at least one cell and do not overlap.
static func touches(a: Rect2i, b: Rect2i) -> bool:
	if a.intersects(b):
		return false
	if a.end.x == b.position.x or b.end.x == a.position.x:
		return minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y) >= 1.0
	if a.end.y == b.position.y or b.end.y == a.position.y:
		return minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x) >= 1.0
	return false


static func room(ship: Dictionary, id: String) -> Dictionary:
	for r: Variant in ship.get("rooms", []):
		if str((r as Dictionary).get("id", "")) == id:
			return r
	return {}


## The room covering `cell`, or an empty Dictionary for open hull.
static func room_at(ship: Dictionary, cell: Vector2i) -> Dictionary:
	for room: Variant in ship.get("rooms", []):
		var r: Dictionary = room
		if rect(r).has_point(cell):
			return r
	return {}


## Hull grid size in cells.
static func grid_size(ship: Dictionary) -> Vector2i:
	var g: Dictionary = ship.get("grid", {})
	return Vector2i(int(g.get("w", 0)), int(g.get("h", 0)))


## Where a link between two rooms physically sits: {"a_cell": cell in a, "b_cell": cell in b across
## the wall}, the middle cell of the shared wall. Empty when the rooms are not linked or do not touch.
static func link_anchor(ship: Dictionary, a_id: String, b_id: String) -> Dictionary:
	var a: Dictionary = room(ship, a_id)
	var b: Dictionary = room(ship, b_id)
	if a.is_empty() or b.is_empty() or not (b_id in a.get("links", [])):
		return {}
	var ra: Rect2i = rect(a)
	var rb: Rect2i = rect(b)
	if not touches(ra, rb):
		return {}
	if ra.end.x == rb.position.x or rb.end.x == ra.position.x:
		var y0: int = maxi(ra.position.y, rb.position.y)
		var y1: int = mini(ra.end.y, rb.end.y)
		var y: int = y0 + (y1 - y0 - 1) / 2
		var east: bool = ra.end.x == rb.position.x
		return {"a_cell": Vector2i(ra.end.x - 1 if east else ra.position.x, y),
			"b_cell": Vector2i(rb.position.x if east else rb.end.x - 1, y)}
	var x0: int = maxi(ra.position.x, rb.position.x)
	var x1: int = mini(ra.end.x, rb.end.x)
	var x: int = x0 + (x1 - x0 - 1) / 2
	var south: bool = ra.end.y == rb.position.y
	return {"a_cell": Vector2i(x, ra.end.y - 1 if south else ra.position.y),
		"b_cell": Vector2i(x, rb.position.y if south else rb.end.y - 1)}
