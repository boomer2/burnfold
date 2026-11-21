extends GutTest
## A-12: bold silhouettes. Exterior outline + modules in data, radiator fins that unfold,
## machines that fit their rooms. Visual only.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	StackSprite.load_sheets()


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				n += 1
	return n


func test_ships_carry_an_exterior() -> void:
	for id: String in ["sparrow", "smuggler_runner"]:
		var ext: Dictionary = ShipPainter.exterior_of(reg.ship(id))
		assert_false(ext.is_empty(), id)
		var kinds: Dictionary = {}
		for m: Variant in ext.get("modules", []):
			kinds[str((m as Dictionary)["kind"])] = true
		assert_true(kinds.has("engine") and kinds.has("radiator") and kinds.has("turret"), id)
	var sp_kinds: Array = ShipPainter.exterior_of(reg.ship("sparrow"))["modules"].map(func(m: Dictionary) -> String: return str(m["kind"]))
	assert_eq(sp_kinds.count("nacelle"), 2, "sparrow: two engine nacelles on trusses")
	var sm_kinds: Array = ShipPainter.exterior_of(reg.ship("smuggler_runner"))["modules"].map(func(m: Dictionary) -> String: return str(m["kind"]))
	assert_between(sm_kinds.count("pod"), 3, 4, "smuggler: 3-4 cargo pods")
	assert_eq(sm_kinds.count("engine"), 1, "smuggler: one oversized engine")


func test_radiator_fins_unfold_when_deployed() -> void:
	ShipPainter.clear_cache()
	var plan: Dictionary = reg.ship("sparrow")
	var stowed: Image = ShipPainter.paint(plan, 16, Vector2i(60, 60), Vector2i(312, 220), false, false)
	var out: Image = ShipPainter.paint(plan, 16, Vector2i(60, 60), Vector2i(312, 220), false, true)
	assert_ne(stowed.get_data(), out.get_data())
	assert_gt(_opaque(out), _opaque(stowed) + 100, "deployed fins add silhouette area")
	# Top fin: x 4.4..7.6 cells, reaches ~1.9 cells above the stowed stack at y -0.95.
	var probe: Vector2i = Vector2i(60 + 6 * 16, 60 - int(2.3 * 16))
	assert_eq(stowed.get_pixelv(probe).a, 0.0, "stowed: open space")
	assert_gt(out.get_pixelv(probe).a, 0.0, "deployed: radiator fin")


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


func test_machines_fit_inside_their_rooms() -> void:
	for tile: int in [16, 20, 32]:
		for rid: String in ["rail_a", "pdc", "reactor", "drive", "bridge", "brig", "fold"]:
			var room: Dictionary = ShipLayout.room(reg.ship("sparrow"), rid)
			var sys: String = ""
			for s: Variant in reg.ship("sparrow")["systems"]:
				if str((s as Dictionary)["room"]) == rid:
					sys = str((s as Dictionary)["system"])
			var prop: String = InGameArt.prop_for_system(sys) if sys != "" else InGameArt.prop_for_system(rid)
			if prop == "":
				continue
			var fit: Dictionary = ShipMapView.prop_fit(prop, Vector2(float(room["w"]), float(room["h"])), tile)
			var size: Vector2 = fit["size"]
			assert_lte(size.x, float(int(room["w"]) * tile) - 4.0, "%s @%d width" % [rid, tile])
			assert_lte(size.y, float(int(room["h"]) * tile) - 4.0, "%s @%d height" % [rid, tile])
			assert_lte(float(fit["scale"]), float(tile) / 32.0 + 0.001)


func test_placeholder_ignores_the_exterior() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map.use_placeholder = true
	var lay: Dictionary = map._layout(screen.combat.player, ShipMapView.PLACEHOLDER_LEFT)
	assert_true(lay.has("bridge"))
