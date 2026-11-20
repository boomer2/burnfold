class_name ShipCombat
extends RefCounted
## Fixed-tick ship combat (M2-07). All state changes go through apply() or step().
## Same seed plus the same input log yields a byte-identical state_dict().
## Tick order: weapons (player then enemy), hazards, pursuit, crew, heat, clock, auto-pause.

const R_UNKNOWN_SHIP: String = "unknown_ship"
const R_UNKNOWN_OP: String = "unknown_op"
const R_PAUSED: String = "paused"

const REASON_MANUAL: String = "manual"
const REASON_WEAPON_CHARGED: String = "weapon_charged"
const REASON_FIRE_STARTED: String = "fire_started"
const REASON_TORPEDO_INCOMING: String = "torpedo_incoming"

const OUTCOME_ESCAPED: String = "escaped"
const OUTCOME_DESTROYED: String = "destroyed"
const OUTCOME_DISABLED: String = "disabled"

var registry: DataRegistry
var player: ShipState
var enemy: ShipState
var seed: int = 1
var rng: SeededRng
var clock: GameTime
var tick_hz: int = 10
var ticks: int = 0
var paused: bool = false
var auto_pause: bool = true
var pause_reason: String = ""
var outcome: String = ""
var player_defeated: bool = false
var ai: RefCounted = null
var ai_enabled: bool = false
var log_actions: bool = true
var action_log: Array[Dictionary] = []
var input_log: Array[Dictionary] = []

var player_heat: ShipHeat
var enemy_heat: ShipHeat
var pursuit: ShipPursuit
var player_weapons: ShipWeapons
var enemy_weapons: ShipWeapons
var player_hazards: ShipHazards
var enemy_hazards: ShipHazards
var player_crew: ShipCrew
var enemy_crew: ShipCrew

var _rules: Dictionary = {}
var _auto_rules: Dictionary = {}
var _seen_incoming: Dictionary = {}


## Builds a match from two ship layout ids. `enemy_id` may be "" for a single-ship power test.
static func create(reg: DataRegistry, player_id: String, enemy_id: String = "", seed_value: int = 1) -> ShipCombat:
	var combat: ShipCombat = ShipCombat.new()
	if not combat._setup(reg, player_id, enemy_id, seed_value):
		return null
	return combat


func ticks_for_seconds(seconds: float) -> int:
	return int(round(seconds * float(tick_hz)))


## Advance `n_ticks` or stop early on pause / auto-pause. step(0) is a no-op.
func step(n_ticks: int) -> Dictionary:
	var ran: int = 0
	if n_ticks <= 0 or paused or is_resolved():
		return {"ok": true, "reason": "", "ticks_run": 0, "paused": paused, "pause_reason": pause_reason, "outcome": outcome, "player_defeated": player_defeated}
	for _i: int in n_ticks:
		if paused or is_resolved():
			break
		_tick_once()
		ran += 1
		if paused or is_resolved():
			break
	return {"ok": true, "reason": "", "ticks_run": ran, "paused": paused, "pause_reason": pause_reason, "outcome": outcome, "player_defeated": player_defeated}


func pause() -> void:
	_set_paused(true, REASON_MANUAL)


func resume() -> void:
	_set_paused(false, "")


func set_auto_pause(enabled: bool) -> void:
	auto_pause = enabled


func is_resolved() -> bool:
	return outcome != "" or player_defeated


## Replay a recorded input log (each entry: {tick, action}) up to end_tick (-1 = last command tick).
static func replay(reg: DataRegistry, player_id: String, enemy_id: String, seed_value: int, log: Array, end_tick: int = -1) -> ShipCombat:
	var combat: ShipCombat = ShipCombat.create(reg, player_id, enemy_id, seed_value)
	if combat == null:
		return null
	combat.ai_enabled = false
	var last: int = end_tick
	if last < 0:
		last = 0
		for entry: Variant in log:
			if typeof(entry) == TYPE_DICTIONARY:
				last = maxi(last, int(entry.get("tick", 0)))
	for entry: Variant in log:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var at: int = int(entry.get("tick", 0))
		var action: Dictionary
		if entry.has("action") and typeof(entry["action"]) == TYPE_DICTIONARY:
			action = entry["action"]
		else:
			action = entry.duplicate(true)
			action.erase("tick")
			action.erase("_tick")
		if at > combat.ticks:
			combat.resume()
			combat.step(at - combat.ticks)
		combat.apply(action)
	if last > combat.ticks:
		combat.resume()
		combat.step(last - combat.ticks)
	return combat


## Commands. `"ship"` defaults to "player". Successful commands are logged with the current tick.
func apply(action: Dictionary) -> Dictionary:
	var op: String = str(action.get("op", ""))
	var result: Dictionary = {}
	match op:
		"pause":
			pause()
			result = {"ok": true, "reason": ""}
		"resume":
			resume()
			result = {"ok": true, "reason": ""}
		"set_auto_pause":
			set_auto_pause(bool(action.get("enabled", true)))
			result = {"ok": true, "reason": ""}
		"set_power":
			result = _set_power(_ship(str(action.get("ship", "player"))), _heat_of(str(action.get("ship", "player"))), str(action.get("room", "")), int(action.get("amount", -1)))
		"raise_power":
			result = _bump_power(str(action.get("ship", "player")), str(action.get("room", "")), 1)
		"lower_power":
			result = _bump_power(str(action.get("ship", "player")), str(action.get("room", "")), -1)
		"damage_room":
			var ship: ShipState = _ship(str(action.get("ship", "player")))
			if ship == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = ship.damage_room(str(action.get("room", "")), int(action.get("amount", -1)))
		"damage_hull":
			var hull_ship: ShipState = _ship(str(action.get("ship", "player")))
			if hull_ship == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = hull_ship.damage_hull(int(action.get("amount", -1)))
		"repair_room":
			var repair_ship: ShipState = _ship(str(action.get("ship", "player")))
			if repair_ship == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = repair_ship.repair_room(str(action.get("room", "")), int(action.get("amount", 1)))
		"set_radiators":
			var heat: ShipHeat = _heat_of(str(action.get("ship", "player")))
			if heat == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				heat.set_radiators_deployed(bool(action.get("deployed", true)))
				result = {"ok": true, "reason": ""}
		"set_gee":
			if pursuit == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = pursuit.set_gee(str(action.get("ship", "player")), str(action.get("gee", "coast")))
				_sync_heat()
		"set_vector":
			if pursuit == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = pursuit.set_vector(str(action.get("ship", "player")), int(action.get("vector", 0)))
		"set_fold_charging":
			if pursuit == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = pursuit.set_fold_charging(str(action.get("ship", "player")), bool(action.get("charging", true)))
				_sync_heat()
		"begin_charge":
			var wpn: ShipWeapons = _weapons_of(str(action.get("ship", "player")))
			if wpn == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = wpn.begin_charge(str(action.get("room", "")), str(action.get("target", "")))
		"fire":
			var fire_wpn: ShipWeapons = _weapons_of(str(action.get("ship", "player")))
			if fire_wpn == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = fire_wpn.fire(str(action.get("room", "")))
				_apply_weapon_events()
				_maybe_auto_pause()
		"assign_crew":
			var crew: ShipCrew = _crew_of(str(action.get("ship", "player")))
			if crew == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = crew.assign(str(action.get("crew", "")), str(action.get("task", "")), str(action.get("room", "")))
		"ignite":
			var hz: ShipHazards = _hazards_of(str(action.get("ship", "player")))
			if hz == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = hz.ignite(str(action.get("room", "")))
				_maybe_auto_pause()
		"breach":
			var br: ShipHazards = _hazards_of(str(action.get("ship", "player")))
			if br == null:
				result = {"ok": false, "reason": R_UNKNOWN_SHIP}
			else:
				result = br.breach(str(action.get("room", "")), bool(action.get("damage_hull", true)))
		_:
			result = {"ok": false, "reason": R_UNKNOWN_OP}
	if result.get("ok", false) and log_actions:
		action_log.append(action.duplicate(true))
		input_log.append({"tick": ticks, "action": action.duplicate(true)})
	_refresh_outcome()
	return result


func state_dict() -> Dictionary:
	var out: Dictionary = {
		"seed": seed,
		"ticks": ticks,
		"paused": paused,
		"auto_pause": auto_pause,
		"pause_reason": pause_reason,
		"outcome": outcome,
		"player_defeated": player_defeated,
		"player": player.state_dict(),
	}
	if player_heat != null:
		out["player_heat"] = player_heat.state_dict()
	if player_hazards != null:
		out["player_hazards"] = player_hazards.state_dict()
	if player_crew != null:
		out["player_crew"] = player_crew.state_dict()
	if player_weapons != null:
		out["player_weapons"] = player_weapons.state_dict()
	if enemy != null:
		out["enemy"] = enemy.state_dict()
	if enemy_heat != null:
		out["enemy_heat"] = enemy_heat.state_dict()
	if enemy_hazards != null:
		out["enemy_hazards"] = enemy_hazards.state_dict()
	if enemy_crew != null:
		out["enemy_crew"] = enemy_crew.state_dict()
	if enemy_weapons != null:
		out["enemy_weapons"] = enemy_weapons.state_dict()
	if pursuit != null:
		out["pursuit"] = pursuit.state_dict()
	if clock != null:
		out["ship_time_sec"] = clock.ship_time_sec
	return out


func _setup(reg: DataRegistry, player_id: String, enemy_id: String, seed_value: int) -> bool:
	registry = reg
	seed = seed_value
	_rules = reg.ship_rules()
	tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	_auto_rules = _rules.get("auto_pause", {})
	auto_pause = bool(_auto_rules.get("default_on", true))
	paused = false
	pause_reason = ""
	outcome = ""
	player_defeated = false
	ai = null
	ai_enabled = false
	log_actions = true
	ticks = 0
	action_log.clear()
	input_log.clear()
	_seen_incoming.clear()
	rng = SeededRng.new()
	rng.setup(seed_value)
	clock = GameTime.new()
	clock.configure(reg.cqb_rules())
	player = ShipState.from_ship(reg, player_id)
	if player == null:
		return false
	player_heat = ShipHeat.new()
	player_heat.setup(reg, player)
	player_hazards = ShipHazards.new()
	player_hazards.setup(reg, player)
	if enemy_id != "":
		enemy = ShipState.from_ship(reg, enemy_id)
		if enemy == null:
			return false
		enemy_heat = ShipHeat.new()
		enemy_heat.setup(reg, enemy)
		enemy_hazards = ShipHazards.new()
		enemy_hazards.setup(reg, enemy)
		pursuit = ShipPursuit.new()
		pursuit.setup(reg, player, enemy)
		player_weapons = ShipWeapons.new()
		player_weapons.setup(reg, player, enemy, player_heat, enemy_heat, rng, pursuit)
		enemy_weapons = ShipWeapons.new()
		enemy_weapons.setup(reg, enemy, player, enemy_heat, player_heat, rng, pursuit)
		player_crew = ShipCrew.new()
		player_crew.setup(reg, player, player_hazards, pursuit)
		enemy_crew = ShipCrew.new()
		enemy_crew.setup(reg, enemy, enemy_hazards, pursuit)
		var script: GDScript = load("res://game/ship/ship_ai.gd") as GDScript
		var brain: RefCounted = script.new() as RefCounted
		brain.call("setup", reg)
		ai = brain
		ai_enabled = true
	else:
		player_crew = ShipCrew.new()
		player_crew.setup(reg, player, player_hazards, null)
	return true


func _tick_once() -> void:
	if ai != null and ai_enabled and ai.has_method("act"):
		ai.call("act", self)
	_sync_heat()
	if player_weapons != null:
		player_weapons.tick()
	if enemy_weapons != null:
		enemy_weapons.tick()
	_apply_weapon_events()
	if player_hazards != null:
		player_hazards.tick()
	if enemy_hazards != null:
		enemy_hazards.tick()
	if pursuit != null:
		pursuit.tick()
	if player_crew != null:
		player_crew.tick()
	if enemy_crew != null:
		enemy_crew.tick()
	if player_heat != null:
		player_heat.tick()
	if enemy_heat != null:
		enemy_heat.tick()
	ticks += 1
	if clock != null:
		clock.ship_time_sec = float(ticks) / float(tick_hz)
	_refresh_outcome()
	_maybe_auto_pause()


func _apply_weapon_events() -> void:
	if player_weapons != null and enemy_hazards != null:
		enemy_hazards.apply_weapon_events(player_weapons.pop_events())
	if enemy_weapons != null and player_hazards != null:
		player_hazards.apply_weapon_events(enemy_weapons.pop_events())


func _sync_heat() -> void:
	if pursuit == null:
		return
	if player_heat != null:
		player_heat.set_gee_id(pursuit.gee_id(ShipPursuit.SIDE_PLAYER))
		player_heat.set_fold_charging(pursuit.fold_charge_milli(ShipPursuit.SIDE_PLAYER) > 0)
	if enemy_heat != null:
		enemy_heat.set_gee_id(pursuit.gee_id(ShipPursuit.SIDE_ENEMY))
		enemy_heat.set_fold_charging(pursuit.fold_charge_milli(ShipPursuit.SIDE_ENEMY) > 0)


func _maybe_auto_pause() -> void:
	# Always drain event buffers so a later enable cannot replay a stale charge.
	var charged: Array[String] = []
	if player_weapons != null:
		charged.append_array(player_weapons.pop_charged())
	if enemy_weapons != null:
		charged.append_array(enemy_weapons.pop_charged())
	var new_fire: bool = _any_new_fire()
	var new_torp: bool = false
	if enemy_weapons != null:
		for shot: Dictionary in enemy_weapons.incoming():
			var sid: int = int(shot["id"])
			if _seen_incoming.has(sid):
				continue
			_seen_incoming[sid] = true
			new_torp = true
	if not auto_pause or paused:
		return
	if new_torp and bool(_auto_rules.get("torpedo_incoming", true)):
		_set_paused(true, REASON_TORPEDO_INCOMING)
		return
	if not charged.is_empty() and bool(_auto_rules.get("weapon_charged", true)):
		_set_paused(true, REASON_WEAPON_CHARGED)
		return
	if new_fire and bool(_auto_rules.get("fire_started", true)):
		_set_paused(true, REASON_FIRE_STARTED)
		return


var _fires_seen: Dictionary = {}


func _any_new_fire() -> bool:
	var found: bool = false
	for pair: Array in [[player_hazards, "player"], [enemy_hazards, "enemy"]]:
		var hz: ShipHazards = pair[0]
		if hz == null or hz.ship == null:
			continue
		var side: String = str(pair[1])
		for rid: String in hz.ship.rooms.keys():
			if not hz.is_on_fire(rid):
				continue
			var key: String = side + ":" + rid
			if not _fires_seen.has(key):
				_fires_seen[key] = true
				found = true
	return found



func _refresh_outcome() -> void:
	if player != null:
		player_defeated = player.hull <= 0
	if outcome != "" or enemy == null:
		return
	if enemy.hull <= 0:
		outcome = OUTCOME_DESTROYED
		return
	if _enemy_escaped():
		outcome = OUTCOME_ESCAPED
		return
	if _enemy_disabled():
		outcome = OUTCOME_DISABLED


func _enemy_escaped() -> bool:
	if pursuit == null:
		return false
	if not pursuit.at_jump_limit() or not pursuit.fold_ready(ShipPursuit.SIDE_ENEMY):
		return false
	return not _system_down(enemy, "fold_drive")


func _enemy_disabled() -> bool:
	# Cannot flee (fold drive down) and cannot fight (no usable mount).
	if not _system_down(enemy, "fold_drive"):
		return false
	return not _can_fight(enemy, enemy_weapons)


func _can_fight(ship: ShipState, guns: ShipWeapons) -> bool:
	if ship == null or guns == null:
		return false
	for rid: String in guns.mount_ids():
		if not ship.rooms.has(rid):
			continue
		var room: Dictionary = ship.rooms[rid]
		if int(room.get("damaged", 0)) < int(room.get("level", 1)):
			return true
	return false


func _system_down(ship: ShipState, system_id: String) -> bool:
	if ship == null:
		return true
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if str(room.get("system", "")) != system_id:
			continue
		return int(room.get("damaged", 0)) >= int(room.get("level", 1))
	return true


func _set_paused(on: bool, reason: String) -> void:
	paused = on
	pause_reason = reason if on else ""


func _set_power(ship: ShipState, heat: ShipHeat, room_id: String, amount: int) -> Dictionary:
	if ship == null:
		return {"ok": false, "reason": R_UNKNOWN_SHIP}
	if heat != null:
		return heat.set_power(room_id, amount)
	return ship.set_power(room_id, amount)


func _bump_power(which: String, room_id: String, delta: int) -> Dictionary:
	var ship: ShipState = _ship(which)
	var heat: ShipHeat = _heat_of(which)
	if ship == null:
		return {"ok": false, "reason": R_UNKNOWN_SHIP}
	if heat != null and heat.is_offline(room_id) and delta > 0:
		return {"ok": false, "reason": "heat_offline"}
	if delta > 0:
		return ship.raise_power(room_id)
	return ship.lower_power(room_id)


func _ship(which: String) -> ShipState:
	if which == "player":
		return player
	if which == "enemy":
		return enemy
	return null


func _heat_of(which: String) -> ShipHeat:
	if which == "player":
		return player_heat
	if which == "enemy":
		return enemy_heat
	return null


func _weapons_of(which: String) -> ShipWeapons:
	if which == "player":
		return player_weapons
	if which == "enemy":
		return enemy_weapons
	return null


func _hazards_of(which: String) -> ShipHazards:
	if which == "player":
		return player_hazards
	if which == "enemy":
		return enemy_hazards
	return null


func _crew_of(which: String) -> ShipCrew:
	if which == "player":
		return player_crew
	if which == "enemy":
		return enemy_crew
	return null
