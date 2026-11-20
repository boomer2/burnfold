class_name ShipSim
extends RefCounted
## M2-10 auto-battle sim: player bot vs ShipAI on sparrow vs smuggler_runner.
## Battle i uses seed `base * 1000003 + i`. Report numbers are integers only (M0-13).
## Intercept (escape-prevention) rate is display-only and never fails CI.

const SETUP_SALT: int = 0x5DEECE66D
const OUTCOMES: Array[String] = ["escaped", "destroyed", "disabled", "player_defeated", "timeout"]
const SIDE: String = "player"

var reg: DataRegistry
var cfg: Dictionary
var _player_gee: String = "g1"
var _radiator_heat: int = 70
var _max_seconds: int = 180
var _player_id: String = "sparrow"
var _enemy_id: String = "smuggler_runner"


func _init(registry: DataRegistry) -> void:
	reg = registry
	var rules: Dictionary = reg.ship_rules()
	cfg = rules.get("bot_sim", {})
	_player_gee = str(cfg.get("player_gee", "g1"))
	_radiator_heat = int(cfg.get("radiator_heat", 70))
	_max_seconds = maxi(1, int(cfg.get("max_seconds", 180)))
	_player_id = str(cfg.get("player_id", "sparrow"))
	_enemy_id = str(cfg.get("enemy_id", "smuggler_runner"))


static func battle_seed(base_seed: int, index: int) -> int:
	return base_seed * 1000003 + index


func play(seed_value: int, max_seconds: int = -1) -> Dictionary:
	var cap: int = _max_seconds if max_seconds < 0 else max_seconds
	var combat: ShipCombat = ShipCombat.create(reg, _player_id, _enemy_id, seed_value)
	if combat == null:
		return {"outcome": "timeout", "ticks": 0, "duration_ms": 0, "player_defeated": 0,
			"player_heat_runaway": 0, "enemy_heat_runaway": 0, "intercepts": 0}
	combat.log_actions = false
	combat.apply({"op": "set_auto_pause", "enabled": false})
	var limit: int = combat.ticks_for_seconds(float(cap)) if cap > 0 else 0
	while not combat.is_resolved() and combat.ticks < limit:
		_player_act(combat)
		combat.step(1)
	var outcome: String = combat.outcome
	if outcome == "" and combat.player_defeated:
		outcome = "player_defeated"
	elif outcome == "":
		outcome = "timeout"
	var intercepts: int = 0
	if combat.player_weapons != null:
		intercepts += combat.player_weapons.intercepts
	if combat.enemy_weapons != null:
		intercepts += combat.enemy_weapons.intercepts
	var dur: int = combat.ticks * 1000 / maxi(1, combat.tick_hz)
	return {
		"outcome": outcome,
		"ticks": combat.ticks,
		"duration_ms": dur,
		"player_defeated": 1 if combat.player_defeated else 0,
		"player_heat_runaway": 1 if _heat_runaway(combat.player_heat) else 0,
		"enemy_heat_runaway": 1 if _heat_runaway(combat.enemy_heat) else 0,
		"intercepts": intercepts,
	}


func run(base_seed: int, matches: int) -> Dictionary:
	var rows: Array = []
	for i: int in matches:
		rows.append(play(battle_seed(base_seed, i)))
	return _stats(rows, matches)


## Escape-prevention rate is shown only and never treated as a failure (M2-10).
func intercept_check(stats: Dictionary) -> Dictionary:
	var intercept_permille: int = int(stats.get("intercept_permille", 0))
	var warn: bool = intercept_permille < 300 or intercept_permille > 500
	var note: String = "display only (not a failure condition)"
	if warn:
		note = "display only (warning: intercept outside 30-50% target)"
	return {
		"intercept_permille": intercept_permille,
		"status": "display_only",
		"warn": 1 if warn else 0,
		"note": note,
	}


@warning_ignore("integer_division")
func _stats(rows: Array, matches: int) -> Dictionary:
	var outcomes: Dictionary = {}
	for o: String in OUTCOMES:
		outcomes[o] = 0
	var durations: Array[int] = []
	var intercepts: int = 0
	var heat_p: int = 0
	var heat_e: int = 0
	var defeated: int = 0
	for r: Dictionary in rows:
		var o: String = str(r["outcome"])
		if not outcomes.has(o):
			outcomes[o] = 0
		outcomes[o] = int(outcomes[o]) + 1
		durations.append(int(r["duration_ms"]))
		intercepts += int(r["intercepts"])
		heat_p += int(r["player_heat_runaway"])
		heat_e += int(r["enemy_heat_runaway"])
		defeated += int(r["player_defeated"])
	var n: int = rows.size()
	var dist: Dictionary = ContractSim._distribution(durations)
	var prevented: int = int(outcomes["destroyed"]) + int(outcomes["disabled"])
	var escaped: int = int(outcomes["escaped"])
	var intercept_permille: int = prevented * 1000 / n if n > 0 else 0
	var stats: Dictionary = {
		"matches": matches,
		"player": _player_id,
		"enemy": _enemy_id,
		"max_seconds": _max_seconds,
		"outcomes": outcomes,
		"escaped_permille": escaped * 1000 / n if n > 0 else 0,
		"destroyed_permille": int(outcomes["destroyed"]) * 1000 / n if n > 0 else 0,
		"disabled_permille": int(outcomes["disabled"]) * 1000 / n if n > 0 else 0,
		"player_defeated_permille": defeated * 1000 / n if n > 0 else 0,
		"timeout_permille": int(outcomes["timeout"]) * 1000 / n if n > 0 else 0,
		"intercept_permille": intercept_permille,
		"duration_ms_mean": int(dist["mean"]),
		"duration_ms_p90": int(dist["p90"]),
		"intercepts": intercepts,
		"player_heat_runaway": heat_p,
		"enemy_heat_runaway": heat_e,
	}
	stats["intercept_check"] = intercept_check(stats)
	return stats


func _heat_runaway(heat: ShipHeat) -> bool:
	if heat == null:
		return false
	return heat.heat_points() >= 100


func _player_act(combat: ShipCombat) -> void:
	if combat == null or combat.player == null or combat.is_resolved():
		return
	_allocate_power(combat)
	if combat.pursuit != null:
		if combat.pursuit.vector(SIDE) != 0:
			combat.apply({"op": "set_vector", "ship": SIDE, "vector": 0})
		if combat.pursuit.gee_id(SIDE) != _player_gee:
			combat.apply({"op": "set_gee", "ship": SIDE, "gee": _player_gee})
	if combat.player_heat != null:
		var want_rad: bool = combat.player_heat.heat_points() >= _radiator_heat
		if combat.player_heat.radiators_deployed != want_rad:
			combat.apply({"op": "set_radiators", "ship": SIDE, "deployed": want_rad})
	var guns: ShipWeapons = combat.player_weapons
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
		combat.apply({"op": "begin_charge", "ship": SIDE, "room": rid, "target": target})


func _allocate_power(combat: ShipCombat) -> void:
	var ship: ShipState = combat.player
	var order: Array[String] = []
	var buckets: Dictionary = {
		"weapon": [], "pdc": [], "drive": [], "life": [], "radiators": [], "other": [],
	}
	var deploy_rad: bool = combat.player_heat != null and combat.player_heat.heat_points() >= _radiator_heat
	for rid: String in ship.rooms.keys():
		var sys: String = str(ship.rooms[rid]["system"])
		var key: String = "other"
		if sys == "railgun_mount" or sys == "torpedo_bay":
			key = "weapon"
		elif sys == "pdc":
			key = "pdc"
		elif sys == "main_drive":
			key = "drive"
		elif sys == "life_support":
			key = "life"
		elif sys == "radiators":
			key = "radiators"
		(buckets[key] as Array).append(rid)
	for key: String in buckets.keys():
		var ids: Array = buckets[key]
		ids.sort()
		buckets[key] = ids
	var names: Array[String] = ["weapon", "pdc", "drive", "life", "radiators", "other"]
	if not deploy_rad:
		names = ["weapon", "pdc", "drive", "life", "other", "radiators"]
	for key: String in names:
		for rid: Variant in buckets[key]:
			order.append(str(rid))
	var desired: Dictionary = {}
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
		combat.apply({"op": "set_power", "ship": SIDE, "room": rid, "amount": want})


func _best_target(combat: ShipCombat) -> String:
	var ship: ShipState = combat.enemy
	if ship == null:
		return ""
	var fold_down: bool = _room_is_down(_room_of(ship, "fold_drive"))
	var guns_up: bool = _enemy_guns_up(combat)
	var best_id: String = ""
	var best_score: int = -1
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var sys: String = str(room["system"])
		var damaged: int = int(room["damaged"])
		# Skip fully-down rooms, except a downed fold that must be kept suppressed
		# once the enemy can no longer fight (otherwise a repaired bar jumps away).
		if _room_is_down(room):
			if not (fold_down and sys == "fold_drive" and not guns_up):
				continue
		var score: int = 10
		if sys == "fold_drive":
			score = 100
		elif sys == "railgun_mount" or sys == "torpedo_bay":
			# After the fold is down, strip guns so the fight can resolve disabled
			# instead of a timeout or a last-second repaired jump.
			score = 110 if fold_down else 80
		elif sys == "main_drive":
			score = 90
		elif sys == "reactor":
			score = 70
		elif sys == "pdc":
			score = 60
		score += int(room["power"]) * 5
		score -= damaged * 3
		if score > best_score or (score == best_score and (best_id == "" or rid < best_id)):
			best_score = score
			best_id = rid
	return best_id


func _room_is_down(room: Dictionary) -> bool:
	if room.is_empty():
		return true
	return int(room.get("damaged", 0)) >= int(room.get("level", 1))


func _room_of(ship: ShipState, system_id: String) -> Dictionary:
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if str(room.get("system", "")) == system_id:
			return room
	return {}


func _enemy_guns_up(combat: ShipCombat) -> bool:
	var ship: ShipState = combat.enemy
	var guns: ShipWeapons = combat.enemy_weapons
	if ship == null or guns == null:
		return false
	for rid: String in guns.mount_ids():
		if not ship.rooms.has(rid):
			continue
		if not _room_is_down(ship.rooms[rid]):
			return true
	return false
