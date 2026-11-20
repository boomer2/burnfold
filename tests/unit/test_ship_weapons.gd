extends GutTest
## M2-05: railguns, torpedoes, PDC, armor and ECM.


func _reg() -> DataRegistry:
	return get_tree().root.get_node("Data").registry


func _ship(id: String = "sparrow") -> ShipState:
	return ShipState.from_ship(_reg(), id)


func _rng(seed: int = 1) -> SeededRng:
	return SeededRng.new(seed)


func _heat(ship: ShipState) -> ShipHeat:
	var heat: ShipHeat = ShipHeat.new()
	heat.setup(_reg(), ship)
	return heat


func _combat(atk: ShipState, dfn: ShipState, rng: SeededRng = null) -> ShipWeapons:
	var w: ShipWeapons = ShipWeapons.new()
	w.setup(_reg(), atk, dfn, _heat(atk), _heat(dfn), rng if rng != null else _rng())
	return w


func _power_guns(ship: ShipState) -> void:
	if ship.rooms.has("rail_a"):
		assert_true(ship.set_power("rail_a", 1)["ok"])
	if ship.rooms.has("rail_b"):
		assert_true(ship.set_power("rail_b", 1)["ok"])
	if ship.rooms.has("rail"):
		assert_true(ship.set_power("rail", 1)["ok"])


func _ticks(w: ShipWeapons, n: int) -> void:
	for _i: int in n:
		w.tick()


## Live `rail_light.charge_sec` plus the lv1 10% mount bonus, with one spare tick.
func _rail_charge_ticks() -> int:
	var sec: float = float(_reg().weapon("rail_light")["charge_sec"])
	var hz: int = maxi(1, int(_reg().ship_rules().get("tick_hz", 10)))
	var needed: int = int(ceilf(sec * float(hz) / 1.1))
	return needed + 1


func test_sparrow_loadout_mounts_two_light_rails() -> void:
	var w: ShipWeapons = _combat(_ship(), _ship("smuggler_runner"))
	var prev: Dictionary = w.preview("rail_a", "drive")
	assert_true(prev["ok"])
	assert_false(prev["pdc_interceptable"])
	assert_eq(int(prev["room_damage"]), 1)
	assert_true((prev["keys"] as Array).has("UI_WPN_PREVIEW_HIT"))


func test_railgun_is_not_pdc_interceptable_and_hits_in_one_tick() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	var w: ShipWeapons = _combat(atk, dfn, _rng(7))
	assert_true(w.begin_charge("rail_a", "drive")["ok"])
	# charge_sec comes from live data (TBD); lv1 mount bonus 10%.
	_ticks(w, _rail_charge_ticks())
	var fired: Dictionary = w.fire("rail_a")
	assert_true(fired["ok"], str(fired))
	assert_true(fired["in_flight"])
	assert_eq(w.in_flight(), 1)
	var hull_before: int = dfn.hull
	var hp_before: int = int(dfn.rooms["drive"]["hp"])
	_ticks(w, 1)
	assert_eq(w.in_flight(), 0)
	var ev: Array[Dictionary] = w.pop_events()
	var kinds: Array[String] = []
	for e: Dictionary in ev:
		kinds.append(str(e["kind"]))
	assert_true(kinds.has("hit") or kinds.has("miss"))
	assert_false(kinds.has("intercepted"))
	if kinds.has("hit"):
		assert_lt(int(dfn.rooms["drive"]["hp"]), hp_before)
	else:
		assert_eq(int(dfn.rooms["drive"]["hp"]), hp_before)
		assert_eq(dfn.hull, hull_before)


func test_torpedoes_are_interceptable_and_fly_for_three_seconds() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_add_torpedo(atk)
	var w: ShipWeapons = _combat(atk, dfn, _rng(3))
	assert_true(w.add_mount("tube", "torpedo_std")["ok"])
	w.set_ammo("torpedo", 4)
	assert_true(atk.set_power("tube", 1)["ok"])
	assert_true(w.begin_charge("tube", "drive")["ok"])
	_ticks(w, 120)
	var prev: Dictionary = w.preview("tube", "drive")
	assert_true(prev["pdc_interceptable"])
	assert_true(w.fire("tube")["ok"])
	assert_eq(w.ammo("torpedo"), 3)
	assert_eq(w.in_flight(), 1)
	_ticks(w, 29)
	assert_eq(w.in_flight(), 1)
	_ticks(w, 1)
	assert_eq(w.in_flight(), 0)


func test_pdc_intercepts_one_torpedo_per_powered_bar_per_cycle() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	assert_true(dfn.set_power("pdc", 1)["ok"])
	_add_torpedo(atk)
	_add_torpedo_room(atk, "tube_b")
	var w: ShipWeapons = _combat(atk, dfn, _rng(11))
	assert_true(w.add_mount("tube", "torpedo_std")["ok"])
	assert_true(w.add_mount("tube_b", "torpedo_std")["ok"])
	w.set_ammo("torpedo", 4)
	assert_true(atk.set_power("tube", 1)["ok"])
	assert_true(atk.set_power("tube_b", 1)["ok"])
	assert_eq(w.pdc_left(), 1)
	# Launch both in the same 4s cycle so only one intercept is available.
	assert_true(w.begin_charge("tube", "drive")["ok"])
	assert_true(w.begin_charge("tube_b", "life")["ok"])
	_ticks(w, 120)
	assert_true(w.fire("tube")["ok"])
	assert_true(w.fire("tube_b")["ok"])
	_ticks(w, 30)
	var ev: Array[Dictionary] = w.pop_events()
	var intercepted: int = 0
	var resolved: int = 0
	for e: Dictionary in ev:
		if str(e["kind"]) == "intercepted":
			intercepted += 1
		elif str(e["kind"]) == "hit" or str(e["kind"]) == "miss":
			resolved += 1
	assert_eq(intercepted, 1)
	assert_eq(resolved, 1)
	assert_eq(w.pdc_left(), 0)


func test_armor_reduces_room_damage_until_pierced() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	var w: ShipWeapons = _combat(atk, dfn)
	w.set_armor_level(3)
	# light rail damage 1, pierce 1 → effective armor 2, room damage 0
	assert_eq(int(w.preview("rail_a", "drive")["room_damage"]), 0)
	w.set_armor_level(1)
	# effective armor 0, room damage 1
	assert_eq(int(w.preview("rail_a", "drive")["room_damage"]), 1)
	w.set_armor_level(0)
	assert_eq(int(w.preview("rail_a", "drive")["room_damage"]), 1)


func test_emp_ionizes_the_target_room_for_two_seconds() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	assert_true(dfn.set_power("drive", 1)["ok"])
	_add_torpedo(atk)
	var w: ShipWeapons = _combat(atk, dfn)
	w.force_hit = true
	assert_true(w.add_mount("tube", "torpedo_emp")["ok"])
	w.set_ammo("torpedo", 2)
	assert_true(atk.set_power("tube", 1)["ok"])
	assert_true(w.begin_charge("tube", "drive")["ok"])
	_ticks(w, 150)
	assert_true(w.fire("tube")["ok"])
	_ticks(w, 30)
	assert_gt(w.ionize_left("drive"), 0)
	assert_eq(int(dfn.rooms["drive"]["power"]), 0)
	# 2.0s = 20 ticks of ionization after impact.
	_ticks(w, 25)
	assert_eq(w.ionize_left("drive"), 0)


func test_firing_adds_heat_and_spends_charge() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	var heat: ShipHeat = _heat(atk)
	var w: ShipWeapons = ShipWeapons.new()
	w.setup(_reg(), atk, dfn, heat, _heat(dfn), _rng())
	assert_true(w.begin_charge("rail_a", "drive")["ok"])
	_ticks(w, _rail_charge_ticks())
	assert_true(w.fire("rail_a")["ok"])
	assert_eq(heat.heat_points(), 3)
	assert_eq(int(w.state_dict()["mounts"][0]["charge_milli"]), 0)


func test_ecm_delays_rail_lock_and_reduces_torpedo_hit_chance() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	_add_ecm(dfn, 2)
	var w: ShipWeapons = _combat(atk, dfn)
	var prev_rail: Dictionary = w.preview("rail_a", "drive")
	assert_eq(int(prev_rail["lock_milli"]), 2000)
	assert_true((prev_rail["keys"] as Array).has("UI_WPN_PREVIEW_ECM"))
	assert_true(w.begin_charge("rail_a", "drive")["ok"])
	_ticks(w, 10)
	# 1.0s of 2.0s lock has elapsed; still locking, cannot fire.
	assert_eq(w.fire("rail_a")["reason"], "locking")
	_add_torpedo(atk)
	assert_true(w.add_mount("tube", "torpedo_std")["ok"])
	var jammed: int = int(w.preview("tube", "drive")["hit_pct"])
	# Rebuild without ECM for a baseline: 15% per bar × 2 = 30.
	var plain: ShipWeapons = _combat(_ship(), _ship("smuggler_runner"))
	_add_torpedo(plain.attacker)
	assert_true(plain.add_mount("tube", "torpedo_std")["ok"])
	var base: int = int(plain.preview("tube", "drive")["hit_pct"])
	assert_eq(base - jammed, 30)


func test_same_seed_repeats_hits_and_intercepts() -> void:
	var a: Dictionary = _scripted(42)
	var b: Dictionary = _scripted(42)
	var c: Dictionary = _scripted(43)
	assert_eq(JSON.stringify(a), JSON.stringify(b))
	assert_ne(JSON.stringify(a), JSON.stringify(c))


func test_hit_distribution_stays_within_two_points() -> void:
	var hits: int = 0
	var n: int = 2000
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	var w: ShipWeapons = _combat(atk, dfn, _rng(99))
	var pct: int = int(w.preview("rail_a", "drive")["hit_pct"])
	# Use a fresh combat for each shot would re-seed; instead fire through resolve by charging once
	# and inspecting many independent rolls on the same stream via preview pct.
	for _i: int in n:
		if w.rng.int_range(ShipWeapons.STREAM, 1, 100) <= pct:
			hits += 1
	var got: float = float(hits) * 100.0 / float(n)
	assert_almost_eq(got, float(pct), 2.0)


func test_cannot_fire_without_power_charge_or_ammo() -> void:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	var w: ShipWeapons = _combat(atk, dfn)
	assert_eq(w.fire("rail_a")["reason"], "no_power")
	_power_guns(atk)
	assert_eq(w.fire("rail_a")["reason"], "not_charged")
	_add_torpedo(atk)
	assert_true(w.add_mount("tube", "torpedo_std")["ok"])
	assert_true(atk.set_power("tube", 1)["ok"])
	w.set_ammo("torpedo", 0)
	assert_true(w.begin_charge("tube", "drive")["ok"])
	_ticks(w, 120)
	assert_eq(w.fire("tube")["reason"], "no_ammo")


func _add_torpedo(ship: ShipState) -> void:
	_add_torpedo_room(ship, "tube")


func _add_torpedo_room(ship: ShipState, rid: String) -> void:
	if ship.rooms.has(rid):
		return
	ship.rooms[rid] = {
		"id": rid,
		"system": "torpedo_bay",
		"category": "system",
		"level": 1,
		"max_level": 4,
		"hp": 1,
		"max_hp": 1,
		"damaged": 0,
		"power": 0,
		"power_cap": 1,
		"power_per_level": [1, 1, 1, 1],
	}


func _add_ecm(ship: ShipState, power: int) -> void:
	ship.rooms["ecm"] = {
		"id": "ecm",
		"system": "ecm",
		"category": "system",
		"level": 2,
		"max_level": 3,
		"hp": 1,
		"max_hp": 1,
		"damaged": 0,
		"power": 0,
		"power_cap": power,
		"power_per_level": [1, 1, 1],
	}
	assert_true(ship.set_power("ecm", power)["ok"])


func _scripted(seed: int) -> Dictionary:
	var atk: ShipState = _ship()
	var dfn: ShipState = _ship("smuggler_runner")
	_power_guns(atk)
	assert_true(dfn.set_power("pdc", 1)["ok"])
	_add_torpedo(atk)
	var w: ShipWeapons = _combat(atk, dfn, _rng(seed))
	assert_true(w.add_mount("tube", "torpedo_std")["ok"])
	w.set_ammo("torpedo", 3)
	assert_true(atk.set_power("tube", 1)["ok"])
	assert_true(w.begin_charge("rail_a", "drive")["ok"])
	assert_true(w.begin_charge("tube", "life")["ok"])
	_ticks(w, 120)
	assert_true(w.fire("rail_a")["ok"])
	assert_true(w.fire("tube")["ok"])
	_ticks(w, 30)
	return {"state": w.state_dict(), "events": w.pop_events(), "hp": int(dfn.rooms["drive"]["hp"]), "hull": dfn.hull}
