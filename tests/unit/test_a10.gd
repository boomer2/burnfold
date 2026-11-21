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
	var img: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), false)
	assert_eq(img.get_size(), Vector2i(312, 220))
	# A room floor cell is opaque; the far corner is open space.
	var life: Vector2i = Vector2i(20, 40) + Vector2i(7, 4) * 17 + Vector2i(8, 8)
	assert_eq(img.get_pixelv(life).a, 1.0, "room floor painted")
	assert_eq(img.get_pixel(0, 0).a, 0.0, "space stays transparent for the backdrop")
	# Deterministic and cached.
	var again: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), false)
	assert_same(img, again)
	ShipPainter.clear_cache()
	var fresh: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), false)
	assert_eq(fresh.get_data(), img.get_data(), "same plan + scale paints the same pixels")


func test_player_and_enemy_hulls_differ_in_tone() -> void:
	var a: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), false)
	var b: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(20, 40), Vector2i(312, 220), true)
	assert_ne(a.get_data(), b.get_data(), "enemy palette is warmer / darker")


func test_ship_view_uses_painted_layer_not_wall_stacks() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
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


func test_hull_pad_keeps_zoom_readable() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	for enemy: bool in [false, true]:
		var ship: ShipState = screen.combat.enemy if enemy else screen.combat.player
		var m: Dictionary = map.view_metrics(ship, map.area_for(enemy))
		assert_gte(int(m["cell"]), 16)
		assert_lte(int(m["cell"]), 32)
		assert_eq(int(m["cols"]), ShipLayout.grid_size(reg.ship(ship.ship_id)).x + 2 * ShipMapView.HULL_PAD)
		assert_eq(int(m["rows"]), ShipLayout.grid_size(reg.ship(ship.ship_id)).y + 2 * ShipMapView.HULL_PAD)
	var whole: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	assert_gt(int(whole["cell"]), 16)


func test_horizontal_ships_get_their_wings_and_pods() -> void:
	# A-11: both ships lie along x. Wings (sparrow) hang off the stern corners, pods (smuggler)
	# off the flanks; both must paint outside the plain hull skin.
	ShipPainter.clear_cache()
	var tile: int = 20
	var o: Vector2i = Vector2i(60, 60)
	var sm: Image = ShipPainter.paint(reg.ship("smuggler_runner"), tile, o, Vector2i(312, 220), true)
	# Smuggler (enemy, prow west): pod above the hull skin, mid-length, one cell above the plan.
	var plan: Dictionary = reg.ship("smuggler_runner")
	var grid: Vector2i = ShipLayout.grid_size(plan)
	var mid_x: int = o.x + grid.x * tile / 2
	var above: int = o.y - tile - 4
	assert_gt(sm.get_pixel(mid_x, above).a, 0.0, "cargo pod above the hull")
	assert_eq(sm.get_pixel(o.x - tile * 2 + 1, above).a, 0.0, "no pod at the far end of the hull")
	var sp: Image = ShipPainter.paint(reg.ship("sparrow"), 17, Vector2i(34, 34), Vector2i(312, 220), false)
	var sgrid: Vector2i = ShipLayout.grid_size(reg.ship("sparrow"))
	# Sparrow (aft west): a swept fin at the stern, beyond the hull skin on the west side.
	assert_gt(sp.get_pixel(34 - 17 - 4, 34 - 17 + 17 / 2).a, 0.0, "stern fin hangs off the aft corner")
	assert_eq(sgrid.x, 14)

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
