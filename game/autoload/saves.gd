extends Node
## Autoload `Saves`: wraps SaveService (game/core/save_service.gd, M0-08) for scenes.
## Slots live in user://saves/slot_N.json. Uses the Rng and GameClock autoloads.

const SAVE_DIR: String = "user://saves"

var service: SaveService = SaveService.new()


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func save_slot(slot: int, payload: Dictionary = {}) -> Dictionary:
	return service.save_to(slot_path(slot), _rng(), _clock(), payload)


## Loads, migrates and applies RNG + time. Returns {ok, error_key, data}.
func load_slot(slot: int) -> Dictionary:
	var res: Dictionary = service.load_from(slot_path(slot))
	if res["ok"] and not service.apply(res["data"], _rng(), _clock()):
		return {"ok": false, "error_key": SaveService.ERR_CORRUPT, "data": {}}
	return res


func peek_slot(slot: int) -> Dictionary:
	return service.peek(slot_path(slot))


func delete_slot(slot: int) -> void:
	if FileAccess.file_exists(slot_path(slot)):
		DirAccess.remove_absolute(slot_path(slot))


func _rng() -> SeededRng:
	return get_node("/root/Rng").rng


func _clock() -> GameTime:
	return get_node("/root/GameClock").clock
