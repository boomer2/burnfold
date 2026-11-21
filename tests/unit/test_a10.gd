extends GutTest
## A-10: ship-art quality pass — painted hull + floors, backdrop, brighter charge bar.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	StackSprite.load_sheets()


func _screen() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func test_painter_fills_hull_and_leaves_space_transparent() -> void:
	ShipPainter.clear_cache()
	var img: Image = ShipPainter.paint(reg.ship("sparrow"), 14, Vector2i(50, 50), Vector2i(312, 220), false)
	assert_eq(img.get_size(), Vector2i(312, 220))
	# A room floor cell is opaque; the far corner is open space.
	var life: Vector2i = Vector2i(50, 50) + Vector2i(7, 4) * 14 + Vector2i(7, 7)
	assert_eq(img.get_pixelv(life).a, 1.0, "room floor painted")
	assert_eq(img.get_pixel(0, 0).a, 0.0, "space stays transparent for the backdrop")
	# Deterministic and cached.
	var again: Image = ShipPainter.paint(reg.ship("sparrow"), 14, Vector2i(50, 50), Vector2i(312, 220), false)
	assert_same(img, again)
	ShipPainter.clear_cache()
	var fresh: Image = ShipPainter.paint(reg.ship("sparrow"), 14, Vector2i(50, 50), Vector2i(312, 220), false)
	assert_eq(fresh.get_data(), img.get_data(), "same plan + scale paints the same pixels")


func test_player_and_enemy_hulls_differ_in_tone() -> void:
	var a: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), false)
	var b: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), true)
	assert_ne(a.get_data(), b.get_data(), "enemy palette is warmer / darker")


func test_ship_view_uses_painted_layer_not_wall_stacks() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map.iso = false  # ISO-1: checks the A-10 top-down look (kept behind --topdown)
	map.player_cursor = "life"
	map._rebuild()
	var painted: Sprite2D = map._player_world.get_node_or_null("Painted") as Sprite2D
	assert_not_null(painted)
	assert_eq(painted.position, map.area_for(false).position)
	assert_eq(painted.texture.get_size(), map.area_for(false).size)
	var ids: Dictionary = {}
	_collect(map._player_world, ids)
	assert_false(ids.has("wall_straight"), "walls are painted on the ship view")
	assert_false(ids.has("hull_edge"), "hull edges are painted")
	assert_false(ids.has("hull_fill"), "no flat hull_fill ghosts")
	assert_false(ids.has("floor_base") or ids.has("floor_plate") or ids.has("floor_wear"), "floors are painted")
	assert_true(ids.has("door_closed_1"), "1-cell door stacks stay")
	assert_true(ids.has("prop_life"), "machine stacks stay")
	assert_false(ids.has("hatch_open"), "A-11: no hatches on a one-deck ship")
	# Reticles / pips draw above the opaque painted ship.
	var host: Control = map.get_node("ViewportHost") as Control
	assert_true(host.show_behind_parent)


func test_view_fits_the_exterior_at_one_shared_cell() -> void:
	# A-12: the zoom box is the painted exterior (+EXT_PAD), not the room grid + HULL_PAD,
	# and both panels share the smaller cell so the two ships compare at true scale.
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map.iso = false  # ISO-1: checks the A-10 top-down look (kept behind --topdown)
	var cells: Array[int] = []
	for enemy: bool in [false, true]:
		var ship: ShipState = screen.combat.enemy if enemy else screen.combat.player
		var m: Dictionary = map.view_metrics(ship, map.area_for(enemy))
		assert_gte(int(m["cell"]), 16)
		assert_lte(int(m["cell"]), 32)
		var ext: Rect2 = ShipPainter.exterior_bounds(reg.ship(ship.ship_id))
		assert_ne(ext.size, Vector2.ZERO, "both ships carry an exterior")
		assert_true((m["bounds"] as Rect2).encloses(ext), "zoom box holds the whole exterior")
		assert_gt(ext.size.x, float(ShipLayout.grid_size(reg.ship(ship.ship_id)).x), "exterior reaches past the rooms")
		cells.append(int(m["cell"]))
	assert_eq(cells[0], cells[1], "one shared cell size")
	map.shared_cell = false
	var solo: Dictionary = map.view_metrics(screen.combat.enemy, map.area_for(true))
	assert_gt(int(solo["cell"]), cells[1], "per-panel fit would blow the smaller smuggler up")


func test_horizontal_ships_get_their_wings_and_pods() -> void:
	# A-12: nacelles (sparrow) and cargo pods (smuggler) come from the exterior data and paint
	# outside the hull outline.
	ShipPainter.clear_cache()
	var tile: int = 16
	var o: Vector2i = Vector2i(60, 60)
	var sm: Image = ShipPainter.paint(reg.ship("smuggler_runner"), tile, o, Vector2i(312, 220), true)
	# Top cargo pod A spans x 2.0..5.2, y -2.4..-1.1 (cells).
	assert_gt(sm.get_pixel(o.x + int(3.6 * tile), o.y - int(1.75 * tile)).a, 0.0, "cargo pod above the hull")
	assert_eq(sm.get_pixel(o.x - tile * 2, o.y - int(1.75 * tile)).a, 0.0, "open space past the prow")
	var sp: Image = ShipPainter.paint(reg.ship("sparrow"), tile, o, Vector2i(312, 220), false)
	# Upper engine nacelle spans x -1.8..3.4, y -2.3..-1.2.
	assert_gt(sp.get_pixel(o.x + tile, o.y - int(1.75 * tile)).a, 0.0, "engine nacelle off the hull")
	assert_eq(ShipLayout.grid_size(reg.ship("sparrow")).x, 14)


func test_backdrop_parallax_and_textures() -> void:
	var screen: Control = _screen()
	var bd: ShipBackdrop = screen._backdrop
	assert_not_null(bd)
	assert_not_null(bd.far_tex)
	assert_not_null(bd.near_tex)
	assert_eq(bd.far_tex.get_size(), Vector2(640, 360))
	bd.time_s = 10.0
	var off: Vector2i = bd.offsets()
	assert_lt(off.x, off.y, "far layer drifts slower than near")
	# The backdrop sits under the ship map.
	assert_lt(bd.get_index(), screen._map.get_index())


func _collect(node: Node, ids: Dictionary) -> void:
	if node is StackSprite:
		ids[(node as StackSprite).sheet_id] = true
	for c: Node in node.get_children():
		_collect(c, ids)
