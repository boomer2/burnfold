class_name BountyBoard
extends RefCounted
## Bounty board contract generator (proposed rules B1-B14, docs/rules/BOUNTY_BOARD.md, tuning: TBD).
## Pure and stateless: the same (career seed, stop, license) always gives the same board, and it never
## touches the shared Rng autoload (each board uses its own SeededRng "contracts" stream), so other
## streams and the golden sim are unaffected. Integer math only for credits.

const DATA_PATH: String = "res://data/bounty_board.json"
const SEED_STEP: int = 7919   # B2: board seed = career seed + stop x SEED_STEP
const STREAM: String = "contracts"
const OUTCOME_KEYS: Dictionary = {"captured": "capture", "killed": "kill"}


static func load_data() -> Dictionary:
	var f: FileAccess = FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("BountyBoard: missing %s" % DATA_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}


static func _rng(career_seed: int, stop: int) -> SeededRng:
	return SeededRng.new(career_seed + stop * SEED_STEP)


## Weighted pick over a {key: weight} dictionary with an optional allowed-key filter.
static func _weighted(r: SeededRng, weights: Dictionary, allowed: Array = []) -> String:
	var keys: Array[String] = []
	var total: int = 0
	for k: Variant in weights.keys():
		if not allowed.is_empty() and not (str(k) in allowed):
			continue
		keys.append(str(k))
		total += int(weights[k])
	keys.sort()
	if keys.is_empty() or total <= 0:
		return keys[0] if not keys.is_empty() else ""
	var roll: int = r.int_range(STREAM, 0, total - 1)
	for k: String in keys:
		roll -= int(weights[k])
		if roll < 0:
			return k
	return keys[keys.size() - 1]


## B3: highest tier on offer = the license tier plus `tiers_above_license` (data), capped at S.
static func license_for(successes: int) -> String:
	var lic: String = "C"
	for step: Dictionary in ContractSim.LICENSE_STEPS:
		if successes >= int(step["successes"]):
			lic = str(step["license"])
	return lic


static func offered_tiers(license: String, doc: Dictionary) -> Array[String]:
	var order: Array[String] = ContractSim.TIER_ORDER
	var top: int = mini(order.size() - 1, maxi(0, order.find(license)) + int(doc["board"]["tiers_above_license"]))
	var out: Array[String] = []
	for i: int in top + 1:
		out.append(order[i])
	return out


## The system the ship is docked at for this stop (B2: first draw of the board's stream).
static func stop_system(career_seed: int, stop: int, doc: Dictionary = {}) -> Dictionary:
	var d: Dictionary = doc if not doc.is_empty() else load_data()
	var systems: Array = d["systems"]
	var r: SeededRng = _rng(career_seed, stop)
	return (systems[r.int_range(STREAM, 0, systems.size() - 1)] as Dictionary).duplicate()


## One stop's board: 2-4 contracts (B1). Draw order is fixed (documented in the rules file):
## stop system, count, face order, then per contract: target variant, tier, terms, base, system, issuer, seed.
static func generate(reg: DataRegistry, career_seed: int, stop: int, license: String = "C", doc: Dictionary = {}) -> Array[Dictionary]:
	var d: Dictionary = doc if not doc.is_empty() else load_data()
	var board: Dictionary = d["board"]
	var r: SeededRng = _rng(career_seed, stop)
	var systems: Array = (d["systems"] as Array).duplicate()
	r.int_range(STREAM, 0, systems.size() - 1)                           # draw 1: the stop system (see stop_system)
	var count: int = int(_weighted(r, board["count_weights"]))          # draw 2
	var faces: Array[int] = [0, 1, 2]                                    # draw 3..4: Fisher-Yates over the three wanted faces
	for i: int in range(faces.size() - 1, 0, -1):
		var j: int = r.int_range(STREAM, 0, i)
		var t: int = faces[i]
		faces[i] = faces[j]
		faces[j] = t
	var tiers: Array[String] = offered_tiers(license, d)
	var tier_doc: Dictionary = {}
	for t: Dictionary in reg.get_doc("contracts")["tiers"]:
		tier_doc[str(t["tier"])] = t
	var notoriety: Dictionary = {}
	for iss: Dictionary in reg.get_doc("contracts")["issuers"]:
		notoriety[str(iss["faction"])] = int(iss.get("notoriety_change_on_success", 0))
	var step: int = maxi(1, int(board["reward_round_cr"]))
	var out: Array[Dictionary] = []
	var variants: Array[int] = []
	for i: int in count:
		var face_n: int = faces[i % faces.size()]
		var variant: int = 1 - variants[0] if i >= faces.size() else r.int_range(STREAM, 0, 1)   # B4: a 4th contract is the other target of the first face
		variants.append(variant)
		var target: Dictionary = _target(d, "wanted_%d" % face_n, variant)
		var tier: String = _weighted(r, board["tier_weights"], tiers)
		var terms: String = _weighted(r, board["terms_weights"])
		var span: Array = tier_doc[tier]["base_reward_cr"]
		var base: int = int(roundf(float(r.int_range(STREAM, int(span[0]), int(span[1]))) / float(step))) * step
		var sys_i: int = r.int_range(STREAM, 0, systems.size() - 1)
		var system: Dictionary = systems[sys_i]
		systems.remove_at(sys_i)   # B5: each contract on a board names a different system
		var issuer: String = str((board["issuers"] as Array)[r.int_range(STREAM, 0, (board["issuers"] as Array).size() - 1)])
		var c: Dictionary = {
			"id": "bc_%d_%d" % [stop, i], "stop": stop, "target_id": str(target["id"]), "face": str(target["face"]),
			"name_key": str(target["name_key"]), "alias_key": str(target["alias_key"]), "crimes": (target["crimes"] as Array).duplicate(),
			"system": str(system["id"]), "system_key": str(system["name_key"]), "tier": tier, "terms": terms,
			"base_cr": base, "issuer": issuer, "notoriety_on_success": int(notoriety.get(issuer, 0)),
			"encounter_seed": r.int_range(STREAM, 1, 0x7FFFFFFF),
		}
		c["reward_max"] = reward_max(reg, c)
		out.append(c)
	return out


static func _target(doc: Dictionary, face: String, variant: int) -> Dictionary:
	for t: Dictionary in doc["targets"]:
		if str(t["face"]) == face and int(t["variant"]) == variant:
			return t
	return (doc["targets"] as Array)[0]


## B6: pay = base x the terms' outcome multiplier (integer percent). Captured uses "capture", killed "kill".
@warning_ignore("integer_division")
static func payout_for(reg: DataRegistry, c: Dictionary, outcome: String) -> Dictionary:
	var terms: Dictionary = reg.contract(str(c["terms"]))
	var key: String = str(OUTCOME_KEYS.get(outcome, ""))
	if key == "":
		return {"payout": 0, "breach": false, "success": false, "notoriety": 0}
	var mult: float = float((terms["outcome_multipliers"] as Dictionary).get(key, 0.0))
	var breach: bool = key == "kill" and str(terms.get("on_kill", "ok")) == "contract_breach"
	var pay: int = int(c["base_cr"]) * int(roundf(mult * 100.0)) / 100
	if breach or mult <= 0.0:
		return {"payout": 0, "breach": breach, "success": false,
				"notoriety": int(terms.get("notoriety_on_breach", 0)) if breach else 0}
	return {"payout": pay, "breach": false, "success": true, "notoriety": int(c["notoriety_on_success"])}


## Best payout the terms allow (what the board shows as "up to").
static func reward_max(reg: DataRegistry, c: Dictionary) -> int:
	return maxi(int(payout_for(reg, c, "captured")["payout"]), int(payout_for(reg, c, "killed")["payout"]))
