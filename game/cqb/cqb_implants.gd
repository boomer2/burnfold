class_name CqbImplants
extends RefCounted
## Implants (rules R15-R20): four slots (head, torso, arms, legs), one implant each, a strain cap per
## species, shop prices, crate loot and immunosuppressant upkeep. Data: cqb_rules.implants.
## Effects only apply in battle when part_hp is enabled (R1). Hard-SF medical/industrial mods, no magic.
## No looting implants from bodies (Q6). Career/shop screens do not exist yet: these are the hooks.

const LOOT_STREAM: String = "loot"


static func defs(rules: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for it: Dictionary in (rules.get("implants", {}) as Dictionary).get("items", []):
		out[str(it["id"])] = it
	return out


static func implant_def(rules: Dictionary, id: String) -> Dictionary:
	return defs(rules).get(id, {})


static func slots(rules: Dictionary) -> Array:
	return (rules.get("implants", {}) as Dictionary).get("slots", [])


## An empty loadout: {"head": "", "torso": "", "arms": "", "legs": ""}.
static func empty_loadout(rules: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for s: Variant in slots(rules):
		out[str(s)] = ""
	return out


## R16: strain cap for a species (default when not listed).
static func strain_cap(rules: Dictionary, species: String) -> int:
	var caps: Dictionary = (rules.get("implants", {}) as Dictionary).get("strain_cap", {})
	return int(caps.get(species, caps.get("default", 0)))


static func strain(rules: Dictionary, loadout: Dictionary) -> int:
	var total: int = 0
	for s: String in loadout:
		var id: String = str(loadout[s])
		if id != "":
			total += int(implant_def(rules, id).get("strain", 0))
	return total


## "" when the loadout is legal, else a reason: unknown_slot, unknown_implant, wrong_slot, over_strain.
static func check_loadout(rules: Dictionary, species: String, loadout: Dictionary) -> String:
	var known: Array = slots(rules)
	for s: String in loadout:
		var id: String = str(loadout[s])
		if not known.has(s):
			return "unknown_slot"
		if id == "":
			continue
		var d: Dictionary = implant_def(rules, id)
		if d.is_empty():
			return "unknown_implant"
		if str(d["slot"]) != s:
			return "wrong_slot"
	if strain(rules, loadout) > strain_cap(rules, species):
		return "over_strain"
	return ""


## Install check for one implant into its own slot (replacing what is there).
static func can_install(rules: Dictionary, species: String, loadout: Dictionary, id: String) -> String:
	var d: Dictionary = implant_def(rules, id)
	if d.is_empty():
		return "unknown_implant"
	var next: Dictionary = loadout.duplicate()
	next[str(d["slot"])] = id
	return check_loadout(rules, species, next)


## R19 shop hooks (credits).
static func price_cr(rules: Dictionary, id: String) -> int:
	return int(rules["implants"]["price_cr_per_strain"]) * int(implant_def(rules, id).get("strain", 0))


static func install_cost_cr(rules: Dictionary) -> int:
	return int(rules["implants"]["install_cost_cr"])


static func remove_cost_cr(rules: Dictionary) -> int:
	return int(rules["implants"]["remove_cost_cr"])


## R19 upkeep: credits per contract settlement = upkeep_cr_per_strain x total strain.
static func upkeep_cr(rules: Dictionary, loadout: Dictionary) -> int:
	return int(rules["implants"]["upkeep_cr_per_strain"]) * strain(rules, loadout)


## R19: unpaid upkeep -> one installed implant is rejected (switched off for the next battle).
## Returns the slot that goes off ("" when nothing is installed). Uses the "loot" stream.
static func reject_slot(rng: SeededRng, loadout: Dictionary) -> String:
	var used: Array[String] = []
	for s: String in loadout:
		if str(loadout[s]) != "":
			used.append(s)
	if used.is_empty():
		return ""
	used.sort()
	return used[rng.int_range(LOOT_STREAM, 0, used.size() - 1)]


## R19 loot hook: one supply crate rolls crate_loot_pct; on success a non-candidate implant id, else "".
static func roll_crate(rng: SeededRng, rules: Dictionary) -> String:
	if rng.int_range(LOOT_STREAM, 1, 100) > int(rules["implants"]["crate_loot_pct"]):
		return ""
	var pool: Array[String] = shop_ids(rules)
	return pool[rng.int_range(LOOT_STREAM, 0, pool.size() - 1)] if not pool.is_empty() else ""


## R19 shop hook: implants a clinic or black market can stock (candidates excluded), data order.
static func shop_ids(rules: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for it: Dictionary in (rules.get("implants", {}) as Dictionary).get("items", []):
		if not bool(it.get("candidate", false)):
			out.append(str(it["id"]))
	return out


## Summed battle effects of an active loadout for a unit of `species`.
## -> {vision_cells, accuracy_pct, glare_accuracy_pct, sprint_accuracy_pct, bleed_per_turn, downed_turns,
##     detect_pct: int, part_hp_bonus: {part: int}, two_handed_one_arm, ignore_one_leg: bool}
static func effects(rules: Dictionary, loadout: Dictionary, species: String) -> Dictionary:
	var out: Dictionary = {"vision_cells": 0, "accuracy_pct": 0, "glare_accuracy_pct": 0, "sprint_accuracy_pct": 0,
			"bleed_per_turn": 0, "downed_turns": 0, "detect_pct": 0, "part_hp_bonus": {},
			"two_handed_one_arm": false, "ignore_one_leg": false}
	for s: String in loadout:
		var d: Dictionary = implant_def(rules, str(loadout[s]))
		if d.is_empty():
			continue
		var e: Dictionary = d.get("effects", {})
		var exempt: bool = (e.get("drawback_species_exempt", []) as Array).has(species)
		for k: String in ["vision_cells", "glare_accuracy_pct", "sprint_accuracy_pct", "bleed_per_turn",
				"downed_turns", "detect_pct"]:
			out[k] = int(out[k]) + int(e.get(k, 0))
		var acc: int = int(e.get("accuracy_pct", 0))
		if not (exempt and acc < 0):
			out["accuracy_pct"] = int(out["accuracy_pct"]) + acc
		for p: String in (e.get("part_hp_bonus", {}) as Dictionary):
			out["part_hp_bonus"][p] = int(out["part_hp_bonus"].get(p, 0)) + int(e["part_hp_bonus"][p])
		for k2: String in ["two_handed_one_arm", "ignore_one_leg"]:
			out[k2] = bool(out[k2]) or bool(e.get(k2, false))
	return out
