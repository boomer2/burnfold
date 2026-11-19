extends GutTest
## M1-04: CqbVision (integer line of sight, vision range, detection, noise rooms) and the CqbBattle wrappers.

const SMALL: String = "res://tests/fixtures/cqb/small_maps.json"
const MAP: String = "m1_three_rooms"
const DOOR_A: Vector2i = Vector2i(9, 3)
const DOOR_B: Vector2i = Vector2i(20, 3)

var reg: DataRegistry
var small: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	small = JSON.parse_string(FileAccess.get_file_as_string(SMALL))


func _grid() -> CqbGrid:
	return CqbGrid.from_map(reg.cqb_map(MAP), reg.cqb_rules())


func _battle() -> CqbBattle:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 3, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}])
	assert_not_null(b)
	return b


func test_los_is_symmetric_on_every_cell_pair() -> void:
	var g: CqbGrid = _grid()
	g.set_door_open(DOOR_A, true)
	var pairs: int = 0
	var bad: Array = []
	var seen: int = 0
	for ay: int in g.height:
		for ax: int in g.width:
			for by: int in g.height:
				for bx: int in g.width:
					var a: Vector2i = Vector2i(ax, ay)
					var b: Vector2i = Vector2i(bx, by)
					if not CqbGrid.cell_less(a, b):
						continue
					pairs += 1
					var ab: bool = CqbVision.has_los(g, a, b)
					if ab != CqbVision.has_los(g, b, a) or CqbVision.line_cells(a, b) != CqbVision.line_cells(b, a):
						bad.append([a, b])
					if ab:
						seen += 1
	assert_eq(pairs, 240 * 239 / 2)
	assert_eq(bad, [], "asymmetric pairs")
	assert_between(seen, 1000, pairs - 1, "some pairs see each other, not all")


func test_line_cells_are_contiguous_8_way() -> void:
	var line: Array[Vector2i] = CqbVision.line_cells(Vector2i(2, 2), Vector2i(7, 5))
	assert_eq(line.front(), Vector2i(2, 2))
	assert_eq(line.back(), Vector2i(7, 5))
	assert_eq(line.size(), 6, "Chebyshev distance 5 -> 6 cells")
	for i: int in range(1, line.size()):
		assert_eq(CqbVision.distance(line[i - 1], line[i]), 1)


func test_walls_block_and_low_cover_does_not() -> void:
	var g: CqbGrid = _grid()
	assert_true(CqbVision.has_los(g, Vector2i(2, 2), Vector2i(7, 5)), "same room")
	assert_false(CqbVision.has_los(g, Vector2i(2, 2), Vector2i(12, 2)), "wall column x=9")
	assert_true(g.is_low_cover(Vector2i(3, 3)) and g.is_low_cover(Vector2i(4, 3)))
	assert_true(CqbVision.has_los(g, Vector2i(2, 3), Vector2i(6, 3)), "low cover never blocks sight (T5)")
	assert_true(CqbVision.has_los(g, Vector2i(1, 1), Vector2i(9, 1)), "a blocking end cell is still seen (walls are drawn)")


func test_doors_block_only_when_closed() -> void:
	var g: CqbGrid = _grid()
	assert_false(CqbVision.has_los(g, Vector2i(5, 3), Vector2i(14, 3)))
	assert_true(CqbVision.has_los(g, Vector2i(8, 3), DOOR_A), "the closed door itself is visible")
	g.set_door_open(DOOR_A, true)
	assert_true(CqbVision.has_los(g, Vector2i(5, 3), Vector2i(14, 3)))
	assert_false(CqbVision.can_see(g, Vector2i(5, 3), Vector2i(14, 3), 8), "distance 9 > range 8")
	assert_true(CqbVision.can_see(g, Vector2i(6, 3), Vector2i(14, 3), 8))


func test_no_sight_through_a_diagonal_wall_corner() -> void:
	var g: CqbGrid = CqbGrid.from_map(small["corner"], reg.cqb_rules())
	assert_true(g.blocks_sight(Vector2i(3, 1)) and g.blocks_sight(Vector2i(2, 2)))
	assert_false(CqbVision.has_los(g, Vector2i(2, 1), Vector2i(3, 2)))
	assert_false(CqbVision.has_los(g, Vector2i(3, 2), Vector2i(2, 1)))
	assert_true(CqbVision.has_los(g, Vector2i(3, 2), Vector2i(2, 3)), "one wall on the side does not block")


func test_visible_cells_range_order_and_blackout() -> void:
	var b: CqbBattle = _battle()
	var cells: Array[Vector2i] = b.visible_cells("cap")
	assert_true(cells.has(Vector2i(8, 6)))
	assert_true(cells.has(Vector2i(9, 2)), "the wall is visible")
	assert_false(cells.has(Vector2i(12, 3)), "behind the closed door")
	for i: int in range(1, cells.size()):
		assert_true(CqbGrid.cell_less(cells[i - 1], cells[i]), "row-major order")
	for c: Vector2i in cells:
		assert_lte(CqbVision.distance(c, Vector2i(2, 2)), 8)
	b.blackout = true
	assert_eq(b.vision_range(b.unit("cap")), int(reg.cqb_rules()["vision"]["blackout_range_cells"]))
	for c: Vector2i in b.visible_cells("cap"):
		assert_lte(CqbVision.distance(c, Vector2i(2, 2)), 2)


func test_stealth_halves_detection_range() -> void:
	var b: CqbBattle = _battle()
	var thug: CqbUnit = b.unit("syndicate_thug_0")
	thug.cell = Vector2i(7, 2)
	assert_true(b.can_detect(thug.id, "cap"), "normal stance, distance 5 <= 8")
	assert_true(b.apply(CqbAction.stance("cap", "stealth"))["ok"])
	assert_eq(CqbVision.detect_range(8, 50), 4)
	assert_false(b.can_detect(thug.id, "cap"), "stealth: distance 5 > 4")
	assert_true(b.can_see(thug.id, "cap"), "plain sight ignores stance")
	thug.cell = Vector2i(6, 2)
	assert_true(b.can_detect(thug.id, "cap"))
	thug.cell = Vector2i(12, 2)
	assert_false(b.can_see(thug.id, "cap"), "wall between")


func test_noise_rooms_follow_open_doors_and_radius() -> void:
	var g: CqbGrid = _grid()
	var shot: int = int(reg.cqb_rules()["noise"]["shot_rooms"])
	var blast: int = int(reg.cqb_rules()["noise"]["explosion_rooms"])
	assert_eq(CqbVision.noise_rooms(g, Vector2i(5, 3), shot, true), ["airlock"] as Array[String], "closed door stops it")
	assert_eq(CqbVision.noise_rooms(g, Vector2i(5, 3), shot, false), ["airlock", "crew_deck"] as Array[String])
	g.set_door_open(DOOR_A, true)
	assert_eq(CqbVision.noise_rooms(g, Vector2i(5, 3), shot, true), ["airlock", "crew_deck"] as Array[String])
	assert_eq(CqbVision.noise_rooms(g, Vector2i(5, 3), blast, true), ["airlock", "crew_deck"] as Array[String], "door B closed")
	g.set_door_open(DOOR_B, true)
	assert_eq(CqbVision.noise_rooms(g, Vector2i(5, 3), blast, true), ["airlock", "crew_deck", "bridge"] as Array[String])
	assert_eq(CqbVision.noise_rooms(g, DOOR_B, 0, true), ["crew_deck", "bridge"] as Array[String], "a door joins two rooms")
	assert_eq(CqbVision.noise_rooms(g, Vector2i(9, 0), 1, true), [] as Array[String], "walls are in no room")


func test_noise_targets_and_door_noise_wake_enemies_once() -> void:
	var b: CqbBattle = _battle()
	assert_eq(b.noise_targets(Vector2i(5, 3), "shot"), [] as Array[String])
	assert_eq(b.noise_targets(Vector2i(5, 3), "explosion"), [] as Array[String], "both doors closed")
	assert_true(b.apply(CqbAction.stance("cap", "sprint"))["ok"])
	assert_true(b.apply(CqbAction.move("cap", Vector2i(8, 3)))["ok"])
	b.apply(CqbAction.end_turn())
	b.apply(CqbAction.end_turn())
	assert_true(b.apply(CqbAction.stance("cap", "normal"))["ok"])
	var r: Dictionary = b.apply(CqbAction.door("cap", DOOR_A, true))
	assert_true(r["ok"])
	assert_eq(r["alerted"], ["syndicate_thug_0"] as Array[String], "door noise reaches both rooms of the door")
	assert_true(b.unit("syndicate_thug_0").alerted)
	assert_false(b.unit("turgan_bruiser_0").alerted)
	assert_eq(b.noise_targets(Vector2i(5, 3), "shot"), [] as Array[String], "already alerted enemies are not listed again")
	assert_true(b.state_dict()["units"][1]["alerted"])
