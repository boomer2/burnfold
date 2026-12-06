extends GutTest
## ISO-4 (size + layout): big player board, enemy board + target read-out, danger rooms.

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


func test_iso_layout_tiles_the_screen() -> void:
	assert_false(ShipHudLayout.iso_any_overlap(), "iso chrome regions do not overlap")
	var view: Rect2 = Rect2(Vector2.ZERO, Vector2(ShipHudLayout.VIEW))
	for r: Rect2 in ShipHudLayout.iso_rects():
		assert_true(view.encloses(r), "%s on screen" % r)
	# SH-LAYOUT2: the boards sit side by side; the player panel is the wider one.
	assert_eq(ShipHudLayout.ISO_PLAYER.position.y, ShipHudLayout.ISO_ENEMY.position.y, "boards side by side")
	assert_gt(ShipHudLayout.ISO_ENEMY.position.x, ShipHudLayout.ISO_PLAYER.position.x, "enemy board to the right")
	assert_gt(ShipHudLayout.ISO_PLAYER.size.x, ShipHudLayout.ISO_ENEMY.size.x, "player panel is the wider one")
	# The A-08 layout is untouched (placeholder / top-down).
	assert_eq(ShipHudLayout.ship_tile_area(false), Rect2(4, 36, 312, 220))
	assert_false(ShipHudLayout.any_overlap())
	assert_true(ShipHudLayout.ships_fit())


func test_boards_take_bigger_tiles_and_fill_their_panels() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	assert_true(map.iso_layout())
	var pm: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var em: Dictionary = map.view_metrics(screen.combat.enemy, map.area_for(true))
	assert_eq(int(pm["cell"]), int(em["cell"]), "both boards share one tile width (SH-LAYOUT2)")
	assert_gte(int(pm["cell"]), 24, "boards at 24px or more")
	for pair: Array in [[pm, map.area_for(false)], [em, map.area_for(true)]]:
		var m: Dictionary = pair[0]
		var area: Rect2 = pair[1]
		var e: Rect2 = m["extent"]
		var on_screen: Rect2 = Rect2((m["origin"] as Vector2) + e.position, e.size)
		assert_true(area.encloses(on_screen), "board inside panel (radiators counted deployed)")
		# Little dead space: the board spans >= 90% of the panel on one axis and >= 70% on the other (the smaller ship is height-slack).
		var fx: float = e.size.x / area.size.x
		var fy: float = e.size.y / area.size.y
		assert_gte(maxf(fx, fy), 0.9, "board fills its panel (%.2f, %.2f)" % [fx, fy])
		assert_gte(minf(fx, fy), 0.7, "no big empty band (%.2f, %.2f)" % [fx, fy])


func test_radiators_deployed_are_not_clipped() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	for is_enemy: bool in [false, true]:
		var ship: ShipState = screen.combat.enemy if is_enemy else screen.combat.player
		var area: Rect2 = map.area_for(is_enemy)
		var m: Dictionary = map.view_metrics(ship, area)
		var o: Vector2 = m["origin"]
		var img: Image = IsoShipPainter.paint(reg.ship(ship.ship_id), int(m["cell"]), Vector2i(int(o.x - area.position.x), int(o.y - area.position.y)), Vector2i(area.size), is_enemy, true)
		var w: int = img.get_width()
		var h: int = img.get_height()
		for x: int in w:
			assert_eq(img.get_pixel(x, 0).a, 0.0)
			assert_eq(img.get_pixel(x, h - 1).a, 0.0)
		for y: int in h:
			assert_eq(img.get_pixel(0, y).a, 0.0)
			assert_eq(img.get_pixel(w - 1, y).a, 0.0)


func test_placeholder_keeps_the_a08_layout() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map.use_placeholder = true
	assert_false(map.iso_layout())
	assert_eq(map.area_for(false), ShipHudLayout.ship_tile_area(false))
	assert_eq(map.area_for(true), ShipHudLayout.ship_tile_area(true))
	map.use_placeholder = false
	assert_eq(map.area_for(false), ShipHudLayout.ISO_PLAYER)


func test_hud_uses_iso_layout_and_system_bar_still_clicks() -> void:
	var screen: Control = _screen()
	screen.refresh()
	var hud: ShipHud = screen._ship_hud
	assert_true(hud.iso_layout)
	assert_eq(ShipHudLayout.title_area(false, true).position, ShipHudLayout.ISO_PLAYER.position)
	var slots: Array[Dictionary] = hud.system_slots()
	assert_gt(slots.size(), 0)
	# SH-UI2: the first slot (a system chip) is clickable at its own centre, in the bottom strip.
	var r: Rect2 = hud.slot_rect(0, slots.size())
	assert_gt(r.position.y, ShipHudLayout.ISO_PLAYER.end.y)
	assert_eq(hud.system_at(r.get_center()), str(slots[0]["id"]))


func test_clicks_and_arrows_at_the_new_scale() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	for side: Array in [[screen.combat.player, false, "sparrow"], [screen.combat.enemy, true, "smuggler_runner"]]:
		var ship: ShipState = side[0]
		var m: Dictionary = map.view_metrics(ship, map.area_for(side[1]))
		var tw: int = int(m["cell"])
		var origin: Vector2 = m["origin"]
		var plan: Dictionary = reg.ship(side[2])
		for rv: Variant in plan.get("rooms", []):
			var room: Dictionary = rv
			var rc: Rect2i = ShipLayout.rect(room)
			# Front-most cell of the room: nothing tall stands in front of it inside the room.
			var cell: Vector2i = rc.end - Vector2i(1, 1)
			var pt: Vector2 = origin + Iso.cell_center(cell, tw)
			assert_eq(str(ShipLayout.room_at(plan, Iso.cell_at(pt - origin, tw)).get("id", "")), str(room["id"]))
			var hit: Dictionary = map.room_at(pt)
			assert_eq(str(hit.get("ship", "")), "enemy" if side[1] else "player")
	# Arrow keys still walk the player rooms (screen-space neighbours).
	screen.player_cursor = "life"
	var moved: int = 0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: String = screen._neighbor(screen.combat.player, "life", d)
		if n != "":
			moved += 1
			assert_true(screen.combat.player.rooms.has(n))
	assert_gte(moved, 3, "life has neighbours in most directions")


func test_danger_rooms_follow_enemy_locks() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	assert_true(map.danger_rooms().is_empty())
	var ids: Array[String] = screen.combat.enemy_weapons.mount_ids()
	assert_gt(ids.size(), 0)
	screen.combat.enemy.set_power(ids[0], int(screen.combat.enemy.rooms[ids[0]].get("power_cap", 1)))
	assert_true(bool(screen.combat.enemy_weapons.begin_charge(ids[0], "bridge").get("ok", false)))
	var d: Dictionary = map.danger_rooms()
	assert_true(d.has("bridge"), "locked room is marked: %s" % d)
	assert_eq(d.size(), 1)
