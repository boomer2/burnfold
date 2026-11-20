class_name ShipCombat
extends RefCounted
## Headless ship-combat command facade (M2-03). All state changes go through apply().
## Heat, weapons, fire and the screen are out of scope here.

const R_UNKNOWN_SHIP: String = "unknown_ship"
const R_UNKNOWN_OP: String = "unknown_op"

var registry: DataRegistry
var player: ShipState
var enemy: ShipState
var action_log: Array[Dictionary] = []


## Builds a match from two ship layout ids. `enemy_id` may be "" for a single-ship power test.
static func create(reg: DataRegistry, player_id: String, enemy_id: String = "") -> ShipCombat:
	var combat: ShipCombat = ShipCombat.new()
	combat.registry = reg
	combat.player = ShipState.from_ship(reg, player_id)
	if combat.player == null:
		return null
	if enemy_id != "":
		combat.enemy = ShipState.from_ship(reg, enemy_id)
		if combat.enemy == null:
			return null
	return combat


## Commands: set_power, raise_power, lower_power, damage_room, damage_hull.
## Each needs `"ship": "player"|"enemy"` except that "player" is the default.
## Returns {"ok": bool, "reason": String}. A refused command changes nothing.
func apply(action: Dictionary) -> Dictionary:
	var ship: ShipState = _ship(str(action.get("ship", "player")))
	if ship == null:
		return {"ok": false, "reason": R_UNKNOWN_SHIP}
	var op: String = str(action.get("op", ""))
	var result: Dictionary = {}
	match op:
		"set_power":
			result = ship.set_power(str(action.get("room", "")), int(action.get("amount", -1)))
		"raise_power":
			result = ship.raise_power(str(action.get("room", "")))
		"lower_power":
			result = ship.lower_power(str(action.get("room", "")))
		"damage_room":
			result = ship.damage_room(str(action.get("room", "")), int(action.get("amount", -1)))
		"damage_hull":
			result = ship.damage_hull(int(action.get("amount", -1)))
		_:
			result = {"ok": false, "reason": R_UNKNOWN_OP}
	if result["ok"]:
		action_log.append(action.duplicate(true))
	return result


func state_dict() -> Dictionary:
	var out: Dictionary = {"player": player.state_dict()}
	if enemy != null:
		out["enemy"] = enemy.state_dict()
	return out


func _ship(which: String) -> ShipState:
	if which == "player":
		return player
	if which == "enemy":
		return enemy
	return null
