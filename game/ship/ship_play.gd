class_name ShipPlay
extends RefCounted
## Shared settings for the playable Sparrow vs smuggler match (M2-11).

const SCREEN: String = "res://game/scenes/ship/ship_screen.tscn"
const RESULT: String = "res://game/scenes/ship/ship_result.tscn"
const BOOT: String = "res://game/scenes/boot/boot.tscn"
const PLAYER_ID: String = "sparrow"
const ENEMY_ID: String = "smuggler_runner"

static var seed_value: int = 5
static var last: Dictionary = {}


static func outcome_key(outcome: String) -> String:
	match outcome:
		"escaped":
			return "UI_SHIP_OUTCOME_ESCAPED"
		"destroyed":
			return "UI_SHIP_OUTCOME_DESTROYED"
		"disabled":
			return "UI_SHIP_OUTCOME_DISABLED"
		"player_defeated":
			return "UI_SHIP_OUTCOME_DEFEATED"
		_:
			return "UI_SHIP_OUTCOME_TIMEOUT"


static func pack(combat: ShipCombat, seed: int = -1) -> Dictionary:
	var used: int = seed if seed >= 0 else seed_value
	var outcome: String = combat.outcome
	if outcome == "" and combat.player_defeated:
		outcome = "player_defeated"
	elif outcome == "":
		outcome = "timeout"
	var dur: int = combat.ticks * 1000 / maxi(1, combat.tick_hz)
	var d: Dictionary = {
		"outcome": outcome,
		"seed": used,
		"ticks": combat.ticks,
		"duration_ms": dur,
		"player_hull": combat.player.hull if combat.player != null else 0,
		"enemy_hull": combat.enemy.hull if combat.enemy != null else 0,
		"player_defeated": 1 if combat.player_defeated else 0,
	}
	last = d
	seed_value = used
	return d
