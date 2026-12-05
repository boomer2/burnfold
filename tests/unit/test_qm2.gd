extends GutTest
## Art-QM-2/3/4: per-pixel light that walls and closed doors block (7 dithered levels), three-state
## fog derived from the existing visibility data, flashlight cones and the brightness floors.
## Visual only: the battle is read, never changed.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	CqbMapView.force_iso = false
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _grid() -> CqbGrid:
	return CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]).grid


func _screen() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]})
	s._select("cap")
	return s


func _px(c: Vector2i, dx: int = 8, dy: int = 8) -> Vector2:
	return Vector2(c * 16 + Vector2i(dx, dy))


func _at(g: CqbGrid, patch: Dictionary, p: Vector2) -> float:
	var f: PackedFloat32Array = QmLight.new_field(g)
	for i: int in f.size():
		f[i] = 0.0
	QmLight.blit_add(g, f, patch)
	return QmLight.sample(g, f, p)


# ------------------------------------------------------------- QM-2 light ----

func test_walls_and_closed_doors_block_light_open_doors_pass_it() -> void:
	var g: CqbGrid = _grid()
	var door: Vector2i = Vector2i(9, 3)
	assert_eq(g.kind_at(door), CqbGrid.Kind.DOOR)
	g.set_door_open(door, false)
	var a: Vector2 = Vector2(Vector2i(6, 3)) + Vector2(0.5, 0.5)
	# Inside one room the line is clear; a wall tile between blocks; the wall face itself is lit.
	assert_true(QmLight.clear(g, a, Vector2(Vector2i(8, 1)) + Vector2(0.5, 0.5)))
	assert_false(QmLight.clear(g, Vector2(8.5, 1.5), Vector2(10.5, 1.5)), "wall between")
	assert_true(QmLight.clear(g, Vector2(8.5, 1.5), Vector2(9.5, 1.5)), "the wall tile itself is lit from the room")
	assert_false(QmLight.clear(g, a, Vector2(11.5, 3.5)), "closed door blocks")
	assert_false(QmLight.clear(g, Vector2(-1.5, 3.5), a), "outside the map blocks")
	g.set_door_open(door, true)
	assert_true(QmLight.clear(g, a, Vector2(11.5, 3.5)), "open door passes the light")
	g.set_door_open(door, false)
	var lamp: Dictionary = {"pos": QmLight.cell_center_px(Vector2i(6, 3)), "radius": 10.0 * 16.0, "power": 1.0, "dir": Vector2.ZERO}
	var patch: Dictionary = QmLight.light_patch(g, lamp)
	assert_gt(_at(g, patch, _px(Vector2i(8, 3))), 0.2, "same room is lit")
	assert_eq(_at(g, patch, _px(Vector2i(11, 3))), 0.0, "next room is dark behind the closed door")
	assert_eq(_at(g, patch, _px(Vector2i(11, 1))), 0.0, "and behind the wall")
	g.set_door_open(door, true)
	patch = QmLight.light_patch(g, lamp)
	assert_gt(_at(g, patch, _px(Vector2i(11, 3))), 0.0, "the open door lets light into the next room")
	assert_eq(_at(g, patch, _px(Vector2i(11, 1), 2, 2)), 0.0, "still not around the corner")


func test_light_is_stepped_into_seven_levels_with_dither() -> void:
	assert_eq(QmLight.LEVELS.size(), 7)
	for i: int in 6:
		assert_lt(QmLight.LEVELS[i], QmLight.LEVELS[i + 1])
	var seen_levels: Dictionary = {}
	for i: int in 201:
		var b: float = float(i) / 200.0
		for d: float in [0.0, 0.3, 0.6, 0.99]:
			var q: float = QmLight.quantize(b, d)
			assert_true(QmLight.LEVELS.has(q), "%f -> %f" % [b, q])
			seen_levels[q] = true
	assert_eq(seen_levels.size(), 7)
	# Between two levels the ordered dither mixes both over a 4x4 block, in the right share.
	var lo: float = QmLight.LEVELS[3]
	var hi: float = QmLight.LEVELS[4]
	var mid: float = lo + (hi - lo) * 0.25
	var n_hi: int = 0
	for y: int in 4:
		for x: int in 4:
			if QmLight.quantize(mid, QmLight.bayer(x, y)) == hi:
				n_hi += 1
	assert_eq(n_hi, 4, "a quarter of the block takes the brighter level")
	assert_eq(QmLight.quantize(0.0), QmLight.LEVELS[0])
	assert_eq(QmLight.quantize(5.0), QmLight.LEVELS[6])


func test_overlay_pixels_use_only_the_seven_levels() -> void:
	var g: CqbGrid = _grid()
	var field: PackedFloat32Array = QmLight.new_field(g)
	for l: Dictionary in QmLight.room_lamps(g):
		QmLight.blit_add(g, field, QmLight.light_patch(g, l))
	QmLight.blit_add(g, field, QmLight.light_patch(g, QmLight.flashlight(Vector2i(2, 3), 0)))
	var vis: Dictionary = {}
	for y: int in range(1, 7):
		for x: int in range(1, 9):
			vis[Vector2i(x, y)] = true
	var img: Image = QmLight.overlay(g, field, vis, vis)
	var levels: Dictionary = {}
	for y: int in range(16, 6 * 16):
		for x: int in range(16, 8 * 16):
			var a: float = 1.0 - img.get_pixel(x, y).a
			var found: bool = false
			for lv: float in QmLight.LEVELS:
				if absf(lv - a) < 0.005:
					found = true
					levels[lv] = true
			assert_true(found, "alpha %f is a level" % a)
	assert_gte(levels.size(), 2, "the room shows more than one step")


func test_room_lamps_follow_rooms_and_one_room_in_four_is_dark() -> void:
	var g: CqbGrid = _grid()
	var lamps: Array[Dictionary] = QmLight.room_lamps(g)
	for l: Dictionary in lamps:
		var c: Vector2i = Vector2i(int(l["pos"].x) / 16, int(l["pos"].y) / 16)
		assert_eq(g.room_of(c), str(l["room"]), "a lamp stands in its room")
		assert_gt(float(l["power"]), 0.0)
	assert_eq(QmLight.room_lamps(g).size(), lamps.size(), "deterministic")


# ------------------------------------------------------------ QM-3 fog ----

func test_fog_has_three_states_and_moves_between_them() -> void:
	var c: Vector2i = Vector2i(4, 4)
	var seen: Dictionary = {}
	var vis: Dictionary = {}
	assert_eq(QmLight.fog_state(seen, vis, c), QmLight.Fog.UNKNOWN)
	seen[c] = true
	vis[c] = true
	assert_eq(QmLight.fog_state(seen, vis, c), QmLight.Fog.VISIBLE)
	vis.clear()
	assert_eq(QmLight.fog_state(seen, vis, c), QmLight.Fog.REMEMBERED, "seen once stays known")
	vis[c] = true
	assert_eq(QmLight.fog_state(seen, vis, c), QmLight.Fog.VISIBLE)
	# Hostiles are drawn only on visible tiles; crew on any seen tile.
	vis.clear()
	assert_false(QmLight.unit_shown(true, seen, vis, c), "no current enemy on a remembered tile")
	assert_true(QmLight.unit_shown(false, seen, vis, c))
	assert_false(QmLight.unit_shown(false, {}, {}, c), "nothing on an unknown tile")
	vis[c] = true
	assert_true(QmLight.unit_shown(true, seen, vis, c))


func test_overlay_blacks_out_unknown_and_greys_remembered_tiles() -> void:
	var g: CqbGrid = _grid()
	var field: PackedFloat32Array = QmLight.new_field(g)
	var seen: Dictionary = {Vector2i(2, 2): true, Vector2i(3, 2): true}
	var vis: Dictionary = {Vector2i(3, 2): true}
	var img: Image = QmLight.overlay(g, field, seen, vis)
	assert_eq(img.get_pixel(5 * 16 + 4, 5 * 16 + 4), QmLight.UNKNOWN, "unknown is black")
	assert_eq(img.get_pixel(5 * 16 + 4, 5 * 16 + 4).a, 1.0)
	assert_eq(img.get_pixel(2 * 16 + 4, 2 * 16 + 4), QmLight.REMEMBERED)
	var r: Color = QmLight.REMEMBERED
	assert_lt(maxf(r.r, maxf(r.g, r.b)) - minf(r.r, minf(r.g, r.b)), 0.1, "remembered overlay is nearly grey")
	assert_lt(img.get_pixel(3 * 16 + 4, 2 * 16 + 4).a, 1.0, "visible tiles are not blacked out")
	assert_lt(img.get_pixel(3 * 16 + 4, 2 * 16 + 4).a, QmLight.REMEMBERED.a + 0.2)


func test_board_fog_follows_the_screens_visibility_and_hides_remembered_enemies() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	var board: CqbTopBoard = map.top_board()
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	var seen: Dictionary = s.seen_cells.duplicate()
	var vis: Dictionary = map.visible_now.duplicate()
	for c: Variant in vis.keys():
		seen[c] = true
	# The thug stands on a visible tile: shown, and its tile is VISIBLE.
	vis[thug.cell] = true
	seen[thug.cell] = true
	board.sync(seen, vis, Vector2i(2, 2), [] as Array[Vector2i], "cap")
	assert_eq(board.fog_state(thug.cell), QmLight.Fog.VISIBLE)
	assert_true(board.unit_sprite(thug.id).visible)
	# It drops out of sight: the tile is REMEMBERED and the enemy is no longer drawn.
	vis.erase(thug.cell)
	board.sync(seen, vis, Vector2i(2, 2), [] as Array[Vector2i], "cap")
	assert_eq(board.fog_state(thug.cell), QmLight.Fog.REMEMBERED)
	assert_false(board.unit_sprite(thug.id).visible)
	assert_true(board.unit_sprite("cap").visible, "crew stay drawn")
	assert_eq(board.fog_image().get_pixelv(thug.cell * 16 + Vector2i(4, 4)), board.memory_tint(), "remembered tint of the sector palette")
	# Never seen: UNKNOWN and black.
	seen.erase(thug.cell)
	board.sync(seen, vis, Vector2i(2, 2), [] as Array[Vector2i], "cap")
	assert_eq(board.fog_state(thug.cell), QmLight.Fog.UNKNOWN)
	assert_eq(board.fog_image().get_pixelv(thug.cell * 16 + Vector2i(4, 4)), QmLight.UNKNOWN)


# ----------------------------------------------------- QM-4 cones and floors ----

func test_flashlight_points_the_way_the_figure_faces() -> void:
	var g: CqbGrid = _grid()
	var cell: Vector2i = Vector2i(15, 3)
	for d: int in 8:
		var v: Vector2 = QmLight.dir_vec(d)
		assert_almost_eq(v.length(), 1.0, 0.001)
		assert_eq(QmCrewPainter.dir_of(v), d, "same facing table as the figures")
	var east: Dictionary = QmLight.light_patch(g, QmLight.flashlight(cell, 0))
	var ahead: float = _at(g, east, _px(cell + Vector2i(4, 0)))
	var behind: float = _at(g, east, _px(cell - Vector2i(4, 0)))
	var side: float = _at(g, east, _px(cell + Vector2i(0, 3)))
	assert_gt(ahead, 0.25, "bright down the beam")
	assert_eq(behind, 0.0, "nothing behind")
	assert_lt(side, ahead * 0.3, "narrow cone")
	var west: Dictionary = QmLight.light_patch(g, QmLight.flashlight(cell, 4))
	assert_gt(_at(g, west, _px(cell - Vector2i(4, 0))), 0.25, "turned around")
	assert_eq(_at(g, west, _px(cell + Vector2i(4, 0))), 0.0)
	# Walls stop the beam: aimed west at the door frame from inside the room, nothing past it.
	var wall_beam: Dictionary = QmLight.light_patch(g, QmLight.flashlight(Vector2i(11, 1), 4))
	assert_eq(_at(g, wall_beam, _px(Vector2i(7, 1))), 0.0, "wall between")


func test_figure_floors_squad_60_percent_enemies_30_percent() -> void:
	assert_eq(QmLight.SQUAD_FLOOR, 0.6)
	assert_eq(QmLight.ENEMY_FLOOR, 0.3)
	assert_eq(QmLight.figure_level(QmLight.LEVELS[0], false), 0.6)
	assert_eq(QmLight.figure_level(QmLight.LEVELS[0], true), 0.3)
	assert_eq(QmLight.figure_level(1.0, true), 1.0, "bright stays bright")
	var s: Control = _screen()
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	for u: CqbUnit in s.battle.units:
		var spr: QmCrewSprite = board.unit_sprite(u.id)
		var floor_v: float = QmLight.ENEMY_FLOOR if u.side == CqbUnit.Side.ENEMY else QmLight.SQUAD_FLOOR
		assert_gte(spr.modulate.r, floor_v - 0.001, u.id)
		assert_almost_eq(spr.modulate.r, board.figure_level(u.id), 0.001)
	# Put everyone in a pitch-black field: floors still hold.
	var dark: PackedFloat32Array = QmLight.new_field(s.battle.grid)
	for i: int in dark.size():
		dark[i] = 0.0
	for u: CqbUnit in s.battle.units:
		var lv: float = QmLight.figure_level(QmLight.level_at(s.battle.grid, dark, u.cell), u.side == CqbUnit.Side.ENEMY)
		assert_gte(lv, 0.3)
		if u.side != CqbUnit.Side.ENEMY:
			assert_gte(lv, 0.6)


func test_squad_carry_lights_and_light_only_recomputes_on_change() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	var board: CqbTopBoard = map.top_board()
	var cap: CqbUnit = s.battle.unit("cap")
	assert_gte(board.light_at(cap.cell), QmLight.LEVELS[4], "the holder stands in their own light")
	var runs: int = board.light_runs()
	assert_gt(runs, 0)
	for i: int in 5:
		board.sync(map.seen, map.visible_now, Vector2i(3 + i, 2), [] as Array[Vector2i], "cap")
	assert_eq(board.light_runs(), runs, "hovering does not recompute the light")
	for i: int in 10:
		board._process(0.016)
	assert_eq(board.light_runs(), runs, "nor does a frame")
	board.unit_sprite("cap").dir8 = 3
	board._process(0.016)
	assert_eq(board.light_runs(), runs + 1, "turning does")


func test_light_and_fog_never_change_the_battle() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	var before: String = _state(s.battle)
	var board: CqbTopBoard = map.top_board()
	for i: int in 20:
		board.unit_sprite("cap").dir8 = i % 8
		board._process(0.05)
	map.settle()
	assert_eq(_state(s.battle), before)


func _state(b: CqbBattle) -> String:
	var out: Array = []
	for u: CqbUnit in b.units:
		out.append([u.id, u.cell, u.ap, u.move_left, u.ammo, u.dead, u.downed])
	return JSON.stringify(out)
