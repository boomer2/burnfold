class_name CqbPartHp
extends RefCounted
## Per-part HP (rules R1-R14, docs/rules/CQB_PART_HP_IMPLANTS.md). Behind cqb_rules.part_hp.enabled
## (default false; a battle setup "part_hp": true/false overrides it). With the flag off nothing here runs
## and M1 rules stay byte-identical (golden summary_hash).
## Phase 1: no aimed shot (R6) and no lasting injuries (R13): part HP lives only inside one battle.

const PARTS: Array[String] = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]
const VITAL: Array[String] = ["head", "torso"]
const ARMS: Array[String] = ["left_arm", "right_arm"]
const LEGS: Array[String] = ["left_leg", "right_leg"]


## R1: data flag, overridden by setup["part_hp"] when present.
static func enabled(rules: Dictionary, setup: Dictionary) -> bool:
	if setup.has("part_hp"):
		return bool(setup["part_hp"])
	return bool((rules.get("part_hp", {}) as Dictionary).get("enabled", false))


## R2: ceil(max_hp x share_pct / 100) + implant bonus, at least 1.
static func part_max(ph: Dictionary, max_hp: int, part: String, bonus: int = 0) -> int:
	var share: int = int((ph["share_pct"] as Dictionary).get(part, 100))
	return maxi(1, ceili(float(max_hp * share) / 100.0) + bonus)


## R3: unit HP lost for `dmg` on `part`: ceil(dmg x pool_pct / 100), at least 1 when dmg > 0.
static func pool_loss(ph: Dictionary, part: String, dmg: int) -> int:
	if dmg <= 0:
		return 0
	var pct: int = int((ph["pool_pct"] as Dictionary).get(part, 100))
	return maxi(1, ceili(float(dmg * pct) / 100.0))


## R4: "ok" (above wounded_pct), "wounded" (1..wounded_pct %), "disabled" (0).
static func state(ph: Dictionary, hp: int, max_hp: int) -> String:
	if hp <= 0:
		return "disabled"
	if hp * 100 <= max_hp * int(ph["wounded_pct"]):
		return "wounded"
	return "ok"


static func disabled_count(part_hp: Dictionary, parts: Array[String]) -> int:
	var n: int = 0
	for p: String in parts:
		if int(part_hp.get(p, 1)) <= 0:
			n += 1
	return n


## R12: the part first aid heals: lowest HP ratio among parts that are hurt but not disabled ("" = none).
static func heal_target(part_hp: Dictionary, part_max_d: Dictionary) -> String:
	var best: String = ""
	var best_num: int = 0
	var best_den: int = 1
	for p: String in PARTS:
		var hp: int = int(part_hp.get(p, 0))
		var mx: int = int(part_max_d.get(p, 0))
		if hp <= 0 or hp >= mx:
			continue
		if best == "" or hp * best_den < best_num * mx:
			best = p
			best_num = hp
			best_den = mx
	return best
