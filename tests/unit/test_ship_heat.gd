extends GutTest
## M2-04: heat, radiators, high-G stages and one-axis pursuit.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _sparrow() -> ShipState:
	return ShipState.from_ship(_reg(), "sparrow")


func _heat(ship: ShipState = null) -> ShipHeat:
	var state: ShipState = ship if ship != null else _sparrow()
	var heat: ShipHeat = ShipHeat.new()
	heat.setup(_reg(), state)
	return heat


func _pursuit(player: ShipState = null, enemy: ShipState = null) -> ShipPursuit:
	var p: ShipState = player if player != null else _sparrow()
	var e: ShipState = enemy if enemy != null else _sparrow()
	var pursuit: ShipPursuit = ShipPursuit.new()
	pursuit.setup(_reg(), p, e)
	return pursuit


func _ticks(heat: ShipHeat, n: int) -> void:
	for _i: int in n:
		heat.tick()


func _pticks(pursuit: ShipPursuit, n: int) -> void:
	for _i: int in n:
		pursuit.tick()


func test_unpowered_ship_cools_and_powered_output_builds_heat() -> void:
	var cool: ShipHeat = _heat()
	cool.add_heat(20.0)
	var before: int = cool.heat_milli
	_ticks(cool, 10)
	assert_lt(cool.heat_milli, before, "idle cooling should lower heat")
	var ship: ShipState = _sparrow()
	assert_true(ship.set_power("drive", 1)["ok"])
	assert_true(ship.set_power("rail_a", 1)["ok"])
	assert_true(ship.set_power("rail_b", 1)["ok"])
	assert_true(ship.set_power("pdc", 1)["ok"])
	var hot: ShipHeat = _heat(ship)
	_ticks(hot, 20)
	assert_gt(hot.heat_milli, 0, "reactor output and powered systems should build heat")
	assert_gt(hot.heat_points(), 0)


func test_deployed_radiators_cool_faster_than_stowed() -> void:
	var stowed: ShipHeat = _heat()
	var deployed: ShipHeat = _heat()
	stowed.add_heat(40.0)
	deployed.add_heat(40.0)
	deployed.set_radiators_deployed(true)
	assert_gt(deployed.cool_per_sec_milli(), stowed.cool_per_sec_milli())
	_ticks(stowed, 20)
	_ticks(deployed, 20)
	assert_lt(deployed.heat_milli, stowed.heat_milli)


func test_deployed_radiators_increase_hit_area() -> void:
	var heat: ShipHeat = _heat()
	assert_eq(heat.hit_area_milli(), 1000)
	heat.set_radiators_deployed(true)
	assert_eq(heat.hit_area_milli(), 1250)


func test_heat_100_shuts_systems_down_in_data_order() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.set_power("rail_a", 1)["ok"])
	assert_true(ship.set_power("rail_b", 1)["ok"])
	assert_true(ship.set_power("pdc", 1)["ok"])
	assert_true(ship.set_power("brig", 1)["ok"])
	assert_true(ship.set_power("drive", 1)["ok"])
	assert_true(ship.set_power("life", 1)["ok"])
	var heat: ShipHeat = _heat(ship)
	heat.add_heat(100.0)
	assert_eq(heat.heat_points(), 100)
	# shutdown_interval_sec 1.0 at 10 Hz → one room per 10 ticks, rail rooms first (id order).
	_ticks(heat, 10)
	assert_eq(int(ship.rooms["rail_a"]["power"]), 0)
	assert_true(heat.is_offline("rail_a"))
	assert_eq(int(ship.rooms["rail_b"]["power"]), 1)
	_ticks(heat, 10)
	assert_true(heat.is_offline("rail_b"))
	assert_eq(int(ship.rooms["pdc"]["power"]), 1)
	_ticks(heat, 10)
	assert_true(heat.is_offline("pdc"))
	assert_eq(heat.set_power("pdc", 1)["reason"], "heat_offline")
	assert_eq(int(ship.rooms["pdc"]["power"]), 0)


func test_systems_can_be_repowered_after_heat_recovers() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.set_power("rail_a", 1)["ok"])
	var heat: ShipHeat = _heat(ship)
	heat.add_heat(100.0)
	_ticks(heat, 10)
	assert_true(heat.is_offline("rail_a"))
	heat.set_radiators_deployed(true)
	# recover_below 90: cool from 100 with deployed idle (2.0/sec) takes 5 seconds, plus margin.
	_ticks(heat, 80)
	assert_lt(heat.heat_points(), 90)
	assert_false(heat.is_offline("rail_a"))
	assert_true(heat.set_power("rail_a", 1)["ok"])
	assert_eq(int(ship.rooms["rail_a"]["power"]), 1)


func test_same_ticks_and_commands_match_heat_range_and_dv() -> void:
	var a: Dictionary = _run_scripted()
	var b: Dictionary = _run_scripted()
	assert_eq(JSON.stringify(a["heat"]), JSON.stringify(b["heat"]))
	assert_eq(JSON.stringify(a["pursuit"]), JSON.stringify(b["pursuit"]))
	assert_eq(int(a["range"]), int(b["range"]))
	assert_eq(int(a["dv"]), int(b["dv"]))


func test_higher_gee_closes_faster_and_slows_work() -> void:
	var slow_p: ShipState = _sparrow()
	var slow_e: ShipState = _sparrow()
	assert_true(slow_e.set_power("drive", 1)["ok"])
	var slow: ShipPursuit = _pursuit(slow_p, slow_e)
	assert_true(slow.set_gee(ShipPursuit.SIDE_ENEMY, "g1")["ok"])
	assert_true(slow.set_vector(ShipPursuit.SIDE_ENEMY, ShipPursuit.VECTOR_FLEE)["ok"])
	var fast_p: ShipState = _sparrow()
	var fast_e: ShipState = _sparrow()
	assert_true(fast_e.set_power("drive", 1)["ok"])
	var fast: ShipPursuit = _pursuit(fast_p, fast_e)
	assert_true(fast.set_gee(ShipPursuit.SIDE_ENEMY, "g6")["ok"])
	assert_true(fast.set_vector(ShipPursuit.SIDE_ENEMY, ShipPursuit.VECTOR_FLEE)["ok"])
	assert_eq(slow.work_speed_milli(ShipPursuit.SIDE_ENEMY), 1000)
	assert_eq(fast.work_speed_milli(ShipPursuit.SIDE_ENEMY), 500)
	_pticks(slow, 20)
	_pticks(fast, 20)
	assert_lt(fast.range_milli, slow.range_milli)
	assert_lt(fast.range_milli, 40 * 1000)
	assert_gt(fast.evasion_pct(ShipPursuit.SIDE_ENEMY), slow.evasion_pct(ShipPursuit.SIDE_ENEMY))


func test_coasting_keeps_velocity_when_the_burn_stops() -> void:
	var player: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	assert_true(enemy.set_power("drive", 1)["ok"])
	var pursuit: ShipPursuit = _pursuit(player, enemy)
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_ENEMY, "g3")["ok"])
	assert_true(pursuit.set_vector(ShipPursuit.SIDE_ENEMY, ShipPursuit.VECTOR_FLEE)["ok"])
	_pticks(pursuit, 10)
	var vel: int = pursuit.velocity_milli(ShipPursuit.SIDE_ENEMY)
	assert_lt(vel, 0)
	var mid: int = pursuit.range_milli
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_ENEMY, ShipPursuit.COAST)["ok"])
	_pticks(pursuit, 10)
	assert_eq(pursuit.velocity_milli(ShipPursuit.SIDE_ENEMY), vel)
	assert_lt(pursuit.range_milli, mid)


func test_fold_charge_reaches_ready_without_finishing_escape() -> void:
	var player: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	var pursuit: ShipPursuit = _pursuit(player, enemy)
	assert_true(pursuit.set_fold_charging(ShipPursuit.SIDE_ENEMY, true)["ok"])
	assert_false(pursuit.fold_ready(ShipPursuit.SIDE_ENEMY))
	# Fold lv1 charges in 30s × 10 Hz.
	_pticks(pursuit, 300)
	assert_true(pursuit.fold_ready(ShipPursuit.SIDE_ENEMY))
	assert_eq(pursuit.fold_charge_milli(ShipPursuit.SIDE_ENEMY), 1000)
	assert_false(pursuit.at_jump_limit())
	assert_eq(player.outcome_preview, "")
	assert_eq(enemy.outcome_preview, "")


func test_six_g_injury_hook_fires_every_ten_seconds() -> void:
	var player: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	assert_true(enemy.set_power("drive", 1)["ok"])
	var pursuit: ShipPursuit = _pursuit(player, enemy)
	assert_eq(pursuit.injury_every_sec(""), 10.0)
	assert_eq(pursuit.injury_every_sec("turgan"), 20.0)
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_ENEMY, "g6")["ok"])
	_pticks(pursuit, 99)
	assert_eq(pursuit.injury_events(ShipPursuit.SIDE_ENEMY), 0)
	_pticks(pursuit, 1)
	assert_eq(pursuit.injury_events(ShipPursuit.SIDE_ENEMY), 1)
	_pticks(pursuit, 100)
	assert_eq(pursuit.injury_events(ShipPursuit.SIDE_ENEMY), 2)


func test_no_drive_power_or_spent_dv_blocks_a_new_burn() -> void:
	var player: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	var pursuit: ShipPursuit = _pursuit(player, enemy)
	var denied: Dictionary = pursuit.set_gee(ShipPursuit.SIDE_ENEMY, "g3")
	assert_false(denied["ok"])
	assert_eq(denied["reason"], "no_drive_power")
	assert_true(enemy.set_power("drive", 1)["ok"])
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_ENEMY, "g6")["ok"])
	assert_true(pursuit.set_vector(ShipPursuit.SIDE_ENEMY, ShipPursuit.VECTOR_FLEE)["ok"])
	# Δv budget 10, spend 6/sec → empty after 2 seconds (20 ticks) with a remainder on the last tick.
	_pticks(pursuit, 30)
	assert_eq(pursuit.dv_milli(ShipPursuit.SIDE_ENEMY), 0)
	var vel: int = pursuit.velocity_milli(ShipPursuit.SIDE_ENEMY)
	_pticks(pursuit, 10)
	assert_eq(pursuit.velocity_milli(ShipPursuit.SIDE_ENEMY), vel)


func test_high_g_and_fold_charging_add_heat() -> void:
	var base_ship: ShipState = _sparrow()
	var gee_ship: ShipState = _sparrow()
	assert_true(gee_ship.set_power("drive", 1)["ok"])
	var base: ShipHeat = _heat(base_ship)
	var gee: ShipHeat = _heat(gee_ship)
	gee.set_gee_id("g6")
	_ticks(base, 20)
	_ticks(gee, 20)
	assert_gt(gee.heat_milli, base.heat_milli)
	var fold_ship: ShipState = _sparrow()
	var idle_ship: ShipState = _sparrow()
	var charging: ShipHeat = _heat(fold_ship)
	var idle: ShipHeat = _heat(idle_ship)
	charging.set_fold_charging(true)
	_ticks(charging, 20)
	_ticks(idle, 20)
	assert_gt(charging.heat_milli, idle.heat_milli)


func _run_scripted() -> Dictionary:
	var player: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	assert_true(player.set_power("drive", 1)["ok"])
	assert_true(player.set_power("radiators", 1)["ok"])
	assert_true(enemy.set_power("drive", 1)["ok"])
	var heat: ShipHeat = _heat(player)
	heat.set_radiators_deployed(true)
	heat.set_gee_id("g3")
	var pursuit: ShipPursuit = _pursuit(player, enemy)
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_PLAYER, "g3")["ok"])
	assert_true(pursuit.set_vector(ShipPursuit.SIDE_PLAYER, ShipPursuit.VECTOR_CHASE)["ok"])
	assert_true(pursuit.set_gee(ShipPursuit.SIDE_ENEMY, "g1")["ok"])
	assert_true(pursuit.set_vector(ShipPursuit.SIDE_ENEMY, ShipPursuit.VECTOR_FLEE)["ok"])
	assert_true(pursuit.set_fold_charging(ShipPursuit.SIDE_ENEMY, true)["ok"])
	for _i: int in 25:
		heat.tick()
		pursuit.tick()
	return {
		"heat": heat.state_dict(),
		"pursuit": pursuit.state_dict(),
		"range": pursuit.range_milli,
		"dv": pursuit.dv_milli(ShipPursuit.SIDE_ENEMY),
	}
