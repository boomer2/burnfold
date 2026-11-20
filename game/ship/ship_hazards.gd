class_name ShipHazards
extends RefCounted
## Fire, hull breaches and room pressure (M2-06). CQB vacuum cells are M3.
## Same starting state plus the same commands yields a byte-identical state_dict().

const SCALE: int = 1000
const FULL: int = 1000

var ship: ShipState
var _rules: Dictionary = {}
var _tick_hz: int = 10
## room id -> {fire: bool, fire_spread_milli: int, breached: bool, pressure_milli: int}
var _rooms: Dictionary = {}


func setup(reg: DataRegistry, state: ShipState) -> void:
	ship = state
	_rules = reg.ship_rules()
	_tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	_rooms.clear()
	for rid: String in ship.rooms.keys():
		_rooms[rid] = {
			"fire": false,
			"fire_spread_milli": 0,
			"breached": false,
			"pressure_milli": FULL,
		}


func ignite(room_id: String) -> Dictionary:
	if not _rooms.has(room_id):
		return {"ok": false, "reason": "unknown_room"}
	if not _has_air(room_id):
		return {"ok": false, "reason": "no_air"}
	var st: Dictionary = _rooms[room_id]
	st["fire"] = true
	st["fire_spread_milli"] = 0
	return {"ok": true, "reason": ""}


func breach(room_id: String, damage_hull: bool = true) -> Dictionary:
	if not _rooms.has(room_id):
		return {"ok": false, "reason": "unknown_room"}
	var st: Dictionary = _rooms[room_id]
	st["breached"] = true
	if damage_hull:
		var hull: int = int(_rules.get("breach", {}).get("hull_damage", 1))
		ship.damage_hull(hull)
	return {"ok": true, "reason": ""}


func seal(room_id: String) -> Dictionary:
	if not _rooms.has(room_id):
		return {"ok": false, "reason": "unknown_room"}
	_rooms[room_id]["breached"] = false
	return {"ok": true, "reason": ""}


func extinguish(room_id: String) -> Dictionary:
	if not _rooms.has(room_id):
		return {"ok": false, "reason": "unknown_room"}
	_rooms[room_id]["fire"] = false
	_rooms[room_id]["fire_spread_milli"] = 0
	return {"ok": true, "reason": ""}


func is_on_fire(room_id: String) -> bool:
	return bool(_rooms.get(room_id, {}).get("fire", false))


func is_breached(room_id: String) -> bool:
	return bool(_rooms.get(room_id, {}).get("breached", false))


func pressure_milli(room_id: String) -> int:
	return int(_rooms.get(room_id, {}).get("pressure_milli", 0))


func is_vacuum(room_id: String) -> bool:
	return pressure_milli(room_id) <= 0


func apply_weapon_events(events: Array) -> void:
	for ev: Variant in events:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		var kind: String = str(ev.get("kind", ""))
		var room: String = str(ev.get("room", ""))
		if kind == "fire":
			ignite(room)
		elif kind == "breach":
			# Weapons already applied hull damage when the chance rolled.
			breach(room, false)


func tick() -> void:
	_tick_pressure()
	_tick_fire()


func state_dict() -> Dictionary:
	var rooms: Array = []
	var ids: Array[String] = []
	for rid: String in _rooms.keys():
		ids.append(rid)
	ids.sort()
	for rid: String in ids:
		var st: Dictionary = _rooms[rid]
		rooms.append({
			"id": rid,
			"fire": bool(st["fire"]),
			"fire_spread_milli": int(st["fire_spread_milli"]),
			"breached": bool(st["breached"]),
			"pressure_milli": int(st["pressure_milli"]),
		})
	return {"rooms": rooms}


func _tick_pressure() -> void:
	var vac: int = _to_milli(_rules.get("depressurize", {}).get("seconds_to_vacuum", 4.0))
	var drop: int = FULL * (SCALE / _tick_hz) / maxi(1, vac)
	var life: Dictionary = _life_room()
	var life_power: int = int(life.get("power", 0))
	var re_pct: float = 0.0
	if life_power > 0:
		var effects: Variant = ship.system_def("life_support").get("effects", {})
		if typeof(effects) == TYPE_DICTIONARY:
			re_pct = float(effects.get("repressurize_pct_per_sec_per_level", 2.0))
	# 2.0 % of full per sec per bar → 20 milli / sec / bar → 20 / tick_hz per tick.
	var raise: int = int(round(re_pct * 10.0)) * life_power / _tick_hz
	for rid: String in _rooms.keys():
		var st: Dictionary = _rooms[rid]
		if bool(st["breached"]):
			st["pressure_milli"] = maxi(0, int(st["pressure_milli"]) - drop)
		elif life_power > 0 and int(st["pressure_milli"]) < FULL:
			st["pressure_milli"] = mini(FULL, int(st["pressure_milli"]) + raise)


func _tick_fire() -> void:
	var spread_need: int = _to_milli(_rules.get("fire", {}).get("spread_sec", 4.0))
	var newly: Array[String] = []
	for rid: String in _rooms.keys():
		var st: Dictionary = _rooms[rid]
		if not bool(st["fire"]):
			continue
		if not _has_air(rid):
			st["fire"] = false
			st["fire_spread_milli"] = 0
			continue
		st["fire_spread_milli"] = int(st["fire_spread_milli"]) + SCALE / _tick_hz
		if int(st["fire_spread_milli"]) >= spread_need:
			st["fire_spread_milli"] -= spread_need
			for nid: String in _links(rid):
				if not bool(_rooms[nid]["fire"]) and _has_air(nid):
					newly.append(nid)
	for nid: String in newly:
		ignite(nid)


func _has_air(room_id: String) -> bool:
	return pressure_milli(room_id) > 0


func _links(room_id: String) -> Array[String]:
	var out: Array[String] = []
	if not ship.rooms.has(room_id):
		return out
	for v: Variant in ship.rooms[room_id].get("links", []):
		var nid: String = str(v)
		if _rooms.has(nid):
			out.append(nid)
	out.sort()
	return out


func _life_room() -> Dictionary:
	for rid: String in ship.rooms.keys():
		if str(ship.rooms[rid].get("system", "")) == "life_support":
			return ship.rooms[rid]
	return {}


func _to_milli(n: Variant) -> int:
	return int(round(float(n) * float(SCALE)))
