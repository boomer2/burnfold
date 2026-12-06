class_name CqbTurret
extends RefCounted
## R21-R27 (docs/rules/CQB_TURRETS.md): a stationary gun emplacement. Pure helpers: the on/off switch
## and the 16-way facing. Everything else lives in CqbBattle / CqbAi, behind `cqb_rules.turrets.enabled`
## (off by default) or the battle setup `"turrets": true`.

const DIRS: int = 16
const DEFAULT_FACING: int = 8   # west: into the ship from the airlock


## The switch: battle setup "turrets" overrides the data flag `cqb_rules.turrets.enabled`.
static func enabled(rules: Dictionary, setup: Dictionary) -> bool:
	if setup.has("turrets"):
		return bool(setup["turrets"])
	return bool((rules.get("turrets", {}) as Dictionary).get("enabled", false))


## R24: nearest of 16 headings (0 = east, clockwise on a y-down grid) from `from` toward `to`.
static func facing_toward(from: Vector2i, to: Vector2i) -> int:
	if from == to:
		return DEFAULT_FACING
	var d: Vector2 = Vector2(to - from)
	return posmod(roundi(atan2(d.y, d.x) / (TAU / float(DIRS))), DIRS)
