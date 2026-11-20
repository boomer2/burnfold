class_name CqbCombat
extends RefCounted
## CQB shooting maths (M1-05). Integer percent only (T3); every roll comes from the SeededRng "cqb" stream.
## Hit % = weapon base + range + low cover + shooter stance + traits + injuries, clamped to accuracy.min_pct..max_pct.

const STREAM: String = "cqb"

## Tooltip reason keys (localised, CQB_HIT_*), in display order.
const K_WEAPON: String = "CQB_HIT_WEAPON"
const K_RANGE: String = "CQB_HIT_RANGE"
const K_COVER: String = "CQB_HIT_COVER"
const K_STANCE: String = "CQB_HIT_STANCE"
const K_TRAIT: String = "CQB_HIT_TRAIT"
const K_INJURY: String = "CQB_HIT_INJURY"
const PART_KEYS: Array[String] = [K_WEAPON, K_RANGE, K_COVER, K_STANCE, K_TRAIT, K_INJURY]


## Range modifier: penalty per cell beyond the weapon's optimal range (accuracy.range_penalty_pct_per_cell).
static func range_pct(weapon: Dictionary, distance: int, accuracy: Dictionary) -> int:
	return maxi(0, distance - int(weapon["optimal_range"])) * int(accuracy["range_penalty_pct_per_cell"])


## Low cover protects the target when the cell next to it on the line of fire is cover.
## Point-blank shots (distance 1) ignore cover.
static func in_low_cover(grid: CqbGrid, shooter: Vector2i, target: Vector2i) -> bool:
	if CqbVision.distance(shooter, target) < 2:
		return false
	var line: Array[Vector2i] = CqbVision.line_cells(shooter, target)
	var i: int = line.find(target)
	var before: Vector2i = line[i + 1] if i == 0 else line[i - 1]
	return grid.is_low_cover(before)


## -> {"pct": int, "parts": [[key, value], ...]}. Zero modifiers are left out of parts (the weapon base is always in).
static func hit_chance(weapon: Dictionary, distance: int, cover: bool, stance_pct: int, trait_pct: int,
		injury_pct: int, accuracy: Dictionary) -> Dictionary:
	var parts: Array = [[K_WEAPON, int(weapon["accuracy_pct"])]]
	var mods: Array = [[K_RANGE, range_pct(weapon, distance, accuracy)],
			[K_COVER, int(accuracy["low_cover_pct"]) if cover else 0],
			[K_STANCE, stance_pct], [K_TRAIT, trait_pct], [K_INJURY, injury_pct]]
	for m: Array in mods:
		if int(m[1]) != 0:
			parts.append(m)
	var total: int = 0
	for p: Array in parts:
		total += int(p[1])
	return {"pct": clampi(total, int(accuracy["min_pct"]), int(accuracy["max_pct"])), "raw": total, "parts": parts}


## One roll 1..100; a hit when roll <= pct.
static func roll_hit(rng: SeededRng, pct: int) -> Dictionary:
	var roll: int = rng.int_range(STREAM, 1, 100)
	return {"hit": roll <= pct, "roll": roll}


## Integer weighted pick over body_parts[].hit_weight -> part id.
static func pick_part(rng: SeededRng, body_parts: Array) -> String:
	var total: int = 0
	for p: Dictionary in body_parts:
		total += maxi(0, int(p["hit_weight"]))
	var roll: int = rng.int_range(STREAM, 1, total)
	for p: Dictionary in body_parts:
		roll -= maxi(0, int(p["hit_weight"]))
		if roll <= 0:
			return str(p["id"])
	return str(body_parts.back()["id"])
