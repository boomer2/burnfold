extends GutTest
## M2-08: enemy ship AI, escape, and terminal outcomes.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _combat(seed_value: int = 1) -> ShipCombat:
	var c: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner", seed_value)
	c.apply({"op": "set_auto_pause", "enabled": false})
	return c


func _room(ship: ShipState, system_id: String) -> String:
	for rid: String in ship.rooms.keys():
		if str(ship.rooms[rid]["system"]) == system_id:
			return rid
	return ""


func test_ai_powers_weapons_and_starts_charging_on_the_first_tick() -> void:
	var c: ShipCombat = _combat()
	assert_not_null(c.ai)
	assert_true(c.ai_enabled)
	assert_eq(int(c.enemy.rooms["rail"]["power"]), 0)
	c.step(1)
	assert_eq(int(c.enemy.rooms["rail"]["power"]), 1)
	assert_true(c.enemy_weapons.is_charging("rail"))
	assert_false(c.ai.fleeing)


func test_low_hull_starts_an_escape_run() -> void:
	var c: ShipCombat = _combat()
	c.apply({"op": "damage_hull", "ship": "enemy", "amount": 8})
	assert_eq(c.enemy.hull, 8)
	c.step(1)
	assert_true(c.ai.fleeing)
	assert_eq(c.pursuit.vector(ShipPursuit.SIDE_ENEMY), ShipPursuit.VECTOR_FLEE)
	assert_eq(c.pursuit.gee_id(ShipPursuit.SIDE_ENEMY), "g6")
	assert_true(c.pursuit.is_fold_charging(ShipPursuit.SIDE_ENEMY))
	assert_gte(int(c.enemy.rooms["drive"]["power"]), 1)


func test_a_damaged_drive_bar_also_starts_an_escape_run() -> void:
	var c: ShipCombat = _combat()
	assert_true(c.apply({"op": "damage_room", "ship": "enemy", "room": "drive", "amount": 1})["ok"])
	c.step(1)
	assert_true(c.ai.fleeing)
	assert_eq(c.pursuit.vector(ShipPursuit.SIDE_ENEMY), ShipPursuit.VECTOR_FLEE)


func test_broken_fold_drive_cannot_escape_even_at_the_jump_limit() -> void:
	var c: ShipCombat = _combat()
	var fold: String = _room(c.enemy, "fold_drive")
	var level: int = int(c.enemy.rooms[fold]["level"])
	assert_true(c.apply({"op": "damage_room", "ship": "enemy", "room": fold, "amount": level})["ok"])
	c.apply({"op": "damage_hull", "ship": "enemy", "amount": 8})
	var r: Dictionary = c.step(c.ticks_for_seconds(30.0))
	assert_eq(str(r["outcome"]), "")
	assert_false(c.pursuit.fold_ready(ShipPursuit.SIDE_ENEMY))
	# They may already be at the limit after a long burn, but cannot jump.
	assert_ne(c.outcome, ShipCombat.OUTCOME_ESCAPED)


func test_reaching_the_jump_limit_with_a_charged_fold_is_an_escape() -> void:
	var c: ShipCombat = _combat()
	c.apply({"op": "damage_hull", "ship": "enemy", "amount": 8})
	var r: Dictionary = c.step(c.ticks_for_seconds(30.0))
	assert_eq(str(r["outcome"]), ShipCombat.OUTCOME_ESCAPED)
	assert_true(c.pursuit.at_jump_limit())
	assert_true(c.pursuit.fold_ready(ShipPursuit.SIDE_ENEMY))
	assert_eq(int(c.step(10)["ticks_run"]), 0, "time should freeze after escape")


func test_zero_hull_is_destroyed() -> void:
	var c: ShipCombat = _combat()
	c.apply({"op": "damage_hull", "ship": "enemy", "amount": c.enemy.hull_max})
	assert_eq(c.outcome, ShipCombat.OUTCOME_DESTROYED)
	assert_eq(int(c.step(5)["ticks_run"]), 0)


func test_downed_fold_and_guns_disable_the_ship() -> void:
	var c: ShipCombat = _combat()
	var fold: String = _room(c.enemy, "fold_drive")
	assert_true(c.apply({"op": "damage_room", "ship": "enemy", "room": fold, "amount": int(c.enemy.rooms[fold]["level"])})["ok"])
	assert_true(c.apply({"op": "damage_room", "ship": "enemy", "room": "rail", "amount": int(c.enemy.rooms["rail"]["level"])})["ok"])
	assert_eq(c.outcome, ShipCombat.OUTCOME_DISABLED)
	assert_false(c.player_defeated)
	assert_eq(int(c.step(5)["ticks_run"]), 0)


func test_player_hull_zero_is_a_separate_defeat_flag() -> void:
	var c: ShipCombat = _combat()
	c.apply({"op": "damage_hull", "ship": "player", "amount": c.player.hull_max})
	assert_true(c.player_defeated)
	assert_eq(c.outcome, "")
	assert_eq(int(c.step(5)["ticks_run"]), 0)


func test_same_seed_repeats_the_ai_battle() -> void:
	var a: ShipCombat = _combat(17)
	a.step(a.ticks_for_seconds(12.0))
	var b: ShipCombat = _combat(17)
	b.step(b.ticks_for_seconds(12.0))
	assert_eq(JSON.stringify(a.state_dict()), JSON.stringify(b.state_dict()))
	var replayed: ShipCombat = ShipCombat.replay(_reg(), "sparrow", "smuggler_runner", 17, a.input_log, a.ticks)
	assert_not_null(replayed)
	assert_eq(JSON.stringify(replayed.state_dict()), JSON.stringify(a.state_dict()))
