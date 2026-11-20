class_name ShipCrew
extends RefCounted
## Crew of 3 (captain + 2): move, fight fires, seal breaches, repair systems (M2-06).
## Captain death sets game_over_preview; the result screen is M2-11.
## Same starting state plus the same commands yields a byte-identical state_dict().

const SCALE: int = 1000
const TASK_IDLE: String = "idle"
const TASK_MOVE: String = "move"
const TASK_EXTINGUISH: String = "extinguish"
const TASK_SEAL: String = "seal"
const TASK_REPAIR: String = "repair"
const PREVIEW_GAME_OVER: String = "game_over"

var ship: ShipState
var hazards: ShipHazards
var pursuit: ShipPursuit
var game_over_preview: String = ""
var _rules: Dictionary = {}
var _crew_rules: Dictionary = {}
var _tick_hz: int = 10
var _members: Array[Dictionary] = []
var _auto: bool = true
var _seen_injury: int = 0


func setup(reg: DataRegistry, state: ShipState, hz: ShipHazards, axis: ShipPursuit = null) -> void:
	ship = state
	hazards = hz
	pursuit = axis
	_rules = reg.ship_rules()
	_crew_rules = _rules.get("crew", {})
	_tick_hz = maxi(1, int(_rules.get("tick_hz", 10)))
	game_over_preview = ""
	_auto = true
	_seen_injury = 0
	_members.clear()
	var start: String = str(_crew_rules.get("start_room", "bridge"))
	if not ship.rooms.has(start):
		start = _first_room()
	var cap_hp: int = int(_crew_rules.get("captain_hp", 10))
	var hp: int = int(_crew_rules.get("crew_hp", 8))
	var names: Array[String] = ["captain", "crew_a", "crew_b"]
	for i: int in 3:
		_members.append({
			"id": names[i],
			"captain": i == 0,
			"species": "human" if i != 2 else "turgan",
			"room": start,
			"hp": cap_hp if i == 0 else hp,
			"hp_max": cap_hp if i == 0 else hp,
			"task": TASK_IDLE,
			"target": "",
			"path": [],
			"work_milli": 0,
			"alive": true,
			"pending_task": TASK_IDLE,
		})


func set_auto(enabled: bool) -> void:
	_auto = enabled


func assign(crew_id: String, task: String, room_id: String) -> Dictionary:
	var m: Dictionary = _member(crew_id)
	if m.is_empty() or not bool(m["alive"]):
		return {"ok": false, "reason": "unknown_crew"}
	if not ship.rooms.has(room_id):
		return {"ok": false, "reason": "unknown_room"}
	if task != TASK_EXTINGUISH and task != TASK_SEAL and task != TASK_REPAIR and task != TASK_IDLE:
		return {"ok": false, "reason": "unknown_task"}
	if task == TASK_IDLE:
		m["task"] = TASK_IDLE
		m["target"] = ""
		m["path"] = []
		m["work_milli"] = 0
		return {"ok": true, "reason": ""}
	m["target"] = room_id
	m["work_milli"] = 0
	if str(m["room"]) == room_id:
		m["task"] = task
		m["path"] = []
	else:
		var path: Array[String] = _path(str(m["room"]), room_id)
		if path.is_empty():
			return {"ok": false, "reason": "no_path"}
		m["task"] = TASK_MOVE
		m["path"] = path
		m["pending_task"] = task
	return {"ok": true, "reason": ""}


func member_ids() -> Array[String]:
	var ids: Array[String] = []
	for m: Dictionary in _members:
		ids.append(str(m["id"]))
	return ids


func member(crew_id: String) -> Dictionary:
	return _member(crew_id)


func captain_down() -> bool:
	var cap: Dictionary = _member("captain")
	return cap.is_empty() or not bool(cap["alive"]) or int(cap["hp"]) <= 0


func apply_injuries(side: String, events: int) -> void:
	if events <= 0:
		return
	var dmg: int = int(_crew_rules.get("injury_damage", 2))
	var seated: Array = _crew_rules.get("seated_systems", ["bridge", "main_drive"])
	for m: Dictionary in _members:
		if not bool(m["alive"]):
			continue
		if _is_seated(m, seated):
			continue
		# Turgan takes half (already longer interval on the hook); still apply full event count,
		# halved damage.
		var hit: int = dmg
		if str(m["species"]) == "turgan":
			hit = int(round(float(dmg) / 2.0))
		_hurt(m, hit * events)


func tick() -> void:
	if pursuit != null:
		var total: int = pursuit.injury_events(ShipPursuit.SIDE_PLAYER)
		var fresh: int = total - _seen_injury
		_seen_injury = total
		if fresh > 0:
			apply_injuries(ShipPursuit.SIDE_PLAYER, fresh)
	if _auto:
		_auto_assign()
	var speed: int = _work_speed_milli()
	for m: Dictionary in _members:
		if not bool(m["alive"]):
			continue
		if str(m["task"]) == TASK_MOVE:
			_tick_move(m, speed)
		elif str(m["task"]) != TASK_IDLE:
			_tick_work(m, speed)
	if captain_down() and game_over_preview.is_empty():
		game_over_preview = PREVIEW_GAME_OVER
		if ship.outcome_preview.is_empty():
			ship.outcome_preview = PREVIEW_GAME_OVER


func state_dict() -> Dictionary:
	var people: Array = []
	for m: Dictionary in _members:
		people.append({
			"id": str(m["id"]),
			"captain": bool(m["captain"]),
			"species": str(m["species"]),
			"room": str(m["room"]),
			"hp": int(m["hp"]),
			"task": str(m["task"]),
			"target": str(m["target"]),
			"work_milli": int(m["work_milli"]),
			"alive": bool(m["alive"]),
		})
	return {"members": people, "game_over_preview": game_over_preview}


func _tick_move(m: Dictionary, speed: int) -> void:
	var need: int = _to_milli(_crew_rules.get("move_sec_per_room", 1.0))
	m["work_milli"] = int(m["work_milli"]) + speed / _tick_hz
	while int(m["work_milli"]) >= need and not (m["path"] as Array).is_empty():
		m["work_milli"] = int(m["work_milli"]) - need
		var path: Array = m["path"]
		m["room"] = str(path[0])
		path.remove_at(0)
		m["path"] = path
	if (m["path"] as Array).is_empty() and str(m["room"]) == str(m["target"]):
		m["task"] = str(m.get("pending_task", TASK_IDLE))
		m["work_milli"] = 0


func _tick_work(m: Dictionary, speed: int) -> void:
	var task: String = str(m["task"])
	var room: String = str(m["target"])
	var need: int = _task_need(task)
	if need <= 0:
		m["task"] = TASK_IDLE
		return
	# Abort if the job disappeared.
	if task == TASK_EXTINGUISH and not hazards.is_on_fire(room):
		m["task"] = TASK_IDLE
		m["work_milli"] = 0
		return
	if task == TASK_SEAL and not hazards.is_breached(room):
		m["task"] = TASK_IDLE
		m["work_milli"] = 0
		return
	if task == TASK_REPAIR and int(ship.rooms[room].get("damaged", 0)) <= 0:
		m["task"] = TASK_IDLE
		m["work_milli"] = 0
		return
	m["work_milli"] = int(m["work_milli"]) + speed / _tick_hz
	if int(m["work_milli"]) < need:
		return
	m["work_milli"] = 0
	if task == TASK_EXTINGUISH:
		hazards.extinguish(room)
	elif task == TASK_SEAL:
		hazards.seal(room)
	elif task == TASK_REPAIR:
		ship.repair_room(room)
		if int(ship.rooms[room].get("damaged", 0)) > 0:
			return
	m["task"] = TASK_IDLE
	m["target"] = ""


func _auto_assign() -> void:
	var fires: Array[String] = _rooms_where("fire")
	var leaks: Array[String] = _rooms_where("breach")
	var broken: Array[String] = _damaged_rooms()
	var claimed: Dictionary = {}
	for m: Dictionary in _members:
		if bool(m["alive"]) and str(m["task"]) != TASK_IDLE:
			claimed[str(m["target"])] = true
	for m: Dictionary in _members:
		if not bool(m["alive"]) or str(m["task"]) != TASK_IDLE:
			continue
		var pick: Array = _first_free(fires, claimed)
		if not pick.is_empty():
			assign(str(m["id"]), TASK_EXTINGUISH, str(pick[0]))
			claimed[str(pick[0])] = true
			continue
		pick = _first_free(leaks, claimed)
		if not pick.is_empty():
			assign(str(m["id"]), TASK_SEAL, str(pick[0]))
			claimed[str(pick[0])] = true
			continue
		pick = _first_free(broken, claimed)
		if not pick.is_empty():
			assign(str(m["id"]), TASK_REPAIR, str(pick[0]))
			claimed[str(pick[0])] = true


func _rooms_where(kind: String) -> Array[String]:
	var ids: Array[String] = []
	for rid: String in ship.rooms.keys():
		if kind == "fire" and hazards.is_on_fire(rid):
			ids.append(rid)
		elif kind == "breach" and hazards.is_breached(rid):
			ids.append(rid)
	ids.sort()
	return ids


func _damaged_rooms() -> Array[String]:
	var ids: Array[String] = []
	for rid: String in ship.rooms.keys():
		if int(ship.rooms[rid].get("damaged", 0)) > 0:
			ids.append(rid)
	ids.sort()
	return ids


func _first_free(ids: Array[String], claimed: Dictionary) -> Array:
	for rid: String in ids:
		if not bool(claimed.get(rid, false)):
			return [rid]
	return []


func _task_need(task: String) -> int:
	if task == TASK_EXTINGUISH:
		return _to_milli(_crew_rules.get("extinguish_sec", 4.0))
	if task == TASK_SEAL:
		return _to_milli(_crew_rules.get("seal_sec", 4.0))
	if task == TASK_REPAIR:
		return _to_milli(_crew_rules.get("repair_bar_sec", 8.0))
	return 0


func _work_speed_milli() -> int:
	if pursuit == null:
		return SCALE
	return pursuit.work_speed_milli(ShipPursuit.SIDE_PLAYER)


func _is_seated(m: Dictionary, seated: Array) -> bool:
	var room: Dictionary = ship.rooms.get(str(m["room"]), {})
	var sid: String = str(room.get("system", ""))
	return seated.has(sid)


func _hurt(m: Dictionary, amount: int) -> void:
	m["hp"] = maxi(0, int(m["hp"]) - amount)
	if int(m["hp"]) <= 0:
		m["alive"] = false
		m["task"] = TASK_IDLE


func _path(src: String, dst: String) -> Array[String]:
	if src == dst:
		return []
	var prev: Dictionary = {src: ""}
	var q: Array[String] = [src]
	var i: int = 0
	while i < q.size():
		var cur: String = q[i]
		i += 1
		if cur == dst:
			break
		for nid: String in _links(cur):
			if prev.has(nid):
				continue
			prev[nid] = cur
			q.append(nid)
	if not prev.has(dst):
		return []
	var acc: Array[String] = []
	var walk: String = dst
	while walk != src:
		acc.insert(0, walk)
		walk = str(prev[walk])
	return acc


func _links(room_id: String) -> Array[String]:
	var out: Array[String] = []
	if not ship.rooms.has(room_id):
		return out
	for v: Variant in ship.rooms[room_id].get("links", []):
		var nid: String = str(v)
		if ship.rooms.has(nid):
			out.append(nid)
	out.sort()
	return out


func _member(crew_id: String) -> Dictionary:
	for m: Dictionary in _members:
		if str(m["id"]) == crew_id:
			return m
	return {}


func _first_room() -> String:
	var ids: Array[String] = []
	for rid: String in ship.rooms.keys():
		ids.append(rid)
	ids.sort()
	return ids[0] if not ids.is_empty() else ""


func _to_milli(n: Variant) -> int:
	return int(round(float(n) * float(SCALE)))
