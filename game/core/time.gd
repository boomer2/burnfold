class_name GameTime
extends RefCounted
## Game time utility (M0-07). Ship combat runs in seconds; CQB runs in turns.
## The turn length comes from data/cqb_rules.json (time.ship_seconds_per_cqb_turn, confirmed 2.0 s).
## No hard-coded turn length here: call configure() with the cqb_rules dictionary first.

var seconds_per_turn: float = 0.0
var ship_time_sec: float = 0.0  # total ship time that has passed
var cqb_turns: int = 0          # CQB turns resolved so far
var paused: bool = false


## Reads the turn length from cqb_rules (DataRegistry.cqb_rules()). Returns false and push_errors when missing.
func configure(cqb_rules: Dictionary) -> bool:
	var t: Variant = (cqb_rules.get("time", {}) as Dictionary).get("ship_seconds_per_cqb_turn")
	if t == null or float(t) <= 0.0:
		push_error("GameTime: cqb_rules.json: time.ship_seconds_per_cqb_turn missing or not positive")
		seconds_per_turn = 0.0
		return false
	seconds_per_turn = float(t)
	return true


func is_configured() -> bool:
	return seconds_per_turn > 0.0


func turns_to_seconds(turns: int) -> float:
	_require_configured()
	return float(turns) * seconds_per_turn


## Exact (fractional) number of turns that fit in `seconds`.
func seconds_to_turns(seconds: float) -> float:
	if not _require_configured():
		return 0.0
	return seconds / seconds_per_turn


## Whole turns that fit completely in `seconds` (rounded down, with float tolerance).
func whole_turns_in(seconds: float) -> int:
	if not _require_configured():
		return 0
	return int(floor(seconds / seconds_per_turn + 1e-9))


func pause() -> void:
	paused = true


func resume() -> void:
	paused = false


func toggle_pause() -> bool:
	paused = not paused
	return paused


## Real-time ship combat: advances ship time unless paused. Returns the seconds actually added.
func advance(delta_sec: float) -> float:
	if paused or delta_sec <= 0.0:
		return 0.0
	ship_time_sec += delta_sec
	return delta_sec


## Turn-based CQB: one resolved turn moves ship time by exactly one turn length (also while paused).
func step_cqb_turn() -> float:
	if not _require_configured():
		return 0.0
	cqb_turns += 1
	ship_time_sec += seconds_per_turn
	return seconds_per_turn


func get_state() -> Dictionary:
	return {"ship_time_sec": ship_time_sec, "cqb_turns": cqb_turns, "paused": paused}


func set_state(state: Dictionary) -> void:
	ship_time_sec = float(state.get("ship_time_sec", 0.0))
	cqb_turns = int(state.get("cqb_turns", 0))
	paused = bool(state.get("paused", false))


func _require_configured() -> bool:
	if seconds_per_turn <= 0.0:
		push_error("GameTime: not configured (call configure(cqb_rules) first)")
		return false
	return true
