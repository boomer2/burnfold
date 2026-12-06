class_name CqbGrid
extends RefCounted
## CQB cell grid built from a data/cqb_maps/*.json map (M1-02). Cells are Vector2i(x, y), origin top-left.
## Pure logic (no nodes). Cell kinds and which kinds are walkable / block sight come from cqb_rules.grid,
## 8-way movement and the no-corner-cutting rule from cqb_rules.movement (confirmed v1.2.9, Q4).

enum Kind { WALL, FLOOR, DOOR, COVER, EXIT }
enum DoorState { OPEN, CLOSED }

const KIND_BY_NAME: Dictionary = {"wall": Kind.WALL, "floor": Kind.FLOOR, "door": Kind.DOOR, "cover": Kind.COVER, "exit": Kind.EXIT}
const DOOR_STATE_BY_NAME: Dictionary = {"open": DoorState.OPEN, "closed": DoorState.CLOSED}
## Neighbour order is fixed (N, NE, E, SE, S, SW, W, NW) so every search is deterministic.
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]

var map_id: String = ""
var width: int = 0
var height: int = 0
var diagonal: bool = true
var corner_cutting: bool = false
var errors: Array[String] = []
## {"player": Array[Vector2i], "enemies": Array[{"enemy": String, "cell": Vector2i, "patrol": Array[Vector2i]}]}
var spawns: Dictionary = {}

var _kinds: PackedInt32Array = PackedInt32Array()
var _walk_kinds: Array[int] = []
var _sight_kinds: Array[int] = []
var _room_ids: Array[String] = []
var _room_at: Dictionary = {}   # Vector2i -> room id
var _doors: Dictionary = {}     # Vector2i -> DoorState
var _stuck: Dictionary = {}     # Vector2i -> true (damaged door: state cannot change, M3 hooks this up)
var _nbr_table: Array[PackedInt32Array] = []  # cell index -> neighbour indices for the current door states
var _nbr_cache: Dictionary = {}   # door-state key -> table (M1-10: AI/bot route checks flip doors often)
var _los: Dictionary = {}         # pair key -> line of sight, for the current door states (CqbVision.has_los)
var _los_ready: bool = false
var _los_cache: Dictionary = {}   # door-state key -> pair dictionary
var _planner: AStarGrid2D = null  # route planner with every non-stuck door open (M1-10), built on first use


## Builds a grid from a map dictionary (DataRegistry.cqb_map) and cqb_rules. Returns null and push_errors
## ("cqb_maps/<id>.json: key: reason", the registry's wording) when the map cannot be used.
static func from_map(map: Dictionary, rules: Dictionary) -> CqbGrid:
	var g: CqbGrid = CqbGrid.new()
	if not g.load_map(map, rules):
		for e: String in g.errors:
			push_error("CqbGrid: " + e)
		return null
	return g


func load_map(map: Dictionary, rules: Dictionary) -> bool:
	errors.clear()
	map_id = str(map.get("id", ""))
	var grid_rules: Dictionary = rules.get("grid", {})
	var legend: Dictionary = grid_rules.get("legend", {})
	var mv: Dictionary = rules.get("movement", {})
	diagonal = bool(mv.get("diagonal", true))
	corner_cutting = bool(mv.get("corner_cutting", false))
	_walk_kinds = _kind_list(grid_rules.get("walkable", []))
	_sight_kinds = _kind_list(grid_rules.get("blocks_sight", []))
	var rows: Array = map.get("rows", [])
	if rows.is_empty():
		_error("rows", "must be a non-empty list of strings")
		return false
	width = str(rows[0]).length()
	height = rows.size()
	for y: int in height:
		if str(rows[y]).length() != width:
			_error("rows[%d]" % y, "length %d != %d" % [str(rows[y]).length(), width])
	if not errors.is_empty():
		return false
	_kinds.resize(width * height)
	_nbr_table = []
	_nbr_cache.clear()
	_los_ready = false
	_los_cache.clear()
	_planner = null
	_doors.clear()
	_stuck.clear()
	var start_state: int = int(DOOR_STATE_BY_NAME.get(str(grid_rules.get("door_start_state", "closed")), DoorState.CLOSED))
	for y: int in height:
		var r: String = rows[y]
		for x: int in width:
			if not legend.has(r[x]) or not KIND_BY_NAME.has(str(legend[r[x]])):
				_error("rows[%d]" % y, "unknown cell '%s' at x=%d" % [r[x], x])
				return false
			var k: int = int(KIND_BY_NAME[str(legend[r[x]])])
			_kinds[y * width + x] = k
			if k == Kind.DOOR:
				_doors[Vector2i(x, y)] = start_state
	_room_ids.clear()
	_room_at.clear()
	for room: Dictionary in map.get("rooms", []):
		var rid: String = str(room.get("id", ""))
		var rect: Array = room.get("rect", [0, 0, 0, 0])
		_room_ids.append(rid)
		for y: int in range(int(rect[1]), int(rect[1]) + int(rect[3])):
			for x: int in range(int(rect[0]), int(rect[0]) + int(rect[2])):
				if kind_at(Vector2i(x, y)) != Kind.WALL:
					_room_at[Vector2i(x, y)] = rid
	var sp: Dictionary = map.get("spawns", {})
	var players: Array[Vector2i] = []
	for c: Array in sp.get("player", []):
		players.append(_v(c))
	var foes: Array[Dictionary] = []
	for e: Dictionary in sp.get("enemies", []):
		var patrol: Array[Vector2i] = []
		for c: Array in e.get("patrol", []):
			patrol.append(_v(c))
		foes.append({"enemy": str(e.get("enemy", "")), "cell": _v(e.get("cell", [0, 0])), "patrol": patrol,
				"facing": int(e.get("facing", CqbTurret.DEFAULT_FACING)), "requires": str(e.get("requires", ""))})
	spawns = {"player": players, "enemies": foes}
	return true


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


## Kind of the cell; outside the map counts as wall.
func kind_at(c: Vector2i) -> int:
	if not in_bounds(c):
		return Kind.WALL
	return _kinds[c.y * width + c.x]


## True when a unit may stand on / pass through the cell (closed doors block).
func is_walkable(c: Vector2i) -> bool:
	var k: int = kind_at(c)
	if not (k in _walk_kinds):
		return false
	return k != Kind.DOOR or int(_doors.get(c, DoorState.CLOSED)) == DoorState.OPEN


## Walls and closed/stuck doors block sight; open doors and low cover do not.
func blocks_sight(c: Vector2i) -> bool:
	var k: int = kind_at(c)
	if k == Kind.DOOR:
		return int(_doors.get(c, DoorState.CLOSED)) == DoorState.CLOSED and k in _sight_kinds
	return k in _sight_kinds


func is_low_cover(c: Vector2i) -> bool:
	return kind_at(c) == Kind.COVER


func is_exit(c: Vector2i) -> bool:
	return kind_at(c) == Kind.EXIT


func door_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in _doors.keys():
		out.append(c)
	out.sort_custom(CqbGrid.cell_less)
	return out


## Door state, or -1 when the cell is not a door.
func door_state(c: Vector2i) -> int:
	return int(_doors.get(c, -1))


## Opens or closes a door. Stuck doors and non-doors refuse (returns false).
func set_door_open(c: Vector2i, open: bool) -> bool:
	if not _doors.has(c) or _stuck.has(c):
		return false
	_doors[c] = DoorState.OPEN if open else DoorState.CLOSED
	_nbr_table = []
	_los_ready = false
	return true


func is_door_stuck(c: Vector2i) -> bool:
	return _stuck.has(c)


## Locks (or frees) a door in its current state ("door system damaged: stuck open", GDD ch.8).
func set_door_stuck(c: Vector2i, stuck: bool) -> bool:
	if not _doors.has(c):
		return false
	if stuck:
		_stuck[c] = true
	else:
		_stuck.erase(c)
	_planner = null
	return true


func room_ids() -> Array[String]:
	return _room_ids.duplicate()


## Room id of the cell, or "" for doors, walls and cells outside every room.
func room_of(c: Vector2i) -> String:
	return str(_room_at.get(c, ""))


## Rooms touching a door (orthogonal neighbours), sorted.
func rooms_by_door(door: Vector2i) -> Array[String]:
	var out: Array[String] = []
	for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var r: String = room_of(door + d)
		if r != "" and not (r in out):
			out.append(r)
	out.sort()
	return out


## Cells a unit can step to from `c` in one move, in DIRS order. Diagonal steps need both orthogonal
## cells walkable when corner cutting is off (so no diagonal step through a door frame or past a wall corner).
func neighbors(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in DIRS:
		var n: Vector2i = c + d
		if not is_walkable(n):
			continue
		if d.x != 0 and d.y != 0:
			if not diagonal:
				continue
			if not corner_cutting and (not is_walkable(Vector2i(c.x + d.x, c.y)) or not is_walkable(Vector2i(c.x, c.y + d.y))):
				continue
		out.append(n)
	return out


## neighbors() for every cell as indices (y * width + x), built once and rebuilt after a door changes.
## Used by the pathfinder's hot loop.
func neighbor_table() -> Array[PackedInt32Array]:
	if _nbr_table.size() == width * height:
		return _nbr_table
	var key: String = _door_key()
	if _nbr_cache.has(key):
		_nbr_table = _nbr_cache[key]
		return _nbr_table
	_nbr_table = []
	for y: int in height:
		for x: int in width:
			var row: PackedInt32Array = PackedInt32Array()
			for n: Vector2i in neighbors(Vector2i(x, y)):
				row.append(n.y * width + n.x)
			_nbr_table.append(row)
	_nbr_cache[key] = _nbr_table
	return _nbr_table


## neighbor_table() as if every closed door that is not stuck were open (M1-10: AI and bot route planning).
## Cached like the normal tables; the real door states are restored before returning.
func neighbor_table_doors_open() -> Array[PackedInt32Array]:
	var saved: Dictionary = _doors.duplicate()
	var saved_table: Array[PackedInt32Array] = _nbr_table
	for c: Vector2i in _doors:
		if not _stuck.has(c):
			_doors[c] = DoorState.OPEN
	_nbr_table = []
	var t: Array[PackedInt32Array] = neighbor_table()
	_doors = saved
	_nbr_table = saved_table
	return t


## Built-in A* (C++) over the map with every non-stuck door open: the AI and the sim bot plan routes with it
## (M1-10 speed). 8-way, no corner cutting, every step costs 1 (Chebyshev). Callers mark units solid and
## restore them. Paths may differ from CqbPathfinder on ties but have the same length.
func route_planner() -> AStarGrid2D:
	if _planner != null:
		return _planner
	var a: AStarGrid2D = AStarGrid2D.new()
	a.region = Rect2i(0, 0, width, height)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES if not corner_cutting else AStarGrid2D.DIAGONAL_MODE_ALWAYS
	if not diagonal:
		a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a.default_compute_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_CHEBYSHEV
	a.update()
	for y: int in height:
		for x: int in width:
			var c: Vector2i = Vector2i(x, y)
			var k: int = kind_at(c)
			var open_door: bool = k == Kind.DOOR and (not _stuck.has(c) or int(_doors[c]) == DoorState.OPEN)
			a.set_point_solid(c, not (open_door or (k != Kind.DOOR and k in _walk_kinds)))
	_planner = a
	return a


## Line-of-sight memo for the current door states (filled by CqbVision.has_los). Sight only depends on
## the cells and the doors, so a result stays valid until a door changes; each door state keeps its own memo.
func los_memo() -> Dictionary:
	if not _los_ready:
		var key: String = _door_key()
		if not _los_cache.has(key):
			_los_cache[key] = {}
		_los = _los_cache[key]
		_los_ready = true
	return _los


## One character per door (sorted cells): "1" open, "0" closed. Tables only depend on door states.
func _door_key() -> String:
	var key: String = ""
	for c: Vector2i in door_cells():
		key += "1" if int(_doors[c]) == DoorState.OPEN else "0"
	return key


func walkable_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in height:
		for x: int in width:
			if is_walkable(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


## Row-major order (y, then x): the tie-break used everywhere in CQB.
static func cell_less(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)


func _error(key: String, reason: String) -> void:
	errors.append("cqb_maps/%s.json: %s: %s" % [map_id, key, reason])


static func _kind_list(names: Variant) -> Array[int]:
	var out: Array[int] = []
	if typeof(names) == TYPE_ARRAY:
		for n: Variant in names:
			if KIND_BY_NAME.has(str(n)):
				out.append(int(KIND_BY_NAME[str(n)]))
	return out


static func _v(c: Variant) -> Vector2i:
	var a: Array = c if typeof(c) == TYPE_ARRAY else [0, 0]
	return Vector2i(int(a[0]), int(a[1]))
