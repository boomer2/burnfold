extends GutTest
## M2-10: sparrow vs smuggler auto-battle sim and report.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _sim() -> ShipSim:
	return ShipSim.new(_reg())


func test_battle_seed_is_stable() -> void:
	assert_eq(ShipSim.battle_seed(1, 0), 1000003)
	assert_eq(ShipSim.battle_seed(1, 1), 1000004)
	assert_ne(ShipSim.battle_seed(1, 0), ShipSim.battle_seed(2, 0))


func test_play_returns_a_known_outcome() -> void:
	var row: Dictionary = _sim().play(1)
	assert_true(ShipSim.OUTCOMES.has(str(row["outcome"])), str(row["outcome"]))
	assert_gte(int(row["ticks"]), 0)
	assert_gte(int(row["duration_ms"]), 0)
	assert_gte(int(row["intercepts"]), 0)


func test_same_seed_repeats_a_battle() -> void:
	var a: Dictionary = _sim().play(11)
	var b: Dictionary = _sim().play(11)
	assert_eq(JSON.stringify(a), JSON.stringify(b))


func test_zero_max_seconds_times_out_immediately() -> void:
	var row: Dictionary = _sim().play(3, 0)
	assert_eq(str(row["outcome"]), "timeout")
	assert_eq(int(row["ticks"]), 0)


func test_player_bot_powers_guns_on_the_first_tick() -> void:
	var combat: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner", 4)
	combat.apply({"op": "set_auto_pause", "enabled": false})
	_sim()._player_act(combat)
	assert_eq(int(combat.player.rooms["rail_a"]["power"]), 1)
	assert_true(combat.player_weapons.is_charging("rail_a") or combat.player_weapons.is_charged("rail_a"))


func test_report_section_is_deterministic_and_complete() -> void:
	var sim: ShipSim = _sim()
	var a: Dictionary = sim.run(1, 8)
	var b: Dictionary = sim.run(1, 8)
	assert_eq(JSON.stringify(a), JSON.stringify(b))
	assert_eq(int(a["matches"]), 8)
	var total: int = 0
	for o: String in ShipSim.OUTCOMES:
		assert_true(a["outcomes"].has(o), o)
		total += int(a["outcomes"][o])
	assert_eq(total, 8)
	assert_true(a.has("intercept_permille"))
	assert_true(a.has("escaped_permille"))
	assert_true(a.has("duration_ms_mean"))
	assert_eq(str(a["intercept_check"]["status"]), "display_only")


func test_intercept_check_is_display_only() -> void:
	var sim: ShipSim = _sim()
	var low: Dictionary = sim.intercept_check({"intercept_permille": 0})
	var mid: Dictionary = sim.intercept_check({"intercept_permille": 400})
	var high: Dictionary = sim.intercept_check({"intercept_permille": 1000})
	assert_eq(str(low["status"]), "display_only")
	assert_eq(str(mid["status"]), "display_only")
	assert_eq(str(high["status"]), "display_only")
	assert_eq(int(low["warn"]), 1)
	assert_eq(int(mid["warn"]), 0)
	assert_eq(int(high["warn"]), 1)
	assert_eq(int(low["intercept_permille"]), 0)
	assert_eq(int(high["intercept_permille"]), 1000)


func test_player_bot_strips_guns_after_fold_is_down() -> void:
	var combat: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner", 4)
	assert_eq(_sim()._best_target(combat), "fold")
	var fold: Dictionary = combat.enemy.rooms["fold"]
	combat.enemy.damage_room("fold", int(fold["level"]))
	assert_eq(_sim()._best_target(combat), "rail")
	var rail: Dictionary = combat.enemy.rooms["rail"]
	combat.enemy.damage_room("rail", int(rail["level"]))
	assert_eq(_sim()._best_target(combat), "fold")
