extends GutTest
## A-10/A-12 (ISO-7 trim): the space backdrop and the exterior zoom box. The top-down painted
## hull (ShipPainter) was retired with `--topdown`; IsoShipPainter has its own tests (ISO-1/2).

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


func test_view_box_holds_the_whole_exterior() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	for enemy: bool in [false, true]:
		var ship: ShipState = screen.combat.enemy if enemy else screen.combat.player
		var m: Dictionary = map.view_metrics(ship, map.area_for(enemy))
		var ext: Rect2 = ShipExterior.exterior_bounds(reg.ship(ship.ship_id))
		assert_ne(ext.size, Vector2.ZERO, "both ships carry an exterior")
		assert_true((m["bounds"] as Rect2).encloses(ext), "zoom box holds the whole exterior")
		assert_gt(ext.size.x, float(ShipLayout.grid_size(reg.ship(ship.ship_id)).x), "exterior reaches past the rooms")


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

