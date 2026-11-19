extends Node
## Autoload `Rng`: the game's single SeededRng (M0-06). Logic lives in game/core/rng.gd.
## Call new_career() when a career starts; save/load goes through get_state()/set_state().

var rng: SeededRng = SeededRng.new(0)


func new_career(seed_value: int = -1) -> int:
	var s: int = SeededRng.make_career_seed() if seed_value < 0 else seed_value
	rng.setup(s)
	return s
