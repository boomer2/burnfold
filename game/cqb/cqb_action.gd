class_name CqbAction
extends RefCounted
## CQB action commands (M1-03). An action is a plain Dictionary so the action log is JSON-serialisable
## and the screen, the enemy AI and the sim bot all build actions the same way.
## Cells are stored as [x, y] arrays (JSON has no Vector2i).

const STANCE: String = "stance"
const MOVE: String = "move"
const DOOR: String = "door"
const WAIT: String = "wait"
const FIELD_COMMAND: String = "field_command"
const END_TURN: String = "end_turn"
const SHOOT: String = "shoot"
const RELOAD: String = "reload"
const FIRST_AID: String = "first_aid"
const RESTRAIN: String = "restrain"
const EXTRACT: String = "extract"
const FACE: String = "face"

const KINDS: Array[String] = [STANCE, MOVE, DOOR, WAIT, FIELD_COMMAND, END_TURN, SHOOT, RELOAD, FIRST_AID,
	RESTRAIN, EXTRACT, FACE]

## Reason codes returned by CqbBattle.apply() when an action is refused. The screen (M1-09) maps them to strings.
const R_UNKNOWN_KIND: String = "unknown_kind"
const R_NO_UNIT: String = "no_unit"
const R_NOT_YOUR_TURN: String = "not_your_turn"
const R_CANNOT_ACT: String = "cannot_act"
const R_BATTLE_OVER: String = "battle_over"
const R_UNKNOWN_STANCE: String = "unknown_stance"
const R_STANCE_LOCKED: String = "stance_locked"
const R_SAME_STANCE: String = "same_stance"
const R_NO_PATH: String = "no_path"
const R_NOT_ENOUGH_AP: String = "not_enough_ap"
const R_NOT_A_DOOR: String = "not_a_door"
const R_NOT_ADJACENT: String = "not_adjacent"
const R_STANCE_FORBIDS: String = "stance_forbids"
const R_DOOR_STUCK: String = "door_stuck"
const R_DOOR_OCCUPIED: String = "door_occupied"
const R_DOOR_UNCHANGED: String = "door_unchanged"
const R_NOT_CAPTAIN: String = "not_captain"
const R_NO_USES_LEFT: String = "no_uses_left"
const R_SQUAD_TOO_SMALL: String = "squad_too_small"
const R_BAD_TARGET: String = "bad_target"
const R_NO_AMMO: String = "no_ammo"
const R_OUT_OF_RANGE: String = "out_of_range"
const R_NO_LOS: String = "no_line_of_sight"
const R_FULL_AMMO: String = "full_ammo"
const R_ARM_INJURED: String = "arm_injured"
const R_LEG_INJURED: String = "leg_injured"
const R_NO_KITS: String = "no_first_aid_kits"
const R_NOTHING_TO_TREAT: String = "nothing_to_treat"
const R_NOT_SUBDUED: String = "not_subdued"
const R_ALREADY_ESCORTED: String = "already_escorted"
const R_BUSY_ESCORTING: String = "busy_escorting"
const R_NOT_AT_EXIT: String = "not_at_exit"
const R_NOT_A_TURRET: String = "not_a_turret"
const R_IMMOBILE: String = "immobile"


static func stance(unit_id: String, stance_id: String) -> Dictionary:
	return {"kind": STANCE, "unit": unit_id, "stance": stance_id}


static func move(unit_id: String, to: Vector2i) -> Dictionary:
	return {"kind": MOVE, "unit": unit_id, "to": [to.x, to.y]}


static func door(unit_id: String, at: Vector2i, open: bool) -> Dictionary:
	return {"kind": DOOR, "unit": unit_id, "cell": [at.x, at.y], "open": open}


static func wait(unit_id: String) -> Dictionary:
	return {"kind": WAIT, "unit": unit_id}


static func field_command(unit_id: String) -> Dictionary:
	return {"kind": FIELD_COMMAND, "unit": unit_id}


static func shoot(unit_id: String, target_id: String) -> Dictionary:
	return {"kind": SHOOT, "unit": unit_id, "target": target_id}


static func reload_weapon(unit_id: String) -> Dictionary:
	return {"kind": RELOAD, "unit": unit_id}


static func first_aid(unit_id: String, target_id: String) -> Dictionary:
	return {"kind": FIRST_AID, "unit": unit_id, "target": target_id}


static func restrain(unit_id: String, target_id: String) -> Dictionary:
	return {"kind": RESTRAIN, "unit": unit_id, "target": target_id}


static func extract(unit_id: String) -> Dictionary:
	return {"kind": EXTRACT, "unit": unit_id}


## R24: a turret turns toward `at` (free, turrets only).
static func face(unit_id: String, at: Vector2i) -> Dictionary:
	return {"kind": FACE, "unit": unit_id, "cell": [at.x, at.y]}


static func end_turn() -> Dictionary:
	return {"kind": END_TURN}


## [x, y] (ints or JSON floats) -> Vector2i.
static func cell(v: Variant) -> Vector2i:
	var a: Array = v as Array
	return Vector2i(int(a[0]), int(a[1]))
