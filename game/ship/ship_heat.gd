class_name ShipHeat
extends RefCounted
## Ship-wide heat gauge, radiator deploy and sequential system shutdown (M2-04).
## Mutate only through the methods below. Same starting state plus the same commands
## yields a byte-identical state_dict(). Heat is stored in milli-units (1000 = 1.0).

const SCALE: int = 1000
const DEFAULT_GEE: String = "g1"

var ship: ShipState
var heat_milli: int = 0
var radiators_deployed: bool = false
var fold_charging: bool = false
var gee_id: String = DEFAULT_GEE
## room id -> true while heat has forced the system offline.
var offline: Dictionary = {}

var _rules: Dictionary = {}
var _heat: Dictionary = {}
var _tick_hz: int = 10
var _max_milli: int = 100 * SCALE
var _shutdown_at_milli: int = 100 * SCALE
var _recover_below_milli: int = 90 * SCALE
var _shutdown_interval_milli: int = 1 * SCALE
var _shutdown_wait_milli: int = 0
var _overheating: bool = false
var _shutdown_order: Array[String] = []


func setup(reg: DataRegistry, state: ShipState) -> void:
	ship = state
	_rules = reg.ship_rules()
	_heat = _rules.get("heat", {})
	_tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	_max_milli = _to_milli(_heat.get("max", 100))
	_shutdown_at_milli = _to_milli(_heat.get("shutdown_at", 100))
	_recover_below_milli = _to_milli(_heat.get("recover_below", 90))
	_shutdown_interval_milli = _to_milli(_heat.get("shutdown_interval_sec", 1.0))
	_shutdown_order.clear()
	for sid: Variant in _heat.get("shutdown_order", []):
		_shutdown_order.append(str(sid))
	heat_milli = 0
	radiators_deployed = false
	fold_charging = false
	gee_id = DEFAULT_GEE
	offline.clear()
	_shutdown_wait_milli = 0
	_overheating = false


func heat_points() -> int:
	return heat_milli / SCALE


func set_radiators_deployed(deployed: bool) -> void:
	radiators_deployed = deployed


func set_fold_charging(charging: bool) -> void:
	fold_charging = charging


func set_gee_id(id: String) -> void:
	if _gee_stage(id).is_empty():
		return
	gee_id = id


## Adds heat in game units (e.g. weapons.json heat_per_shot). Hook for M2-05.
func add_heat(amount: float) -> void:
	_set_heat(heat_milli + _to_milli(amount))


func cool_per_sec_milli() -> int:
	var cool: int = _to_milli(_heat.get("idle_cool_per_sec", 1.0))
	var deploy_mult: int = SCALE
	if radiators_deployed:
		deploy_mult = _to_milli(_heat.get("radiator_deployed_cool_mult", 2.0))
	cool = cool * deploy_mult / SCALE
	var rad: Dictionary = _radiator_room()
	if not rad.is_empty():
		var power: int = int(rad.get("power", 0))
		if power > 0:
			var effects: Dictionary = _effects(str(rad.get("system", "")))
			var per_bar: int = _to_milli(effects.get("cooling_per_sec_per_level", 0.0))
			var extra: int = per_bar * power
			if radiators_deployed:
				var sys_mult: int = _to_milli(effects.get("deployed_cooling_mult", 1.0))
				extra = extra * sys_mult / SCALE
			cool += extra
	return cool


func hit_area_milli() -> int:
	if not radiators_deployed:
		return SCALE
	var rad: Dictionary = _radiator_room()
	var effects: Dictionary = _effects(str(rad.get("system", "radiators")))
	var mult: Variant = effects.get("deployed_hit_area_mult", 1.25)
	return _to_milli(mult)


func is_offline(room_id: String) -> bool:
	return bool(offline.get(room_id, false))


## Power change that respects heat-offline rooms.
func set_power(room_id: String, amount: int) -> Dictionary:
	if is_offline(room_id) and amount != 0:
		return {"ok": false, "reason": "heat_offline"}
	return ship.set_power(room_id, amount)


func tick() -> void:
	# Apply heat gain first so a ship sitting at 100% still shuts a system even if
	# net cooling this tick would dip just below the cap.
	var gain: int = _gain_milli_per_sec() / _tick_hz
	var cool: int = cool_per_sec_milli() / _tick_hz
	_set_heat(heat_milli + gain)
	if heat_milli >= _shutdown_at_milli:
		if not _overheating:
			_overheating = true
			_shutdown_wait_milli = 0
			_shutdown_next()
		else:
			_shutdown_wait_milli += SCALE / _tick_hz
			while _shutdown_wait_milli >= _shutdown_interval_milli:
				_shutdown_wait_milli -= _shutdown_interval_milli
				_shutdown_next()
	_set_heat(heat_milli - cool)
	if heat_milli < _recover_below_milli:
		_shutdown_wait_milli = 0
		_overheating = false
		if not offline.is_empty():
			offline.clear()


func state_dict() -> Dictionary:
	var offline_ids: Array[String] = []
	for rid: String in offline.keys():
		if bool(offline[rid]):
			offline_ids.append(rid)
	offline_ids.sort()
	return {
		"heat_milli": heat_milli,
		"radiators_deployed": radiators_deployed,
		"fold_charging": fold_charging,
		"gee_id": gee_id,
		"offline": offline_ids,
		"shutdown_wait_milli": _shutdown_wait_milli,
		"overheating": _overheating,
	}


func _gain_milli_per_sec() -> int:
	var gain: int = 0
	# Reactor heat scales with allocated output (unpowered start should not cook the ship).
	var reactor: Dictionary = _room_of("reactor")
	if not reactor.is_empty():
		var rdef: Dictionary = _system_def(str(reactor.get("system", "reactor")))
		gain += _to_milli(rdef.get("heat_per_sec_per_level", 0.0)) * ship.allocated_power()
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var sid: String = str(room.get("system", ""))
		if sid == "reactor":
			continue
		var defn: Dictionary = _system_def(sid)
		var per: int = _to_milli(defn.get("heat_per_sec_per_level", 0.0))
		if per <= 0:
			continue
		if sid == "fold_drive" and fold_charging and int(room.get("damaged", 0)) < int(room.get("level", 1)):
			gain += per * maxi(1, int(room.get("level", 1)))
			continue
		var power: int = int(room.get("power", 0))
		if power > 0:
			gain += per * power
	var gheat: Dictionary = _heat.get("high_g_heat_per_sec", {})
	if typeof(gheat) == TYPE_DICTIONARY and gheat.has(gee_id) and _drive_powered():
		gain += _to_milli(gheat[gee_id])
	return gain


func _shutdown_next() -> void:
	for sid: String in _shutdown_order:
		var rooms: Array[String] = _rooms_with_system(sid)
		for rid: String in rooms:
			if is_offline(rid):
				continue
			if int(ship.rooms[rid]["power"]) <= 0:
				continue
			ship.set_power(rid, 0)
			offline[rid] = true
			return


func _set_heat(value: int) -> void:
	heat_milli = clampi(value, 0, _max_milli)


func _drive_powered() -> bool:
	var drive: Dictionary = _room_of("main_drive")
	return not drive.is_empty() and int(drive.get("power", 0)) > 0


func _radiator_room() -> Dictionary:
	return _room_of("radiators")


func _room_of(system_id: String) -> Dictionary:
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if str(room.get("system", "")) == system_id:
			return room
	return {}


func _rooms_with_system(system_id: String) -> Array[String]:
	var ids: Array[String] = []
	for rid: String in ship.rooms.keys():
		if str(ship.rooms[rid].get("system", "")) == system_id:
			ids.append(rid)
	ids.sort()
	return ids


func _system_def(system_id: String) -> Dictionary:
	return ship.system_def(system_id)


func _effects(system_id: String) -> Dictionary:
	var defn: Dictionary = _system_def(system_id)
	var effects: Variant = defn.get("effects", {})
	if typeof(effects) == TYPE_DICTIONARY:
		return effects
	return {}


func _gee_stage(id: String) -> Dictionary:
	var gee: Dictionary = _rules.get("gee", {})
	for stage_v: Variant in gee.get("stages", []):
		if typeof(stage_v) == TYPE_DICTIONARY and str(stage_v.get("id", "")) == id:
			return stage_v
	return {}


func _to_milli(n: Variant) -> int:
	return int(round(float(n) * float(SCALE)))
