extends Node
## Autoload `GameClock`: the game's GameTime (M0-07), configured from data/cqb_rules.json via Data.
## Logic lives in game/core/time.gd. Autoload order: Data must load before GameClock.

var clock: GameTime = GameTime.new()


func _ready() -> void:
	var data: Node = get_node_or_null("/root/Data")
	if data == null or not data.registry.is_valid():
		push_error("[GameClock] Data registry not ready; game time not configured")
		return
	clock.configure(data.registry.cqb_rules())
