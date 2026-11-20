class_name ShipPursuit
extends RefCounted
## One-axis range, Δv, high-G stages and fold-drive charge (M2-04).
## Escape completion (at the jump limit with fold charged) is M2-08.
## Same starting state plus the same commands yields a byte-identical state_dict().

const SCALE: int = 1000
const SIDE_PLAYER: String = "player"
const SIDE_ENEMY: String = "enemy"
const DEFAULT_GEE: String = "g1"
const COAST: String = "coast"
## Toward the jump-limit (data range.jump_limit, usually 0).
const VECTOR_FLEE: int = -1
const VECTOR_CHASE: int = 1

var range_milli: int = 0
var _rules: Dictionary = {}
var _tick_hz: int = 10
var _jump_limit_milli: int = 0
var _sides: Dictionary = {}  # side id -> Dictionary


func setup(reg: DataRegistry, player: ShipState, enemy: ShipState) -> void:
	_rules = reg.ship_rules()
	_tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	var rng: Dictionary = _rules.get("range", {})
	range_milli = _to_milli(rng.get("start", 40))
	_jump_limit_milli = _to_milli(rng.get("jump_limit", 0))
	_sides.clear()
	_sides[SIDE_PLAYER] = _make_side(player)
	_sides[SIDE_ENEMY] = _make_side(enemy)


func set_gee(side: String, gee_id: String) -> Dictionary:
	var st: Dictionary = _side(side)
	if st.is_empty():
		return {"ok": false, "reason": "unknown_side"}
	if gee_id != COAST and _stage(gee_id).is_empty():
		return {"ok": false, "reason": "unknown_stage"}
	if gee_id != COAST and not _drive_powered(st):
		return {"ok": false, "reason": "no_drive_power"}
	if gee_id == COAST:
		st["gee_id"] = COAST
		st["burning"] = false
	else:
		st["gee_id"] = gee_id
		st["burning"] = true
	return {"ok": true, "reason": ""}


func set_vector(side: String, vector: int) -> Dictionary:
	var st: Dictionary = _side(side)
	if st.is_empty():
		return {"ok": false, "reason": "unknown_side"}
	if vector != VECTOR_FLEE and vector != VECTOR_CHASE and vector != 0:
		return {"ok": false, "reason": "bad_vector"}
	st["vector"] = vector
	return {"ok": true, "reason": ""}


func set_fold_charging(side: String, charging: bool) -> Dictionary:
	var st: Dictionary = _side(side)
	if st.is_empty():
		return {"ok": false, "reason": "unknown_side"}
	st["fold_charging"] = charging
	return {"ok": true, "reason": ""}


func vector(side: String) -> int:
	return int(_side(side).get("vector", 0))


func is_fold_charging(side: String) -> bool:
	return bool(_side(side).get("fold_charging", false))


func gee_id(side: String) -> String:
	return str(_side(side).get("gee_id", COAST))


func work_speed_milli(side: String) -> int:
	var st: Dictionary = _side(side)
	if st.is_empty() or not _is_burning(st):
		return SCALE
	var stage: Dictionary = _stage(str(st["gee_id"]))
	return _to_milli(stage.get("work_speed_mult", 1.0))


func evasion_pct(side: String) -> int:
	var st: Dictionary = _side(side)
	if st.is_empty() or not _drive_powered(st):
		return 0
	var room: Dictionary = _room_of(st["ship"], "main_drive")
	var level: int = int(room.get("level", 1))
	var effects: Dictionary = _effects(st["ship"], "main_drive")
	var table: Variant = effects.get("evasion_pct_per_level", [])
	var base: int = 0
	if typeof(table) == TYPE_ARRAY and level >= 1 and level <= (table as Array).size():
		base = int(table[level - 1])
	if not _is_burning(st):
		return base
	var stage: Dictionary = _stage(str(st["gee_id"]))
	return base + int(stage.get("evasion_bonus_pct", 0))


func dv_milli(side: String) -> int:
	return int(_side(side).get("dv_milli", 0))


func velocity_milli(side: String) -> int:
	return int(_side(side).get("velocity_milli", 0))


func fold_charge_milli(side: String) -> int:
	return int(_side(side).get("fold_charge_milli", 0))


func fold_ready(side: String) -> bool:
	return fold_charge_milli(side) >= SCALE


func at_jump_limit() -> bool:
	if range_milli <= _jump_limit_milli:
		return true
	return false


func injury_events(side: String) -> int:
	return int(_side(side).get("injury_events", 0))


## Seconds between 6G injury checks. Turgan waits twice as long (GDD ch.7).
func injury_every_sec(species_id: String = "") -> float:
	var stage: Dictionary = _stage("g6")
	var every: float = float(stage.get("injury_every_sec", 10))
	if species_id == "turgan":
		var gee: Dictionary = _rules.get("gee", {})
		every *= float(gee.get("turgan_injury_mult", 2.0))
	return every


func tick() -> void:
	_tick_side(SIDE_PLAYER)
	_tick_side(SIDE_ENEMY)
	# Relative velocity along the range axis (positive opens range, away from the jump limit).
	var rel: int = velocity_milli(SIDE_PLAYER) + velocity_milli(SIDE_ENEMY)
	range_milli = range_milli + rel / _tick_hz
	if range_milli < _jump_limit_milli:
		range_milli = _jump_limit_milli


func state_dict() -> Dictionary:
	return {
		"range_milli": range_milli,
		"player": _side_dict(SIDE_PLAYER),
		"enemy": _side_dict(SIDE_ENEMY),
	}


func _tick_side(side: String) -> void:
	var st: Dictionary = _side(side)
	if st.is_empty():
		return
	if not _drive_powered(st):
		st["burning"] = false
		st["gee_id"] = COAST
	if _is_burning(st) and int(st["dv_milli"]) > 0:
		var stage: Dictionary = _stage(str(st["gee_id"]))
		var accel: int = _to_milli(stage.get("accel_per_sec", 0.0))
		var spend: int = _to_milli(stage.get("dv_spend_per_sec", 0.0))
		var vec: int = int(st.get("vector", 0))
		var d_vel: int = accel * vec / _tick_hz
		var d_dv: int = spend / _tick_hz
		if d_dv > int(st["dv_milli"]):
			# Partial tick: scale the remaining burn.
			d_vel = d_vel * int(st["dv_milli"]) / maxi(1, d_dv)
			d_dv = int(st["dv_milli"])
		st["dv_milli"] = int(st["dv_milli"]) - d_dv
		st["velocity_milli"] = int(st["velocity_milli"]) + d_vel
	_tick_fold(st)
	_tick_injury(st)


func _tick_fold(st: Dictionary) -> void:
	if not bool(st.get("fold_charging", false)):
		return
	var ship: ShipState = st["ship"]
	var room: Dictionary = _room_of(ship, "fold_drive")
	if room.is_empty():
		return
	if int(room.get("damaged", 0)) >= int(room.get("level", 1)):
		return
	var effects: Dictionary = _effects(ship, "fold_drive")
	var table: Variant = effects.get("charge_sec_per_level", [30])
	var level: int = clampi(int(room.get("level", 1)), 1, 99)
	var sec: float = 30.0
	if typeof(table) == TYPE_ARRAY and level <= (table as Array).size():
		sec = float(table[level - 1])
	if sec <= 0.0:
		st["fold_charge_milli"] = SCALE
		return
	var needed: int = maxi(1, int(round(sec * float(_tick_hz))))
	st["fold_charge_ticks"] = int(st.get("fold_charge_ticks", 0)) + 1
	st["fold_charge_milli"] = mini(SCALE, int(st["fold_charge_ticks"]) * SCALE / needed)


func _tick_injury(st: Dictionary) -> void:
	if not _is_burning(st) or str(st.get("gee_id", "")) != "g6":
		return
	var every: int = _to_milli(injury_every_sec(""))
	if every <= 0:
		return
	st["injury_wait_milli"] = int(st["injury_wait_milli"]) + SCALE / _tick_hz
	while int(st["injury_wait_milli"]) >= every:
		st["injury_wait_milli"] = int(st["injury_wait_milli"]) - every
		st["injury_events"] = int(st["injury_events"]) + 1


func _make_side(ship: ShipState) -> Dictionary:
	var budget: int = _dv_budget(ship)
	return {
		"ship": ship,
		"gee_id": COAST,
		"burning": false,
		"vector": 0,
		"dv_milli": budget,
		"dv_max_milli": budget,
		"velocity_milli": 0,
		"fold_charging": false,
		"fold_charge_milli": 0,
		"injury_wait_milli": 0,
		"injury_events": 0,
		"fold_charge_ticks": 0,
	}


func _dv_budget(ship: ShipState) -> int:
	var room: Dictionary = _room_of(ship, "main_drive")
	if room.is_empty():
		return 0
	var effects: Dictionary = _effects(ship, "main_drive")
	var per: int = int(effects.get("delta_v_budget_per_level", 10))
	return _to_milli(per * maxi(1, int(room.get("level", 1))))


func _side(side: String) -> Dictionary:
	var st: Variant = _sides.get(side, {})
	if typeof(st) == TYPE_DICTIONARY:
		return st
	return {}


func _side_dict(side: String) -> Dictionary:
	var st: Dictionary = _side(side)
	if st.is_empty():
		return {}
	return {
		"gee_id": str(st["gee_id"]),
		"burning": bool(st["burning"]),
		"vector": int(st["vector"]),
		"dv_milli": int(st["dv_milli"]),
		"velocity_milli": int(st["velocity_milli"]),
		"fold_charging": bool(st["fold_charging"]),
		"fold_charge_milli": int(st["fold_charge_milli"]),
		"injury_wait_milli": int(st["injury_wait_milli"]),
		"injury_events": int(st["injury_events"]),
		"fold_charge_ticks": int(st.get("fold_charge_ticks", 0)),
	}


func _is_burning(st: Dictionary) -> bool:
	return bool(st.get("burning", false)) and str(st.get("gee_id", COAST)) != COAST


func _drive_powered(st: Dictionary) -> bool:
	var room: Dictionary = _room_of(st["ship"], "main_drive")
	return not room.is_empty() and int(room.get("power", 0)) > 0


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


func _stage(id: String) -> Dictionary:
	var gee: Dictionary = _rules.get("gee", {})
	for stage_v: Variant in gee.get("stages", []):
		if typeof(stage_v) == TYPE_DICTIONARY and str(stage_v.get("id", "")) == id:
			return stage_v
	return {}


func _to_milli(n: Variant) -> int:
	return int(round(float(n) * float(SCALE)))
