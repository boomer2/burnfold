class_name CqbBattle
extends RefCounted
## CQB battle state and turn flow (M1-03).
## Rule T2: every state change goes through apply(action) -> Dictionary. A refused action changes nothing and
## returns {"ok": false, "reason": <CqbAction.R_*>}. Accepted actions are appended to action_log, so
## replay(registry, setup, action_log) rebuilds the same state_dict().
## Turn order (GDD ch. 11): every player unit (any order) -> every enemy -> turn_ended (one CQB turn = ship time
## from data, 2 s). Stances change only before a unit acts in its turn (GDD ch. 9).

signal turn_ended(turn: int, ship_seconds: float)

var rules: Dictionary = {}
var grid: CqbGrid
var rng: SeededRng
var time: GameTime
var setup: Dictionary = {}          # {"map", "seed", "squad"}: everything replay() needs besides the log
var units: Array[CqbUnit] = []       # player crew first (setup order), then enemies (map spawn order)
var turn: int = 1
var side_to_act: int = CqbUnit.Side.PLAYER
var over: bool = false              # true once `result` is set
var action_log: Array[Dictionary] = []
var field_command_uses_left: int = 0
## "" while running, then one of OUTCOMES (M1-06/M1-07). result_dict() is the battle report.
var result: String = ""
var contract: String = "dead_or_alive"   # contracts.json id; capture_only turns on the lethal-shot warning
var flags: Dictionary = {"direct_arrest": false}
var first_aid_kits: int = 0          # shared by the player's squad (data downed.first_aid_kits_per_squad)
var blackout: bool = false          # power out: vision drops to vision.blackout_range_cells (M3 links it to the ship)
## R1: per-part HP and implant effects (cqb_rules.part_hp.enabled, setup "part_hp" overrides). Off = M1 rules.
var part_hp_on: bool = false
var turrets_on: bool = false      # R22: CqbTurret.enabled(rules, setup)

const OUTCOMES: Array[String] = ["captured", "killed", "escaped", "wiped", "extracted", "captain_dead"]
const CONTRACTS: Array[String] = ["capture_only", "dead_or_alive", "kill_only"]

var _by_id: Dictionary = {}          # id -> CqbUnit
var _weapons: Dictionary = {}        # cqb_weapons id -> definition (only the ones in this battle)
var _reg: DataRegistry
var _stances: Dictionary = {}        # stance id -> stance dictionary from cqb_rules
var _field_command_turn: int = -1
var _squad_size: int = 0


## Builds a battle from data. squad: Array of {"id", "species", "weapon", "captain"(optional)} for the
## player's crew, placed on the map's player spawns in order. Returns null and push_errors on bad input.
## options: {"contract": contracts id (default dead_or_alive)}.
static func create(reg: DataRegistry, map_id: String, seed_value: int, squad: Array, options: Dictionary = {}) -> CqbBattle:
	var b: CqbBattle = CqbBattle.new()
	var setup_value: Dictionary = {"map": map_id, "seed": seed_value, "squad": squad.duplicate(true)}
	for k: String in options:
		setup_value[k] = options[k]
	var err: String = b._setup(reg, setup_value)
	if err != "":
		push_error("CqbBattle: " + err)
		return null
	return b


## Rebuilds a battle from its setup and replays an action log. Returns null if any logged action is refused.
static func replay(reg: DataRegistry, setup_value: Dictionary, log: Array) -> CqbBattle:
	var opts: Dictionary = setup_value.duplicate(true)
	for k: String in ["map", "seed", "squad"]:
		opts.erase(k)
	var b: CqbBattle = create(reg, str(setup_value.get("map", "")), int(setup_value.get("seed", 0)),
			setup_value.get("squad", []) as Array, opts)
	if b == null:
		return null
	for i: int in log.size():
		var res: Dictionary = b.apply(log[i] as Dictionary)
		if not res["ok"]:
			push_error("CqbBattle: replay: action %d refused: %s" % [i, res["reason"]])
			return null
	return b


func _reg_weapon(id: String) -> Dictionary:
	return _reg.cqb_weapon(id)


func _setup(reg: DataRegistry, setup_value: Dictionary) -> String:
	_reg = reg
	setup = setup_value
	rules = reg.cqb_rules()
	var map: Dictionary = reg.cqb_map(str(setup["map"]))
	if map.is_empty():
		return "unknown map '%s'" % setup["map"]
	grid = CqbGrid.from_map(map, rules)
	if grid == null:
		return "map '%s' did not load" % setup["map"]
	rng = SeededRng.new(int(setup["seed"]))
	part_hp_on = CqbPartHp.enabled(rules, setup)
	turrets_on = CqbTurret.enabled(rules, setup)
	contract = str(setup.get("contract", "dead_or_alive"))
	if not CONTRACTS.has(contract):
		return "unknown contract '%s'" % contract
	time = GameTime.new()
	if not time.configure(rules):
		return "time rules missing"
	for s: Dictionary in rules["stances"]["items"]:
		_stances[str(s["id"])] = s
	var squad_rules: Dictionary = rules["squad"]
	var squad: Array = setup["squad"]
	var player_spawns: Array[Vector2i] = grid.spawns["player"]
	if squad.size() < int(squad_rules["min_size"]) or squad.size() > int(squad_rules["max_size"]):
		return "squad size %d outside %d..%d" % [squad.size(), squad_rules["min_size"], squad_rules["max_size"]]
	if squad.size() > player_spawns.size():
		return "squad size %d > %d player spawns" % [squad.size(), player_spawns.size()]
	_squad_size = squad.size()
	for i: int in squad.size():
		var m: Dictionary = squad[i]
		var u: CqbUnit = CqbUnit.new()
		u.id = str(m.get("id", ""))
		u.side = CqbUnit.Side.PLAYER
		u.species = str(m.get("species", "human"))
		u.weapon = str(m.get("weapon", ""))
		u.captain = bool(m.get("captain", false))
		if not reg.has_item("crew_species", u.species):
			return "squad[%d]: unknown species '%s'" % [i, u.species]
		if not reg.has_item("cqb_weapons", u.weapon):
			return "squad[%d]: unknown weapon '%s'" % [i, u.weapon]
		for t: Variant in m.get("traits", []):
			if not reg.has_item("crew_traits", str(t)):
				return "squad[%d]: unknown trait '%s'" % [i, t]
			u.traits.append(str(t))
			u.accuracy_trait_pct += int((reg.crew_trait(str(t)).get("effects", {}) as Dictionary).get("cqb_accuracy_pct", 0))
		var mods: Dictionary = reg.species(u.species).get("modifiers", {})
		u.max_hp = int(rules["unit"]["base_hp"]) + int(mods.get("max_hp", 0))
		u.cell = player_spawns[i]
		var err_i: String = _setup_implants(u, m.get("implants", {}), m.get("implants_off", []))
		if err_i != "":
			return "squad[%d]: %s" % [i, err_i]
		var err: String = _add_unit(u, mods)
		if err != "":
			return "squad[%d]: %s" % [i, err]
	var counts: Dictionary = {}
	var foes: Array = grid.spawns["enemies"]
	if setup.has("enemies"):
		var err_e: String = _enemy_override(setup["enemies"])
		if err_e != "":
			return err_e
		foes = _override_spawns(setup["enemies"])
	for e: Dictionary in foes:
		if str(e.get("requires", "")) == "turrets" and not turrets_on:
			continue   # R22: a turret spawn waits for the switch
		var etype: String = str(e["enemy"])
		var def: Dictionary = reg.cqb_enemy(etype)
		if def.is_empty():
			return "unknown enemy '%s'" % etype
		var u: CqbUnit = CqbUnit.new()
		var n: int = int(counts.get(etype, 0))
		counts[etype] = n + 1
		u.id = "%s_%d" % [etype, n]
		u.side = CqbUnit.Side.ENEMY
		u.enemy_type = etype
		u.species = str(def["species"])
		u.weapon = str(def["weapon"])
		u.target = bool(def["is_target"])
		u.max_hp = int(def["max_hp"])
		u.cell = e["cell"]
		u.ai_profile = str(def["ai_profile"])
		u.patrol = (e["patrol"] as Array[Vector2i]).duplicate()
		if str(def.get("kind", "")) == "turret":   # R21: stationary, always on watch
			u.turret = true
			u.alerted = true
			u.facing = posmod(int(e.get("facing", CqbTurret.DEFAULT_FACING)), CqbTurret.DIRS)
		var eload: Dictionary = {}
		for iid: Variant in def.get("implants", []):   # R20: optional, empty in phase 1 data
			eload[str(CqbImplants.implant_def(rules, str(iid)).get("slot", ""))] = str(iid)
		var err_ei: String = _setup_implants(u, eload, [])
		if err_ei != "":
			return "enemy '%s': %s" % [etype, err_ei]
		var err: String = _add_unit(u, reg.species(u.species).get("modifiers", {}))
		if err != "":
			return err
	field_command_uses_left = int(squad_rules["captain_field_command"]["uses_per_battle"])
	first_aid_kits = int(rules["downed"]["first_aid_kits_per_squad"])
	_begin_side(CqbUnit.Side.PLAYER)
	return ""


## Checks setup "enemies" (sim and test scenarios replace the map's enemy spawns):
## [{"enemy": id, "cell": [x, y], "patrol": [[x, y], ...]}]. Cells must be walkable and free.
func _enemy_override(list: Variant) -> String:
	if not list is Array:
		return "enemies must be an array"
	var used: Dictionary = {}
	for u: CqbUnit in units:
		used[u.cell] = true
	for i: int in (list as Array).size():
		var e: Variant = list[i]
		if not e is Dictionary or not _is_cell(e.get("cell")):
			return "enemies[%d]: needs enemy and cell" % i
		var c: Vector2i = CqbAction.cell(e["cell"])
		if not grid.is_walkable(c) or used.has(c):
			return "enemies[%d]: cell %s not walkable or taken" % [i, c]
		used[c] = true
		for pc: Variant in e.get("patrol", []):
			if not _is_cell(pc) or not grid.is_walkable(CqbAction.cell(pc)):
				return "enemies[%d]: bad patrol cell" % i
	return ""


func _override_spawns(list: Array) -> Array:
	var out: Array = []
	for e: Dictionary in list:
		var patrol: Array[Vector2i] = []
		for pc: Variant in e.get("patrol", []):
			patrol.append(CqbAction.cell(pc))
		out.append({"enemy": str(e.get("enemy", "")), "cell": CqbAction.cell(e["cell"]), "patrol": patrol,
				"facing": int(e.get("facing", CqbTurret.DEFAULT_FACING)), "requires": str(e.get("requires", ""))})
	return out


func _add_unit(u: CqbUnit, mods: Dictionary) -> String:
	if u.id == "" or _by_id.has(u.id):
		return "unit id '%s' empty or used twice" % u.id
	if not _weapons.has(u.weapon):
		_weapons[u.weapon] = _reg_weapon(u.weapon)
	u.ammo = int(_weapons[u.weapon]["mag"])
	u.hp = u.max_hp
	u.stance = str(rules["stances"]["default"])
	u.move_cells_per_ap_delta = int(mods.get("move_cells_per_ap_delta", 0))
	u.injury_ignores_left = int(mods.get("first_part_injury_ignored_per_battle", 0))
	if part_hp_on:
		var ph: Dictionary = rules["part_hp"]
		u.implant_fx = CqbImplants.effects(rules, u.implants, u.species)
		var bonus: Dictionary = u.implant_fx["part_hp_bonus"]
		for p: String in CqbPartHp.PARTS:
			u.part_max[p] = CqbPartHp.part_max(ph, u.max_hp, p, int(bonus.get(p, 0)))
		u.part_hp = u.part_max.duplicate()
	units.append(u)
	_by_id[u.id] = u
	return ""


## R15/R16: checks and stores a unit's implant loadout (slot -> id). Slots in `off` were rejected (R19 upkeep)
## and stay empty this battle. Without implant data (frozen fixtures) an empty loadout is fine.
func _setup_implants(u: CqbUnit, loadout: Variant, off: Variant) -> String:
	if not loadout is Dictionary:
		return "implants must be a dictionary"
	if (loadout as Dictionary).is_empty():
		return ""
	if not rules.has("implants"):
		return "no implant data"
	var lo: Dictionary = CqbImplants.empty_loadout(rules)
	for s: Variant in loadout:
		lo[str(s)] = str(loadout[s])
	var why: String = CqbImplants.check_loadout(rules, u.species, lo)
	if why != "":
		return "implants: " + why
	for s2: Variant in (off as Array if off is Array else []):
		if lo.has(str(s2)):
			lo[str(s2)] = ""
	u.implants = lo
	return ""


func unit(id: String) -> CqbUnit:
	return _by_id.get(id) as CqbUnit


func units_of(side: int) -> Array[CqbUnit]:
	var out: Array[CqbUnit] = []
	for u: CqbUnit in units:
		if u.side == side:
			out.append(u)
	return out


func squad_size() -> int:
	return _squad_size


func is_solo() -> bool:
	return _squad_size == 1


func stance_def(stance_id: String) -> Dictionary:
	return _stances.get(stance_id, {})


## AP a unit gets at the start of this turn in its current stance, with solo focus and field command.
func turn_ap(u: CqbUnit) -> int:
	if u.turret:
		return int(rules["turrets"]["ap_per_turn"])   # R23
	var ap: int = maxi(1, int(stance_def(u.stance)["ap_per_turn"]) + int(injury_effects(u)["max_ap"]))
	if u.side != CqbUnit.Side.PLAYER:
		return ap
	var sq: Dictionary = rules["squad"]
	var focus: Dictionary = sq["solo_focus"]
	if is_solo() and turn % int(focus["every_turns"]) == 0:
		ap += int(focus["bonus_ap"])
	if _field_command_turn == turn:
		ap += int(sq["captain_field_command"]["bonus_ap"])
	return ap


## Cells one AP buys: stance cells_per_ap + species delta (Turgan -1) + leg fractures (-1 each), never below 1.
func cells_per_ap(u: CqbUnit) -> int:
	if part_hp_on and bool(injury_effects(u).get("crawl", false)):
		return int(rules["part_hp"]["crawl_cells_per_ap"])   # R10: both legs disabled
	return maxi(1, int(stance_def(u.stance)["cells_per_ap"]) + u.move_cells_per_ap_delta
			+ int(injury_effects(u)["cells_per_ap"]))


## Cells taken by other living units (downed and restrained bodies still block).
func occupied_cells(except: CqbUnit = null) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for u: CqbUnit in units:
		if u != except and not u.dead:
			out.append(u.cell)
	return out


## Shared by the screen, the enemy AI and the sim bot. Does not change state.
## -> {"ok", "reason", "path": Array[Vector2i], "cells", "ap_cost"}
@warning_ignore("integer_division")
func preview_move(unit_id: String, to: Vector2i) -> Dictionary:
	var res: Dictionary = {"ok": false, "reason": "", "path": [] as Array[Vector2i], "cells": 0, "ap_cost": 0}
	var u: CqbUnit = unit(unit_id)
	if u == null:
		res["reason"] = CqbAction.R_NO_UNIT
		return res
	if not u.can_act():
		res["reason"] = CqbAction.R_CANNOT_ACT
		return res
	var path: Array[Vector2i] = CqbPathfinder.find_path(grid, u.cell, to, occupied_cells(u))
	if path.is_empty():
		res["reason"] = CqbAction.R_NO_PATH
		return res
	var cpa: int = cells_per_ap(u)
	var need: int = maxi(0, path.size() - u.move_left)
	res["path"] = path
	res["cells"] = path.size()
	res["ap_cost"] = (need + cpa - 1) / cpa
	if int(res["ap_cost"]) > u.ap:
		res["reason"] = CqbAction.R_NOT_ENOUGH_AP
		return res
	res["ok"] = true
	return res


## The single entry point for state changes (T2).
func apply(action: Dictionary) -> Dictionary:
	var res: Dictionary = _apply(action)
	if res["ok"]:
		action_log.append(action.duplicate(true))
	return res


func _refuse(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "ap_spent": 0}


func _apply(a: Dictionary) -> Dictionary:
	if over:
		return _refuse(CqbAction.R_BATTLE_OVER)
	var kind: String = str(a.get("kind", ""))
	if not CqbAction.KINDS.has(kind):
		return _refuse(CqbAction.R_UNKNOWN_KIND)
	if kind == CqbAction.END_TURN:
		return _end_side()
	var u: CqbUnit = unit(str(a.get("unit", "")))
	if u == null:
		return _refuse(CqbAction.R_NO_UNIT)
	if u.side != side_to_act:
		return _refuse(CqbAction.R_NOT_YOUR_TURN)
	if not u.can_act():
		return _refuse(CqbAction.R_CANNOT_ACT)
	match kind:
		CqbAction.FACE:
			if not u.turret:
				return _refuse(CqbAction.R_NOT_A_TURRET)
			if not _is_cell(a.get("cell")):
				return _refuse(CqbAction.R_UNKNOWN_KIND)
			u.facing = CqbTurret.facing_toward(u.cell, CqbAction.cell(a["cell"]))
			return {"ok": true, "reason": "", "ap_spent": 0}
		CqbAction.STANCE:
			if u.turret:
				return _refuse(CqbAction.R_IMMOBILE)
			return _do_stance(u, str(a.get("stance", "")))
		CqbAction.MOVE:
			if u.turret:
				return _refuse(CqbAction.R_IMMOBILE)
			if not _is_cell(a.get("to")):
				return _refuse(CqbAction.R_UNKNOWN_KIND)
			return _do_move(u, CqbAction.cell(a["to"]))
		CqbAction.DOOR:
			if not _is_cell(a.get("cell")) or typeof(a.get("open")) != TYPE_BOOL:
				return _refuse(CqbAction.R_UNKNOWN_KIND)
			return _do_door(u, CqbAction.cell(a["cell"]), bool(a["open"]))
		CqbAction.WAIT:
			u.ap = 0
			u.acted_this_turn = true
			return {"ok": true, "reason": "", "ap_spent": 0}
		CqbAction.FIELD_COMMAND:
			return _do_field_command(u)
		CqbAction.SHOOT:
			return _do_shoot(u, str(a.get("target", "")))
		CqbAction.RELOAD:
			return _do_reload(u)
		CqbAction.FIRST_AID:
			return _do_first_aid(u, str(a.get("target", "")))
		CqbAction.RESTRAIN:
			return _do_restrain(u, str(a.get("target", "")))
		CqbAction.EXTRACT:
			return _do_extract(u)
	return _refuse(CqbAction.R_UNKNOWN_KIND)


static func _is_cell(v: Variant) -> bool:
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2:
		return false
	for x: Variant in v as Array:
		if typeof(x) != TYPE_INT and typeof(x) != TYPE_FLOAT:
			return false
	return true


func _do_stance(u: CqbUnit, stance_id: String) -> Dictionary:
	if not _stances.has(stance_id):
		return _refuse(CqbAction.R_UNKNOWN_STANCE)
	if bool(rules["stances"]["change_only_at_turn_start"]) and u.acted_this_turn:
		return _refuse(CqbAction.R_STANCE_LOCKED)
	if stance_id == u.stance:
		return _refuse(CqbAction.R_SAME_STANCE)
	if not stance_allowed(u, stance_id):
		return _refuse(CqbAction.R_LEG_INJURED)
	u.stance = stance_id
	u.ap = turn_ap(u)
	u.move_left = 0
	return {"ok": true, "reason": "", "ap_spent": 0}


func _do_move(u: CqbUnit, to: Vector2i) -> Dictionary:
	var p: Dictionary = preview_move(u.id, to)
	if not p["ok"]:
		return _refuse(str(p["reason"]))
	var cost: int = int(p["ap_cost"])
	var from: Vector2i = u.cell
	u.move_left = u.move_left + cost * cells_per_ap(u) - int(p["cells"])
	u.ap -= cost
	u.cell = to
	u.acted_this_turn = true
	var res: Dictionary = {"ok": true, "reason": "", "ap_spent": cost, "path": p["path"]}
	_follow_escort(u, from, p["path"] as Array[Vector2i])
	_check_exit(u)
	return res


func _do_door(u: CqbUnit, at: Vector2i, open: bool) -> Dictionary:
	if grid.kind_at(at) != CqbGrid.Kind.DOOR:
		return _refuse(CqbAction.R_NOT_A_DOOR)
	var d: Vector2i = (at - u.cell).abs()
	if maxi(d.x, d.y) != 1:
		return _refuse(CqbAction.R_NOT_ADJACENT)
	var st: Dictionary = stance_def(u.stance)
	if not bool(st["allows_interact"]):
		return _refuse(CqbAction.R_STANCE_FORBIDS)
	if grid.is_door_stuck(at):
		return _refuse(CqbAction.R_DOOR_STUCK)
	var want: int = CqbGrid.DoorState.OPEN if open else CqbGrid.DoorState.CLOSED
	if grid.door_state(at) == want:
		return _refuse(CqbAction.R_DOOR_UNCHANGED)
	if not open and occupied_cells().has(at):
		return _refuse(CqbAction.R_DOOR_OCCUPIED)
	var cost: int = 0 if bool(st["interact_ap_free"]) else int(rules["action_costs"]["door_toggle"])
	if cost > u.ap:
		return _refuse(CqbAction.R_NOT_ENOUGH_AP)
	grid.set_door_open(at, open)
	u.ap -= cost
	u.acted_this_turn = true
	return {"ok": true, "reason": "", "ap_spent": cost, "alerted": _emit_noise(at, "door")}


func _do_field_command(u: CqbUnit) -> Dictionary:
	var fc: Dictionary = rules["squad"]["captain_field_command"]
	if not u.captain:
		return _refuse(CqbAction.R_NOT_CAPTAIN)
	if _squad_size < int(fc["min_squad_size"]):
		return _refuse(CqbAction.R_SQUAD_TOO_SMALL)
	if field_command_uses_left <= 0:
		return _refuse(CqbAction.R_NO_USES_LEFT)
	field_command_uses_left -= 1
	_field_command_turn = turn
	for m: CqbUnit in units_of(CqbUnit.Side.PLAYER):
		if m.can_act():
			m.ap += int(fc["bonus_ap"])
	return {"ok": true, "reason": "", "ap_spent": 0}


func _end_side() -> Dictionary:
	var res: Dictionary = {"ok": true, "reason": "", "ap_spent": 0, "bled": {},
			"downed_units": [] as Array[String], "dead_units": [] as Array[String]}
	if side_to_act == CqbUnit.Side.PLAYER:
		_begin_side(CqbUnit.Side.ENEMY, res)
		return res
	var secs: float = time.step_cqb_turn()
	var ended: int = turn
	_count_down_downed(ended, res)
	_check_wiped()
	turn += 1
	_begin_side(CqbUnit.Side.PLAYER, res)
	res["turn_ended"] = ended
	res["ship_seconds"] = secs
	turn_ended.emit(ended, secs)
	return res


## Start of a side's turn: bleeding first (M1-06), then stance checks and fresh AP.
func _begin_side(side: int, res: Dictionary = {}) -> void:
	side_to_act = side
	for u: CqbUnit in units:
		if u.side != side or u.dead or u.downed:
			continue
		var bleed: int = int(injury_effects(u)["bleed_per_turn"])
		if bleed > 0 and not over:
			u.hp = maxi(0, u.hp - bleed)
			if res.has("bled"):
				res["bled"][u.id] = bleed
			if u.hp == 0:
				_on_zero_hp(u, res)
	if side == CqbUnit.Side.ENEMY and not over:
		_spot_checks(res)
		_capture_checks(res)
	for u: CqbUnit in units:
		u.acted_this_turn = false
		u.move_left = 0
		if u.side == side and u.can_act() and not stance_allowed(u, u.stance):
			u.stance = str(rules["stances"]["default"])
		u.ap = turn_ap(u) if u.side == side and u.can_act() else 0


## End of a full turn: downed units that went down before this turn lose one turn; at 0 they die.
## Down in turn T -> alive through turns T+1 and T+2, dead at the end of T+2 unless treated (confirmed 2 turns).
func _count_down_downed(ended: int, res: Dictionary) -> void:
	for u: CqbUnit in units:
		if u.downed and not u.dead and u.downed_turn < ended:
			u.downed_turns_left -= 1
			if u.downed_turns_left <= 0:
				_kill(u, res)


## --- Shooting (M1-05) ---

func weapon_def(u: CqbUnit) -> Dictionary:
	return _weapons.get(u.weapon, {})


## Accuracy change from injuries (head -10, each arm -15).
func injury_accuracy_pct(u: CqbUnit) -> int:
	return int(injury_effects(u)["accuracy_pct"])


## Read-only check + hit chance, shared by the screen (tooltip), the enemy AI and the bot.
## -> {"ok", "reason", "pct", "raw", "parts", "distance", "cover"}
func preview_shot(shooter_id: String, target_id: String) -> Dictionary:
	var res: Dictionary = {"ok": false, "reason": "", "pct": 0, "raw": 0, "parts": [], "distance": 0, "cover": false}
	var u: CqbUnit = unit(shooter_id)
	var t: CqbUnit = unit(target_id)
	if u == null:
		res["reason"] = CqbAction.R_NO_UNIT
		return res
	if not u.can_act():
		res["reason"] = CqbAction.R_CANNOT_ACT
		return res
	if t == null or t.dead or t.side == u.side:
		res["reason"] = CqbAction.R_BAD_TARGET
		return res
	var w: Dictionary = weapon_def(u)
	var d: int = CqbVision.distance(u.cell, t.cell)
	var cover: bool = CqbCombat.in_low_cover(grid, u.cell, t.cell)
	if cover and part_hp_on and bool(injury_effects(t).get("crawl", false)):
		cover = false   # R10: a crawling target gets no cover
	var hc: Dictionary = CqbCombat.hit_chance(w, d, cover, int(stance_def(u.stance)["accuracy_pct"]),
			u.accuracy_trait_pct, injury_accuracy_pct(u), rules["accuracy"])
	res.merge(hc, true)
	res["distance"] = d
	res["cover"] = cover
	res["capture_warning"] = contract == "capture_only" and t.target and not bool(w["nonlethal"]) \
			and CqbCapture.warning(t.hp, t.max_hp, rules["capture"])
	var reason: String = _shot_blocker(u, t, w, d)
	res["reason"] = reason
	res["ok"] = reason == ""
	return res


## First reason a shot cannot be taken, or "".
func _shot_blocker(u: CqbUnit, t: CqbUnit, w: Dictionary, d: int) -> String:
	if part_hp_on and bool(injury_effects(u).get("no_shoot", false)):
		return CqbAction.R_ARM_INJURED   # R9: both arms disabled, no one-hand exception (Q4)
	if bool(w["two_handed"]) and bool(injury_effects(u)["no_two_handed"]):
		return CqbAction.R_ARM_INJURED
	if u.ammo <= 0:
		return CqbAction.R_NO_AMMO
	if d > int(w["max_range"]):
		return CqbAction.R_OUT_OF_RANGE
	if not CqbVision.can_see(grid, u.cell, t.cell, vision_range(u)):
		return CqbAction.R_NO_LOS
	if int(w["ap_cost"]) > u.ap:
		return CqbAction.R_NOT_ENOUGH_AP
	return ""


func _do_shoot(u: CqbUnit, target_id: String) -> Dictionary:
	var p: Dictionary = preview_shot(u.id, target_id)
	if not p["ok"]:
		return _refuse(str(p["reason"]))
	var t: CqbUnit = unit(target_id)
	var w: Dictionary = weapon_def(u)
	var cost: int = int(w["ap_cost"])
	u.ap -= cost
	u.ammo -= 1
	u.acted_this_turn = true
	if u.turret:
		u.facing = CqbTurret.facing_toward(u.cell, t.cell)
	var r: Dictionary = CqbCombat.roll_hit(rng, int(p["pct"]))
	var res: Dictionary = {"ok": true, "reason": "", "ap_spent": cost, "pct": p["pct"], "roll": r["roll"],
			"hit": r["hit"], "part": "", "damage": 0, "nonlethal": bool(w["nonlethal"]), "dead_units": [] as Array[String]}
	if r["hit"]:
		res["part"] = CqbCombat.pick_part(rng, rules["body_parts"])
		res["damage"] = int(w["damage"])
		_apply_hit(t, res)
	if t.side == CqbUnit.Side.ENEMY and not t.dead:
		t.alerted = true
		t.alert_cell = u.cell
	res["alerted"] = _emit_noise(u.cell, "shot")
	return res


## Applies a resolved hit to the target and fills res: injury, injury_ignored, downed_units, dead_units.
## A hit on a downed unit kills it. A hit that leaves HP above 0 may injure the hit part (M1-06).
func _apply_hit(t: CqbUnit, res: Dictionary) -> void:
	var dmg: int = int(res["damage"])
	res["injury"] = {}
	res["injury_ignored"] = false
	res["downed_units"] = [] as Array[String]
	res["knocked_out"] = false
	if t.turret:
		# R25: one hull pool, no injuries, no stun; stun rounds overload its electronics for full damage.
		t.hp = maxi(0, t.hp - dmg)
		if t.hp == 0:
			_kill(t, res)
		return
	if res["nonlethal"]:
		t.stun += dmg
		if not t.knocked_out and CqbCapture.knocked_out(t.hp, t.stun, t.max_hp, rules["capture"]):
			t.knocked_out = true
			t.ap = 0
			res["knocked_out"] = true
		return
	if t.downed:
		_kill(t, res)
		return
	if part_hp_on:
		_apply_part_hit(t, res)
		return
	t.hp = maxi(0, t.hp - dmg)
	if t.hp == 0:
		_on_zero_hp(t, res)
		return
	var kind: String = CqbInjuries.roll(rng, rules["injuries"], dmg)
	if kind == "":
		return
	if t.injury_ignores_left > 0:
		t.injury_ignores_left -= 1
		res["injury_ignored"] = true
		return
	var inj: Dictionary = {"part": str(res["part"]), "type": kind, "stabilized": false}
	t.injuries.append(inj)
	res["injury"] = inj.duplicate()


## R3, R7, R8, R11: part HP and pool damage, a disabled limb fractures, otherwise one bleed roll
## (chance x wounded_bleed_chance_mult when the part is wounded or worse). Fractures only come from part HP.
func _apply_part_hit(t: CqbUnit, res: Dictionary) -> void:
	var ph: Dictionary = rules["part_hp"]
	var dmg: int = int(res["damage"])
	var part: String = str(res["part"])
	var before: int = int(t.part_hp.get(part, 0))
	var left: int = maxi(0, before - dmg)
	t.part_hp[part] = left
	res["part_hp"] = left
	res["part_max"] = int(t.part_max.get(part, 0))
	t.hp = maxi(0, t.hp - CqbPartHp.pool_loss(ph, part, dmg))
	if left == 0 and CqbPartHp.VITAL.has(part):
		t.hp = 0
	if t.hp == 0:
		_on_zero_hp(t, res)
		return
	if left == 0 and before > 0:
		var frac: Dictionary = {"part": part, "type": "fracture", "stabilized": false}
		t.injuries.append(frac)
		res["injury"] = frac.duplicate()
		res["disabled"] = true
		return
	var chance: int = CqbInjuries.chance_pct(rules["injuries"], dmg)
	if CqbPartHp.state(ph, left, int(t.part_max.get(part, 1))) != "ok":
		chance = mini(100, chance * int(ph["wounded_bleed_chance_mult"]))
	if rng.int_range(CqbInjuries.STREAM, 1, 100) > chance:
		return
	if t.injury_ignores_left > 0:
		t.injury_ignores_left -= 1
		res["injury_ignored"] = true
		return
	var inj: Dictionary = {"part": part, "type": "bleed", "stabilized": false}
	t.injuries.append(inj)
	res["injury"] = inj.duplicate()


## --- Capture, surrender, escort, outcomes (M1-07) ---

## Conscious crew members next to `u` (Chebyshev 1).
func adjacent_crew(u: CqbUnit) -> int:
	var n: int = 0
	for m: CqbUnit in units:
		if m.side == CqbUnit.Side.PLAYER and m.can_act() and CqbVision.distance(m.cell, u.cell) == 1:
			n += 1
	return n


## True if any conscious crew member can see `u` (surrender needs someone pointing a gun at it).
func crew_sees(u: CqbUnit) -> bool:
	for m: CqbUnit in units:
		if m.side == CqbUnit.Side.PLAYER and m.can_act() and CqbVision.can_see(grid, m.cell, u.cell, vision_range(m)):
			return true
	return false


## Start of the enemy side (M1-08): enemies that can detect a crew member become alerted and remember the
## nearest one's cell (distance, then setup order). Lives inside apply(end_turn) so replays match (T2).
func _spot_checks(res: Dictionary) -> void:
	for u: CqbUnit in units:
		if u.side != CqbUnit.Side.ENEMY or not u.can_act():
			continue
		var best: CqbUnit = null
		var best_d: int = 1 << 30
		for m: CqbUnit in units:
			if m.side != CqbUnit.Side.PLAYER or m.dead or not can_detect(u.id, m.id):
				continue
			var d: int = CqbVision.distance(u.cell, m.cell)
			if d < best_d:
				best = m
				best_d = d
		if best == null:
			continue
		if not u.alerted and res.has("bled"):
			res["spotted"] = (res.get("spotted", []) as Array) + [u.id]
		u.alerted = true
		u.alert_cell = best.cell


## Start of the enemy side: restrained targets left alone try to slip free, then seen targets may surrender.
func _capture_checks(res: Dictionary) -> void:
	var cap: Dictionary = rules["capture"]
	for u: CqbUnit in units:
		if u.side != CqbUnit.Side.ENEMY or u.dead or not u.restrained or u.knocked_out:
			continue
		if adjacent_crew(u) > 0:
			continue
		if rng.int_range("cqb", 1, 100) <= int(cap["escape_check_pct"]):
			u.restrained = false
			u.surrendered = false
			u.alerted = true
			_drop_escort_of(u)
			if res.has("bled"):
				res["slipped_free"] = (res.get("slipped_free", []) as Array) + [u.id]
	for u: CqbUnit in units:
		if u.side != CqbUnit.Side.ENEMY or not u.target or not u.can_act() or not u.alerted or not crew_sees(u):
			continue
		var ch: Dictionary = CqbCapture.surrender_chance(u.hp, u.max_hp, adjacent_crew(u), cap)
		if rng.int_range("cqb", 1, 100) <= int(ch["pct"]):
			u.surrendered = true
			u.ap = 0
			if res.has("bled"):
				res["surrendered"] = (res.get("surrendered", []) as Array) + [u.id]


## Restrain (capture.restrain_ap AP, adjacent, an interacting stance) a knocked-out or surrendered enemy.
## The restrainer becomes its escort. Taking over an unescorted restrained unit costs action_costs.interact.
func _do_restrain(u: CqbUnit, target_id: String) -> Dictionary:
	var t: CqbUnit = unit(target_id)
	if t == null or t.dead or t.side == u.side:
		return _refuse(CqbAction.R_BAD_TARGET)
	if CqbVision.distance(u.cell, t.cell) != 1:
		return _refuse(CqbAction.R_NOT_ADJACENT)
	if not bool(stance_def(u.stance)["allows_interact"]):
		return _refuse(CqbAction.R_STANCE_FORBIDS)
	if u.escorting != "":
		return _refuse(CqbAction.R_BUSY_ESCORTING)
	var cost: int = int(rules["capture"]["restrain_ap"])
	if t.restrained:
		if t.escorted_by != "":
			return _refuse(CqbAction.R_ALREADY_ESCORTED)
		cost = int(rules["action_costs"]["interact"])
	elif not t.knocked_out and not t.surrendered:
		return _refuse(CqbAction.R_NOT_SUBDUED)
	if cost > u.ap:
		return _refuse(CqbAction.R_NOT_ENOUGH_AP)
	u.ap -= cost
	u.acted_this_turn = true
	t.restrained = true
	t.escorted_by = u.id
	u.escorting = t.id
	if u.captain and t.target:
		flags["direct_arrest"] = true
	return {"ok": true, "reason": "", "ap_spent": cost}


## A restrained unit walks behind its escort: it takes the cell the escort passed through last
## (the escort's old cell after a one-step move). That cell is always free and next to the escort.
func _follow_escort(u: CqbUnit, from: Vector2i, path: Array[Vector2i]) -> void:
	if u.escorting == "":
		return
	var t: CqbUnit = unit(u.escorting)
	if t == null or t.dead or not t.restrained:
		return
	var dest: Vector2i = path[path.size() - 2] if path.size() >= 2 else from
	if dest != t.cell:
		t.cell = dest


func _drop_escort(u: CqbUnit) -> void:
	if u.escorting != "":
		var t: CqbUnit = unit(u.escorting)
		if t != null:
			t.escorted_by = ""
		u.escorting = ""


func _drop_escort_of(t: CqbUnit) -> void:
	if t.escorted_by != "":
		var e: CqbUnit = unit(t.escorted_by)
		if e != null:
			e.escorting = ""
		t.escorted_by = ""


## Exit rules: an escort reaching an exit with the bounty target -> captured; the target itself reaching an
## exit free -> escaped.
func _check_exit(u: CqbUnit) -> void:
	if not grid.is_exit(u.cell):
		return
	if u.side == CqbUnit.Side.PLAYER and u.escorting != "" and unit(u.escorting).target:
		_finish("captured")
	elif u.side == CqbUnit.Side.ENEMY and u.target and not u.restrained:
		_finish("escaped")


## Leave without the target: the acting unit must stand on an exit. Crew farther than 1 cell from every exit
## are left behind (listed in the report).
func _do_extract(u: CqbUnit) -> Dictionary:
	if u.side != CqbUnit.Side.PLAYER or not grid.is_exit(u.cell):
		return _refuse(CqbAction.R_NOT_AT_EXIT)
	_finish("extracted")
	return {"ok": true, "reason": "", "ap_spent": 0, "left_behind": left_behind()}


func exit_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in grid.height:
		for x: int in grid.width:
			if grid.is_exit(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func left_behind() -> Array[String]:
	var out: Array[String] = []
	var exits: Array[Vector2i] = exit_cells()
	for m: CqbUnit in units:
		if m.side != CqbUnit.Side.PLAYER or m.dead:
			continue
		var near: bool = false
		for e: Vector2i in exits:
			if CqbVision.distance(e, m.cell) <= 1:
				near = true
		if not near:
			out.append(m.id)
	return out


## Every crew member down or dead at the end of a turn -> wiped (the captain is down, not dead).
func _check_wiped() -> void:
	if over:
		return
	for m: CqbUnit in units:
		if m.side == CqbUnit.Side.PLAYER and not m.dead and not m.downed:
			return
	_finish("wiped")


func _finish(outcome: String) -> void:
	if result == "":
		result = outcome
		over = true


## Battle report (ints and strings only): outcome, turns, ship seconds, flags, casualties.
func result_dict() -> Dictionary:
	var dead: Array[String] = []
	var downed: Array[String] = []
	for m: CqbUnit in units:
		if m.dead:
			dead.append(m.id)
		elif m.downed:
			downed.append(m.id)
	var cap: CqbUnit = null
	for m: CqbUnit in units:
		if m.captain:
			cap = m
	return {
		"outcome": result, "contract": contract, "turns": turn, "ship_seconds": int(time.ship_time_sec),
		"flags": flags.duplicate(), "dead_units": dead, "downed_units": downed,
		"captain_alive": cap != null and not cap.dead,
		"left_behind": left_behind() if result == "extracted" else [] as Array[String],
	}


## --- Injuries, downed state, first aid (M1-06) ---

func injury_effects(u: CqbUnit) -> Dictionary:
	if not part_hp_on:
		return CqbInjuries.effects(u.injuries, rules["body_parts"], rules["injuries"])
	return _part_effects(u)


## R9, R10, R17, R18: injury effects with part HP on. Adds no_shoot (both arms disabled) and crawl (both legs),
## then the implant effects (vision, accuracy incl. glare and sprint drawbacks, bleed reduction).
func _part_effects(u: CqbUnit) -> Dictionary:
	var fx: Dictionary = u.implant_fx
	var injs: Array = u.injuries
	var legs: int = CqbPartHp.disabled_count(u.part_hp, CqbPartHp.LEGS)
	var arms: int = CqbPartHp.disabled_count(u.part_hp, CqbPartHp.ARMS)
	if bool(fx.get("ignore_one_leg", false)) and legs == 1:
		var bad: String = CqbPartHp.LEGS[0] if int(u.part_hp.get(CqbPartHp.LEGS[0], 1)) <= 0 else CqbPartHp.LEGS[1]
		injs = injs.filter(func(i: Dictionary) -> bool: return not (str(i["part"]) == bad and str(i["type"]) == "fracture"))
	var out: Dictionary = CqbInjuries.effects(injs, rules["body_parts"], rules["injuries"])
	out["no_shoot"] = arms >= 2
	out["crawl"] = legs >= 2
	if out["crawl"]:
		out["no_sprint"] = true
	if bool(fx.get("two_handed_one_arm", false)) and arms == 1:
		out["no_two_handed"] = false
	if fx.is_empty():
		return out
	out["vision_cells"] = int(out["vision_cells"]) + int(fx["vision_cells"])
	var acc: int = int(fx["accuracy_pct"])
	if not blackout:
		acc += int(fx["glare_accuracy_pct"])
	if u.stance == "sprint":
		acc += int(fx["sprint_accuracy_pct"])
	out["accuracy_pct"] = int(out["accuracy_pct"]) + acc
	if int(out["bleed_per_turn"]) > 0:
		out["bleed_per_turn"] = maxi(0, int(out["bleed_per_turn"]) + int(fx["bleed_per_turn"]))
	return out


## Sprint needs both legs whole.
func stance_allowed(u: CqbUnit, stance_id: String) -> bool:
	return not (stance_id == "sprint" and bool(injury_effects(u)["no_sprint"]))


## Captain and crew go down for downed.turns_before_death turns (data downed.applies_to); everyone else dies.
func can_go_down(u: CqbUnit) -> bool:
	if u.side != CqbUnit.Side.PLAYER:
		return false
	var applies: Array = rules["downed"]["applies_to"]
	return applies.has("captain" if u.captain else "crew")


func _on_zero_hp(u: CqbUnit, res: Dictionary) -> void:
	if can_go_down(u):
		u.downed = true
		u.downed_turn = turn
		u.downed_turns_left = int(rules["downed"]["turns_before_death"])
		if part_hp_on and not u.implant_fx.is_empty():
			u.downed_turns_left += int(u.implant_fx["downed_turns"])   # R18 pain_gate_shunt
		u.ap = 0
		_drop_escort(u)
		if res.has("downed_units"):
			(res["downed_units"] as Array[String]).append(u.id)
	else:
		_kill(u, res)


func _kill(u: CqbUnit, res: Dictionary) -> void:
	u.dead = true
	u.downed = false
	u.hp = 0
	u.ap = 0
	if res.has("dead_units"):
		(res["dead_units"] as Array[String]).append(u.id)
	_drop_escort(u)
	if u.captain and u.side == CqbUnit.Side.PLAYER:
		_finish("captain_dead")
	elif u.target:
		_finish("killed")


## First aid (action_costs.first_aid AP, one shared kit): adjacent or self, same side. Stabilises every injury
## (bleeding stops, fracture effects stay); a downed unit gets up with downed.revive_hp HP.
func _do_first_aid(u: CqbUnit, target_id: String) -> Dictionary:
	var t: CqbUnit = unit(target_id)
	if t == null or t.dead or t.side != u.side:
		return _refuse(CqbAction.R_BAD_TARGET)
	if CqbVision.distance(u.cell, t.cell) > 1:
		return _refuse(CqbAction.R_NOT_ADJACENT)
	if not bool(stance_def(u.stance)["allows_interact"]):
		return _refuse(CqbAction.R_STANCE_FORBIDS)
	var heal_part: String = CqbPartHp.heal_target(t.part_hp, t.part_max) if part_hp_on else ""
	if not t.downed and not CqbInjuries.has_untreated(t.injuries) and heal_part == "":
		return _refuse(CqbAction.R_NOTHING_TO_TREAT)
	if u.side != CqbUnit.Side.PLAYER or first_aid_kits <= 0:
		return _refuse(CqbAction.R_NO_KITS)
	var cost: int = int(rules["action_costs"]["first_aid"])
	if cost > u.ap:
		return _refuse(CqbAction.R_NOT_ENOUGH_AP)
	u.ap -= cost
	u.acted_this_turn = true
	first_aid_kits -= 1
	var revived: bool = t.downed
	for inj: Dictionary in t.injuries:
		inj["stabilized"] = true
	if revived:
		t.downed = false
		t.downed_turn = -1
		t.downed_turns_left = 0
		t.hp = int(rules["downed"]["revive_hp"])
		if part_hp_on:
			for vp: String in CqbPartHp.VITAL:
				t.part_hp[vp] = maxi(1, int(t.part_hp.get(vp, 0)))
	var res: Dictionary = {"ok": true, "reason": "", "ap_spent": cost, "revived": revived}
	if part_hp_on and not revived and heal_part != "":
		# R12: heal the worst hurt (not disabled) part; unit HP follows by the part's pool_pct.
		var ph: Dictionary = rules["part_hp"]
		var before: int = int(t.part_hp[heal_part])
		t.part_hp[heal_part] = mini(int(t.part_max[heal_part]), before + int(ph["first_aid_heal"]))
		var healed: int = int(t.part_hp[heal_part]) - before
		t.hp = mini(t.max_hp, t.hp + CqbPartHp.pool_loss(ph, heal_part, healed))
		res["healed_part"] = heal_part
		res["healed"] = healed
	return res


func _do_reload(u: CqbUnit) -> Dictionary:
	var mag: int = int(weapon_def(u)["mag"])
	if u.ammo >= mag:
		return _refuse(CqbAction.R_FULL_AMMO)
	var cost: int = int(rules["action_costs"]["reload"])
	if cost > u.ap:
		return _refuse(CqbAction.R_NOT_ENOUGH_AP)
	u.ap -= cost
	u.ammo = mag
	u.acted_this_turn = true
	return {"ok": true, "reason": "", "ap_spent": cost}


## --- Vision and noise (M1-04) ---

## Vision range in cells: data range (or the blackout range), never below 1.
func vision_range(u: CqbUnit) -> int:
	var v: Dictionary = rules["vision"]
	var r: int = int(v["blackout_range_cells"]) if blackout else int(v["range_cells"])
	return maxi(1, r + int(injury_effects(u)["vision_cells"]))


func has_los(a: Vector2i, b: Vector2i) -> bool:
	return CqbVision.has_los(grid, a, b)


func visible_cells(unit_id: String) -> Array[Vector2i]:
	var u: CqbUnit = unit(unit_id)
	if u == null or u.dead:
		return []
	return CqbVision.visible_cells(grid, u.cell, vision_range(u))


## Plain sight: target cell within the watcher's vision range and in line of sight.
func can_see(watcher_id: String, target_id: String) -> bool:
	var w: CqbUnit = unit(watcher_id)
	var t: CqbUnit = unit(target_id)
	if w == null or t == null or w.dead or t.dead:
		return false
	return CqbVision.can_see(grid, w.cell, t.cell, vision_range(w))


## Detection: like can_see, but the range shrinks with the target's stance (stealth detect_mult_pct 50 = half).
func can_detect(watcher_id: String, target_id: String) -> bool:
	var w: CqbUnit = unit(watcher_id)
	var t: CqbUnit = unit(target_id)
	if w == null or t == null or w.dead or t.dead:
		return false
	var mult: int = int(stance_def(t.stance)["detect_mult_pct"])
	if part_hp_on and not t.implant_fx.is_empty():
		mult += int(t.implant_fx["detect_pct"])   # R18 servo_tendon_sleeve: servo whine
	var r: int = CqbVision.detect_range(vision_range(w), mult)
	return CqbVision.can_see(grid, w.cell, t.cell, r)


## Rooms a noise of `kind` (shot, explosion, door) at `at` reaches, from data noise.<kind>_rooms.
func noise_rooms(at: Vector2i, kind: String) -> Array[String]:
	var n: Dictionary = rules["noise"]
	return CqbVision.noise_rooms(grid, at, int(n[kind + "_rooms"]), bool(n["closed_door_blocks"]))


## Read-only: ids of living, not yet alerted enemies a noise would wake (map spawn order).
func noise_targets(at: Vector2i, kind: String) -> Array[String]:
	var rooms: Array[String] = noise_rooms(at, kind)
	var out: Array[String] = []
	for u: CqbUnit in units:
		if u.side != CqbUnit.Side.ENEMY or u.dead or u.downed or u.alerted:
			continue
		var here: Array[String] = [grid.room_of(u.cell)]
		if grid.kind_at(u.cell) == CqbGrid.Kind.DOOR:
			here = grid.rooms_by_door(u.cell)
		for r: String in here:
			if rooms.has(r):
				out.append(u.id)
				break
	return out


## Called from inside apply() only (T2): wakes the enemies a noise reaches and returns their ids.
func _emit_noise(at: Vector2i, kind: String) -> Array[String]:
	var ids: Array[String] = noise_targets(at, kind)
	for id: String in ids:
		unit(id).alerted = true
		unit(id).alert_cell = at
	return ids


## Full state snapshot for replay checks and (later) saves.
func state_dict() -> Dictionary:
	var doors: Array = []
	for c: Vector2i in grid.door_cells():
		doors.append([c.x, c.y, grid.door_state(c), grid.is_door_stuck(c)])
	var us: Array = []
	for u: CqbUnit in units:
		us.append(u.to_dict())
	return {
		"map": grid.map_id, "turn": turn, "side_to_act": side_to_act, "over": over,
		"ship_time_sec": time.ship_time_sec, "cqb_turns": time.cqb_turns,
		"field_command_uses_left": field_command_uses_left, "blackout": blackout,
		"result": result, "first_aid_kits": first_aid_kits, "contract": contract, "flags": flags.duplicate(), "field_command_turn": _field_command_turn,
		"doors": doors, "units": us, "rng": rng.get_state(),
	}
