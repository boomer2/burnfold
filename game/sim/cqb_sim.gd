class_name CqbSim
extends RefCounted
## M1-10 CQB bot sim: CqbBot (crew) vs CqbAi (enemies) on data cqb_rules.bot_sim settings.
## Battle i of a run plays squad size (i % 4) + 1 and threat tier (i / 4) % tiers, so every size x tier cell
## gets a near-equal share. Enemy budget = tier base_budget x squad.threat_budget_pct[size] / 100; enemies are
## bought at random (setup stream) until nothing fits, plus the bounty target, plus the elite extra at
## squad.elite_extra_at_size. Report numbers are integers only (M0-13).

const SETUP_SALT: int = 0x5DEECE66D   # setup RNG seed = battle seed ^ salt, independent of the battle's own rng
const OUTCOMES: Array[String] = ["captured", "killed", "escaped", "wiped", "extracted", "captain_dead", "timeout"]

var reg: DataRegistry
var rules: Dictionary
var cfg: Dictionary


## R1/R22: play with per-part HP on (tests only; the sim report and golden hash use the data flag, off).
var part_hp: bool = false


func _init(registry: DataRegistry) -> void:
	reg = registry
	rules = reg.cqb_rules()
	cfg = rules["bot_sim"]


static func battle_seed(base_seed: int, index: int) -> int:
	return base_seed * 1000003 + index


func tiers() -> Array:
	return cfg["threat_tiers"]


@warning_ignore("integer_division")
func budget(size: int, tier_index: int) -> int:
	var pct: int = int(rules["squad"]["threat_budget_pct"][str(size)])
	return int(tiers()[tier_index]["base_budget"]) * pct / 100


func squad(size: int) -> Array:
	var out: Array = [{"id": "cap", "species": "human", "weapon": str(cfg["captain_weapon"]), "captain": true}]
	var weapons: Array = cfg["crew_weapons"]
	for i: int in size - 1:
		out.append({"id": "crew%d" % (i + 1), "species": "human", "weapon": str(weapons[i % weapons.size()])})
	return out


## Enemy list for the battle setup option "enemies" (see CqbBattle._enemy_override).
func enemies(size: int, tier_index: int, seed_value: int) -> Array:
	var rng: SeededRng = SeededRng.new(seed_value ^ SETUP_SALT)
	var map: Dictionary = reg.cqb_map(str(cfg["map"]))
	var grid: CqbGrid = CqbGrid.from_map(map, rules)
	var player_rooms: Dictionary = {}
	for c: Vector2i in grid.spawns["player"]:
		player_rooms[grid.room_of(c)] = true
	var free: Array[Vector2i] = []
	for c: Vector2i in grid.walkable_cells():
		if grid.kind_at(c) == CqbGrid.Kind.FLOOR and grid.room_of(c) != "" and not player_rooms.has(grid.room_of(c)):
			free.append(c)
	var types: Array[String] = []
	var target_type: String = ""
	for id: String in reg.ids("cqb_enemies"):
		var e: Dictionary = reg.cqb_enemy(id)
		if not bool(e.get("mvp", false)):
			continue
		if bool(e["is_target"]):
			if target_type == "":
				target_type = str(e["id"])
		else:
			types.append(str(e["id"]))
	var picks: Array[String] = [target_type]
	var left: int = budget(size, tier_index)
	while true:
		var fits: Array[String] = []
		for t: String in types:
			if int(reg.cqb_enemy(t)["threat_cost"]) <= left:
				fits.append(t)
		if fits.is_empty():
			break
		var t2: String = fits[rng.int_range("cqb", 0, fits.size() - 1)]
		picks.append(t2)
		left -= int(reg.cqb_enemy(t2)["threat_cost"])
	if size >= int(rules["squad"]["elite_extra_at_size"]):
		picks.append(str(cfg["elite_extra_enemy"]))
	var turrets: Dictionary = rules.get("turrets", {})
	if bool(turrets.get("enabled", false)) and size >= int(turrets.get("min_squad_size", 3)):
		for i: int in int(turrets.get("per_battle", 1)):   # T2: bought last, so the other picks keep their RNG draws
			picks.append("turret_sentry")
	var out: Array = []
	for t3: String in picks:
		if free.is_empty():
			break
		var c: Vector2i = free.pop_at(rng.int_range("cqb", 0, free.size() - 1))
		var patrol: Array = []
		if not bool(reg.cqb_enemy(t3)["is_target"]) and str(reg.cqb_enemy(t3).get("kind", "")) != "turret":
			var room: String = grid.room_of(c)
			var same: Array[Vector2i] = []
			for f: Vector2i in free:
				if grid.room_of(f) == room:
					same.append(f)
			for i: int in mini(int(cfg["patrol_points_per_enemy"]), same.size()):
				var pc: Vector2i = same.pop_at(rng.int_range("cqb", 0, same.size() - 1))
				patrol.append([pc.x, pc.y])
		out.append({"enemy": t3, "cell": [c.x, c.y], "patrol": patrol})
	return out


## Plays one battle to the end or bot_sim.max_turns. -> {"outcome", "turns", "ship_seconds", "captain_alive",
## "crew_dead", "enemies"} (ints and strings only).
func play(size: int, tier_index: int, seed_value: int) -> Dictionary:
	var opts: Dictionary = {"contract": str(cfg["contract"]), "enemies": enemies(size, tier_index, seed_value)}
	if part_hp:
		opts["part_hp"] = true   # T2 flag-on sanity runs; the default report keeps M1 rules
	var b: CqbBattle = CqbBattle.create(reg, str(cfg["map"]), seed_value, squad(size), opts)
	var bot: CqbBot = CqbBot.new(b)
	var ai: CqbAi = CqbAi.new(b)
	var max_turns: int = int(cfg["max_turns"])
	while not b.over and b.turn <= max_turns:
		bot.take_player_turn()
		ai.take_enemy_turn()
	var r: Dictionary = b.result_dict()
	var crew_dead: int = 0
	for u: CqbUnit in b.units_of(CqbUnit.Side.PLAYER):
		crew_dead += 1 if u.dead else 0
	var turret_spawned: int = 0
	var turret_killed: int = 0
	for e: CqbUnit in b.units_of(CqbUnit.Side.ENEMY):
		if e.turret:
			turret_spawned += 1
			turret_killed += 1 if e.dead else 0
	return {
		"outcome": str(r["outcome"]) if b.over else "timeout",
		"turns": mini(b.turn, max_turns),
		"ship_seconds": int(r["ship_seconds"]),
		"captain_alive": 1 if bool(r["captain_alive"]) else 0,
		"crew_dead": crew_dead,
		"enemies": b.units_of(CqbUnit.Side.ENEMY).size(),
		"turret_spawned": turret_spawned,
		"turret_killed": turret_killed,
	}


## `matches` battles from `base_seed`. -> the "cqb" section of the sim report.
@warning_ignore("integer_division")
func run(base_seed: int, matches: int) -> Dictionary:
	var n_tiers: int = tiers().size()
	var cells: Array = []
	for size: int in range(1, 5):
		for ti: int in n_tiers:
			cells.append({"size": size, "tier": str(tiers()[ti]["id"]), "budget": budget(size, ti), "_rows": []})
	for i: int in matches:
		var size: int = i % 4 + 1
		var ti: int = (i / 4) % n_tiers
		cells[(size - 1) * n_tiers + ti]["_rows"].append(play(size, ti, battle_seed(base_seed, i)))
	var out_cells: Array = []
	var by_size: Array = []
	var size_rows: Dictionary = {}
	for c: Dictionary in cells:
		var rows: Array = c["_rows"]
		var s: Dictionary = _stats(rows)
		s["size"] = c["size"]
		s["tier"] = c["tier"]
		s["budget"] = c["budget"]
		out_cells.append(s)
		if not size_rows.has(c["size"]):
			size_rows[c["size"]] = []
		(size_rows[c["size"]] as Array).append_array(rows)
	for size: int in range(1, 5):
		var s2: Dictionary = _stats(size_rows.get(size, []))
		s2["size"] = size
		by_size.append(s2)
	return {
		"matches": matches, "map": str(cfg["map"]), "contract": str(cfg["contract"]), "max_turns": int(cfg["max_turns"]),
		"cells": out_cells, "by_size": by_size, "balance_check": balance_check(out_cells, by_size),
	}


## GDD ch.11: squads of 1-4 should survive within 10 %p of each other. Shown only, never a failure.
func balance_check(cells: Array, by_size: Array) -> Dictionary:
	var limit: int = int(cfg["balance_gap_limit_permille"])
	var per_tier: Array = []
	for t: Dictionary in tiers():
		var lo: int = 1000
		var hi: int = 0
		for c: Dictionary in cells:
			if c["tier"] == t["id"] and int(c["battles"]) > 0:
				lo = mini(lo, int(c["captain_survival_permille"]))
				hi = maxi(hi, int(c["captain_survival_permille"]))
		per_tier.append({"tier": str(t["id"]), "gap_permille": maxi(0, hi - lo)})
	var lo2: int = 1000
	var hi2: int = 0
	for s: Dictionary in by_size:
		if int(s["battles"]) > 0:
			lo2 = mini(lo2, int(s["captain_survival_permille"]))
			hi2 = maxi(hi2, int(s["captain_survival_permille"]))
	var gap: int = maxi(0, hi2 - lo2)
	return {"limit_permille": limit, "overall_gap_permille": gap, "status": "within" if gap <= limit else "over",
		"per_tier": per_tier, "note": "display only (not a failure condition)"}


@warning_ignore("integer_division")
func _stats(rows: Array) -> Dictionary:
	var outcomes: Dictionary = {}
	for o: String in OUTCOMES:
		outcomes[o] = 0
	var turns: Array[int] = []
	var secs: int = 0
	var alive: int = 0
	var dead: int = 0
	var enemies_total: int = 0
	for r: Dictionary in rows:
		outcomes[r["outcome"]] = int(outcomes[r["outcome"]]) + 1
		turns.append(int(r["turns"]))
		secs += int(r["ship_seconds"])
		alive += int(r["captain_alive"])
		dead += int(r["crew_dead"])
		enemies_total += int(r["enemies"])
	var n: int = rows.size()
	var dist: Dictionary = ContractSim._distribution(turns)
	return {
		"battles": n,
		"captain_survival_permille": alive * 1000 / n if n > 0 else 0,
		"success_permille": (int(outcomes["captured"]) + int(outcomes["killed"])) * 1000 / n if n > 0 else 0,
		"capture_permille": int(outcomes["captured"]) * 1000 / n if n > 0 else 0,
		"outcomes": outcomes,
		"turns_mean": int(dist["mean"]), "turns_p90": int(dist["p90"]),
		"ship_seconds_mean": secs / n if n > 0 else 0,
		"crew_dead": dead,
		"enemies_mean_x10": enemies_total * 10 / n if n > 0 else 0,
	}
