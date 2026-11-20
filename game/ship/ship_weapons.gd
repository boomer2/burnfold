class_name ShipWeapons
extends RefCounted
## Railguns, torpedoes, EMP, PDC, armor and ECM (M2-05).
## Mutate only through the methods below. Same seed plus the same commands yields a
## byte-identical state_dict() and the same hit / intercept rolls.

const STREAM: String = "combat"
const SCALE: int = 1000

const R_UNKNOWN_MOUNT: String = "unknown_mount"
const R_NO_POWER: String = "no_power"
const R_NOT_CHARGED: String = "not_charged"
const R_NO_AMMO: String = "no_ammo"
const R_UNKNOWN_ROOM: String = "unknown_room"
const R_LOCKING: String = "locking"
const R_NO_WEAPON: String = "no_weapon"

var attacker: ShipState
var defender: ShipState
var attacker_heat: ShipHeat
var defender_heat: ShipHeat
var pursuit: ShipPursuit
var rng: SeededRng

var _rules: Dictionary = {}
var _combat: Dictionary = {}
var _weapons: Dictionary = {}  # id -> def
var _tick_hz: int = 10
var _mounts: Dictionary = {}  # room id -> mount dict
var _shots: Array[Dictionary] = []
var _ammo: Dictionary = {}  # kind -> int
var _pdc_left: int = 0
var _pdc_wait_milli: int = 0
var _ionize_left: Dictionary = {}  # room id -> ticks
var _events: Array[Dictionary] = []
var _next_shot: int = 1
var force_hit: bool = false
var _just_charged: Array[String] = []
var intercepts: int = 0


func setup(
	reg: DataRegistry,
	from_ship: ShipState,
	to_ship: ShipState,
	from_heat: ShipHeat,
	to_heat: ShipHeat,
	stream: SeededRng,
	axis: ShipPursuit = null
) -> void:
	attacker = from_ship
	defender = to_ship
	attacker_heat = from_heat
	defender_heat = to_heat
	rng = stream
	pursuit = axis
	_rules = reg.ship_rules()
	_combat = _rules.get("combat", {})
	_tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	_weapons.clear()
	for id: String in reg.ids("weapons"):
		_weapons[id] = reg.weapon(id)
	_mounts.clear()
	_shots.clear()
	_events.clear()
	_just_charged.clear()
	intercepts = 0
	_ionize_left.clear()
	_next_shot = 1
	_ammo = {"torpedo": int(_combat.get("starting_torpedo_ammo", 8))}
	_armor_cache = 0
	if defender != null:
		var def_layout: Dictionary = reg.ship(defender.ship_id)
		_armor_cache = int(def_layout.get("armor_level", 0))
	if attacker != null:
		var atk_layout: Dictionary = reg.ship(attacker.ship_id)
		if atk_layout.has("torpedo_ammo"):
			_ammo["torpedo"] = int(atk_layout["torpedo_ammo"])
		for entry: Variant in atk_layout.get("loadout", []):
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			add_mount(str(entry.get("room", "")), str(entry.get("weapon", "")))
	_reset_pdc_cycle(true)


func add_mount(room_id: String, weapon_id: String) -> Dictionary:
	if attacker == null or not attacker.rooms.has(room_id):
		return {"ok": false, "reason": R_UNKNOWN_ROOM}
	if not _weapons.has(weapon_id):
		return {"ok": false, "reason": R_NO_WEAPON}
	_mounts[room_id] = {
		"room": room_id,
		"weapon": weapon_id,
		"charge_milli": 0,
		"charge_ticks": 0,
		"lock_milli": 0,
		"target": "",
		"charging": false,
	}
	return {"ok": true, "reason": ""}


func set_ammo(kind: String, amount: int) -> void:
	_ammo[kind] = maxi(0, amount)


func set_armor_level(level: int) -> void:
	_armor_cache = maxi(0, level)


func ammo(kind: String) -> int:
	return int(_ammo.get(kind, 0))



func mount_ids() -> Array[String]:
	var ids: Array[String] = []
	for rid: String in _mounts.keys():
		ids.append(rid)
	ids.sort()
	return ids


func is_charged(room_id: String) -> bool:
	if not _mounts.has(room_id):
		return false
	return int(_mounts[room_id]["charge_milli"]) >= SCALE


func is_charging(room_id: String) -> bool:
	if not _mounts.has(room_id):
		return false
	return bool(_mounts[room_id]["charging"])


func begin_charge(room_id: String, target_room: String) -> Dictionary:
	if not _mounts.has(room_id):
		return {"ok": false, "reason": R_UNKNOWN_MOUNT}
	if not defender.rooms.has(target_room):
		return {"ok": false, "reason": R_UNKNOWN_ROOM}
	if not _powered(room_id):
		return {"ok": false, "reason": R_NO_POWER}
	var mount: Dictionary = _mounts[room_id]
	var wpn: Dictionary = _weapon_of(room_id)
	mount["target"] = target_room
	mount["charging"] = true
	if str(wpn.get("type", "")) == "railgun":
		mount["lock_milli"] = _ecm_lock_milli()
	else:
		mount["lock_milli"] = 0
	return {"ok": true, "reason": ""}


func fire(room_id: String) -> Dictionary:
	if not _mounts.has(room_id):
		return {"ok": false, "reason": R_UNKNOWN_MOUNT}
	if not _powered(room_id):
		return {"ok": false, "reason": R_NO_POWER}
	var mount: Dictionary = _mounts[room_id]
	if int(mount["lock_milli"]) > 0:
		return {"ok": false, "reason": R_LOCKING}
	if int(mount["charge_milli"]) < SCALE:
		return {"ok": false, "reason": R_NOT_CHARGED}
	var wpn: Dictionary = _weapon_of(room_id)
	var ammo_need: int = int(wpn.get("ammo_per_shot", 0))
	if ammo_need > 0:
		var kind: String = _ammo_kind(wpn)
		if ammo(kind) < ammo_need:
			return {"ok": false, "reason": R_NO_AMMO}
		_ammo[kind] = ammo(kind) - ammo_need
	if attacker_heat != null:
		attacker_heat.add_heat(float(wpn.get("heat_per_shot", 0.0)))
	var shot: Dictionary = {
		"id": _next_shot,
		"weapon": str(mount["weapon"]),
		"from": room_id,
		"target": str(mount["target"]),
		"ticks_left": _flight_ticks(wpn),
		"interceptable": bool(wpn.get("pdc_interceptable", false)),
	}
	_next_shot += 1
	mount["charge_milli"] = 0
	mount["charge_ticks"] = 0
	mount["charging"] = false
	if int(shot["ticks_left"]) <= 0:
		_resolve(shot)
	else:
		_shots.append(shot)
	return {"ok": true, "reason": "", "shot": int(shot["id"]), "in_flight": int(shot["ticks_left"]) > 0}


func preview(room_id: String, target_room: String) -> Dictionary:
	if not _mounts.has(room_id):
		return {"ok": false, "reason": R_UNKNOWN_MOUNT}
	if not defender.rooms.has(target_room):
		return {"ok": false, "reason": R_UNKNOWN_ROOM}
	var wpn: Dictionary = _weapon_of(room_id)
	var pct: int = hit_pct(wpn)
	var dmg: int = _room_damage(wpn)
	var keys: Array[String] = ["UI_WPN_PREVIEW_HIT", "UI_WPN_PREVIEW_ARMOR"]
	if bool(wpn.get("pdc_interceptable", false)):
		keys.append("UI_WPN_PREVIEW_PDC")
	if str(wpn.get("type", "")) == "railgun" and _ecm_lock_milli() > 0:
		keys.append("UI_WPN_PREVIEW_ECM")
	return {
		"ok": true,
		"reason": "",
		"hit_pct": pct,
		"pdc_interceptable": bool(wpn.get("pdc_interceptable", false)),
		"pdc_intercepts_left": _pdc_left,
		"room_damage": dmg,
		"lock_milli": _ecm_lock_milli() if str(wpn.get("type", "")) == "railgun" else 0,
		"keys": keys,
	}


func hit_pct(wpn: Dictionary) -> int:
	var pct: int = int(_combat.get("base_hit_pct", 80))
	if defender_heat != null and defender_heat.radiators_deployed:
		pct += int(_combat.get("radiator_deployed_hit_bonus_pct", 10))
	if pursuit != null:
		pct -= pursuit.evasion_pct(ShipPursuit.SIDE_ENEMY)
	if bool(wpn.get("pdc_interceptable", false)):
		pct -= _ecm_jam_pct()
	var lo: int = int(_combat.get("min_hit_pct", 5))
	var hi: int = int(_combat.get("max_hit_pct", 95))
	return clampi(pct, lo, hi)


func pdc_left() -> int:
	return _pdc_left


func in_flight() -> int:
	return _shots.size()


func ionize_left(room_id: String) -> int:
	return int(_ionize_left.get(room_id, 0))


func pop_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = _events.duplicate()
	_events.clear()
	return out


func pop_charged() -> Array[String]:
	var out: Array[String] = _just_charged.duplicate()
	_just_charged.clear()
	intercepts = 0
	return out


## Interceptable shots still in flight, nearest first.
func incoming() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in _shots:
		if not bool(s.get("interceptable", false)):
			continue
		out.append({"id": int(s["id"]), "ticks_left": int(s["ticks_left"]), "weapon": str(s["weapon"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["ticks_left"]) < int(b["ticks_left"]))
	return out


func tick() -> void:
	_tick_ionize()
	_tick_pdc()
	_tick_charge()
	_tick_shots()


func state_dict() -> Dictionary:
	var mounts: Array = []
	var ids: Array[String] = []
	for rid: String in _mounts.keys():
		ids.append(rid)
	ids.sort()
	for rid: String in ids:
		var m: Dictionary = _mounts[rid]
		mounts.append({
			"room": rid,
			"weapon": str(m["weapon"]),
			"charge_milli": int(m["charge_milli"]),
			"lock_milli": int(m["lock_milli"]),
			"target": str(m["target"]),
			"charging": bool(m["charging"]),
		})
	var shots: Array = []
	for s: Dictionary in _shots:
		shots.append({
			"id": int(s["id"]),
			"weapon": str(s["weapon"]),
			"target": str(s["target"]),
			"ticks_left": int(s["ticks_left"]),
			"interceptable": bool(s["interceptable"]),
		})
	var ion: Array = []
	var ion_ids: Array[String] = []
	for rid: String in _ionize_left.keys():
		ion_ids.append(rid)
	ion_ids.sort()
	for rid: String in ion_ids:
		ion.append({"room": rid, "ticks": int(_ionize_left[rid])})
	return {
		"ammo": {"torpedo": ammo("torpedo")},
		"pdc_left": _pdc_left,
		"pdc_wait_milli": _pdc_wait_milli,
		"mounts": mounts,
		"shots": shots,
		"ionize": ion,
	}


func _tick_charge() -> void:
	for rid: String in _mounts.keys():
		var mount: Dictionary = _mounts[rid]
		if not bool(mount["charging"]):
			continue
		if not _powered(rid):
			continue
		if int(mount["lock_milli"]) > 0:
			var step: int = SCALE / _tick_hz
			mount["lock_milli"] = maxi(0, int(mount["lock_milli"]) - step)
			continue
		if int(mount["charge_milli"]) >= SCALE:
			continue
		var wpn: Dictionary = _weapon_of(rid)
		var sec: float = float(wpn.get("charge_sec", 1.0))
		if sec <= 0.0:
			if int(mount["charge_milli"]) < SCALE:
				_just_charged.append(rid)
			mount["charge_milli"] = SCALE
			continue
		var needed: int = maxi(1, int(round(sec * float(_tick_hz))))
		var speed: int = SCALE + _charge_bonus_milli(rid)
		mount["charge_ticks"] = int(mount.get("charge_ticks", 0)) + 1
		var was: int = int(mount["charge_milli"])
		mount["charge_milli"] = mini(SCALE, int(mount["charge_ticks"]) * speed / needed)
		if was < SCALE and int(mount["charge_milli"]) >= SCALE:
			_just_charged.append(rid)


func _tick_shots() -> void:
	var kept: Array[Dictionary] = []
	for shot: Dictionary in _shots:
		shot["ticks_left"] = int(shot["ticks_left"]) - 1
		if int(shot["ticks_left"]) > 0:
			kept.append(shot)
			continue
		if bool(shot["interceptable"]) and _try_intercept():
			intercepts += 1
			_events.append({"kind": "intercepted", "shot": int(shot["id"]), "weapon": str(shot["weapon"])})
			continue
		_resolve(shot)
	_shots = kept


func _resolve(shot: Dictionary) -> void:
	var wpn: Dictionary = _weapons.get(str(shot["weapon"]), {})
	var target: String = str(shot["target"])
	var pct: int = hit_pct(wpn)
	var roll: int = 1
	var hit: bool = true
	if force_hit:
		roll = 1
		hit = true
	elif rng != null:
		roll = rng.int_range(STREAM, 1, 100)
		hit = roll <= pct
	if not hit:
		_events.append({"kind": "miss", "shot": int(shot["id"]), "roll": roll, "pct": pct, "room": target})
		return
	var dmg: int = _room_damage(wpn)
	if dmg > 0 and defender.rooms.has(target):
		defender.damage_room(target, dmg)
	_apply_on_hit(wpn, target, int(shot["id"]))
	_events.append({
		"kind": "hit",
		"shot": int(shot["id"]),
		"roll": roll,
		"pct": pct,
		"room": target,
		"damage": dmg,
	})


func _apply_on_hit(wpn: Dictionary, room_id: String, shot_id: int) -> void:
	var table: Dictionary = _combat.get("on_hit", {})
	for tag: Variant in wpn.get("on_hit", []):
		var key: String = str(tag)
		var spec: Dictionary = table.get(key, {})
		var kind: String = str(spec.get("kind", ""))
		if kind == "ionize":
			var ticks: int = maxi(1, int(round(float(spec.get("seconds", 2.0)) * float(_tick_hz))))
			_ionize_left[room_id] = maxi(int(_ionize_left.get(room_id, 0)), ticks)
			if defender.rooms.has(room_id):
				defender.set_power(room_id, 0)
			_events.append({"kind": "ionize", "shot": shot_id, "room": room_id, "ticks": ticks})
			continue
		var chance: int = int(spec.get("chance_pct", 0))
		var rolled: bool = true
		if force_hit:
			rolled = true
		elif rng != null:
			rolled = rng.chance_pct(STREAM, float(chance))
		if not rolled:
			continue
		if kind == "breach":
			var hull: int = int(_rules.get("breach", {}).get("hull_damage", 1))
			defender.damage_hull(hull)
			_events.append({"kind": "breach", "shot": shot_id, "room": room_id, "hull": hull})
		elif kind == "fire":
			_events.append({"kind": "fire", "shot": shot_id, "room": room_id})


func _try_intercept() -> bool:
	if _pdc_left <= 0:
		return false
	_pdc_left -= 1
	return true


func _tick_pdc() -> void:
	var cycle: int = _to_milli(_combat.get("pdc_cycle_sec", 4.0))
	_pdc_wait_milli += SCALE / _tick_hz
	if _pdc_wait_milli >= cycle:
		_pdc_wait_milli -= cycle
		_reset_pdc_cycle(false)


func _reset_pdc_cycle(initial: bool) -> void:
	_pdc_left = _pdc_capacity()
	if initial:
		_pdc_wait_milli = 0


func _pdc_capacity() -> int:
	var room: Dictionary = _room_of(defender, "pdc")
	if room.is_empty():
		return 0
	var power: int = int(room.get("power", 0))
	if power <= 0:
		return 0
	var effects: Dictionary = _effects(defender, "pdc")
	var per: int = int(effects.get("intercepts_per_cycle_per_level", 1))
	return power * per


func _tick_ionize() -> void:
	var kept: Dictionary = {}
	for rid: String in _ionize_left.keys():
		var left: int = int(_ionize_left[rid]) - 1
		if left > 0:
			kept[rid] = left
			if defender.rooms.has(rid) and int(defender.rooms[rid]["power"]) > 0:
				defender.set_power(rid, 0)
	_ionize_left = kept


func _room_damage(wpn: Dictionary) -> int:
	var raw: int = int(wpn.get("damage", 0))
	var pierce: int = int(wpn.get("armor_pierce", 0))
	var armor: int = _armor_value()
	var effective: int = maxi(0, armor - pierce)
	return maxi(0, raw - effective)


func _armor_value() -> int:
	# armor is a hull attribute (ships.armor_level), not a powered room.
	var level: int = 0
	# Prefer the live ship field copied onto a convention key if present in rooms; else from starting hull.
	# ShipState does not expose armor_level yet — read via first matching layout by checking a stored value.
	level = _defender_armor_level()
	var effects: Dictionary = defender.system_def("armor").get("effects", {})
	var per: int = int(effects.get("damage_reduction_per_level", 1))
	return level * per


func _defender_armor_level() -> int:
	# Stored on the state at setup time from the layout; fall back to 0.
	return int(_armor_cache)


var _armor_cache: int = 0


func _flight_ticks(wpn: Dictionary) -> int:
	var typ: String = str(wpn.get("type", ""))
	if typ == "railgun":
		return maxi(0, int(_combat.get("rail_flight_ticks", 1)))
	var sec: float = float(_combat.get("torpedo_flight_sec", 3.0))
	return maxi(1, int(round(sec * float(_tick_hz))))


func _powered(room_id: String) -> bool:
	if attacker == null or not attacker.rooms.has(room_id):
		return false
	var room: Dictionary = attacker.rooms[room_id]
	var wpn: Dictionary = _weapon_of(room_id)
	var need: int = int(wpn.get("power", 1))
	if int(room.get("power", 0)) < need:
		return false
	if attacker_heat != null and attacker_heat.is_offline(room_id):
		return false
	if ionize_left(room_id) > 0:
		return false
	return true


func _weapon_of(room_id: String) -> Dictionary:
	var mount: Dictionary = _mounts.get(room_id, {})
	return _weapons.get(str(mount.get("weapon", "")), {})


func _ammo_kind(wpn: Dictionary) -> String:
	var typ: String = str(wpn.get("type", ""))
	if typ == "torpedo" or typ == "emp_torpedo":
		return "torpedo"
	return typ


func _charge_bonus_milli(room_id: String) -> int:
	var room: Dictionary = attacker.rooms[room_id]
	var sid: String = str(room.get("system", ""))
	var effects: Dictionary = _effects(attacker, sid)
	var per: float = float(effects.get("charge_speed_mult_per_level", 0.0))
	var level: int = int(room.get("level", 1))
	return int(round(per * float(level) * float(SCALE)))


func _ecm_power() -> int:
	var room: Dictionary = _room_of(defender, "ecm")
	if room.is_empty():
		return 0
	return int(room.get("power", 0))


func _ecm_lock_milli() -> int:
	var power: int = _ecm_power()
	if power <= 0:
		return 0
	var effects: Dictionary = _effects(defender, "ecm")
	var per: float = float(effects.get("enemy_railgun_lock_delay_sec_per_level", 1.0))
	return _to_milli(per) * power


func _ecm_jam_pct() -> int:
	var power: int = _ecm_power()
	if power <= 0:
		return 0
	var effects: Dictionary = _effects(defender, "ecm")
	return int(effects.get("torpedo_hit_chance_reduction_pct_per_level", 15)) * power


func _room_of(ship: ShipState, system_id: String) -> Dictionary:
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		if str(room.get("system", "")) == system_id:
			return room
	return {}


func _effects(ship: ShipState, system_id: String) -> Dictionary:
	var effects: Variant = ship.system_def(system_id).get("effects", {})
	if typeof(effects) == TYPE_DICTIONARY:
		return effects
	return {}


func _to_milli(n: Variant) -> int:
	return int(round(float(n) * float(SCALE)))
