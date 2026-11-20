extends GutTest
## M2-06: fire, breaches, ship-room decompression and crew repair.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _sparrow() -> ShipState:
	return ShipState.from_ship(_reg(), "sparrow")


func _kit() -> Dictionary:
	var ship: ShipState = _sparrow()
	var hz: ShipHazards = ShipHazards.new()
	hz.setup(_reg(), ship)
	var crew: ShipCrew = ShipCrew.new()
	crew.setup(_reg(), ship, hz)
	return {"ship": ship, "hazards": hz, "crew": crew}


func _ticks(hz: ShipHazards, n: int, crew: ShipCrew = null) -> void:
	for _i: int in n:
		hz.tick()
		if crew != null:
			crew.tick()


func test_fire_needs_air_and_vacuum_snuffs_it() -> void:
	var k: Dictionary = _kit()
	var hz: ShipHazards = k["hazards"]
	assert_true(hz.breach("rail_a")["ok"])
	_ticks(hz, 40)
	assert_true(hz.is_vacuum("rail_a"))
	assert_false(hz.ignite("rail_a")["ok"])
	assert_true(hz.ignite("bridge")["ok"])
	assert_true(hz.breach("bridge")["ok"])
	_ticks(hz, 40)
	assert_true(hz.is_vacuum("bridge"))
	assert_false(hz.is_on_fire("bridge"), "vacuum should extinguish fire")


func test_fire_spreads_to_linked_rooms_after_four_seconds() -> void:
	var k: Dictionary = _kit()
	var hz: ShipHazards = k["hazards"]
	assert_true(hz.ignite("bridge")["ok"])
	_ticks(hz, 39)
	assert_false(hz.is_on_fire("life"))
	assert_false(hz.is_on_fire("rail_a"))
	_ticks(hz, 1)
	assert_true(hz.is_on_fire("life"))
	assert_true(hz.is_on_fire("rail_a"))
	assert_true(hz.is_on_fire("rail_b"))
	assert_false(hz.is_on_fire("reactor"), "reactor is not linked to the bridge")


func test_breach_drops_pressure_and_damages_hull_once() -> void:
	var k: Dictionary = _kit()
	var ship: ShipState = k["ship"]
	var hz: ShipHazards = k["hazards"]
	var hull: int = ship.hull
	assert_true(hz.breach("brig")["ok"])
	assert_eq(ship.hull, hull - 1)
	_ticks(hz, 20)
	assert_eq(hz.pressure_milli("brig"), 500)
	assert_eq(ship.hull, hull - 1, "hull damage is applied once at the breach")
	_ticks(hz, 20)
	assert_true(hz.is_vacuum("brig"))


func test_life_support_repressurizes_a_sealed_room() -> void:
	var k: Dictionary = _kit()
	var ship: ShipState = k["ship"]
	var hz: ShipHazards = k["hazards"]
	assert_true(hz.breach("brig")["ok"])
	_ticks(hz, 40)
	assert_true(hz.is_vacuum("brig"))
	assert_true(hz.seal("brig")["ok"])
	assert_false(hz.is_breached("brig"))
	# Unpowered life support should not raise pressure.
	_ticks(hz, 10)
	assert_eq(hz.pressure_milli("brig"), 0)
	assert_true(ship.set_power("life", 1)["ok"])
	_ticks(hz, 50)  # 2% /sec * 5s = 10%
	assert_eq(hz.pressure_milli("brig"), 100)
	_ticks(hz, 450)
	assert_eq(hz.pressure_milli("brig"), 1000)


func test_crew_auto_fights_fire_before_breach_before_repair() -> void:
	var k: Dictionary = _kit()
	var ship: ShipState = k["ship"]
	var hz: ShipHazards = k["hazards"]
	var crew: ShipCrew = k["crew"]
	assert_true(hz.ignite("rail_a")["ok"])
	assert_true(hz.breach("rail_b", false)["ok"])
	assert_true(ship.damage_room("pdc", 1)["ok"])
	crew.tick()
	var jobs: Dictionary = {}
	for cid: String in crew.member_ids():
		var m: Dictionary = crew.member(cid)
		var task: String = str(m["task"])
		if task == "move":
			task = str(m.get("pending_task", ""))
		jobs[str(m["target"])] = task
	assert_eq(str(jobs.get("rail_a", "")), "extinguish")
	assert_eq(str(jobs.get("rail_b", "")), "seal")
	assert_eq(str(jobs.get("pdc", "")), "repair")


func test_crew_extinguishes_in_four_seconds_and_repairs_one_bar_in_eight() -> void:
	var k: Dictionary = _kit()
	var ship: ShipState = k["ship"]
	var hz: ShipHazards = k["hazards"]
	var crew: ShipCrew = k["crew"]
	crew.set_auto(false)
	assert_true(hz.ignite("bridge")["ok"])
	assert_true(crew.assign("captain", "extinguish", "bridge")["ok"])
	_ticks(hz, 39, crew)
	assert_true(hz.is_on_fire("bridge"))
	_ticks(hz, 1, crew)
	assert_false(hz.is_on_fire("bridge"))
	assert_eq(str(crew.member("captain")["task"]), "idle")
	# Reactor is level 6 so two damaged bars can stack. Bridge is only level 1.
	assert_true(ship.damage_room("reactor", 2)["ok"])
	assert_eq(int(ship.rooms["reactor"]["damaged"]), 2)
	assert_true(crew.assign("captain", "repair", "reactor")["ok"])
	_ticks(hz, 20, crew)  # bridge -> life -> reactor
	assert_eq(str(crew.member("captain")["room"]), "reactor")
	assert_eq(str(crew.member("captain")["task"]), "repair")
	_ticks(hz, 80, crew)
	assert_eq(int(ship.rooms["reactor"]["damaged"]), 1)
	_ticks(hz, 80, crew)
	assert_eq(int(ship.rooms["reactor"]["damaged"]), 0)


func test_crew_moves_one_second_per_room_then_works() -> void:
	var k: Dictionary = _kit()
	var hz: ShipHazards = k["hazards"]
	var crew: ShipCrew = k["crew"]
	crew.set_auto(false)
	assert_true(hz.ignite("pdc")["ok"])  # bridge -> rail_a -> pdc, two hops
	assert_true(crew.assign("crew_a", "extinguish", "pdc")["ok"])
	assert_eq(str(crew.member("crew_a")["task"]), "move")
	_ticks(hz, 10, crew)
	assert_eq(str(crew.member("crew_a")["room"]), "rail_a")
	_ticks(hz, 10, crew)
	assert_eq(str(crew.member("crew_a")["room"]), "pdc")
	assert_eq(str(crew.member("crew_a")["task"]), "extinguish")
	_ticks(hz, 40, crew)
	assert_false(hz.is_on_fire("pdc"))


func test_high_g_slows_repair_and_injures_unseated_crew() -> void:
	var ship: ShipState = _sparrow()
	var enemy: ShipState = _sparrow()
	assert_true(ship.set_power("drive", 1)["ok"])
	var hz: ShipHazards = ShipHazards.new()
	hz.setup(_reg(), ship)
	var axis: ShipPursuit = ShipPursuit.new()
	axis.setup(_reg(), ship, enemy)
	assert_true(axis.set_gee(ShipPursuit.SIDE_PLAYER, "g6")["ok"])
	var crew: ShipCrew = ShipCrew.new()
	crew.setup(_reg(), ship, hz, axis)
	crew.set_auto(false)
	# Captain starts on the bridge (seated). Move crew_a to pdc (unseated).
	# crew_b is Turgan, also move to radiators.
	assert_true(crew.assign("crew_a", "repair", "pdc")["ok"])
	assert_true(crew.assign("crew_b", "repair", "radiators")["ok"])
	# Walk them there (path length * 1s, but at 6G work speed 0.5 so 2s per room).
	# Don't apply injury until they arrive: tick pursuit after they sit? Better:
	# move first without 6G, then start 6G.
	# Re-setup without burning first.
	axis.set_gee(ShipPursuit.SIDE_PLAYER, "coast")
	# Finish the walks at 1G equivalent (coast work speed is full).
	for _i: int in 40:
		crew.tick()
	assert_eq(str(crew.member("crew_a")["room"]), "pdc")
	assert_eq(str(crew.member("crew_b")["room"]), "radiators")
	assert_true(axis.set_gee(ShipPursuit.SIDE_PLAYER, "g6")["ok"])
	var cap_hp: int = int(crew.member("captain")["hp"])
	var a_hp: int = int(crew.member("crew_a")["hp"])
	var b_hp: int = int(crew.member("crew_b")["hp"])
	# 10 seconds at 6G → one injury event.
	for _i: int in 100:
		axis.tick()
		crew.tick()
	assert_eq(int(crew.member("captain")["hp"]), cap_hp, "seated captain is safe")
	assert_eq(int(crew.member("crew_a")["hp"]), a_hp - 2)
	assert_eq(int(crew.member("crew_b")["hp"]), b_hp - 1, "Turgan takes half damage")
	# 6G work_speed_mult 0.5: a 4s extinguish needs 8s.
	assert_true(hz.ignite("bridge")["ok"])
	assert_true(crew.assign("captain", "extinguish", "bridge")["ok"])
	for _j: int in 79:
		axis.tick()
		hz.tick()
		crew.tick()
	assert_true(hz.is_on_fire("bridge"), "half-speed work should still be going at 7.9s")
	axis.tick()
	hz.tick()
	crew.tick()
	assert_false(hz.is_on_fire("bridge"))


func test_captain_death_sets_game_over_preview() -> void:
	var k: Dictionary = _kit()
	var crew: ShipCrew = k["crew"]
	var cap: Dictionary = crew.member("captain")
	crew.apply_injuries(ShipPursuit.SIDE_PLAYER, 10)  # plenty, but captain is seated
	# Force damage by temporarily treating the captain as unseated: apply after moving?
	# apply_injuries skips seated. Hit them by assigning off the bridge first.
	crew.set_auto(false)
	assert_true(crew.assign("captain", "repair", "pdc")["ok"])
	for _i: int in 20:
		crew.tick()
	assert_eq(str(crew.member("captain")["room"]), "pdc")
	# captain_hp 10, injury_damage 2 → 5 events to drop to 0.
	crew.apply_injuries(ShipPursuit.SIDE_PLAYER, 5)
	crew.tick()
	assert_true(crew.captain_down())
	assert_eq(crew.game_over_preview, "game_over")
	assert_eq(str(k["ship"].outcome_preview), "game_over")


func test_weapon_events_start_fire_and_breach_without_double_hull_hit() -> void:
	var k: Dictionary = _kit()
	var ship: ShipState = k["ship"]
	var hz: ShipHazards = k["hazards"]
	var hull: int = ship.hull
	hz.apply_weapon_events([
		{"kind": "fire", "room": "life"},
		{"kind": "breach", "room": "life"},
	])
	assert_true(hz.is_on_fire("life"))
	assert_true(hz.is_breached("life"))
	assert_eq(ship.hull, hull, "weapons already applied hull damage")


func test_same_commands_yield_byte_identical_state() -> void:
	var a: Dictionary = _kit()
	var b: Dictionary = _kit()
	for k: Dictionary in [a, b]:
		assert_true(k["hazards"].ignite("rail_b")["ok"])
		assert_true(k["hazards"].breach("brig")["ok"])
		assert_true(k["ship"].damage_room("pdc", 1)["ok"])
		_ticks(k["hazards"], 25, k["crew"])
	assert_eq(JSON.stringify(a["hazards"].state_dict()), JSON.stringify(b["hazards"].state_dict()))
	assert_eq(JSON.stringify(a["crew"].state_dict()), JSON.stringify(b["crew"].state_dict()))
	assert_eq(JSON.stringify(a["ship"].state_dict()), JSON.stringify(b["ship"].state_dict()))
