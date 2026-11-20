extends GutTest
## M2-07: fixed ticks, pause, auto-pause and deterministic replay.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _combat(seed_value: int = 1) -> ShipCombat:
	var c: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner", seed_value)
	c.ai_enabled = false
	return c


func _rail_charge_sec() -> float:
	return float(_reg().weapon("rail_light")["charge_sec"])


func test_two_seconds_are_exactly_tick_hz_times_two() -> void:
	var c: ShipCombat = _combat()
	var need: int = c.ticks_for_seconds(2.0)
	assert_eq(need, c.tick_hz * 2)
	assert_eq(need, 20)
	var r: Dictionary = c.step(need)
	assert_eq(int(r["ticks_run"]), 20)
	assert_eq(c.ticks, 20)
	assert_eq(c.clock.ship_time_sec, 2.0)


func test_step_zero_and_paused_step_do_not_advance_time() -> void:
	var c: ShipCombat = _combat()
	assert_eq(int(c.step(0)["ticks_run"]), 0)
	assert_eq(c.ticks, 0)
	c.pause()
	assert_eq(int(c.step(20)["ticks_run"]), 0)
	assert_eq(c.ticks, 0)
	assert_eq(c.clock.ship_time_sec, 0.0)
	c.resume()
	assert_eq(int(c.step(5)["ticks_run"]), 5)
	assert_eq(c.ticks, 5)


func test_same_seed_and_log_replay_to_the_same_state() -> void:
	var log: Array[Dictionary] = [
		{"op": "set_power", "room": "drive", "amount": 1},
		{"op": "set_power", "room": "rail_a", "amount": 1},
		{"op": "set_power", "room": "life", "amount": 1},
		{"op": "set_gee", "gee": "g1"},
		{"op": "set_vector", "vector": -1},
		{"op": "begin_charge", "room": "rail_a", "target": "rail"},
	]
	var a: ShipCombat = _combat(17)
	for cmd: Dictionary in log:
		assert_true(a.apply(cmd)["ok"], str(cmd))
	a.step(30)
	var b: ShipCombat = ShipCombat.replay(_reg(), "sparrow", "smuggler_runner", 17, a.input_log, a.ticks)
	assert_eq(JSON.stringify(a.state_dict()), JSON.stringify(b.state_dict()))
	var c: ShipCombat = ShipCombat.replay(_reg(), "sparrow", "smuggler_runner", 17, a.input_log, a.ticks)
	assert_eq(JSON.stringify(b.state_dict()), JSON.stringify(c.state_dict()))


func test_firing_replay_stays_byte_identical_after_hit_rolls() -> void:
	var a: ShipCombat = _combat(1)
	assert_true(a.apply({"op": "set_auto_pause", "enabled": false})["ok"])
	assert_true(a.apply({"op": "set_power", "room": "rail_a", "amount": 1})["ok"])
	assert_true(a.apply({"op": "begin_charge", "room": "rail_a", "target": "rail"})["ok"])
	a.step(a.ticks_for_seconds(_rail_charge_sec()))
	assert_true(a.apply({"op": "fire", "room": "rail_a"})["ok"])
	a.step(2)
	var replayed: ShipCombat = ShipCombat.replay(_reg(), "sparrow", "smuggler_runner", 1, a.input_log, a.ticks)
	assert_eq(JSON.stringify(a.state_dict()), JSON.stringify(replayed.state_dict()))


func test_auto_pause_when_a_weapon_finishes_charging() -> void:
	var c: ShipCombat = _combat()
	assert_true(c.apply({"op": "set_power", "room": "rail_a", "amount": 1})["ok"])
	assert_true(c.apply({"op": "begin_charge", "room": "rail_a", "target": "rail"})["ok"])
	var r: Dictionary = c.step(c.ticks_for_seconds(_rail_charge_sec()))
	assert_true(bool(r["paused"]))
	assert_eq(str(r["pause_reason"]), ShipCombat.REASON_WEAPON_CHARGED)
	assert_gt(c.ticks, 0)
	assert_lte(c.ticks, c.ticks_for_seconds(_rail_charge_sec()))
	assert_eq(int(c.step(5)["ticks_run"]), 0, "time should stay frozen after auto-pause")


func test_auto_pause_when_a_fire_starts() -> void:
	var c: ShipCombat = _combat()
	assert_true(c.apply({"op": "ignite", "room": "brig"})["ok"])
	assert_true(c.paused)
	assert_eq(c.pause_reason, ShipCombat.REASON_FIRE_STARTED)
	assert_eq(c.ticks, 0)


func test_auto_pause_when_a_torpedo_is_launched_at_the_player() -> void:
	var c: ShipCombat = _combat()
	assert_true(c.apply({"op": "set_auto_pause", "enabled": false})["ok"])
	assert_true(c.enemy_weapons.add_mount("rail", "torpedo_std")["ok"])
	assert_true(c.apply({"op": "set_power", "ship": "enemy", "room": "rail", "amount": 1})["ok"])
	assert_true(c.apply({"op": "begin_charge", "ship": "enemy", "room": "rail", "target": "bridge"})["ok"])
	c.step(c.ticks_for_seconds(12.0))
	assert_false(c.paused)
	assert_true(c.apply({"op": "set_auto_pause", "enabled": true})["ok"])
	assert_true(c.apply({"op": "fire", "ship": "enemy", "room": "rail"})["ok"])
	assert_true(c.paused)
	assert_eq(c.pause_reason, ShipCombat.REASON_TORPEDO_INCOMING)


func test_auto_pause_can_be_turned_off() -> void:
	var c: ShipCombat = _combat()
	assert_true(c.apply({"op": "set_auto_pause", "enabled": false})["ok"])
	assert_true(c.apply({"op": "ignite", "room": "brig"})["ok"])
	assert_false(c.paused)
	assert_true(c.apply({"op": "set_power", "room": "rail_a", "amount": 1})["ok"])
	assert_true(c.apply({"op": "begin_charge", "room": "rail_a", "target": "rail"})["ok"])
	c.step(c.ticks_for_seconds(_rail_charge_sec()) + 5)
	assert_false(c.paused)
	assert_eq(c.ticks, c.ticks_for_seconds(_rail_charge_sec()) + 5)


func test_commands_still_apply_while_paused() -> void:
	var c: ShipCombat = _combat()
	c.pause()
	assert_true(c.apply({"op": "set_power", "room": "pdc", "amount": 1})["ok"])
	assert_eq(int(c.player.rooms["pdc"]["power"]), 1)
	assert_eq(c.ticks, 0)
	assert_eq(c.action_log.size(), 1)


func test_existing_power_commands_stay_deterministic() -> void:
	var commands: Array[Dictionary] = [
		{"op": "set_power", "room": "drive", "amount": 1},
		{"op": "raise_power", "room": "pdc"},
		{"op": "damage_room", "room": "life", "amount": 1},
		{"op": "damage_hull", "amount": 2},
		{"op": "set_power", "room": "bridge", "amount": 1},
	]
	var a: ShipCombat = _combat()
	var b: ShipCombat = _combat()
	for cmd: Dictionary in commands:
		assert_eq(a.apply(cmd)["ok"], b.apply(cmd)["ok"])
	assert_eq(JSON.stringify(a.state_dict()), JSON.stringify(b.state_dict()))
	assert_eq(a.player.hull, 18)
	assert_eq(a.action_log.size(), 4)
