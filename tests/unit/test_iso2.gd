extends GutTest
## ISO-2: ship board art (machines, badges, 8-direction turrets, fire/breach, tall-object picking).

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func _cell(img: Image, i: int, cols: int, cw: int, ch: int) -> PackedByteArray:
	return img.get_region(Rect2i((i % cols) * cw, (i / cols) * ch, cw, ch)).get_data()


func _count(img: Image, col: Color) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(col):
				n += 1
	return n


func test_ten_machines_are_distinct_with_zone_colour() -> void:
	assert_eq(IsoShipPainter.MACHINE_SYSTEMS.size(), 10)
	var tw: int = 20
	var img: Image = IsoShipPainter.machine_sheet(tw, false)
	var cw: int = tw * 2 + 8
	var ch: int = tw * 2 + 8
	assert_eq(img.get_size(), Vector2i(5 * cw, 2 * ch))
	var seen: Dictionary = {}
	for i: int in 10:
		var data: PackedByteArray = _cell(img, i, 5, cw, ch)
		var h: int = hash(data)
		assert_false(seen.has(h), "machine %s looks unique" % IsoShipPainter.MACHINE_SYSTEMS[i])
		seen[h] = true
		# Zone colour shows up in each cell (badge frame / working top).
		var sub: Image = img.get_region(Rect2i((i % 5) * cw, (i / 5) * ch, cw, ch))
		var z: Color = IsoShipPainter.ZONE[IsoShipPainter.zone_of(IsoShipPainter.MACHINE_SYSTEMS[i])]
		assert_gt(_count(sub, z), 3, "zone colour on %s" % IsoShipPainter.MACHINE_SYSTEMS[i])
	# Each system has its own badge glyph.
	var glyphs: Dictionary = {}
	for sys: String in IsoShipPainter.MACHINE_SYSTEMS:
		assert_true(IsoShipPainter.BADGE.has(sys), "badge for %s" % sys)
		glyphs[str(IsoShipPainter.BADGE[sys])] = true
	assert_eq(glyphs.size(), 10, "10 different badge glyphs")


func test_dir8_snapping_and_turret_frames_differ() -> void:
	assert_eq(IsoShipPainter.dir8(Vector2(1, 0)), 0)
	assert_eq(IsoShipPainter.dir8(Vector2(1, 1)), 1)
	assert_eq(IsoShipPainter.dir8(Vector2(0, 1)), 2)
	assert_eq(IsoShipPainter.dir8(Vector2(-1, 0)), 4)
	assert_eq(IsoShipPainter.dir8(Vector2(0, -1)), 6)
	assert_eq(IsoShipPainter.dir8(Vector2(1, -0.3)), 0)
	for d: int in 8:
		assert_eq(IsoShipPainter.dir8(IsoShipPainter.dir8_vec(d)), d)
	var m: Dictionary = {"kind": "turret", "x": 3, "y": 3, "r": 0.5, "dir": "e", "len": 4, "barrels": 2, "system": "railgun_mount"}
	var frames: Dictionary = {}
	for d: int in 8:
		var t: Dictionary = IsoShipPainter.turret_image(m, d, 20, false)
		var img: Image = t["image"]
		assert_not_null(img)
		frames[hash(img.get_data())] = true
	assert_eq(frames.size(), 8, "8 different turret frames")
	var sheet: Image = IsoShipPainter.turret_sheet(m, 20, false)
	assert_gt(sheet.get_width(), 0)


func test_fire_and_breach_images() -> void:
	var fire: Array[int] = []
	for f: int in IsoShipPainter.HAZARD_FRAMES:
		var img: Image = IsoShipPainter.hazard_image("fire", f, 20)
		assert_eq(img.get_size(), Vector2i(20, 20))
		assert_gt(_count(img, IsoShipPainter.FIRE_YELLOW), 2, "flame tips")
		assert_gt(_count(img, IsoShipPainter.FIRE_RED), 2, "flame bodies")
		fire.append(hash(img.get_data()))
	assert_ne(fire[0], fire[1], "fire flickers")
	var b: Image = IsoShipPainter.hazard_image("breach", 0, 20)
	assert_gt(_count(b, IsoShipPainter.BREACH_HOLE), 6, "breach hole")
	assert_ne(hash(b.get_data()), hash(IsoShipPainter.hazard_image("breach", 1, 20).get_data()), "air streaks move")


func test_board_paint_without_turrets_and_zone_tinted_floor() -> void:
	IsoShipPainter.clear_cache()
	var plan: Dictionary = reg.ship("sparrow")
	var o: Vector2i = Vector2i(140, 40)
	var a: Image = IsoShipPainter.paint(plan, 20, o, Vector2i(312, 220), false)
	var b: Image = IsoShipPainter.paint(plan, 20, o, Vector2i(312, 220), false, false, true)
	assert_ne(hash(a.get_data()), hash(b.get_data()), "turrets are separate sprites on the live board")
	# Floors of two different zones are tinted differently (same checker parity).
	var c1: Color = a.get_pixelv(Vector2i(Vector2(o) + Iso.cell_center(Vector2i(8, 3), 20)))  # life (support)
	var c2: Color = a.get_pixelv(Vector2i(Vector2(o) + Iso.cell_center(Vector2i(12, 3), 20)))  # bridge (command)
	# Art-SH-2: dark plates, tinted per system.
	assert_lt(c1.get_luminance(), 0.45)
	assert_lt(c2.get_luminance(), 0.45)
	assert_false(c1.is_equal_approx(c2), "zone-tinted floors: %s vs %s" % [c1, c2])


func test_turret_sprites_aim_at_targets() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	var turrets: Array[Sprite2D] = []
	for ch: Node in map._player_world.get_children():
		if ch is Sprite2D and str(ch.name).begins_with("Turret"):
			turrets.append(ch as Sprite2D)
	assert_gt(turrets.size(), 0, "player turrets are sprites")
	screen.aim_cursor = "reactor"
	map.aim_cursor = "reactor"
	map._process(0.0)
	var target: Vector2 = map.room_centers(screen.combat.enemy, true)["reactor"]
	for spr: Sprite2D in turrets:
		assert_not_null(spr.texture)
		var want: int = IsoShipPainter.dir8(Iso.screen_dir_to_plan((target - spr.position).normalized()))
		assert_eq(int(spr.get_meta("dir8")), want)
	var enemy_t: int = 0
	for ch2: Node in map._enemy_world.get_children():
		if ch2 is Sprite2D and str(ch2.name).begins_with("Turret"):
			enemy_t += 1
			assert_not_null((ch2 as Sprite2D).texture)
	assert_gt(enemy_t, 0, "enemy turrets are sprites")


func test_hazard_layer_lists_fire_and_breach() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	assert_not_null(map._player_world.get_node_or_null("Hazards"))
	assert_true(map.hazard_draw_list(false).is_empty())
	screen.combat.player_hazards.ignite("life")
	screen.combat.enemy_hazards.breach("reactor")
	var p: Array[Dictionary] = map.hazard_draw_list(false)
	assert_gt(p.size(), 0)
	for it: Dictionary in p:
		assert_eq(str(it["kind"]), "fire")
		assert_eq(str(it["room"]), "life")
		assert_true(map.area_for(false).has_point(it["pos"]), "fire inside the player panel")
	var e: Array[Dictionary] = map.hazard_draw_list(true)
	assert_eq(e.size(), 1)
	assert_eq(str(e[0]["kind"]), "breach")


func test_tall_machines_and_badges_are_clickable() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	var m: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var tw: int = int(m["cell"])
	var origin: Vector2 = m["origin"]
	# Somewhere the bridge machine/badge covers another room's floor (or space): the machine wins.
	var bridge: Dictionary = {}
	for rv0: Variant in reg.ship("sparrow").get("rooms", []):
		if str((rv0 as Dictionary).get("id", "")) == "bridge":
			bridge = rv0
	var br: Rect2 = IsoShipPainter.machine_screen_rect(bridge, tw, origin)
	var covered: int = 0
	for yy: int in range(int(br.position.y), int(br.end.y)):
		for xx: int in range(int(br.position.x), int(br.end.x)):
			var pt: Vector2 = Vector2(xx, yy) + Vector2(0.5, 0.5)
			if not IsoShipPainter.machine_hit(bridge, tw, pt - origin):
				continue
			var floor_room: String = str(ShipLayout.room_at(reg.ship("sparrow"), Iso.cell_at(pt - origin, tw)).get("id", ""))
			if floor_room != "bridge":
				covered += 1
				assert_eq(str(map.room_at(pt).get("room", "")), "bridge")
	assert_gt(covered, 0, "bridge machine overlaps floor that is not the bridge")
	# Every machine is clickable somewhere above the deck (its own room).
	var plan: Dictionary = reg.ship("sparrow")
	for rv: Variant in plan.get("rooms", []):
		var room: Dictionary = rv
		var r: Rect2 = IsoShipPainter.machine_screen_rect(room, tw, origin)
		var found: bool = false
		var y: float = r.position.y
		while y < r.end.y and not found:
			var x: float = r.position.x
			while x < r.end.x:
				if IsoShipPainter.machine_hit(room, tw, Vector2(x, y) - origin) and str(map.room_at(Vector2(x, y)).get("room", "")) == str(room["id"]):
					found = true
					break
				x += 1.0
			y += 1.0
		assert_true(found, "machine of %s is clickable" % room["id"])
