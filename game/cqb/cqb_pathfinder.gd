class_name CqbPathfinder
extends RefCounted
## Deterministic integer A* and reachability on a CqbGrid (M1-02, decision T4 in docs/M1_spec.md).
## Every step costs one cell (diagonals too, cqb_rules.movement.diagonal_cost_cells = 1). Ties are broken by
## (f, h, y, x) through one integer heap key, so the same grid and blockers always give the same path.

const _KEY_CELLS: int = 4096  # > width * height of any allowed map (40 x 22)


## Shortest path from `from` to `to`, excluding `from`, including `to`. Cells in `blocked` (other units)
## cannot be entered. Returns [] when `to` is unreachable, blocked, or equal to `from`.
@warning_ignore("integer_division")
## `doors_open` (M1-10, AI and sim bot routes): plan as if every closed door that is not stuck were open.
static func find_path(grid: CqbGrid, from: Vector2i, to: Vector2i, blocked: Array[Vector2i] = [],
		doors_open: bool = false) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reachable_to: bool = grid.is_walkable(to) or (doors_open and grid.kind_at(to) == CqbGrid.Kind.DOOR and not grid.is_door_stuck(to))
	if from == to or not reachable_to or to in blocked:
		return out
	var table: Array[PackedInt32Array] = grid.neighbor_table_doors_open() if doors_open else grid.neighbor_table()
	var w: int = grid.width
	var n_cells: int = w * grid.height
	var start: int = from.y * w + from.x
	var goal: int = to.y * w + to.x
	var g_cost: PackedInt32Array = PackedInt32Array()
	g_cost.resize(n_cells)
	g_cost.fill(-1)
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(n_cells)
	parent.fill(-1)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(n_cells)
	for b: Vector2i in blocked:
		if grid.in_bounds(b):
			closed[b.y * w + b.x] = 1
	g_cost[start] = 0
	var heap: Array[int] = []
	var h0: int = _h(from, to)
	_push(heap, _key(h0, h0, start))
	while not heap.is_empty():
		var idx: int = _pop(heap) % _KEY_CELLS
		if idx == goal:
			break
		if closed[idx] == 1:
			continue
		closed[idx] = 1
		var g: int = g_cost[idx] + 1
		for n: int in table[idx]:
			if closed[n] == 1:
				continue
			if g_cost[n] < 0 or g < g_cost[n]:
				g_cost[n] = g
				parent[n] = idx
				var h: int = maxi(absi(n % w - to.x), absi(n / w - to.y))
				_push(heap, _key(g + h, h, n))
	if parent[goal] < 0:
		return out
	var c: int = goal
	while c != start:
		out.append(Vector2i(c % w, c / w))
		c = parent[c]
	out.reverse()
	return out


## Cells reachable from `from` within `max_cells` steps -> step count (from itself excluded).
## Breadth-first in DIRS order; used for move-range previews.
@warning_ignore("integer_division")
static func reachable(grid: CqbGrid, from: Vector2i, max_cells: int, blocked: Array[Vector2i] = []) -> Dictionary:
	var w: int = grid.width
	var table: Array[PackedInt32Array] = grid.neighbor_table()
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * grid.height)
	for b: Vector2i in blocked:
		if grid.in_bounds(b):
			seen[b.y * w + b.x] = 1
	var start: int = from.y * w + from.x
	seen[start] = 1
	var dist: Dictionary = {}
	var frontier: PackedInt32Array = PackedInt32Array([start])
	for step: int in range(1, max_cells + 1):
		var next: PackedInt32Array = PackedInt32Array()
		for c: int in frontier:
			for n: int in table[c]:
				if seen[n] == 0:
					seen[n] = 1
					dist[Vector2i(n % w, n / w)] = step
					next.append(n)
		frontier = next
		if frontier.is_empty():
			break
	return dist


## Chebyshev distance: the exact step count on an open 8-way grid.
static func _h(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## Heap key: f, then h, then cell index (= row-major y, x). Unique per cell, so pops are fully ordered.
static func _key(f: int, h: int, index: int) -> int:
	return (f * 256 + h) * _KEY_CELLS + index


@warning_ignore("integer_division")
static func _push(heap: Array[int], v: int) -> void:
	heap.append(v)
	var i: int = heap.size() - 1
	while i > 0:
		var p: int = (i - 1) / 2
		if heap[p] <= heap[i]:
			break
		var t: int = heap[p]
		heap[p] = heap[i]
		heap[i] = t
		i = p


static func _pop(heap: Array[int]) -> int:
	var top: int = heap[0]
	var last: int = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i: int = 0
	var n: int = heap.size()
	while true:
		var l: int = 2 * i + 1
		var r: int = l + 1
		var m: int = i
		if l < n and heap[l] < heap[m]:
			m = l
		if r < n and heap[r] < heap[m]:
			m = r
		if m == i:
			break
		var t: int = heap[m]
		heap[m] = heap[i]
		heap[i] = t
		i = m
	return top
