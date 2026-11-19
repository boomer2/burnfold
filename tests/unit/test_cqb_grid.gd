extends GutTest
## M1-02: CqbGrid (map loader, cell kinds, doors, rooms, 8-way neighbours without corner cutting) and
## CqbPathfinder (deterministic integer A*, reachability).

const SMALL: String = "res://tests/fixtures/cqb/small_maps.json"

var reg: DataRegistry
var small: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	small = JSON.parse_string(FileAccess.get_file_as_string(SMALL))


func _grid(name: String) -> CqbGrid:
	var map: Dictionary = reg.cqb_map(name) if name == "m1_three_rooms" else small[name]
	return CqbGrid.from_map(map, reg.cqb_rules())


func test_loads_the_m1_map() -> void:
	var g: CqbGrid = _grid("m1_three_rooms")
	assert_eq([g.width, g.height], [30, 8])
	assert_eq(g.room_ids(), ["airlock", "crew_deck", "bridge"] as Array[String])
	assert_eq(g.room_of(Vector2i(2, 2)), "airlock")
	assert_eq(g.room_of(Vector2i(26, 2)), "bridge")
	assert_eq(g.room_of(Vector2i(9, 3)), "", "doors belong to no room")
	assert_eq(g.door_cells(), [Vector2i(9, 3), Vector2i(20, 3)] as Array[Vector2i])
	assert_eq(g.rooms_by_door(Vector2i(9, 3)), ["airlock", "crew_deck"] as Array[String])
	assert_true(g.is_exit(Vector2i(1, 1)))
	assert_eq((g.spawns["player"] as Array).size(), 4)
	assert_eq(g.spawns["enemies"][2]["enemy"], "bounty_target_c")
	assert_eq(g.spawns["enemies"][0]["patrol"][1], Vector2i(17, 6))


func test_cell_kinds_walking_and_sight() -> void:
	var g: CqbGrid = _grid("m1_three_rooms")
	var door: Vector2i = Vector2i(9, 3)
	assert_false(g.is_walkable(Vector2i(0, 0)), "wall")
	assert_false(g.is_walkable(Vector2i(3, 3)), "low cover blocks movement")
	assert_false(g.blocks_sight(Vector2i(3, 3)), "low cover does not block sight")
	assert_true(g.blocks_sight(Vector2i(0, 0)))
	assert_false(g.is_walkable(Vector2i(-1, 3)), "outside the map")
	assert_eq(g.door_state(door), CqbGrid.DoorState.CLOSED, "doors start closed (cqb_rules.grid.door_start_state)")
	assert_false(g.is_walkable(door))
	assert_true(g.blocks_sight(door))
	assert_true(g.set_door_open(door, true))
	assert_true(g.is_walkable(door))
	assert_false(g.blocks_sight(door))
	assert_eq(g.door_state(Vector2i(2, 2)), -1, "not a door")
	assert_false(g.set_door_open(Vector2i(2, 2), true))


func test_stuck_door_keeps_its_state() -> void:
	var g: CqbGrid = _grid("m1_three_rooms")
	var door: Vector2i = Vector2i(20, 3)
	g.set_door_open(door, true)
	assert_true(g.set_door_stuck(door, true))
	assert_false(g.set_door_open(door, false), "stuck open")
	assert_true(g.is_walkable(door))
	g.set_door_stuck(door, false)
	assert_true(g.set_door_open(door, false))


func test_eight_way_neighbours_in_fixed_order() -> void:
	var g: CqbGrid = _grid("open_room")
	assert_eq(g.neighbors(Vector2i(3, 2)), [Vector2i(3, 1), Vector2i(4, 1), Vector2i(4, 2), Vector2i(4, 3),
		Vector2i(3, 3), Vector2i(2, 3), Vector2i(2, 2), Vector2i(2, 1)] as Array[Vector2i])
	assert_eq(g.neighbors(Vector2i(1, 1)).size(), 3, "corner of the room")


func test_no_corner_cutting_past_walls_or_door_frames() -> void:
	var g: CqbGrid = _grid("corner")
	# (1,2) -> (2,3) would cut the wall corner at (2,2).
	assert_false(Vector2i(2, 3) in g.neighbors(Vector2i(1, 2)))
	assert_true(Vector2i(2, 3) in g.neighbors(Vector2i(1, 3)))
	assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(2, 3)).size(), 2, "goes around the corner")
	var two: CqbGrid = _grid("two_rooms")
	two.set_door_open(Vector2i(4, 2), true)
	assert_false(Vector2i(4, 2) in two.neighbors(Vector2i(3, 1)), "no diagonal step into a door frame")
	assert_true(Vector2i(4, 2) in two.neighbors(Vector2i(3, 2)))


func test_path_is_shortest_and_every_step_is_legal() -> void:
	var g: CqbGrid = _grid("open_room")
	var from: Vector2i = Vector2i(1, 1)
	var to: Vector2i = Vector2i(5, 3)
	var path: Array[Vector2i] = CqbPathfinder.find_path(g, from, to)
	assert_eq(path.size(), 4, "Chebyshev distance: diagonals cost one cell")
	assert_eq(path[-1], to)
	var prev: Vector2i = from
	for c: Vector2i in path:
		assert_true(c in g.neighbors(prev), "%s -> %s" % [prev, c])
		prev = c


func test_ties_resolve_the_same_way_every_time() -> void:
	# Many shortest paths exist from (1,1) to (5,2); the result is pinned so a change to tie-breaking shows up.
	var expected: Array[Vector2i] = [Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 2)]
	for i: int in 3:
		var g: CqbGrid = _grid("open_room")
		assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 1), Vector2i(5, 2)), expected, "run %d" % i)


func test_doors_and_units_block_paths() -> void:
	var g: CqbGrid = _grid("two_rooms")
	assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(7, 2)), [] as Array[Vector2i], "closed door")
	g.set_door_open(Vector2i(4, 2), true)
	var path: Array[Vector2i] = CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(7, 2))
	assert_eq(path.size(), 6)
	assert_true(Vector2i(4, 2) in path)
	var blocked: Array[Vector2i] = [Vector2i(4, 2)]
	assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(7, 2), blocked), [] as Array[Vector2i], "unit in the doorway")
	assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(1, 2)), [] as Array[Vector2i], "already there")
	assert_eq(CqbPathfinder.find_path(g, Vector2i(1, 2), Vector2i(0, 0)), [] as Array[Vector2i], "wall")


func test_reachable_counts_steps() -> void:
	var g: CqbGrid = _grid("open_room")
	var r: Dictionary = CqbPathfinder.reachable(g, Vector2i(1, 1), 2)
	assert_eq(int(r[Vector2i(3, 3)]), 2)
	assert_eq(int(r[Vector2i(2, 2)]), 1)
	assert_false(r.has(Vector2i(4, 1)), "3 steps away")
	assert_false(r.has(Vector2i(1, 1)), "start excluded")
	var blocked: Array[Vector2i] = [Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 2)]
	assert_eq(CqbPathfinder.reachable(g, Vector2i(1, 1), 5, blocked).size(), 0, "boxed in")


func test_all_pairs_on_the_m1_map_match_bfs_and_stay_fast() -> void:
	var g: CqbGrid = _grid("m1_three_rooms")
	for d: Vector2i in g.door_cells():
		g.set_door_open(d, true)
	var cells: Array[Vector2i] = g.walkable_cells()
	var dists: Dictionary = {}
	for a: Vector2i in cells:
		dists[a] = CqbPathfinder.reachable(g, a, 999)
	var pairs: int = 0
	var mismatches: int = 0
	var t0: int = Time.get_ticks_msec()
	for a: Vector2i in cells:
		for b: Vector2i in cells:
			if a == b:
				continue
			pairs += 1
			if CqbPathfinder.find_path(g, a, b).size() != int((dists[a] as Dictionary).get(b, -1)):
				mismatches += 1
	var ms: int = Time.get_ticks_msec() - t0
	gut.p("all pairs: %d paths in %d ms" % [pairs, ms])
	assert_eq(mismatches, 0)
	assert_gt(pairs, 10000)
	# M1-02 target is 1.5 s on the dev box (Q5, confirmed v1.2.10); the guard is looser for slower CI runners.
	assert_lt(ms, 3000, "all-pairs pathfinding too slow")


func test_bad_maps_report_the_registry_wording() -> void:
	var g: CqbGrid = CqbGrid.new()
	assert_false(g.load_map(small["uneven"], reg.cqb_rules()))
	assert_eq(g.errors, ["cqb_maps/uneven.json: rows[1]: length 4 != 5"] as Array[String])
	assert_false(g.load_map(small["unknown_cell"], reg.cqb_rules()))
	assert_eq(g.errors, ["cqb_maps/unknown_cell.json: rows[1]: unknown cell '?' at x=2"] as Array[String])
	assert_null(CqbGrid.from_map(small["uneven"], reg.cqb_rules()))
	assert_push_error("CqbGrid: cqb_maps/uneven.json: rows[1]: length 4 != 5")
