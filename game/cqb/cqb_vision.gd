class_name CqbVision
extends RefCounted
## CQB line of sight, vision range and noise (M1-04). Pure functions over a CqbGrid; CqbBattle adds units.
## T5: integer line between cell centres (Bresenham), drawn from the row-major smaller end so
## has_los(a, b) == has_los(b, a). Walls and closed doors block sight, low cover does not.
## A diagonal step squeezing between two sight-blocking cells is blocked (same rule as movement, Q4).
## Distances are Chebyshev (8-way grid, a diagonal counts as one cell).


static func distance(a: Vector2i, b: Vector2i) -> int:
	var d: Vector2i = (a - b).abs()
	return maxi(d.x, d.y)


## Cells on the line from a to b, both ends included, always in the same order for (a, b) and (b, a).
static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var p0: Vector2i = a
	var p1: Vector2i = b
	if CqbGrid.cell_less(b, a):
		p0 = b
		p1 = a
	var out: Array[Vector2i] = []
	var dx: int = absi(p1.x - p0.x)
	var dy: int = -absi(p1.y - p0.y)
	var sx: int = 1 if p0.x < p1.x else -1
	var sy: int = 1 if p0.y < p1.y else -1
	var err: int = dx + dy
	var c: Vector2i = p0
	while true:
		out.append(c)
		if c == p1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			c.x += sx
		if e2 <= dx:
			err += dx
			c.y += sy
	return out


static func has_los(grid: CqbGrid, a: Vector2i, b: Vector2i) -> bool:
	if not grid.in_bounds(a) or not grid.in_bounds(b):
		return false
	var ia: int = a.y * grid.width + a.x
	var ib: int = b.y * grid.width + b.x
	var key: int = mini(ia, ib) * grid.width * grid.height + maxi(ia, ib)
	var memo: Dictionary = grid.los_memo()
	if memo.has(key):
		return memo[key]
	var r: bool = _trace_los(grid, a, b)
	memo[key] = r
	return r


## Uncached line-of-sight walk (has_los memoises it per door state, M1-10).
static func _trace_los(grid: CqbGrid, a: Vector2i, b: Vector2i) -> bool:
	var line: Array[Vector2i] = line_cells(a, b)
	for i: int in range(1, line.size()):
		var prev: Vector2i = line[i - 1]
		var c: Vector2i = line[i]
		if c.x != prev.x and c.y != prev.y:
			if grid.blocks_sight(Vector2i(c.x, prev.y)) and grid.blocks_sight(Vector2i(prev.x, c.y)):
				return false
		if i < line.size() - 1 and grid.blocks_sight(c):
			return false
	return true


## In range (Chebyshev) and in line of sight.
static func can_see(grid: CqbGrid, from: Vector2i, to: Vector2i, range_cells: int) -> bool:
	return distance(from, to) <= range_cells and has_los(grid, from, to)


## Every cell `from` can see within range (walls included, so the screen can draw them), row-major order.
static func visible_cells(grid: CqbGrid, from: Vector2i, range_cells: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(maxi(0, from.y - range_cells), mini(grid.height, from.y + range_cells + 1)):
		for x: int in range(maxi(0, from.x - range_cells), mini(grid.width, from.x + range_cells + 1)):
			if has_los(grid, from, Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


## Detection range against a target in a stance with detect_mult_pct (stealth 50 -> half), integer.
@warning_ignore("integer_division")
static func detect_range(range_cells: int, detect_mult_pct: int) -> int:
	return range_cells * detect_mult_pct / 100


## Rooms a noise at `cell` reaches: the room(s) of the cell, then `radius` steps through doors.
## A door cell belongs to both rooms it joins. Closed doors stop the noise when closed_door_blocks is true.
## Result keeps the map's room order.
static func noise_rooms(grid: CqbGrid, cell: Vector2i, radius: int, closed_door_blocks: bool) -> Array[String]:
	var dist: Dictionary = {}
	var frontier: Array[String] = []
	var start: Array[String] = [grid.room_of(cell)]
	if grid.kind_at(cell) == CqbGrid.Kind.DOOR:
		start = grid.rooms_by_door(cell)
	for r: String in start:
		if r != "" and not dist.has(r):
			dist[r] = 0
			frontier.append(r)
	for step: int in radius:
		var next: Array[String] = []
		for door: Vector2i in grid.door_cells():
			if closed_door_blocks and grid.door_state(door) == CqbGrid.DoorState.CLOSED:
				continue
			var pair: Array[String] = grid.rooms_by_door(door)
			for r: String in pair:
				if frontier.has(r):
					for other: String in pair:
						if not dist.has(other):
							dist[other] = step + 1
							next.append(other)
		frontier = next
	var out: Array[String] = []
	for r: String in grid.room_ids():
		if dist.has(r):
			out.append(r)
	return out
