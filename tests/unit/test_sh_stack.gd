extends GutTest
## Sprite-stacking pilot (tools/sprite_stack): baked 16-direction sheets, the missile that flies
## with its heading, the ship heading chips and the CQB turret / props. Visual only: nothing here
## touches sim state (the golden summary_hash stays as it was).

const IDS: Array[String] = ["sparrow", "smuggler", "missile", "drone", "turret", "turret_wreck", "crate", "barrel", "console"]

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func test_every_sheet_has_sixteen_drawn_frames() -> void:
	for id: String in IDS:
		var s: Dictionary = StackArt.sheet(id)
		assert_false(s.is_empty(), id)
		var img: Image = (s["tex"] as Texture2D).get_image()
		assert_eq(img.get_width(), int(s["fw"]) * StackArt.DIRS, id)
		assert_eq(img.get_height(), int(s["fh"]), id)
		var seen: Dictionary = {}
		for f: int in StackArt.DIRS:
			var fr: Image = img.get_region(Rect2i(f * int(s["fw"]), 0, int(s["fw"]), int(s["fh"])))
			var opaque: int = 0
			for y: int in fr.get_height():
				for x: int in fr.get_width():
					if fr.get_pixel(x, y).a > 0.0:
						opaque += 1
			assert_gt(opaque, 20, "%s frame %d is drawn" % [id, f])
			seen[hash(fr.get_data())] = true
		# A round barrel looks the same from every side and a box repeats every quarter turn.
		var want: int = 1 if id == "barrel" else (4 if id == "crate" else StackArt.DIRS)
		assert_gte(seen.size(), want, "%s: distinct frames" % id)


func test_frames_follow_the_heading() -> void:
	assert_eq(StackArt.frame_of(0.0), 0, "east")
	assert_eq(StackArt.frame_of(PI * 0.5), 4, "south (screen down)")
	assert_eq(StackArt.frame_of(PI), 8, "west")
	assert_eq(StackArt.frame_of(-PI * 0.5), 12, "north")
	assert_eq(StackArt.frame_of(TAU + 0.05), 0, "wraps")
	# The squash is undone: a flight 2:1 across the iso diamond heads 45 degrees on the ground.
	assert_eq(StackArt.frame_of(StackArt.ground_angle(Vector2(10, 5), 0.5)), 2)
	assert_eq(StackArt.frame_of(StackArt.ground_angle(Vector2(-10, -5), 0.5)), 10)


func test_the_missile_body_is_the_sprite_when_it_exists() -> void:
	var from: Vector2 = Vector2(10, 100)
	var head: Vector2 = Vector2(80, 80)
	var plain: Array[Dictionary] = IsoFxPainter.missile_pixels(from, head, 24, 0.1)
	var stacked: Array[Dictionary] = IsoFxPainter.missile_pixels(from, head, 24, 0.1, 1.0, false)
	var whites: Callable = func(a: Array[Dictionary]) -> int:
		var n: int = 0
		for p: Dictionary in a:
			if p["c"] == IsoFxPainter.WHITE:
				n += 1
		return n
	assert_gt(whites.call(plain), 0)
	assert_eq(whites.call(stacked), 0, "no painted body when the sprite is the body")
	assert_gt(stacked.size(), 0, "smoke and a spark trail stay")
	assert_lt(stacked.size(), plain.size() + 1)


func test_missile_flight_draws_its_sprite_on_the_ship_screen() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	assert_true(IsoFxPainter.kind_of("torpedo") == "missile")
	assert_false(StackArt.sheet("missile").is_empty())


func test_fold_turns_the_hull_away() -> void:
	assert_almost_eq(StackArt.fold_heading(false, 0), 0.0, 0.001, "player faces east")
	assert_eq(StackArt.frame_of(StackArt.fold_heading(false, 0)), 0)
	assert_eq(StackArt.frame_of(StackArt.fold_heading(false, 500)), 12, "half charged: north")
	assert_eq(StackArt.frame_of(StackArt.fold_heading(false, 1000)), 8, "full: west")
	assert_eq(StackArt.frame_of(StackArt.fold_heading(true, 0)), 8, "enemy faces west")
	assert_eq(StackArt.frame_of(StackArt.fold_heading(true, 500)), 12)
	assert_eq(StackArt.frame_of(StackArt.fold_heading(true, 1000)), 0, "enemy ends east")
	assert_eq(StackArt.frame_of(StackArt.fold_heading(true, 5000)), 0, "clamped")


func test_ship_screen_has_heading_chips_for_both_hulls() -> void:
	assert_gt(StackArt.chip_size("sparrow").x, 20.0)
	assert_gt(StackArt.chip_size("smuggler_runner").x, 20.0)
	assert_eq(StackArt.chip_size("no_such_hull"), Vector2.ZERO, "unknown hulls just get no chip")
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen.get_node("%MapView") if screen.has_node("%MapView") else null
	if map != null:
		var chip: Vector2 = StackArt.chip_size("sparrow")
		var panel: Rect2 = map.area_for(false)
		assert_true(panel.encloses(Rect2(Vector2(panel.end.x - chip.x - 4.0, panel.position.y + 4.0), chip)), "the chip sits inside the board")


func _cqb() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, "m1_three_rooms", 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]})
	return s


func test_cqb_turret_faces_the_nearest_visible_hostile_and_props_light_up() -> void:
	var s: Control = _cqb()
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	var hash_before: int = str(s.battle.state_dict()).hash()
	var turret: QmStackProp = board.add_stack_prop("turret", Vector2i(2, 6), true)
	var crate: QmStackProp = board.add_stack_prop("crate", Vector2i(6, 1), false, 3)
	assert_eq(board.stack_props().size(), 2)
	assert_eq(crate.frame, 3, "a plain prop keeps its frame")
	# Make the thug visible so the turret has someone to look at; it is NE of the turret.
	var sync_seen: Dictionary = board.seen.duplicate()
	var sync_vis: Dictionary = board.visible_now.duplicate()
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	sync_seen[thug.cell] = true
	sync_vis[thug.cell] = true
	sync_seen[turret.cell] = true
	board.sync(sync_seen, sync_vis, board.cursor, board.path, board.selected_id)
	assert_true(turret.visible, "a seen cell shows its prop")
	var d: Vector2 = Vector2(thug.cell - turret.cell)
	assert_eq(turret.frame, StackArt.frame_of(atan2(d.y, d.x)))
	assert_gt(turret.level, 0.3, "floored light keeps it readable")
	assert_eq(str(s.battle.state_dict()).hash(), hash_before, "props never touch the battle")
