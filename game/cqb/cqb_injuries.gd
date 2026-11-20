class_name CqbInjuries
extends RefCounted
## CQB body-part injuries (M1-06). Two types (data injuries.types): bleed and fracture.
## - bleed: HP -injuries.bleed_hp_per_turn at the start of the unit's side turn until stabilised (first aid).
## - fracture: the part's effect table (body_parts[].injury). Its bleed_per_turn (torso) stops once stabilised;
##   the other effects stay for the battle (healing is out of M1 scope).
## Effects of different parts add up; the same part injured twice counts once.

const STREAM: String = "cqb"


## Aggregated effects of a unit's injuries.
## -> {vision_cells, accuracy_pct, max_ap, cells_per_ap, bleed_per_turn: int, no_two_handed, no_sprint: bool}
static func effects(injuries: Array, body_parts: Array, rules_injuries: Dictionary) -> Dictionary:
	var out: Dictionary = {"vision_cells": 0, "accuracy_pct": 0, "max_ap": 0, "cells_per_ap": 0,
			"bleed_per_turn": 0, "no_two_handed": false, "no_sprint": false}
	var table: Dictionary = {}
	for p: Dictionary in body_parts:
		table[str(p["id"])] = p.get("injury", {})
	var fractured: Dictionary = {}   # part -> stabilised (true only if every fracture there is stabilised)
	for inj: Dictionary in injuries:
		var stab: bool = bool(inj["stabilized"])
		if str(inj["type"]) == "bleed":
			if not stab:
				out["bleed_per_turn"] = int(out["bleed_per_turn"]) + int(rules_injuries["bleed_hp_per_turn"])
		elif str(inj["type"]) == "fracture":
			var part: String = str(inj["part"])
			fractured[part] = bool(fractured.get(part, true)) and stab
	for part: String in fractured:
		var e: Dictionary = table.get(part, {})
		for k: String in ["vision_cells", "accuracy_pct", "max_ap", "cells_per_ap"]:
			out[k] = int(out[k]) + int(e.get(k, 0))
		if not fractured[part]:
			out["bleed_per_turn"] = int(out["bleed_per_turn"]) + int(e.get("bleed_per_turn", 0))
		for k: String in ["no_two_handed", "no_sprint"]:
			out[k] = bool(out[k]) or bool(e.get(k, false))
	return out


## Chance of an injury from one hit: injuries.chance_pct_per_damage x damage, at most 100.
static func chance_pct(rules_injuries: Dictionary, damage: int) -> int:
	return mini(100, int(rules_injuries["chance_pct_per_damage"]) * maxi(0, damage))


## Rolls whether a hit injures and which type. "" = no injury. Uses 1 roll, plus 1 more when injured.
static func roll(rng: SeededRng, rules_injuries: Dictionary, damage: int) -> String:
	if rng.int_range(STREAM, 1, 100) > chance_pct(rules_injuries, damage):
		return ""
	var types: Array = rules_injuries["types"]
	return str(types[rng.int_range(STREAM, 0, types.size() - 1)])


static func has_untreated(injuries: Array) -> bool:
	for inj: Dictionary in injuries:
		if not bool(inj["stabilized"]):
			return true
	return false
