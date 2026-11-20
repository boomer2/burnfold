class_name CqbBot
extends RefCounted
## Simple player-side policy for the CQB bot sim (M1-10). Like the enemy AI it only builds CqbAction
## dictionaries and hands them to apply() (T2); no randomness of its own. Per unit, first match wins:
##   1. escorting the target -> walk it to the nearest exit (arriving = captured)
##   2. a downed crew mate and kits left -> the nearest free crew member goes there and gives first aid
##   3. the target knocked out / surrendered / left restrained -> the nearest free crew member restrains it
##   4. a visible threat and a shot >= bot.min_shot_pct -> shoot (reload when empty). The stun captain prefers
##      the target; lethal weapons leave the target alone unless it is within bot.lethal_on_target_within_exit_cells
##      of an exit (about to escape)
##   5. untreated injuries on itself or an adjacent mate with no threat in sight -> first aid
##   6. retreat: from bot.give_up_turn the crew head for the exit and the captain extracts there
##   7. position: with a threat in sight and no good shot, crew move to the best cover / line-of-fire cell
##      (enemy AI scoring, bot.position_profile) or close in keeping AP for a shot; the captain (squads) holds.
##      Without threats: crew walk to the target (the contract gives its position); the captain follows the
##      nearest crew member (bot.captain_follow_cells) until it sees the target itself
## Tuning (data cqb_rules.bot_sim.bot) is TBD.

var battle: CqbBattle
var cfg: Dictionary
var _pos: CqbAi   # borrows the enemy AI's position scoring (cautious profile)
var _threats: Dictionary = {}   # unit id -> threats(), valid during one next_action() call


func _init(b: CqbBattle) -> void:
	battle = b
	cfg = b.rules["bot_sim"]["bot"]
	_pos = CqbAi.new(b)


## Plays the whole player side, then end_turn. -> [{"action", "result"}, ...]
func take_player_turn() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle.over or battle.side_to_act != CqbUnit.Side.PLAYER:
		return out
	var cap: int = int(cfg["max_actions_per_unit"])
	var order: Array[CqbUnit] = []
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.PLAYER and not u.captain:
			order.append(u)
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.PLAYER and u.captain:
			order.append(u)   # the captain moves last and stays behind the crew
	for u: CqbUnit in order:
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


func next_action(unit_id: String) -> Dictionary:
	var u: CqbUnit = battle.unit(unit_id)
	if u == null or u.side != CqbUnit.Side.PLAYER or not u.can_act() or (u.ap <= 0 and u.move_left <= 0):
		return {}
	_threats.clear()
	for step: Callable in [_escort, _rescue, _restrain, _fight, _patch_up, _retreat, _approach]:
		var a: Dictionary = step.call(u)
		if not a.is_empty():
			return a
	return {}


func target_unit() -> CqbUnit:
	for e: CqbUnit in battle.units:
		if e.side == CqbUnit.Side.ENEMY and e.target:
			return e
	return null


## Enemies worth shooting that `u` can detect: still able to act.
func threats(u: CqbUnit) -> Array[CqbUnit]:
	if _threats.has(u.id):
		return _threats[u.id]
	var out: Array[CqbUnit] = []
	for e: CqbUnit in battle.units:
		if e.side == CqbUnit.Side.ENEMY and e.can_act() and battle.can_detect(u.id, e.id):
			out.append(e)
	out.sort_custom(func(a: CqbUnit, b: CqbUnit) -> bool:
		var da: int = CqbVision.distance(u.cell, a.cell)
		var db: int = CqbVision.distance(u.cell, b.cell)
		return da < db if da != db else CqbGrid.cell_less(a.cell, b.cell))
	_threats[u.id] = out
	return out


## True if `u` is the closest free (can act, not escorting) crew member to `cell` (ties: setup order).
func _closest_helper(u: CqbUnit, cell: Vector2i) -> bool:
	var best: CqbUnit = null
	for m: CqbUnit in battle.units:
		if m.side != CqbUnit.Side.PLAYER or not m.can_act() or m.escorting != "":
			continue
		if best == null or CqbVision.distance(m.cell, cell) < CqbVision.distance(best.cell, cell):
			best = m
	return best == u


func _nearest_exit_path(u: CqbUnit) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for x: Vector2i in battle.exit_cells():
		var p: Array[Vector2i] = CqbAi.route(battle, u, x)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	return best


func _escort(u: CqbUnit) -> Dictionary:
	if u.escorting == "":
		return {}
	return CqbAi.walk(battle, u, _nearest_exit_path(u))


func _rescue(u: CqbUnit) -> Dictionary:
	if battle.first_aid_kits <= 0 or u.escorting != "":
		return {}
	for m: CqbUnit in battle.units:
		if m.side != CqbUnit.Side.PLAYER or not m.downed or m.dead or not _closest_helper(u, m.cell):
			continue
		if CqbVision.distance(u.cell, m.cell) <= 1:
			if u.ap >= int(battle.rules["action_costs"]["first_aid"]):
				return CqbAction.first_aid(u.id, m.id)
			return {}
		return CqbAi.walk(battle, u, CqbAi.route(battle, u, m.cell))
	return {}


func _restrain(u: CqbUnit) -> Dictionary:
	var t: CqbUnit = target_unit()
	if t == null or t.dead or u.escorting != "":
		return {}
	var subdued: bool = (t.knocked_out or t.surrendered) and not t.restrained
	var dropped: bool = t.restrained and t.escorted_by == ""
	if not (subdued or dropped) or not _closest_helper(u, t.cell):
		return {}
	if CqbVision.distance(u.cell, t.cell) == 1:
		var cost: int = int(battle.rules["capture"]["restrain_ap"]) if subdued else int(battle.rules["action_costs"]["interact"])
		return CqbAction.restrain(u.id, t.id) if u.ap >= cost else {}
	return CqbAi.walk(battle, u, CqbAi.route(battle, u, t.cell))


func _fight(u: CqbUnit) -> Dictionary:
	if u.escorting != "":
		return {}
	if u.ammo <= 0:
		return CqbAction.reload_weapon(u.id) if u.ap >= int(battle.rules["action_costs"]["reload"]) else {}
	var foes: Array[CqbUnit] = threats(u)
	if foes.is_empty():
		return {}
	var w: Dictionary = battle.weapon_def(u)
	var best: String = ""
	var best_pct: int = int(cfg["min_shot_pct"]) - 1
	for f: CqbUnit in foes:
		if f.target and not _may_shoot_target(u, f, w):
			continue
		var p: Dictionary = battle.preview_shot(u.id, f.id)
		if not p["ok"]:
			continue
		var pct: int = int(p["pct"])
		if f.target and bool(w["nonlethal"]):
			pct += 100   # the stun captain goes for the target first
		if pct > best_pct:
			best = f.id
			best_pct = pct
	return {} if best == "" else CqbAction.shoot(u.id, best)


func _may_shoot_target(u: CqbUnit, t: CqbUnit, w: Dictionary) -> bool:
	if bool(w["nonlethal"]) or battle.contract == "kill_only":
		return true
	if battle.contract == "capture_only":
		return false
	for x: Vector2i in battle.exit_cells():
		if CqbVision.distance(t.cell, x) <= int(cfg["lethal_on_target_within_exit_cells"]):
			return true
	return false


func _patch_up(u: CqbUnit) -> Dictionary:
	if battle.first_aid_kits <= 0 or not threats(u).is_empty() or u.ap < int(battle.rules["action_costs"]["first_aid"]):
		return {}
	for m: CqbUnit in battle.units:
		if m.side == CqbUnit.Side.PLAYER and not m.dead and CqbVision.distance(u.cell, m.cell) <= 1 \
				and CqbInjuries.has_untreated(m.injuries):
			return CqbAction.first_aid(u.id, m.id)
	return {}


## From bot.give_up_turn on, the crew walk back to the exit; the captain extracts from it (left_behind lists
## anyone more than 1 cell away). Shooting and rescues still come first.
func _retreat(u: CqbUnit) -> Dictionary:
	if battle.turn < int(cfg["give_up_turn"]) or u.escorting != "":
		return {}
	if battle.grid.is_exit(u.cell):
		return CqbAction.extract(u.id) if u.captain else {}
	return CqbAi.walk(battle, u, _nearest_exit_path(u))


func _approach(u: CqbUnit) -> Dictionary:
	if u.escorting != "":
		return {}
	var foes: Array[CqbUnit] = threats(u)
	var t: CqbUnit = target_unit()
	var solo: bool = _nearest_crew(u) == null
	if not foes.is_empty():
		if u.captain and not solo:
			return {}   # the crew handles threats; the captain holds back
		var mv: Dictionary = _pos.best_position(u, foes[0], str(cfg["position_profile"]))
		if not mv.is_empty():
			return mv
		var keep: int = u.ap - int(battle.weapon_def(u)["ap_cost"])
		return CqbAi.walk(battle, u, CqbAi.route(battle, u, foes[0].cell), keep if keep > 0 else -1)
	if t == null or t.dead or t.restrained:
		return {}
	if u.captain and not solo and not battle.can_detect(u.id, t.id):
		var lead: CqbUnit = _nearest_crew(u)
		if lead != null and CqbVision.distance(u.cell, lead.cell) > int(cfg["captain_follow_cells"]):
			return CqbAi.walk(battle, u, CqbAi.route(battle, u, lead.cell))
		return {}
	return CqbAi.walk(battle, u, CqbAi.route(battle, u, t.cell))


func _nearest_crew(u: CqbUnit) -> CqbUnit:
	var best: CqbUnit = null
	for m: CqbUnit in battle.units:
		if m == u or m.side != CqbUnit.Side.PLAYER or not m.can_act():
			continue
		if best == null or CqbVision.distance(u.cell, m.cell) < CqbVision.distance(u.cell, best.cell):
			best = m
	return best
