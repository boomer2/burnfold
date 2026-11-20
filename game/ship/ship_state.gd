class_name ShipState
extends RefCounted
## Ship rooms, system levels, power allocation and hull (M2-03).
## Mutate only through the methods below (or ShipCombat.apply). Same starting state plus the same
## commands yields a byte-identical state_dict().

const R_UNKNOWN_ROOM: String = "unknown_room"
const R_NO_POWER_SLOTS: String = "no_power_slots"
const R_OVER_CAP: String = "over_cap"
const R_OVER_BUDGET: String = "over_budget"
const R_BAD_AMOUNT: String = "bad_amount"

const PREVIEW_DESTROYED: String = "destroyed"

var ship_id: String = ""
var hull: int = 0
var hull_max: int = 0
var reactor_power: int = 0
var outcome_preview: String = ""
## room id -> {id, name_key, deck, links, system, category, level, max_level, max_hp, hp, damaged, power, power_cap}
var rooms: Dictionary = {}

var _defs: Dictionary = {}  # system id -> ship_systems item


## Builds a state from a ship layout. Returns null and push_error when the ship is unknown.
static func from_ship(reg: DataRegistry, id: String) -> ShipState:
	var layout: Dictionary = reg.ship(id)
	if layout.is_empty():
		push_error("ShipState: unknown ship '%s'" % id)
		return null
	var state: ShipState = ShipState.new()
	state._setup(reg, layout)
	return state


func system_def(system_id: String) -> Dictionary:
	var defn: Variant = _defs.get(system_id, {})
	if typeof(defn) == TYPE_DICTIONARY:
		return defn
	return {}


func allocated_power() -> int:
	var total: int = 0
	for rid: String in rooms.keys():
		total += int(rooms[rid]["power"])
	return total


func available_power() -> int:
	return reactor_power - allocated_power()


func set_power(room_id: String, amount: int) -> Dictionary:
	if not rooms.has(room_id):
		return _refuse(R_UNKNOWN_ROOM)
	if amount < 0:
		return _refuse(R_BAD_AMOUNT)
	var room: Dictionary = rooms[room_id]
	var cap: int = int(room["power_cap"])
	if cap <= 0 and amount != 0:
		return _refuse(R_NO_POWER_SLOTS)
	if amount > cap:
		return _refuse(R_OVER_CAP)
	var others: int = allocated_power() - int(room["power"])
	if others + amount > reactor_power:
		return _refuse(R_OVER_BUDGET)
	room["power"] = amount
	return {"ok": true, "reason": ""}


func raise_power(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return _refuse(R_UNKNOWN_ROOM)
	return set_power(room_id, int(rooms[room_id]["power"]) + 1)


func lower_power(room_id: String) -> Dictionary:
	if not rooms.has(room_id):
		return _refuse(R_UNKNOWN_ROOM)
	return set_power(room_id, maxi(0, int(rooms[room_id]["power"]) - 1))


## Hits a room: lowers room HP and damages that room's system bars. Excess power on the
## damaged bars is returned to the reactor. Does not change hull (call damage_hull for that).
func damage_room(room_id: String, amount: int) -> Dictionary:
	if not rooms.has(room_id):
		return _refuse(R_UNKNOWN_ROOM)
	if amount < 0:
		return _refuse(R_BAD_AMOUNT)
	var room: Dictionary = rooms[room_id]
	room["hp"] = maxi(0, int(room["hp"]) - amount)
	room["damaged"] = mini(int(room["level"]), int(room["damaged"]) + amount)
	_refresh_cap(room)
	if int(room["power"]) > int(room["power_cap"]):
		room["power"] = int(room["power_cap"])
	return {"ok": true, "reason": ""}


## Restore damaged system bars and HP, then refresh the power cap.
func repair_room(room_id: String, amount: int = 1) -> Dictionary:
	if not rooms.has(room_id):
		return _refuse(R_UNKNOWN_ROOM)
	if amount < 0:
		return _refuse(R_BAD_AMOUNT)
	var room: Dictionary = rooms[room_id]
	var repaired: int = mini(amount, int(room["damaged"]))
	room["damaged"] = int(room["damaged"]) - repaired
	room["hp"] = mini(int(room["max_hp"]), int(room["hp"]) + repaired)
	_refresh_cap(room)
	return {"ok": true, "reason": ""}


func damage_hull(amount: int) -> Dictionary:
	if amount < 0:
		return _refuse(R_BAD_AMOUNT)
	hull = maxi(0, hull - amount)
	if hull == 0:
		outcome_preview = PREVIEW_DESTROYED
	return {"ok": true, "reason": ""}


## Deterministic snapshot: sorted room ids, ints and strings only.
func state_dict() -> Dictionary:
	var room_list: Array = []
	var ids: Array[String] = _sorted_ids()
	for rid: String in ids:
		var room: Dictionary = rooms[rid]
		room_list.append({
			"id": rid,
			"system": str(room["system"]),
			"category": str(room["category"]),
			"level": int(room["level"]),
			"hp": int(room["hp"]),
			"max_hp": int(room["max_hp"]),
			"damaged": int(room["damaged"]),
			"power": int(room["power"]),
			"power_cap": int(room["power_cap"]),
		})
	return {
		"ship_id": ship_id,
		"hull": hull,
		"hull_max": hull_max,
		"reactor_power": reactor_power,
		"allocated_power": allocated_power(),
		"outcome_preview": outcome_preview,
		"rooms": room_list,
	}


func _setup(reg: DataRegistry, layout: Dictionary) -> void:
	ship_id = str(layout["id"])
	hull = int(layout["hull"])
	hull_max = hull
	reactor_power = int(layout["reactor_power"])
	outcome_preview = ""
	_defs.clear()
	for sid: String in reg.ids("ship_systems"):
		_defs[sid] = reg.ship_system(sid)
	var by_room: Dictionary = {}
	for entry: Variant in layout.get("systems", []):
		if typeof(entry) == TYPE_DICTIONARY:
			by_room[str(entry.get("room", ""))] = entry
	for room_v: Variant in layout.get("rooms", []):
		if typeof(room_v) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = room_v
		var rid: String = str(src.get("id", ""))
		if rid.is_empty():
			continue
		var sid: String = str(src.get("system", ""))
		var entry: Dictionary = by_room.get(rid, {})
		if entry.has("system"):
			sid = str(entry["system"])
		var defn: Dictionary = _defs.get(sid, {})
		var level: int = int(entry.get("level", 1))
		var max_hp: int = int(src.get("max_hp", 1))
		var room: Dictionary = {
			"id": rid,
			"name_key": str(src.get("name_key", "")),
			"deck": int(src.get("deck", 0)),
			"links": src.get("links", []),
			"system": sid,
			"category": str(defn.get("category", "")),
			"level": level,
			"max_level": int(defn.get("max_level", level)),
			"max_hp": max_hp,
			"hp": max_hp,
			"damaged": 0,
			"power": 0,
			"power_cap": 0,
			"power_per_level": defn.get("power_per_level", []),
		}
		_refresh_cap(room)
		rooms[rid] = room


func _slot_budget(room: Dictionary) -> int:
	var ppl: Variant = room.get("power_per_level", [])
	if typeof(ppl) != TYPE_ARRAY:
		return 0
	var bars: Array = ppl
	var total: int = 0
	var n: int = mini(int(room["level"]), bars.size())
	for i: int in n:
		total += int(bars[i])
	return total


func _refresh_cap(room: Dictionary) -> void:
	room["power_cap"] = maxi(0, _slot_budget(room) - int(room["damaged"]))


func _sorted_ids() -> Array[String]:
	var ids: Array[String] = []
	for rid: String in rooms.keys():
		ids.append(rid)
	ids.sort()
	return ids


func _refuse(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
