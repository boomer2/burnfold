extends GutTest
## ISO-1: isometric renderer core + ship boards. Visual only.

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


func test_projection_round_trips_and_picks_cells() -> void:
	for tw: int in [12, 16, 20, 32]:
		for p: Vector2 in [Vector2(0, 0), Vector2(3.25, 1.5), Vector2(-2, 7), Vector2(13.5, 6.5)]:
			var back: Vector2 = Iso.to_plan(Iso.to_screen(p, tw), tw)
			assert_almost_eq(back.x, p.x, 0.001)
			assert_almost_eq(back.y, p.y, 0.001)
		for c: Vector2i in [Vector2i(0, 0), Vector2i(5, 2), Vector2i(-1, 4), Vector2i(12, 6)]:
			assert_eq(Iso.cell_at(Iso.cell_center(c, tw), tw), c)
	# 2:1: one cell step in x moves (tw/2, tw/4) on screen.
	assert_eq(Iso.to_screen(Vector2(1, 0), 20), Vector2(10, 5))
	assert_eq(Iso.to_screen(Vector2(0, 1), 20), Vector2(-10, 5))


func test_pixel_tiles_cover_the_plane_exactly_once() -> void:
	var tw: int = 20
	var hits: Dictionary = {}
	for cy: int in range(-3, 4):
		for cx: int in range(-3, 4):
			var n: Vector2i = Vector2i((cx - cy) * Iso.half_w(tw), (cx + cy) * Iso.half_h(tw))
			for r: int in tw / 2:
				var sp: Vector2i = Iso.row_span(r, tw)
				for x: int in range(sp.x, sp.y + 1):
					var k: Vector2i = n + Vector2i(x, r)
					hits[k] = int(hits.get(k, 0)) + 1
	# Inside the patch every pixel belongs to exactly one tile (no seams, no double edges).
	for y: int in range(-10, 11):
		for x: int in range(-20, 20):
			assert_eq(int(hits.get(Vector2i(x, y), 0)), 1, "pixel %d,%d" % [x, y])


func test_screen_arrows_map_to_plan_diagonals() -> void:
	assert_eq(Iso.screen_dir_to_plan(Vector2(0, -1)), Vector2(-1, -1), "up is back on both axes")
	assert_eq(Iso.screen_dir_to_plan(Vector2(1, 0)), Vector2(0.5, -0.5), "right is +x / -y")
	assert_lt(Iso.depth(Vector2i(2, 2)), Iso.depth(Vector2i(3, 2)))
	assert_lt(Iso.depth(Vector2i(4, 0)), Iso.depth(Vector2i(0, 5)))


func test_board_paints_slab_floor_walls_and_machines() -> void:
	IsoShipPainter.clear_cache()
	var plan: Dictionary = reg.ship("sparrow")
	var tw: int = 20
	var o: Vector2i = Vector2i(140, 40)
	var img: Image = IsoShipPainter.paint(plan, tw, o, Vector2i(312, 220), false)
	assert_eq(img.get_size(), Vector2i(312, 220))
	assert_eq(img.get_pixel(0, 0).a, 0.0, "space stays transparent")
	# Life room cell (8, 3): Art-SH-2 dark plate floor tinted by its system (teal for life support).
	var c: Vector2 = Vector2(o) + Iso.cell_center(Vector2i(8, 3), tw)
	var floor_px: Color = img.get_pixelv(Vector2i(c))
	assert_eq(floor_px.a, 1.0)
	assert_lt(floor_px.get_luminance(), 0.45, "dark SH room floor")
	assert_gt(floor_px.g, floor_px.r, "life-support floor leans teal")
	# Machine in the life room's back corner (7, 2): zone colour (support green) on top.
	# (ISO-2: the zone colour now rides on the machine's badge frame and working top.)
	var top: Vector2i = Vector2i(Vector2(o) + Iso.cell_center(Vector2i(7, 2), tw))
	var zone_px: int = 0
	for y: int in range(top.y - 30, top.y + 4):
		for x: int in range(top.x - 12, top.x + 13):
			if img.get_pixel(x, y).is_equal_approx(IsoShipPainter.ZONE["support"]):
				zone_px += 1
	assert_gt(zone_px, 3, "support-zone colour on the life-support machine")
	# Slab side under the bottom hull row is dark (visible thickness).
	var cells: Dictionary = IsoShipPainter.hull_cells(plan)
	var front: Vector2i = Vector2i(5, 7)
	assert_true(cells.has(front) and not cells.has(front + Vector2i(0, 1)), "front hull row")
	var s: Vector2 = Vector2(o) + Iso.to_screen(Vector2(front) + Vector2(0.25, 1.0), tw) + Vector2(0, 3)
	var side: Color = img.get_pixelv(Vector2i(s))
	assert_eq(side.a, 1.0)
	assert_lt(side.get_luminance(), 0.45, "slab side face")
	# Amber door sills exist (linked rooms), and the board has an ink outline.
	var sill: int = 0
	var ink: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.is_equal_approx(IsoShipPainter.SILL):
				sill += 1
			elif px.is_equal_approx(IsoShipPainter.INK):
				ink += 1
	assert_gt(sill, 10, "door sills")
	assert_gt(ink, 200, "bold outline")
	assert_same(IsoShipPainter.paint(plan, tw, o, Vector2i(312, 220), false), img, "cached")
	var enemy: Image = IsoShipPainter.paint(plan, tw, o, Vector2i(312, 220), true)
	assert_ne(enemy.get_data(), img.get_data(), "enemy palette")
	var deployed: Image = IsoShipPainter.paint(plan, tw, o, Vector2i(312, 220), false, true)
	assert_ne(deployed.get_data(), img.get_data(), "radiators unfold on the board")


func test_ship_screen_defaults_to_iso_boards_that_fit() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	assert_true(map.iso_layout(), "ISO-1 is the default ship view")
	map._rebuild()
	var tws: Array[int] = []
	for pair: Array in [[screen.combat.player, false], [screen.combat.enemy, true]]:
		var area: Rect2 = map.area_for(pair[1])
		var m: Dictionary = map.view_metrics(pair[0], area)
		assert_true(bool(m["iso"]))
		var tw: int = int(m["cell"])
		assert_eq(tw % 4, 0, "tile width is a multiple of 4")
		assert_gte(tw, 16, "readable tiles")
		tws.append(tw)
		var e: Rect2 = m["extent"]
		var on_screen: Rect2 = Rect2((m["origin"] as Vector2) + e.position, e.size)
		assert_true(area.encloses(on_screen), "board inside its panel: %s in %s" % [on_screen, area])
	# ISO-4 (amended rule 7): each board takes its own fit; the player board is never smaller.
	assert_gte(tws[0], tws[1], "player board tiles >= enemy board tiles")
	var painted: Sprite2D = map._player_world.get_node_or_null("Painted") as Sprite2D
	assert_not_null(painted)
	assert_eq(painted.texture.get_size(), map.area_for(false).size)


func test_picking_uses_the_inverse_projection() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	var m: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var tw: int = int(m["cell"])
	var origin: Vector2 = m["origin"]
	for pair: Array in [[Vector2i(11, 3), "bridge"], [Vector2i(8, 3), "life"], [Vector2i(1, 3), "drive"], [Vector2i(10, 0), "rail_a"]]:
		# (ISO-2: (8, 0) is now under the bridge badge, which is clickable; see test_iso2.)
		var hit: Dictionary = map.room_at(origin + Iso.cell_center(pair[0], tw))
		assert_eq(str(hit.get("ship", "")), "player")
		assert_eq(str(hit.get("room", "")), pair[1])
	var me: Dictionary = map.view_metrics(screen.combat.enemy, map.area_for(true))
	var hit2: Dictionary = map.room_at((me["origin"] as Vector2) + Iso.cell_center(Vector2i(6, 3), int(me["cell"])))
	assert_eq(str(hit2.get("ship", "")), "enemy")
	assert_eq(str(hit2.get("room", "")), "reactor")
	assert_true(map.room_at(Vector2(2, 2)).is_empty(), "outside both boards")
	# Clicking through the screen selects the room.
	assert_true(screen._click(origin + Iso.cell_center(Vector2i(8, 3), tw)))
	assert_eq(screen.player_cursor, "life")


func test_crew_stand_on_their_room_tiles() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._rebuild()
	var m: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var placed: int = 0
	for k: Variant in map._crew_nodes.keys():
		if not str(k).begins_with("player:"):
			continue
		var spr: Node2D = map._crew_nodes[k] as Node2D
		var hit: Dictionary = map.room_at(spr.position - Vector2(0, 1))
		assert_eq(str(hit.get("ship", "")), "player", "crew %s on the player board" % k)
		assert_ne(str(hit.get("room", "")), "", "crew %s stands in a room" % k)
		placed += 1
	assert_gt(placed, 0)


func test_arrows_follow_the_screen_on_the_iso_board() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	var iso_c: Dictionary = map.room_centers(screen.combat.player, false)
	map.use_placeholder = true
	var top_c: Dictionary = map.room_centers(screen.combat.player, false)
	map.use_placeholder = false
	assert_eq(iso_c.size(), top_c.size())
	# In iso the bridge (prow) is lower on screen than the pod (aft, top-left).
	assert_gt((iso_c["bridge"] as Vector2).y, (iso_c["pod"] as Vector2).y)
	screen.player_cursor = "bridge"
	screen.focus_enemy = false
	assert_true(screen._move_cursor(Vector2i(0, -1)))
	assert_eq(screen.player_cursor, "rail_a", "up from the bridge is rail_a on screen")


func test_placeholder_keeps_the_flat_path() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map.use_placeholder = true
	map._process(0.0)
	assert_null(map._world, "placeholder never builds the iso world")
