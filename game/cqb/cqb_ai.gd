class_name CqbAi
extends RefCounted
## Basic CQB enemy AI (M1-08). Reads the battle, builds CqbAction dictionaries and hands them to apply() (T2):
## it never changes battle state itself. Scores are integers; ties go to unit order, then cells row-major.
## No randomness of its own, so the same seed and the same player actions give the same action log.
##
## States (state_of):
##   idle / patrol  not alerted: walk the spawn's patrol points in order (idle if there are none)
##   alert          alerted but no crew in sight: walk to alert_cell (the noise, sighting or shot), then patrol
##   combat         crew in sight: reload when empty, shoot when hit % >= ai.min_hit_pct[profile],
##                  otherwise move to the best-scoring cell (line of fire, low cover, preferred range), else shoot anyway
##   flee           alerted bounty target (profile "target"): run for the nearest exit, shoot only when cornered
##   surrender      surrendered (M1-07): does nothing

const IDLE: String = "idle"
const PATROL: String = "patrol"
const ALERT: String = "alert"
const COMBAT: String = "combat"
const FLEE: String = "flee"
const SURRENDER: String = "surrender"

var battle: CqbBattle
var _mem: Dictionary = {}   # unit id -> {"patrol_index": int, "investigated": Vector2i}
var _seen: Dictionary = {}  # unit id -> visible_foes(), valid during one next_action() call


func _init(b: CqbBattle) -> void:
	battle = b


func _ai() -> Dictionary:
	return battle.rules["ai"]


func state_of(u: CqbUnit) -> String:
	if u.surrendered:
		return SURRENDER
	if u.turret:
		return COMBAT if not visible_foes(u).is_empty() else IDLE   # R24: never patrols or walks
	if not u.alerted:
		return IDLE if u.patrol.is_empty() else PATROL
	if u.ai_profile == "target":
		return FLEE
	if not visible_foes(u).is_empty():
		return COMBAT
	return ALERT


## Plays the whole enemy side: each enemy (unit order) acts until it has nothing useful left, then end_turn.
## -> [{"action": Dictionary, "result": Dictionary}, ...] in the order applied.
func take_enemy_turn() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle.over or battle.side_to_act != CqbUnit.Side.ENEMY:
		return out
	var cap: int = int(_ai()["max_actions_per_unit"])
	for u: CqbUnit in battle.units:
		if u.side != CqbUnit.Side.ENEMY:
			continue
		for i: int in cap:
			if battle.over or not u.can_act():
				break
			var a: Dictionary = next_action(u.id)
			if a.is_empty():
				break
			var r: Dictionary = battle.apply(a)
			out.append({"action": a, "result": r})
			if not r["ok"]:
				break
	if not battle.over:
		var e: Dictionary = CqbAction.end_turn()
		out.append({"action": e, "result": battle.apply(e)})
	return out


## The next action for one enemy, or {} when it is done for this turn. Read-only.
func next_action(unit_id: String) -> Dictionary:
	var u: CqbUnit = battle.unit(unit_id)
	if u == null or u.side != CqbUnit.Side.ENEMY or not u.can_act() or (u.ap <= 0 and u.move_left <= 0):
		return {}
	_seen.clear()
	if u.turret:
		return _turret(u)
	match state_of(u):
		FLEE:
			return _flee(u)
		COMBAT:
			return _combat(u)
		ALERT:
			return _investigate(u)
		PATROL:
			return _patrol(u)
	return {}


## Living crew `u` can detect: conscious first, then nearest, then setup order.
func visible_foes(u: CqbUnit) -> Array[CqbUnit]:
	if _seen.has(u.id):
		return _seen[u.id]
	var out: Array[CqbUnit] = []
	for m: CqbUnit in battle.units:
		if m.side == CqbUnit.Side.PLAYER and not m.dead and battle.can_detect(u.id, m.id):
			out.append(m)
	var order: Dictionary = {}
	for i: int in battle.units.size():
		order[battle.units[i].id] = i
	out.sort_custom(func(a: CqbUnit, b: CqbUnit) -> bool:
		if a.downed != b.downed:
			return not a.downed
		var da: int = CqbVision.distance(u.cell, a.cell)
		var db: int = CqbVision.distance(u.cell, b.cell)
		if da != db:
			return da < db
		return int(order[a.id]) < int(order[b.id]))
	_seen[u.id] = out
	return out


func _mem_of(u: CqbUnit) -> Dictionary:
	if not _mem.has(u.id):
		_mem[u.id] = {"patrol_index": 0, "investigated": Vector2i(-1, -1)}
	return _mem[u.id]


## R24: a turret reloads when empty, turns toward the foe it hits best (free), then fires; it never
## moves. Idle with nobody in sight.
func _turret(u: CqbUnit) -> Dictionary:
	if u.ammo <= 0:
		return CqbAction.reload_weapon(u.id) if u.ap >= int(battle.rules["action_costs"]["reload"]) else {}
	var shot: Dictionary = _best_shot(u, visible_foes(u))
	if shot.is_empty():
		return {}
	var t: CqbUnit = battle.unit(str(shot["target"]))
	if u.facing != CqbTurret.facing_toward(u.cell, t.cell):
		return CqbAction.face(u.id, t.cell)
	return CqbAction.shoot(u.id, t.id)


func _combat(u: CqbUnit) -> Dictionary:
	if u.ammo <= 0:
		return CqbAction.reload_weapon(u.id) if u.ap >= int(battle.rules["action_costs"]["reload"]) else {}
	var foes: Array[CqbUnit] = visible_foes(u)
	var shot: Dictionary = _best_shot(u, foes)
	if not shot.is_empty() and int(shot["pct"]) >= int(_ai()["min_hit_pct"][u.ai_profile]):
		return CqbAction.shoot(u.id, str(shot["target"]))
	var mv: Dictionary = best_position(u, foes[0])
	if not mv.is_empty():
		return mv
	if not shot.is_empty():
		return CqbAction.shoot(u.id, str(shot["target"]))
	return walk(battle, u, route(battle, u, foes[0].cell))


## Highest hit % among legal shots (ties: foe order) -> {"target", "pct"} or {}.
func _best_shot(u: CqbUnit, foes: Array[CqbUnit]) -> Dictionary:
	var best: Dictionary = {}
	for f: CqbUnit in foes:
		var p: Dictionary = battle.preview_shot(u.id, f.id)
		if p["ok"] and (best.is_empty() or int(p["pct"]) > int(best["pct"])):
			best = {"target": f.id, "pct": int(p["pct"])}
	return best


## Move to the reachable cell with the best score if it beats staying put. Keeps the AP for one shot when it can.
## `profile` "" = the unit's own ai_profile (the sim bot passes "cautious" for crew).
@warning_ignore("integer_division")
func best_position(u: CqbUnit, foe: CqbUnit, profile: String = "") -> Dictionary:
	var prof: String = u.ai_profile if profile == "" else profile
	var w: Dictionary = battle.weapon_def(u)
	var shoot_ap: int = int(w["ap_cost"])
	var budget: int = u.ap - shoot_ap if u.ap > shoot_ap else u.ap
	var max_cells: int = u.move_left + budget * battle.cells_per_ap(u)
	if max_cells <= 0:
		return {}
	var reach: Dictionary = CqbPathfinder.reachable(battle.grid, u.cell, max_cells, battle.occupied_cells(u))
	var cells: Array = reach.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return CqbGrid.cell_less(a, b))
	var best: Vector2i = u.cell
	var best_s: int = score_cell(u, u.cell, foe, w, prof)
	for c: Vector2i in cells:
		var s: int = score_cell(u, c, foe, w, prof)
		if s > best_s:
			best = c
			best_s = s
	if best == u.cell:
		return {}
	return CqbAction.move(u.id, best)


## Integer position score against one foe: line of fire, low cover (seen from the foe), distance from the weapon's
## optimal range.
func score_cell(u: CqbUnit, c: Vector2i, foe: CqbUnit, w: Dictionary, profile: String = "") -> int:
	var ai: Dictionary = _ai()
	var d: int = CqbVision.distance(c, foe.cell)
	var s: int = 0
	if d <= int(w["max_range"]) and CqbVision.can_see(battle.grid, c, foe.cell, battle.vision_range(u)):
		s += int(ai["score_line_of_fire"])
	if CqbCombat.in_low_cover(battle.grid, foe.cell, c):
		s += int(ai["score_cover"][u.ai_profile if profile == "" else profile])
	s -= absi(d - int(w["optimal_range"])) * int(ai["score_per_cell_off_range"])
	return s


func _investigate(u: CqbUnit) -> Dictionary:
	var m: Dictionary = _mem_of(u)
	var goal: Vector2i = u.alert_cell
	if goal.x >= 0 and m["investigated"] != goal and CqbVision.distance(u.cell, goal) > 1:
		var a: Dictionary = walk(battle, u, route(battle, u, goal))
		if not a.is_empty():
			return a
	m["investigated"] = goal
	return _patrol(u)


## Patrol at an unhurried pace: at most ai.patrol_ap_per_turn AP per turn on walking the points.
func _patrol(u: CqbUnit) -> Dictionary:
	if u.patrol.is_empty():
		return {}
	var left: int = int(_ai()["patrol_ap_per_turn"]) - (battle.turn_ap(u) - u.ap)
	if left <= 0 and u.move_left <= 0:
		return {}
	var m: Dictionary = _mem_of(u)
	for i: int in u.patrol.size():
		var goal: Vector2i = u.patrol[int(m["patrol_index"]) % u.patrol.size()]
		if goal != u.cell:
			var a: Dictionary = walk(battle, u, route(battle, u, goal), maxi(0, left))
			if not a.is_empty():
				return a
		m["patrol_index"] = int(m["patrol_index"]) + 1
	return {}


func _flee(u: CqbUnit) -> Dictionary:
	var best: Array[Vector2i] = []
	for e: Vector2i in battle.exit_cells():
		var p: Array[Vector2i] = route(battle, u, e)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	var a: Dictionary = walk(battle, u, best)
	if not a.is_empty():
		return a
	var shot: Dictionary = _best_shot(u, visible_foes(u))
	if not shot.is_empty() and int(shot["pct"]) >= int(_ai()["min_hit_pct"][u.ai_profile]):
		return CqbAction.shoot(u.id, str(shot["target"]))
	return {}


## Shortest path for `u` to `goal`, other units blocking, planned as if closed (not stuck) doors were open:
## walk() opens them on the way. A goal held by a unit ends next to it. If units close every way, the path
## ignores them and walk() stops in front of the first one. Shared with the sim bot (M1-10).
static func route(b: CqbBattle, u: CqbUnit, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var a: AStarGrid2D = b.grid.route_planner()
	if u.cell == goal or not a.is_in_boundsv(goal) or a.is_point_solid(goal):
		return path
	var held: bool = false
	var marked: Array[Vector2i] = []
	for c: Vector2i in b.occupied_cells(u):
		if c == goal:
			held = true
		elif not a.is_point_solid(c):
			a.set_point_solid(c, true)
			marked.append(c)
	var ids: Array[Vector2i] = a.get_id_path(u.cell, goal)
	for c: Vector2i in marked:
		a.set_point_solid(c, false)
	if ids.is_empty() and not marked.is_empty():
		ids = a.get_id_path(u.cell, goal)   # units close every way: walk() stops in front of the first one
	for i: int in range(1, ids.size()):
		path.append(ids[i])
	if held and not path.is_empty():
		path.pop_back()
	return path


## First action along `path`: open the closed door right ahead, else move as far as AP allows
## (stopping before a closed door). `ap_limit` >= 0 caps the AP spent (the sim bot keeps AP for a shot).
## {} if nothing fits.
@warning_ignore("integer_division")
static func walk(b: CqbBattle, u: CqbUnit, path: Array[Vector2i], ap_limit: int = -1) -> Dictionary:
	if path.is_empty():
		return {}
	var ap: int = u.ap if ap_limit < 0 else mini(u.ap, ap_limit)
	var first: Vector2i = path[0]
	if b.grid.kind_at(first) == CqbGrid.Kind.DOOR and b.grid.door_state(first) == CqbGrid.DoorState.CLOSED:
		var st: Dictionary = b.stance_def(u.stance)
		var cost: int = 0 if bool(st["interact_ap_free"]) else int(b.rules["action_costs"]["door_toggle"])
		if not bool(st["allows_interact"]) or cost > ap:
			return {}
		return CqbAction.door(u.id, first, true)
	var cpa: int = b.cells_per_ap(u)
	var occupied: Array[Vector2i] = b.occupied_cells(u)
	var last: int = -1
	for i: int in path.size():
		var c: Vector2i = path[i]
		if b.grid.kind_at(c) == CqbGrid.Kind.DOOR and b.grid.door_state(c) == CqbGrid.DoorState.CLOSED:
			break
		if occupied.has(c):
			break
		var need: int = maxi(0, i + 1 - u.move_left)
		if (need + cpa - 1) / cpa > ap:
			break
		last = i
	if last < 0:
		return {}
	return CqbAction.move(u.id, path[last])
