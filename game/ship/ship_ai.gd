class_name ShipAI
extends RefCounted
## M2-08: enemy ship policy (power, fire, high-G, escape). Integer scores only.


const SIDE: String = "enemy"

var fleeing: bool = false
var _rules: Dictionary = {}
var _flee_hull_pct: int = 50
var _flee_drive_bars: int = 1
var _fight_gee: String = "g1"
var _flee_gee: String = "g6"
var _radiator_heat: int = 70


func setup(reg: DataRegistry) -> void:
	_rules = {}
	fleeing = false
	if reg != null:
		var rules: Dictionary = reg.ship_rules()
		_rules = rules.get("ai", {})
	_flee_hull_pct = int(_rules.get("flee_hull_pct", 50))
	_flee_drive_bars = int(_rules.get("flee_drive_damaged_bars", 1))
	_fight_gee = str(_rules.get("fight_gee", "g1"))
	_flee_gee = str(_rules.get("flee_gee", "g6"))
	_radiator_heat = int(_rules.get("radiator_heat", 70))


func act(combat: ShipCombat) -> void:
	if combat == null or combat.enemy == null or combat.is_resolved():
		return
	_update_fleeing(combat)
	_allocate_power(combat)
	_set_motion(combat)
	_set_radiators(combat)
	_use_weapons(combat)


func _update_fleeing(combat: ShipCombat) -> void:
	if fleeing:
		return
	var ship: ShipState = combat.enemy
	var hull_pct: int = ship.hull * 100 / maxi(1, ship.hull_max)
	if hull_pct <= _flee_hull_pct:
		fleeing = true
		return
	if _damaged_bars(ship, "main_drive") >= _flee_drive_bars:
		fleeing = true
		return
	if _damaged_bars(ship, "fold_drive") >= _flee_drive_bars:
		fleeing = true


func _allocate_power(combat: ShipCombat) -> void:
	var ship: ShipState = combat.enemy
	var desired: Dictionary = {}
	var order: Array[String] = _power_order(combat)
	var budget: int = ship.reactor_power
	for rid: String in order:
		if not ship.rooms.has(rid):
			continue
		var cap: int = int(ship.rooms[rid]["power_cap"])
		var give: int = mini(cap, budget)
		desired[rid] = give
		budget -= give
	for rid: String in ship.rooms.keys():
		var want: int = int(desired.get(rid, 0))
		if int(ship.rooms[rid]["power"]) == want:
			continue
		combat.apply({
			"op": "set_power",
			"ship": SIDE,
			"room": rid,
			"amount": want,
		})


func _power_order(combat: ShipCombat) -> Array[String]:
	var ship: ShipState = combat.enemy
	var buckets: Dictionary = {
		"drive": [],
		"pdc": [],
		"weapon": [],
		"life": [],
		"radiators": [],
		"other": [],
	}
	var deploy_rad: bool = combat.enemy_heat != null and combat.enemy_heat.heat_points() >= _radiator_heat
	for rid: String in ship.rooms.keys():
		var sys: String = str(ship.rooms[rid]["system"])
		var key: String = "other"
		if sys == "main_drive":
			key = "drive"
		elif sys == "pdc":
			key = "pdc"
		elif sys == "railgun_mount" or sys == "torpedo_bay":
			key = "weapon"
		elif sys == "life_support":
			key = "life"
		elif sys == "radiators":
			key = "radiators"
		(buckets[key] as Array).append(rid)
	for key: String in buckets.keys():
		var ids: Array = buckets[key]
		ids.sort()
		buckets[key] = ids
	var order: Array[String] = []
	var names: Array[String] = []
	if fleeing:
		names = ["drive", "pdc", "radiators", "weapon", "life", "other"]
		if not deploy_rad:
			names = ["drive", "pdc", "weapon", "life", "radiators", "other"]
	else:
		names = ["weapon", "pdc", "life", "radiators", "drive", "other"]
		if not deploy_rad:
			names = ["weapon", "pdc", "life", "drive", "radiators", "other"]
	for key: String in names:
		for rid: Variant in buckets[key]:
			order.append(str(rid))
	return order


func _set_motion(combat: ShipCombat) -> void:
	if combat.pursuit == null:
		return
	var vec: int = ShipPursuit.VECTOR_FLEE if fleeing else 0
	if combat.pursuit.vector(SIDE) != vec:
		combat.apply({"op": "set_vector", "ship": SIDE, "vector": vec})
	var gee: String = _flee_gee if fleeing else _fight_gee
	if combat.pursuit.gee_id(SIDE) != gee:
		combat.apply({"op": "set_gee", "ship": SIDE, "gee": gee})
	var want_fold: bool = fleeing and not _system_down(combat.enemy, "fold_drive") and not combat.pursuit.fold_ready(SIDE)
	if combat.pursuit.is_fold_charging(SIDE) != want_fold:
		combat.apply({"op": "set_fold_charging", "ship": SIDE, "charging": want_fold})


func _set_radiators(combat: ShipCombat) -> void:
	if combat.enemy_heat == null:
		return
	var want: bool = combat.enemy_heat.heat_points() >= _radiator_heat
	if combat.enemy_heat.radiators_deployed == want:
		return
	combat.apply({"op": "set_radiators", "ship": SIDE, "deployed": want})


func _use_weapons(combat: ShipCombat) -> void:
	var guns: ShipWeapons = combat.enemy_weapons
	if guns == null:
		return
	var target: String = _best_target(combat)
	if target == "":
		return
	for rid: String in guns.mount_ids():
		if guns.is_charged(rid):
			combat.apply({"op": "fire", "ship": SIDE, "room": rid})
			continue
		if guns.is_charging(rid):
			continue
		combat.apply({
			"op": "begin_charge",
			"ship": SIDE,
			"room": rid,
			"target": target,
		})


func _best_target(combat: ShipCombat) -> String:
	var ship: ShipState = combat.player
	if ship == null:
		return ""
	var best_id: String = ""
	var best_score: int = -1
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var sys: String = str(room["system"])
		var score: int = 10
		if sys == "main_drive":
			score = 100
		elif sys == "fold_drive":
			score = 90
		elif sys == "railgun_mount" or sys == "torpedo_bay":
			score = 80
		elif sys == "reactor":
			score = 70
		elif sys == "pdc":
			score = 60
		score += int(room["power"]) * 5
		score -= int(room["damaged"]) * 3
		if score > best_score or (score == best_score and (best_id == "" or rid < best_id)):
			best_score = score
			best_id = rid
	return best_id


func _damaged_bars(ship: ShipState, system_id: String) -> int:
	var room: Dictionary = _room_of(ship, system_id)
	if room.is_empty():
		return 0
	return int(room.get("damaged", 0))


func _system_down(ship: ShipState, system_id: String) -> bool:
	var room: Dictionary = _room_of(ship, system_id)
	if room.is_empty():
		return true
	return int(room.get("damaged", 0)) >= int(room.get("level", 1))


func _room_of(ship: ShipState, system_id: String) -> Dictionary:
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if str(room.get("system", "")) == system_id:
			return room
	return {}
