extends GutTest
## ISO-8d: shot effects on the ship boards, read from sim state only.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _pos(side: String, room: String) -> Vector2:
	if room == "":
		return Vector2.INF
	return Vector2(100.0 if side == "player" else 500.0, 50.0 + float(room.length()) * 10.0)


func _charge_and_fire(combat: ShipCombat, fx: ShipShotFx, target: String) -> void:
	assert_true(combat.player.set_power("rail_a", 1)["ok"])
	assert_true(combat.apply({"op": "begin_charge", "ship": "player", "room": "rail_a", "target": target})["ok"])
	combat.set_auto_pause(false)
	combat.resume()
	for i: int in 400:
		var m: Dictionary = combat.player_weapons.state_dict()["mounts"][0]
		for mv: Variant in combat.player_weapons.state_dict()["mounts"]:
			if str((mv as Dictionary)["room"]) == "rail_a":
				m = mv
		if int(m["charge_milli"]) >= 1000:
			break
		combat.step(1)
		fx.observe(combat, _pos, 0.1)
	combat.pause()
	assert_true(combat.apply({"op": "fire", "ship": "player", "room": "rail_a"})["ok"])


func test_firing_flashes_then_flies_then_lands() -> void:
	var combat: ShipCombat = ShipCombat.create(reg, "sparrow", "smuggler_runner", 5)
	var fx: ShipShotFx = ShipShotFx.new()
	fx.observe(combat, _pos, 0.0)
	assert_eq(fx.fx.size(), 0, "nothing on the first look")
	_charge_and_fire(combat, fx, "drive")
	var hull0: int = combat.enemy.hull
	fx.observe(combat, _pos, 0.016)
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_true(kinds.has("flash"), "muzzle flash")
	assert_eq(fx.slugs.size(), 1, "one slug")
	var s: Dictionary = fx.slugs.values()[0]
	assert_eq(str(s["from"]), "rail_a")
	assert_eq(str(s["target"]), "drive")
	assert_gte(float(s["dur"]), ShipShotFx.SLUG_SEC)
	# The sim resolves the rail shot next tick; the slug keeps flying on screen, then lands.
	combat.resume()
	combat.step(1)
	combat.pause()
	fx.observe(combat, _pos, 0.05)
	var mine: Array = fx.slugs.keys().filter(func(k: Variant) -> bool: return str(k).begins_with("player:"))
	assert_eq(mine.size(), 1, "still on screen")
	assert_true(bool(fx.slugs[mine[0]]["resolved"]))
	assert_lt(ShipShotFx.slug_progress(fx.slugs[mine[0]]), 1.0)
	for i: int in 20:
		fx.observe(combat, _pos, 0.05)
	assert_false(fx.slugs.has(mine[0]))
	var landed: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	if combat.enemy.hull < hull0:
		assert_true(landed.has("impact") or fx.fx.is_empty(), str(landed))
	else:
		assert_true(landed.has("miss") or fx.fx.is_empty(), str(landed))


func test_arrival_kind_follows_the_hull() -> void:
	var fx: ShipShotFx = ShipShotFx.new()
	fx.slugs["player:1"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true}
	fx.slugs["player:2"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 0.29, "dur": 0.3, "resolved": true, "hit": false}
	fx.slugs["player:3"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 5.0, "dur": 0.3, "resolved": false, "hit": false}
	fx.observe(null, _pos, 0.05)
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_true(kinds.has("impact"))
	assert_true(kinds.has("miss"))
	assert_true(fx.slugs.has("player:3"), "an unresolved shot waits")
	assert_almost_eq(ShipShotFx.slug_progress(fx.slugs["player:3"]), 0.96, 0.001)
	for i: int in 20:
		fx.observe(null, _pos, 0.05)
	assert_true(fx.fx.is_empty(), "effects fade out")


func test_ship_map_draws_effects_without_touching_the_sim() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.016)
	var before: String = JSON.stringify(screen.combat.state_dict())
	map.shot_fx.slugs["player:9"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.1, "dur": 0.3, "resolved": true, "hit": true}
	assert_ne(map.fx_pos.call("player", "rail_a"), Vector2.INF)
	assert_ne(map.fx_pos.call("enemy", "drive"), Vector2.INF)
	map._process(0.016)
	map.queue_redraw()
	await get_tree().process_frame
	assert_eq(JSON.stringify(screen.combat.state_dict()), before, "visual only")
