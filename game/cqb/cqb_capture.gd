class_name CqbCapture
extends RefCounted
## CQB capture maths (M1-07): knock-out threshold, surrender and escape chances. Integer percent only (T3).
## CqbBattle applies the results; this file only computes them from data (cqb_rules.capture).


## HP at or below which a unit counts as badly hurt: max_hp x hp_threshold_pct / 100 (integer).
@warning_ignore("integer_division")
static func threshold_hp(max_hp: int, capture: Dictionary) -> int:
	return max_hp * int(capture["hp_threshold_pct"]) / 100


## Nonlethal damage knocks a unit out once HP - stun drops to the threshold (25% of max HP).
static func knocked_out(hp: int, stun: int, max_hp: int, capture: Dictionary) -> bool:
	return hp - stun <= threshold_hp(max_hp, capture)


## Surrender chance at the start of the enemy turn: base + low-HP bonus + per adjacent conscious crew member.
## -> {"pct", "parts": [[key, value], ...]} (keys are for the debug log; the screen uses the outcome only).
static func surrender_chance(hp: int, max_hp: int, adjacent_crew: int, capture: Dictionary) -> Dictionary:
	var parts: Array = [["base", int(capture["surrender_base_pct"])]]
	if hp <= threshold_hp(max_hp, capture):
		parts.append(["low_hp", int(capture["surrender_low_hp_bonus_pct"])])
	if adjacent_crew > 0:
		parts.append(["surrounded", adjacent_crew * int(capture["surrender_per_adjacent_pct"])])
	var total: int = 0
	for p: Array in parts:
		total += int(p[1])
	return {"pct": clampi(total, 0, 100), "parts": parts}


## Capture-only contracts warn before a lethal shot at a target at or below capture_only_warning_hp_pct.
static func warning(hp: int, max_hp: int, capture: Dictionary) -> bool:
	return hp * 100 <= max_hp * int(capture["capture_only_warning_hp_pct"])
