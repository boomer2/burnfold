extends GutTest
## Art-QM-1 / Art-QM-6: the default top-down CQB board (16px tiles, walls with a south face),
## the 3/4 slice-stacked figures from the part / palette table, and click-to-tile picking.
## Visual only: the battle is read, never changed.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	CqbMapView.force_iso = false
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen(enemies: Array = [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]) -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": enemies})
	s._select("cap")
	return s


# ------------------------------------------------------------ tile / pixel ----

func test_tile_pixel_mapping_round_trips() -> void:
	assert_eq(QmTilePainter.T, 16)
	for c: Vector2i in [Vector2i(0, 0), Vector2i(3, 2), Vector2i(29, 7), Vector2i(57, 40)]:
		var r: Rect2 = QmTilePainter.cell_rect(c)
		assert_eq(r.position, Vector2(c * 16))
		assert_eq(QmTilePainter.cell_center(c), Vector2(c * 16) + Vector2(8, 8))
		assert_eq(QmTilePainter.cell_at(QmTilePainter.cell_center(c)), c)
		assert_eq(QmTilePainter.cell_at(r.position), c, "top-left pixel")
		assert_eq(QmTilePainter.cell_at(r.end - Vector2(0.01, 0.01)), c, "bottom-right pixel")
	assert_eq(QmTilePainter.cell_at(Vector2(-0.5, -0.5)), Vector2i(-1, -1), "floors, not truncates")


func test_deck_paints_walls_with_a_south_face_doors_and_cover() -> void:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}])
	var g: CqbGrid = b.grid
	var img: Image = QmTilePainter.deck_image(g)
	assert_eq(img.get_size(), Vector2i(g.width * 16, g.height * 16))
	var P: Dictionary = QmTilePainter.PAL
	# Top wall row (y = 0) over floor: top face above, the south face in the bottom 6px.
	var w: Vector2i = Vector2i(4, 0)
	assert_eq(g.kind_at(w), CqbGrid.Kind.WALL)
	assert_eq(img.get_pixel(4 * 16 + 1, 5), P["wall"], "top face")
	assert_eq(img.get_pixel(4 * 16 + 8, 16 - QmTilePainter.FACE), P["edge"], "south face rim")
	assert_eq(img.get_pixel(4 * 16 + 8, 15), P["ink"], "south face foot")
	# A wall with a wall below has no south face.
	var inner: Vector2i = Vector2i(9, 1)
	assert_eq(g.kind_at(inner), CqbGrid.Kind.WALL)
	assert_eq(g.kind_at(inner + Vector2i(0, 1)), CqbGrid.Kind.WALL)
	assert_ne(img.get_pixel(9 * 16 + 5, 16 + 12), P["face"])
	# Cover reads as a crate with a darker front face; a door has its frame posts.
	var cov: Vector2i = Vector2i(3, 3)
	assert_eq(g.kind_at(cov), CqbGrid.Kind.COVER)
	var top: Color = img.get_pixel(cov.x * 16 + 8, cov.y * 16 + 6)
	var front: Color = img.get_pixel(cov.x * 16 + 8, cov.y * 16 + 11)
	assert_lt(front.get_luminance(), top.get_luminance(), "crate front is darker than its top")
	var door: Vector2i = Vector2i(9, 3)
	assert_eq(g.kind_at(door), CqbGrid.Kind.DOOR)
	assert_false(QmTilePainter.door_spans_x(g, door), "door in an up-down wall")
	var shut: Color = img.get_pixel(door.x * 16 + 7, door.y * 16 + 8)
	assert_true(g.set_door_open(door, not (g.door_state(door) == CqbGrid.DoorState.OPEN)))
	var img2: Image = QmTilePainter.deck_image(g)
	assert_ne(img2.get_pixel(door.x * 16 + 7, door.y * 16 + 8), shut, "the door panel changes with its state")


# --------------------------------------------------------------- part table ----

func test_every_look_renders_eight_facings_and_the_dead_pose_with_an_outline() -> void:
	for id: String in QmCrewPainter.CHARS.keys():
		var c: Dictionary = QmCrewPainter.look(id)
		var seen_frames: Dictionary = {}
		for d: int in 8:
			var fr: Dictionary = QmCrewPainter.frame(c, d, "idle")
			var img: Image = fr["image"]
			assert_eq(img.get_size(), Vector2i(QmCrewPainter.SIZE, QmCrewPainter.SIZE))
			assert_eq(fr["anchor"], QmCrewPainter.ANCHOR)
			var used: Rect2i = img.get_used_rect()
			assert_gt(used.size.y, 10, "%s dir %d is a standing figure" % [id, d])
			assert_lte(used.end.y, QmCrewPainter.SIZE)
			assert_true(_has_ink(img), "%s dir %d has an ink outline" % [id, d])
			seen_frames[img.get_data()] = true
		assert_gte(seen_frames.size(), 6, "%s: facings differ" % id)
		var dead: Image = QmCrewPainter.frame(c, 0, "dead")["image"]
		assert_lt(dead.get_used_rect().size.y, QmCrewPainter.frame(c, 0, "idle")["image"].get_used_rect().size.y, "%s lies down" % id)
		assert_true(_has_ink(dead))


func _has_ink(img: Image) -> bool:
	for y: int in img.get_height():
		for x: int in img.get_width():
			var p: Color = img.get_pixel(x, y)
			if p.a > 0.5 and p.is_equal_approx(QmCrewPainter.INK):
				return true
	return false


func test_hunter_suits_match_the_ship_crew() -> void:
	for i: int in 4:
		assert_eq(QmCrewPainter.suit_color("suit_%d" % i), IsoCrewPainter.WORK_SUIT_BASE[i])
	var ids: Array[String] = ["hunter_captain", "hunter_deckhand", "hunter_turgan", "hunter_violet"]
	for i: int in ids.size():
		var pal: Dictionary = QmCrewPainter.palette(QmCrewPainter.look(ids[i]))
		assert_eq(pal["suit"], IsoCrewPainter.WORK_SUIT_BASE[i], ids[i])


func test_swaps_change_only_the_swapped_parts() -> void:
	var base: Dictionary = QmCrewPainter.look("pirate_heavy")
	var sw: Dictionary = QmCrewPainter.swap(base, {"suit": "grey", "weapon": "shotgun"})
	assert_eq(sw["suit"], "grey")
	assert_eq(sw["weapon"], "shotgun")
	for k: Variant in base.keys():
		if str(k) != "suit" and str(k) != "weapon":
			assert_eq(sw[k], base[k], str(k))
	assert_eq(base["suit"], QmCrewPainter.look("pirate_heavy")["suit"], "the base is not changed")
	var a: Image = QmCrewPainter.frame(base, 1)["image"]
	var b: Image = QmCrewPainter.frame(sw, 1)["image"]
	assert_ne(a.get_data(), b.get_data())


func test_units_get_looks_by_side_species_and_weapon() -> void:
	var cap: CqbUnit = CqbUnit.new()
	cap.side = CqbUnit.Side.PLAYER
	cap.species = "human"
	cap.weapon = "carbine"
	var l0: Dictionary = QmCrewPainter.look_for_unit(cap, 0)
	assert_eq(l0["suit"], "suit_0")
	assert_eq(l0["weapon"], "carbine")
	var tg: CqbUnit = CqbUnit.new()
	tg.side = CqbUnit.Side.PLAYER
	tg.species = "turgan"
	assert_eq(QmCrewPainter.look_for_unit(tg, 1)["skin"], "turgan")
	assert_eq(QmCrewPainter.look_for_unit(tg, 1)["suit"], "suit_1")
	var human2: CqbUnit = CqbUnit.new()
	human2.side = CqbUnit.Side.PLAYER
	human2.species = "human"
	assert_ne(QmCrewPainter.look_for_unit(human2, 2)["skin"], "turgan")
	var foe: CqbUnit = CqbUnit.new()
	foe.side = CqbUnit.Side.ENEMY
	foe.enemy_type = "turgan_bruiser"
	assert_eq(QmCrewPainter.look_for_unit(foe, 0)["skin"], "turgan")
	foe.target = true
	assert_eq(QmCrewPainter.look_for_unit(foe, 0)["hair_style"], QmCrewPainter.look("bounty_mark")["hair_style"])
	var thug: CqbUnit = CqbUnit.new()
	thug.side = CqbUnit.Side.ENEMY
	thug.enemy_type = "syndicate_thug"
	assert_true(str(QmCrewPainter.look_for_unit(thug, 0)["suit"]) in QmCrewPainter.SUIT_BASE)


func test_dir_of_is_eight_way_clockwise_from_east() -> void:
	var dirs: Array[Vector2] = [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1),
			Vector2(-1, 0), Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1)]
	for i: int in dirs.size():
		assert_eq(QmCrewPainter.dir_of(dirs[i]), i, str(dirs[i]))


# ------------------------------------------------------------ screen / input ----

func test_top_down_board_is_the_default_and_iso_is_a_dev_flag() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	assert_true(map.is_top())
	assert_false(map.is_iso())
	assert_null(map.iso_board())
	var board: CqbTopBoard = map.top_board()
	assert_not_null(board)
	assert_eq(map.board(), board)
	assert_true(board.is_built())
	assert_true(s.uses_iso_hud(), "the ISO-6 HUD rides on any board")
	assert_eq(map.plan_step(Vector2i(4, 4), Vector2i(1, 0)), Vector2i(1, 0), "keys are not rotated")
	assert_eq(map.plan_step(Vector2i(4, 4), Vector2i(0, -1)), Vector2i(0, -1))
	for id: String in ["cap", "gun", "syndicate_thug_0", "turgan_bruiser_0"]:
		assert_not_null(board.unit_sprite(id), id)
	CqbMapView.force_iso = true
	var s2: Control = _screen()
	var map2: CqbMapView = s2.get_node("%MapView")
	CqbMapView.force_iso = false
	assert_true(map2.is_iso())
	assert_not_null(map2.iso_board())


func test_clicks_map_to_tiles_and_figures_first() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	map.settle()
	var board: CqbTopBoard = map.top_board()
	for c: Vector2i in [Vector2i(2, 2), Vector2i(6, 1), Vector2i(1, 6), Vector2i(12, 5), Vector2i(28, 6)]:
		var at: Vector2 = board.position + CqbTopBoard.cell_center(c)
		assert_eq(map.cell_at(at), c, str(c))
		assert_eq(map.cell_at(board.position + Vector2(c * 16) + Vector2(1, 1)), c, "corner of %s" % c)
		assert_eq(map.cell_to_view(c), at)
	# The thug's head is drawn over the cell above it; clicking it still picks the thug.
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	var spr: QmCrewSprite = board.unit_sprite(thug.id)
	assert_true(spr.visible)
	var head: Vector2 = Vector2.ZERO
	var found: bool = false
	for y: int in range(int(spr.body_rect().position.y), int(spr.position.y)):
		for x: int in range(int(spr.body_rect().position.x), int(spr.body_rect().end.x)):
			var p: Vector2 = Vector2(x, y) + Vector2(0.5, 0.5)
			if not found and spr.covers(p) and QmTilePainter.cell_at(p) != thug.cell:
				head = p
				found = true
	assert_true(found, "the figure overlaps the cell above")
	assert_eq(map.cell_at(board.position + head), thug.cell)
	# A real pointer event on the map view: hover and click report the cell.
	var hovered: Array[Vector2i] = []
	var clicked: Array[Vector2i] = []
	map.cell_hovered.connect(func(c: Vector2i) -> void: hovered.append(c))
	map.cell_clicked.connect(func(c: Vector2i) -> void: clicked.append(c))
	var mv: InputEventMouseMotion = InputEventMouseMotion.new()
	mv.position = board.position + CqbTopBoard.cell_center(Vector2i(4, 2))
	map._gui_input(mv)
	var bt: InputEventMouseButton = InputEventMouseButton.new()
	bt.button_index = MOUSE_BUTTON_LEFT
	bt.pressed = true
	bt.position = board.position + CqbTopBoard.cell_center(Vector2i(3, 5))
	map._gui_input(bt)
	assert_eq(hovered, [Vector2i(4, 2)] as Array[Vector2i])
	assert_eq(clicked, [Vector2i(3, 5)] as Array[Vector2i])
	assert_eq(map.mouse_filter, Control.MOUSE_FILTER_STOP, "the map takes the clicks")


func test_hover_range_path_and_target_marker_on_the_grid() -> void:
	var s: Control = _screen([{"enemy": "syndicate_thug", "cell": [5, 3]}])
	var map: CqbMapView = s.get_node("%MapView")
	var board: CqbTopBoard = map.top_board()
	var cap: CqbUnit = s.battle.unit("cap")
	var rng: Dictionary = board.move_range()
	assert_false(rng.is_empty())
	for k: Variant in rng.keys():
		assert_true(bool(s.battle.preview_move("cap", k).get("ok", false)), str(k))
	assert_false(rng.has(cap.cell))
	# Hover a hostile: attack cursor and a line of fire that matches the preview.
	board.sync(s.seen_cells, map.visible_now, Vector2i(5, 3), [] as Array[Vector2i], "cap")
	assert_eq(board.cursor_mode(), "attack")
	var lof: Dictionary = board.line_of_fire()
	if not lof.is_empty():
		var shot: Dictionary = s.battle.preview_shot("cap", "syndicate_thug_0")
		assert_eq(int(lof["pct"]), int(shot.get("pct", -1)))
		assert_eq(lof["to"], board.chest(Vector2i(5, 3)))
	# Bounty target marker sits over the target's head, inside its column.
	var t: CqbUnit = s.battle.unit("syndicate_thug_0")
	t.target = true
	var spr: QmCrewSprite = board.unit_sprite(t.id)
	var m: Vector2 = board.target_marker_at(spr)
	assert_lt(m.y, spr.body_rect().position.y)
	assert_eq(QmTilePainter.cell_at(Vector2(m.x, spr.position.y)).x, t.cell.x)


func test_camera_scrolls_maps_larger_than_40_by_22() -> void:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}])
	var board: CqbTopBoard = CqbTopBoard.new()
	add_child_autofree(board)
	board.build(b)
	# Pretend a 64x40 seen area by widening the extent the camera frames.
	var seen: Dictionary = {}
	for y: int in b.grid.height:
		for x: int in b.grid.width:
			seen[Vector2i(x, y)] = true
	board.sync(seen, seen, Vector2i(1, 1), [] as Array[Vector2i], "")
	var view: Vector2 = Vector2(640, 360)
	var free: Rect2 = CqbTopBoard.free_rect(view)
	# 30x8 rows fit: centred top to bottom in the free area.
	var o: Vector2 = board.snap_camera(view)
	var r: Rect2 = Rect2(o + board.seen_bounds().position, board.seen_bounds().size)
	assert_almost_eq(r.get_center().y, free.get_center().y, 1.0)
	# A 64x40 seen area does not fit: the camera follows the focus, clamped to the bounds.
	board.ext = Rect2(0, 0, 64 * 16, 40 * 16)
	board.seen = {}
	board.cursor = Vector2i(60, 36)
	var o2: Vector2 = board.snap_camera(view)
	var f: Vector2 = o2 + CqbTopBoard.cell_center(Vector2i(60, 36))
	assert_true(free.grow(1.0).has_point(f), "far corner focus is on screen: %s" % f)
	board.cursor = Vector2i(0, 0)
	var o3: Vector2 = board.snap_camera(view)
	assert_true(free.grow(1.0).has_point(o3 + CqbTopBoard.cell_center(Vector2i(0, 0))))
	assert_ne(o2, o3, "the camera scrolls")


func test_board_never_changes_the_battle() -> void:
	var s: Control = _screen()
	var map: CqbMapView = s.get_node("%MapView")
	var before: String = JSON.stringify(_state(s.battle))
	for i: int in 30:
		map.top_board()._process(0.05)
	map.settle()
	map.top_board().preview_shot_fx(Vector2i(2, 3), Vector2i(5, 3), true)
	map.top_board().set_reload_hold("gun")
	assert_eq(JSON.stringify(_state(s.battle)), before)


func _state(b: CqbBattle) -> Array:
	var out: Array = []
	for u: CqbUnit in b.units:
		out.append([u.id, u.cell, u.ap, u.move_left, u.ammo, u.dead, u.downed])
	return out
