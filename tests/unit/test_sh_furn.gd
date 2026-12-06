extends GutTest
## SH-FURN: room furniture per room type (player and enemy ships) and weapon-kind fire effects
## (kinetic / laser / missile, hit and miss feedback). Visual only.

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


func _props(ship_id: String, enemy: bool) -> Dictionary:
	var plan: Dictionary = reg.ship(ship_id)
	var cells: Dictionary = IsoShipPainter.hull_cells(plan)
	var doors: Dictionary = IsoShipPainter.door_edges(plan)
	var by_sys: Dictionary = {}
	for rv: Variant in plan["rooms"]:
		var room: Dictionary = rv
		var names: Array[String] = []
		for e: Dictionary in IsoFurniture.layout(room, cells, doors, plan, enemy):
			names.append(str(e["prop"]))
		var sys: String = str(room["system"])
		if not by_sys.has(sys):
			by_sys[sys] = []
		(by_sys[sys] as Array).append_array(names)
	return by_sys


func test_every_room_type_gets_its_own_props_on_both_ships() -> void:
	for pair: Array in [["sparrow", false], ["smuggler_runner", true]]:
		var by_sys: Dictionary = _props(str(pair[0]), bool(pair[1]))
		var seen: Dictionary = {}
		for sys: String in by_sys.keys():
			var names: Array = by_sys[sys]
			for n: Variant in names:
				seen[str(n)] = true
		var needs: Array[String] = ["console", "rack", "pump"]
		if pair[0] == "sparrow":
			needs.append_array(["desk", "cap_bank", "tank"])
		for need: String in needs:
			assert_true(seen.has(need), "%s has a %s" % [pair[0], need])
		assert_true((by_sys.get("bridge", []) as Array).has("console"), "%s bridge console" % pair[0])
		var guns: Array = (by_sys.get("railgun_mount", []) as Array) + (by_sys.get("pdc", []) as Array)
		assert_true(guns.has("rack"), "%s weapons rooms have racks" % pair[0])
		assert_true((by_sys.get("main_drive", []) as Array).has("pump"), "%s engine pumps" % pair[0])
	var sp: Dictionary = _props("sparrow", false)
	assert_true((sp["life_support"] as Array).has("bunk") or (sp["life_support"] as Array).has("med_bed"), "quarters / med bay beds")


func test_engine_pumps_follow_the_engine_data() -> void:
	assert_eq(IsoFurniture.engine_count(reg.ship("sparrow")), 3, "sparrow lists three engines")
	assert_eq(IsoFurniture.engine_count(reg.ship("smuggler_runner")), 1)
	assert_eq(IsoFurniture.engine_dir(reg.ship("sparrow")), "w")
	assert_eq(IsoFurniture.engine_dir(reg.ship("smuggler_runner")), "e")
	var sp: int = (_props("sparrow", false)["main_drive"] as Array).count("pump")
	var sm: int = (_props("smuggler_runner", true)["main_drive"] as Array).count("pump")
	assert_gt(sp, sm, "the three-engine ship shows more pumps than the one-engine ship")
	assert_eq(sm, 1)
	assert_lte(sp, 3)


func test_furniture_is_stable_and_painted_into_the_board() -> void:
	var plan: Dictionary = reg.ship("sparrow")
	var a: Image = IsoShipPainter.paint(plan, 24, Vector2i(150, 60), Vector2i(400, 230), false)
	IsoShipPainter.clear_cache()
	var b: Image = IsoShipPainter.paint(plan, 24, Vector2i(150, 60), Vector2i(400, 230), false)
	assert_eq(a.get_data(), b.get_data(), "same plan and width paint the same board")
	assert_eq(IsoFurniture.layout(plan["rooms"][0], IsoShipPainter.hull_cells(plan), IsoShipPainter.door_edges(plan), plan, false), IsoFurniture.layout(plan["rooms"][0], IsoShipPainter.hull_cells(plan), IsoShipPainter.door_edges(plan), plan, false))


func test_weapon_kinds_and_their_pixels_differ() -> void:
	assert_eq(IsoFxPainter.kind_of("rail_light"), "kinetic")
	assert_eq(IsoFxPainter.kind_of("rail_heavy"), "kinetic")
	assert_eq(IsoFxPainter.kind_of("torpedo_std"), "missile")
	assert_eq(IsoFxPainter.kind_of("torpedo_emp"), "missile")
	assert_eq(IsoFxPainter.kind_of("laser_light"), "laser")
	var a: Vector2 = Vector2(10, 40)
	var b: Vector2 = Vector2(150, 90)
	var kin: Array[Dictionary] = IsoFxPainter.kinetic_pixels(a, b, 24)
	var las: Array[Dictionary] = IsoFxPainter.laser_pixels(a, b, 24, 0.05)
	var mis: Array[Dictionary] = IsoFxPainter.missile_pixels(a, b, 24, 0.05)
	for set: Array[Dictionary] in [kin, las, mis]:
		assert_gt(set.size(), 8)
	var las_cols: Dictionary = {}
	for px: Dictionary in las:
		las_cols[(px["c"] as Color).to_html()] = true
	assert_true(las_cols.has(IsoFxPainter.LASER_CORE.to_html()), "laser has a hot core")
	assert_true(las.size() > kin.size() or las.size() > 40, "the beam spans the path")
	var smoke_cols: int = 0
	for px2: Dictionary in mis:
		if (px2["c"] as Color) == IsoFxPainter.SMOKE_LT or (px2["c"] as Color) == IsoFxPainter.SMOKE:
			smoke_cols += 1
	assert_gt(smoke_cols, 4, "the missile leaves a smoke trail")
	assert_eq(IsoFxPainter.missile_pixels(a, b, 24, 0.05), mis, "pure function")
	assert_gt(IsoFxPainter.debris_pixels(b, 24, 0.1, 3).size(), 4)
	assert_gt(IsoFxPainter.smoke_pixels(b, 24, 0.4).size(), 8)
	assert_gt(IsoFxPainter.heat_glow_pixels(b, 24, 0.1).size(), 8)
	assert_gt(IsoFxPainter.glyph_pixels("-3", Vector2i(0, 0), Color.WHITE).size(), 10)


func _pos(side: String, room: String) -> Vector2:
	return Vector2(20, 40) if side == "player" else Vector2(220, 90)


func test_hit_and_miss_feedback_marks() -> void:
	for wpn: String in ["rail_light", "laser_light", "torpedo_std"]:
		for hit: bool in [true, false]:
			var fx: ShipShotFx = ShipShotFx.new()
			fx._launch("player:1", "player", "rail_a", "bridge", 0.4, _pos, wpn)
			assert_eq(str(fx.slugs["player:1"]["wk"]), IsoFxPainter.kind_of(wpn))
			fx.slugs["player:1"]["resolved"] = true
			fx.slugs["player:1"]["hit"] = hit
			fx.slugs["player:1"]["dmg"] = 2 if hit else 0
			fx._age(1.0, _pos)
			var kinds: Array[String] = []
			var text: String = ""
			for e: Dictionary in fx.fx:
				kinds.append(str(e["kind"]))
				if str(e["kind"]) == "mark":
					text = str(e["text"])
			assert_true(kinds.has("mark"), "%s %s leaves a mark" % [wpn, hit])
			assert_eq(text, "-2" if hit else "x")
			if hit:
				match IsoFxPainter.kind_of(wpn):
					"kinetic":
						assert_true(kinds.has("impact") and kinds.has("debris"), "kinetic: sparks")
					"laser":
						assert_true(kinds.has("glow"), "laser: heat glow")
					"missile":
						assert_true(kinds.has("boom") and kinds.has("smoke"), "missile: explosion + smoke")
			else:
				assert_true(kinds.has("miss"))


func test_laser_beam_is_short_lived() -> void:
	var fx: ShipShotFx = ShipShotFx.new()
	fx._launch("player:1", "player", "rail_a", "bridge", 5.0, _pos, "laser_light")
	assert_lte(float(fx.slugs["player:1"]["dur"]), ShipShotFx.LASER_SEC)
	fx._launch("player:2", "player", "rail_a", "bridge", 2.0, _pos, "torpedo_std")
	assert_eq(float(fx.slugs["player:2"]["dur"]), 2.0, "missiles keep the sim flight time")


func test_demo_volley_draws_and_never_touches_the_sim() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.016)
	var before: String = JSON.stringify(screen.combat.state_dict())
	map.demo_fx = "impact"
	for i: int in 4:
		map._process(0.016)
	assert_true(map.shot_fx.frozen)
	var kinds: Dictionary = {}
	for k: Variant in map.shot_fx.slugs.keys():
		kinds[str(map.shot_fx.slugs[k]["wk"])] = true
	assert_eq(kinds.keys().size(), 3, "one slug of each weapon kind")
	map.queue_redraw()
	await get_tree().process_frame
	assert_eq(JSON.stringify(screen.combat.state_dict()), before, "visual only")
