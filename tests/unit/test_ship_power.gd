extends GutTest
## M2-03: rooms, system levels, power allocation, room damage and a hull-zero preview.


func _sparrow() -> ShipState:
	return ShipState.from_ship(_reg(), "sparrow")


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func test_sparrow_starts_with_confirmed_hull_and_unpowered_rooms() -> void:
	var ship: ShipState = _sparrow()
	assert_eq(ship.ship_id, "sparrow")
	assert_eq(ship.hull, 20)
	assert_eq(ship.hull_max, 20)
	assert_eq(ship.reactor_power, 6)
	assert_eq(ship.allocated_power(), 0)
	assert_eq(ship.outcome_preview, "")
	assert_eq(ship.rooms.size(), 11)


func test_power_sum_cannot_exceed_reactor() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.set_power("drive", 1)["ok"])
	assert_true(ship.set_power("life", 1)["ok"])
	assert_true(ship.set_power("rail_a", 1)["ok"])
	assert_true(ship.set_power("rail_b", 1)["ok"])
	assert_true(ship.set_power("pdc", 1)["ok"])
	assert_true(ship.set_power("brig", 1)["ok"])
	assert_eq(ship.allocated_power(), 6)
	var denied: Dictionary = ship.set_power("radiators", 1)
	assert_false(denied["ok"])
	assert_eq(denied["reason"], ShipState.R_OVER_BUDGET)
	assert_eq(int(ship.rooms["radiators"]["power"]), 0)


func test_subsystems_reject_power() -> void:
	var ship: ShipState = _sparrow()
	for rid: String in ["bridge", "fold", "pod"]:
		var denied: Dictionary = ship.set_power(rid, 1)
		assert_false(denied["ok"], rid)
		assert_eq(denied["reason"], ShipState.R_NO_POWER_SLOTS, rid)
		assert_eq(int(ship.rooms[rid]["power"]), 0)
	# Reactor is the source and has no power slots either.
	assert_eq(ship.set_power("reactor", 1)["reason"], ShipState.R_NO_POWER_SLOTS)


func test_cannot_exceed_the_system_level_cap() -> void:
	var ship: ShipState = _sparrow()
	# Starting rail mounts are level 1, power_per_level [1,1,1,1] → cap 1.
	assert_eq(int(ship.rooms["rail_a"]["power_cap"]), 1)
	assert_true(ship.set_power("rail_a", 1)["ok"])
	var denied: Dictionary = ship.set_power("rail_a", 2)
	assert_false(denied["ok"])
	assert_eq(denied["reason"], ShipState.R_OVER_CAP)
	assert_eq(int(ship.rooms["rail_a"]["power"]), 1)


func test_raise_and_lower_power() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.raise_power("life")["ok"])
	assert_eq(int(ship.rooms["life"]["power"]), 1)
	assert_true(ship.lower_power("life")["ok"])
	assert_eq(int(ship.rooms["life"]["power"]), 0)
	assert_true(ship.lower_power("life")["ok"])
	assert_eq(int(ship.rooms["life"]["power"]), 0)
	assert_eq(ship.raise_power("nope")["reason"], ShipState.R_UNKNOWN_ROOM)


func test_room_damage_hurts_the_system_and_sheds_power() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.set_power("drive", 1)["ok"])
	var before_hp: int = int(ship.rooms["drive"]["hp"])
	assert_true(ship.damage_room("drive", 1)["ok"])
	assert_eq(int(ship.rooms["drive"]["hp"]), before_hp - 1)
	assert_eq(int(ship.rooms["drive"]["damaged"]), 1)
	assert_eq(int(ship.rooms["drive"]["power_cap"]), 0)
	assert_eq(int(ship.rooms["drive"]["power"]), 0)
	assert_eq(ship.allocated_power(), 0)
	assert_eq(ship.available_power(), 6)


func test_hull_zero_sets_destroyed_preview() -> void:
	var ship: ShipState = _sparrow()
	assert_true(ship.damage_hull(19)["ok"])
	assert_eq(ship.hull, 1)
	assert_eq(ship.outcome_preview, "")
	assert_true(ship.damage_hull(1)["ok"])
	assert_eq(ship.hull, 0)
	assert_eq(ship.outcome_preview, ShipState.PREVIEW_DESTROYED)
	# A further hit keeps the preview and stays at 0.
	assert_true(ship.damage_hull(3)["ok"])
	assert_eq(ship.hull, 0)
	assert_eq(ship.outcome_preview, ShipState.PREVIEW_DESTROYED)


func test_same_commands_give_the_same_state_dict() -> void:
	var commands: Array[Dictionary] = [
		{"op": "set_power", "room": "drive", "amount": 1},
		{"op": "raise_power", "room": "pdc"},
		{"op": "damage_room", "room": "life", "amount": 1},
		{"op": "damage_hull", "amount": 2},
		{"op": "set_power", "room": "bridge", "amount": 1},  # refused, must not appear in the log
	]
	var a: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner")
	var b: ShipCombat = ShipCombat.create(_reg(), "sparrow", "smuggler_runner")
	for cmd: Dictionary in commands:
		assert_eq(a.apply(cmd)["ok"], b.apply(cmd)["ok"])
	assert_eq(JSON.stringify(a.state_dict()), JSON.stringify(b.state_dict()))
	assert_eq(a.player.hull, 18)
	assert_eq(a.action_log.size(), 4)
	assert_eq(a.apply({"op": "nope"})["reason"], ShipCombat.R_UNKNOWN_OP)
	assert_eq(a.apply({"op": "damage_hull", "ship": "nobody", "amount": 1})["reason"], ShipCombat.R_UNKNOWN_SHIP)
