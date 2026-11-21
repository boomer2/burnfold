extends GutTest
## A-12: bold silhouettes. Exterior outline + modules in data, radiator fins that unfold,
## iso board repaint on toggle. Visual only (ISO-7: ShipPainter -> ShipExterior / IsoShipPainter).

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				n += 1
	return n


func test_ships_carry_an_exterior() -> void:
	for id: String in ["sparrow", "smuggler_runner"]:
		var ext: Dictionary = ShipExterior.exterior_of(reg.ship(id))
		assert_false(ext.is_empty(), id)
		var kinds: Dictionary = {}
		for m: Variant in ext.get("modules", []):
			kinds[str((m as Dictionary)["kind"])] = true
		assert_true(kinds.has("engine") and kinds.has("radiator") and kinds.has("turret"), id)
	var sp_kinds: Array = ShipExterior.exterior_of(reg.ship("sparrow"))["modules"].map(func(m: Dictionary) -> String: return str(m["kind"]))
	assert_eq(sp_kinds.count("nacelle"), 2, "sparrow: two engine nacelles on trusses")
	var sm_kinds: Array = ShipExterior.exterior_of(reg.ship("smuggler_runner"))["modules"].map(func(m: Dictionary) -> String: return str(m["kind"]))
	assert_between(sm_kinds.count("pod"), 3, 4, "smuggler: 3-4 cargo pods")
	assert_eq(sm_kinds.count("engine"), 1, "smuggler: one oversized engine")


func test_radiator_fins_unfold_when_deployed() -> void:
	IsoShipPainter.clear_cache()
	var plan: Dictionary = reg.ship("sparrow")
	var size: Vector2i = Vector2i(420, 300)
	var o: Vector2i = Vector2i(200, 60)
	var stowed: Image = IsoShipPainter.paint(plan, 16, o, size, false, false)
	var out: Image = IsoShipPainter.paint(plan, 16, o, size, false, true)
	assert_ne(stowed.get_data(), out.get_data())
	assert_gt(_opaque(out), _opaque(stowed) + 100, "deployed fins add silhouette area")


func test_map_repaints_when_radiators_toggle() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	var before: String = map._build_key()
	var m0: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	screen.combat.player_heat.radiators_deployed = not screen.combat.player_heat.radiators_deployed
	assert_ne(map._build_key(), before, "radiator state is part of the build key")
	var m1: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	assert_eq(m1["cell"], m0["cell"], "zoom does not jump when fins unfold")
	assert_eq(m1["origin"], m0["origin"])


func test_placeholder_ignores_the_exterior() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map.use_placeholder = true
	var lay: Dictionary = map._layout(screen.combat.player, ShipMapView.PLACEHOLDER_LEFT)
	assert_true(lay.has("bridge"))
