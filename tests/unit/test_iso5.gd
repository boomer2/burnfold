extends GutTest
## ISO-5: the CQB map on the 2:1 iso board: wall cutaway, door / cover pieces, y-sorted crew from
## the ISO-3b model, inverse-projection picking, screen-relative keys, fog, move range, path,
## line of fire, cover pips, and the --placeholder path left as it was (--topdown retired in ISO-7).

const MAP: String = "m1_three_rooms"

var reg: DataRegistry
var screen: Control


func before_all() -> void:
	# Art-QM-1: the top-down board is the default; these tests cover the old iso board.
	CqbMapView.force_iso = true
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	screen = null


func _screen(enemies: Array = [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]) -> Control:
	screen = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": enemies})
	# The screen keeps the previous selection across start_battle; tests drive the captain.
	screen._select("cap")
	return screen


func _map(s: Control) -> Control:
	return s.get_node("%MapView")


func _grid() -> CqbGrid:
	return CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]).grid


func test_wall_cutaway_rule_back_walls_tall_front_and_partitions_low() -> void:
	var g: CqbGrid = _grid()
	assert_true(IsoCqbPainter.wall_is_high(g, Vector2i(0, 0)), "back corner")
	assert_true(IsoCqbPainter.wall_is_high(g, Vector2i(5, 0)), "back wall (-y edge)")
	assert_true(IsoCqbPainter.wall_is_high(g, Vector2i(0, 4)), "back wall (-x edge)")
	assert_true(IsoCqbPainter.wall_is_high(g, Vector2i(15, 0)))
	assert_false(IsoCqbPainter.wall_is_high(g, Vector2i(5, 7)), "front edge is a cut sill")
	assert_false(IsoCqbPainter.wall_is_high(g, Vector2i(29, 3)), "front (+x) edge")
	assert_false(IsoCqbPainter.wall_is_high(g, Vector2i(9, 2)), "room partition")
	assert_false(IsoCqbPainter.wall_is_high(g, Vector2i(3, 3)), "not a wall")
	var tw: int = IsoCqbPainter.TW
	var hi: Dictionary = IsoCqbPainter.wall_image(g, Vector2i(5, 0), tw)
	var lo: Dictionary = IsoCqbPainter.wall_image(g, Vector2i(5, 7), tw)
	assert_true(bool(hi["high"]))
	assert_false(bool(lo["high"]))
	assert_gt((hi["image"] as Image).get_used_rect().size.y, (lo["image"] as Image).get_used_rect().size.y + 10)


func test_floor_board_covers_the_map_in_the_ship_tile_style() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	var fl: Dictionary = IsoCqbPainter.floor_image(g, tw)
	var img: Image = fl["image"]
	var ext: Rect2 = fl["extent"]
	assert_eq(fl["origin"], Vector2i(-int(ext.position.x), -int(ext.position.y)))
	assert_gte(float(img.get_width()), ext.size.x)
	for c: Vector2i in [Vector2i(0, 0), Vector2i(g.width, 0), Vector2i(0, g.height), Vector2i(g.width, g.height)]:
		assert_true(ext.grow(0.5).has_point(Iso.to_screen(Vector2(c), tw)), str(c))
	# A floor cell centre is painted; the exit hatch carries the amber sill colour somewhere.
	var o: Vector2 = Vector2(fl["origin"] as Vector2i)
	var mid: Vector2 = o + Iso.cell_center(Vector2i(5, 5), tw)
	assert_gt(img.get_pixelv(Vector2i(mid)).a, 0.9)
	var exit_c: Vector2i = g.exit_cells()[0] if g.has_method("exit_cells") else Vector2i(1, 1)
	var e_mid: Vector2 = o + Iso.cell_center(exit_c, tw)
	var amber: bool = false
	for dy: int in range(-8, 9):
		for dx: int in range(-14, 15):
			var px: Color = img.get_pixel(int(e_mid.x) + dx, int(e_mid.y) + dy)
			if px.is_equal_approx(IsoShipPainter.SILL):
				amber = true
	assert_true(amber, "hazard ring on the exit hatch")
	# Wall cells are left for the y-sorted pieces.
	var w_mid: Vector2 = o + Iso.cell_center(Vector2i(5, 0), tw)
	assert_eq(img.get_pixelv(Vector2i(w_mid)).a, 0.0)


func test_door_and_cover_pieces() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	var door: Vector2i = Vector2i(9, 3)
	assert_eq(g.kind_at(door), CqbGrid.Kind.DOOR)
	assert_true(IsoCqbPainter.door_along_y(g, door))
	var shut: Image = IsoCqbPainter.door_image(g, door, tw, false)["image"]
	var open: Image = IsoCqbPainter.door_image(g, door, tw, true)["image"]
	assert_ne(shut.get_data(), open.get_data(), "open and closed doors differ")
	var cov: Dictionary = IsoCqbPainter.cover_image(Vector2i(3, 3), tw)
	assert_gt((cov["image"] as Image).get_used_rect().size.x, tw / 2)
	assert_between(int(cov["variant"]), 0, 2)
	assert_lt(int(IsoCqbPainter.heights(tw)["cover"]), IsoCrewPainter.body_h(tw) / 2 + 2, "low cover stays below the chest")


## Art-QM-1: with `force_iso` (dev flag `--cqb-iso`) the old iso board still builds.
func test_cqb_screen_defaults_to_the_iso_board() -> void:
	var s: Control = _screen()
	var map: Control = _map(s)
	assert_true(map.is_iso())
	assert_null(map.get_node_or_null("ViewportHost"), "no top-down world")
	var board: CqbIsoBoard = map.iso_board()
	assert_not_null(board)
	assert_true(board.is_built())
	var g: CqbGrid = s.battle.grid
	var walls: int = 0
	var doors: int = 0
	var covers: int = 0
	for y: int in g.height:
		for x: int in g.width:
			var k: int = g.kind_at(Vector2i(x, y))
			if k == CqbGrid.Kind.WALL:
				walls += 1
			elif k == CqbGrid.Kind.DOOR:
				doors += 1
			elif k == CqbGrid.Kind.COVER:
				covers += 1
	var counts: Dictionary = {}
	for n: Node in board.get_node("Sorted").get_children():
		if n.has_meta("kind"):
			counts[n.get_meta("kind")] = int(counts.get(n.get_meta("kind"), 0)) + 1
	assert_eq(int(counts.get("wall", 0)), walls)
	assert_eq(int(counts.get("door", 0)), doors)
	assert_eq(int(counts.get("cover", 0)), covers)
	# Units are ISO-3b crew sprites in the same y-sorted layer as the pieces.
	var cap: IsoCrewSprite = board.unit_sprite("cap")
	var thug: IsoCrewSprite = board.unit_sprite("syndicate_thug_0")
	var turgan: IsoCrewSprite = board.unit_sprite("turgan_bruiser_0")
	assert_not_null(cap)
	assert_false(cap.is_enemy)
	assert_true(thug.is_enemy)
	assert_eq(thug.variant, "")
	assert_eq(turgan.variant, "turgan", "Turgan keeps option A colours")
	assert_gt(turgan.tw, cap.tw, "and its bulk")
	assert_eq(cap.get_parent(), board.get_node("Sorted"))
	assert_true((board.get_node("Sorted") as Node2D).y_sort_enabled)
	assert_eq(cap.tag, 1, "crew carry the ISO-4b roster plates")
	assert_true(cap.tag_selected)
	assert_eq(thug.tag, 0)
	assert_eq(cap.position, Iso.cell_center(s.battle.unit("cap").cell, board.tw))


func test_turgan_palette_is_a_variant_of_the_shared_model() -> void:
	var base: Image = IsoCrewPainter.frame(true, 28, 1, "idle", 0)["image"]
	var again: Image = IsoCrewPainter.frame(true, 28, 1, "idle", 0, "")["image"]
	var tg: Image = IsoCrewPainter.frame(true, 28, 1, "idle", 0, "turgan")["image"]
	assert_eq(base.get_data(), again.get_data(), "ship crew frames are unchanged")
	assert_ne(base.get_data(), tg.get_data())
	assert_eq(base.get_size(), tg.get_size())
	var u: CqbUnit = CqbUnit.new()
	u.side = CqbUnit.Side.ENEMY
	u.enemy_type = "turgan_bruiser"
	assert_eq(CqbIsoBoard.variant_for(u), "turgan")
	u.enemy_type = "syndicate_thug"
	assert_eq(CqbIsoBoard.variant_for(u), "")


func test_wall_and_cover_pieces_sort_with_units() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var cap: IsoCrewSprite = board.unit_sprite("cap")
	var cap_cell: Vector2i = s.battle.unit("cap").cell
	var back: Sprite2D = board.piece(Vector2i(cap_cell.x, 0))
	var front: Sprite2D = board.piece(Vector2i(cap_cell.x, 7))
	assert_lt(back.position.y, cap.position.y, "back wall draws before the crew")
	assert_gt(front.position.y, cap.position.y, "front sill draws after the crew")
	var door: Sprite2D = board.piece(Vector2i(9, 3))
	assert_lt(door.position.y, Iso.cell_center(Vector2i(9, 3), board.tw).y, "a unit in the doorway draws over the door")


func test_door_in_front_of_a_unit_fades() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	s.battle.unit("cap").cell = Vector2i(8, 3)
	s.refresh()
	board.settle()
	assert_true(board.is_faded(Vector2i(9, 3)), "door posts in front of the crew fade")
	assert_almost_eq(board.piece(Vector2i(9, 3)).modulate.a, CqbIsoBoard.FADE_ALPHA, 0.001)
	assert_false(board.is_faded(Vector2i(4, 0)), "back walls never fade")
	s.battle.unit("cap").cell = Vector2i(2, 2)
	s.refresh()
	board.settle()
	assert_false(board.is_faded(Vector2i(9, 3)))


func test_clicks_use_inverse_projection_and_sprites_first() -> void:
	var s: Control = _screen()
	var map: Control = _map(s)
	var board: CqbIsoBoard = map.iso_board()
	for c: Vector2i in [Vector2i(2, 2), Vector2i(6, 1), Vector2i(1, 6), Vector2i(8, 5)]:
		var local: Vector2 = board.position + Iso.cell_center(c, board.tw)
		assert_eq(map.cell_at(local), c, str(c))
	# The thug's helmet is drawn over the cell behind it; clicking it still picks the thug.
	var thug_cell: Vector2i = s.battle.unit("syndicate_thug_0").cell
	var head: Vector2 = board.position + Iso.cell_center(thug_cell, board.tw) - Vector2(0, float(IsoCrewPainter.body_h(board.tw)) - 3.0)
	assert_ne(Iso.cell_at(head - board.position, board.tw), thug_cell, "plain projection would miss")
	assert_eq(map.cell_at(head), thug_cell)
	assert_eq(map.cell_to_view(thug_cell), board.position + Iso.cell_center(thug_cell, board.tw))


func test_keys_follow_the_screen() -> void:
	var tw: int = 32
	for start: Vector2i in [Vector2i(4, 4), Vector2i(4, 5)]:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var step: Vector2i = CqbIsoBoard.key_step(start, d)
			assert_eq(absi(step.x) + absi(step.y), 1, "one plan-axis step")
			var sv: Vector2 = Iso.to_screen(Vector2(step), tw)
			if d.x != 0:
				assert_eq(signf(sv.x), float(d.x), "moves the way the key points %s %s" % [start, d])
			else:
				assert_eq(signf(sv.y), float(d.y), "moves the way the key points %s %s" % [start, d])
			var back: Vector2i = CqbIsoBoard.key_step(start + step, -d)
			assert_eq(start + step + back, start, "the opposite key undoes it")
	# ISO-8: no zigzag. A key always takes the same plan axis, so two presses run straight
	# along one screen diagonal (rotated 45 degrees clockwise: right = down-right).
	var a: Vector2i = Vector2i(4, 4)
	var b: Vector2i = a + CqbIsoBoard.key_step(a, Vector2i(1, 0))
	b += CqbIsoBoard.key_step(b, Vector2i(1, 0))
	assert_eq(b - a, Vector2i(2, 0))
	var sv2: Vector2 = Iso.to_screen(Vector2(b - a), tw)
	assert_gt(sv2.x, 0.0)
	assert_gt(sv2.y, 0.0)
	# Every cell is reachable with the four keys.
	var seen: Dictionary = {a: true}
	var todo: Array[Vector2i] = [a]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d2: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + CqbIsoBoard.key_step(c, d2)
			if n.x >= 0 and n.y >= 0 and n.x < 8 and n.y < 8 and not seen.has(n):
				seen[n] = true
				todo.append(n)
	assert_eq(seen.size(), 64)


func test_screen_cursor_uses_iso_steps() -> void:
	var s: Control = _screen()
	var start: Vector2i = s.cursor
	var ev: InputEventAction = InputEventAction.new()
	ev.action = "cqb_cursor_right"
	ev.pressed = true
	assert_true(s.handle_event(ev))
	assert_eq(s.cursor, start + CqbIsoBoard.key_step(start, Vector2i(1, 0)))
	_map(s).use_placeholder = true
	var c2: Vector2i = s.cursor
	assert_true(s.handle_event(ev))
	assert_eq(s.cursor, c2 + Vector2i(1, 0), "placeholder keeps plan steps")


func test_fog_hides_unseen_pieces_and_units() -> void:
	var s: Control = _screen([{"enemy": "syndicate_thug", "cell": [24, 3]}])
	var board: CqbIsoBoard = _map(s).iso_board()
	assert_false(s.is_seen(Vector2i(24, 3)))
	assert_false(board.unit_sprite("syndicate_thug_0").visible, "unseen hostile is not drawn")
	assert_false(board.piece(Vector2i(25, 0)).visible, "unseen walls are not drawn")
	assert_true(board.piece(Vector2i(2, 0)).visible, "airlock back wall is seen")
	assert_true(board.unit_sprite("cap").visible)


func test_move_range_path_and_cover_pips() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var cap: CqbUnit = s.battle.unit("cap")
	var rng: Dictionary = board.move_range()
	assert_gt(rng.size(), 4)
	assert_false(rng.has(cap.cell))
	for k: Variant in rng.keys():
		assert_true(bool(s.battle.preview_move("cap", k).get("ok", false)), str(k))
	assert_false(rng.has(Vector2i(0, 0)), "walls are not in range")
	# Path from the screen reaches the board.
	s.cursor = Vector2i(6, 1)
	s.refresh()
	assert_eq(board.path, s.path_preview().get("path", []))
	assert_eq(board.cursor_mode(), "move")
	# Next to the crates at (3,3)/(4,3): a half shield toward them; next to the back wall a full one.
	var pips: Array[Dictionary] = board.cover_pips(Vector2i(3, 2))
	var half: int = 0
	var full: int = 0
	for p: Dictionary in pips:
		if bool(p["full"]):
			full += 1
		else:
			half += 1
	assert_eq(half, 1)
	assert_eq(board.cover_pips(Vector2i(3, 1)).size(), 1)
	assert_true(bool(board.cover_pips(Vector2i(3, 1))[0]["full"]))


func test_line_of_fire_matches_the_shot_preview() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	s.cursor = thug.cell
	s.refresh()
	assert_eq(board.cursor_mode(), "attack")
	var lof: Dictionary = board.line_of_fire()
	var shot: Dictionary = s.shot_preview_at_cursor()
	assert_true(bool(shot["ok"]))
	assert_false(lof.is_empty())
	assert_eq(int(lof["pct"]), int(shot["pct"]))
	assert_eq(bool(lof["cover"]), bool(shot["cover"]))
	assert_eq(lof["to"], board.chest(thug.cell))
	assert_eq(CqbIsoBoard.fire_color(80), CqbHudStyle.CYAN)
	assert_eq(CqbIsoBoard.fire_color(40), CqbHudStyle.AMBER)
	assert_eq(CqbIsoBoard.fire_color(10), CqbHudStyle.RED)
	s.cursor = Vector2i(6, 1)
	s.refresh()
	assert_true(board.line_of_fire().is_empty())


func test_actions_walk_the_path_and_fire_a_tracer() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var cap: CqbUnit = s.battle.unit("cap")
	var dest: Vector2i = Vector2i(3, 1)
	s.cursor = dest
	s.refresh()
	var steps: Array = s.path_preview()["path"]
	s.handle_action("cqb_confirm")
	assert_eq(cap.cell, dest)
	var spr: IsoCrewSprite = board.unit_sprite("cap")
	var before: Vector2i = steps[steps.size() - 2] if steps.size() > 1 else Vector2i(2, 2)
	assert_eq(spr.dir8, IsoShipPainter.dir8(Vector2(dest - before)), "faces along the last step")
	board.settle()
	assert_eq(spr.position, Iso.cell_center(dest, board.tw))
	s.cursor = s.battle.unit("syndicate_thug_0").cell
	s.refresh()
	var ammo: int = cap.ammo
	s.handle_action("cqb_confirm")
	assert_eq(cap.ammo, ammo - 1)
	assert_eq(board.effects().size(), 1)
	assert_eq(str(board.effects()[0]["kind"]), "tracer")


func test_placeholder_path_stays() -> void:
	var s: Control = _screen()
	var map: Control = _map(s)
	assert_true(map.is_iso())
	assert_not_null(map.iso_board())
	var map_script: Script = load("res://game/scenes/cqb/cqb_map_view.gd")
	var ph: Control = map_script.new()
	ph.use_placeholder = true
	add_child_autofree(ph)
	assert_false(ph.is_iso(), "--placeholder wins over iso")
	assert_eq(ph.plan_step(Vector2i(3, 3), Vector2i(1, 0)), Vector2i(1, 0))


func after_all() -> void:
	CqbMapView.force_iso = false
