extends GutTest
## M0-08 save system tests.

const DIR: String = "user://test_saves"
const FIXED_DATE: String = "2026-11-19T12:00:00Z"

var svc: SaveService
var rng: SeededRng
var gt: GameTime


func before_each() -> void:
	svc = SaveService.new()
	svc.clock_source = func() -> String: return FIXED_DATE
	rng = SeededRng.new(987654321987654321)
	gt = GameTime.new()
	gt.configure({"time": {"ship_seconds_per_cqb_turn": 2.0}})


func after_each() -> void:
	var d: DirAccess = DirAccess.open(DIR)
	if d != null:
		for f: String in d.get_files():
			d.remove(f)
		DirAccess.remove_absolute(DIR)


func _path(n: String) -> String:
	return "%s/%s.json" % [DIR, n]


func _write_raw(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func test_save_load_round_trip_restores_rng_time_and_payload() -> void:
	for i: int in 37:
		rng.next_int("combat")
	rng.next_float("loot")
	gt.advance(41.5)
	gt.step_cqb_turn()
	svc.ironman = true
	var payload: Dictionary = {"credits": 1200, "crew": ["ana", "bo"], "sector": 3}
	var res: Dictionary = svc.save_to(_path("rt"), rng, gt, payload)
	assert_true(res["ok"])
	assert_false(FileAccess.file_exists(_path("rt") + ".tmp"), "temp file is renamed away")
	# What the original would roll next:
	var expected: Array[int] = []
	for i: int in 20:
		expected.append(rng.next_int("combat"))
	var expected_loot: float = rng.next_float("loot")

	var loader: SaveService = SaveService.new()
	var loaded: Dictionary = loader.load_from(_path("rt"))
	assert_true(loaded["ok"])
	var data: Dictionary = loaded["data"]
	assert_eq(int(data["save_version"]), SaveService.SAVE_VERSION)
	assert_eq(data["saved_at"], FIXED_DATE)
	assert_eq(data["career_seed"], "987654321987654321")
	assert_eq(data["payload"]["credits"], 1200.0)
	assert_eq(data["payload"]["crew"], ["ana", "bo"])
	var rng2: SeededRng = SeededRng.new(1)
	var gt2: GameTime = GameTime.new()
	assert_true(loader.apply(data, rng2, gt2))
	assert_eq(rng2.career_seed, 987654321987654321)
	assert_true(loader.ironman)
	var got: Array[int] = []
	for i: int in 20:
		got.append(rng2.next_int("combat"))
	assert_eq(got, expected, "RNG continues exactly where the save left off")
	assert_eq(rng2.next_float("loot"), expected_loot)
	assert_eq(gt2.ship_time_sec, 43.5)
	assert_eq(gt2.cqb_turns, 1)


func test_save_is_blocked_in_combat() -> void:
	svc.in_combat = true
	assert_false(svc.can_save())
	var res: Dictionary = svc.save_to(_path("combat"), rng, gt)
	assert_false(res["ok"])
	assert_eq(res["error_key"], "UI_SAVE_BLOCKED_COMBAT")
	assert_false(FileAccess.file_exists(_path("combat")), "nothing written")
	svc.in_combat = false
	assert_true(svc.save_to(_path("combat"), rng, gt)["ok"])


func test_blocked_key_exists_in_strings_csv() -> void:
	var csv: String = FileAccess.get_file_as_string("res://localization/strings.csv")
	assert_true(csv.contains("\n" + SaveService.ERR_BLOCKED_COMBAT + ","))


func test_old_version_calls_migration_hook() -> void:
	var old: Dictionary = svc.build(rng, gt, {"gold": 5})
	old["save_version"] = 0
	_write_raw(_path("old"), old)
	var calls: Array = []
	svc.migration_hook = func(d: Dictionary, from_version: int) -> Dictionary:
		calls.append(from_version)
		d["save_version"] = SaveService.SAVE_VERSION
		d["payload"]["credits"] = d["payload"]["gold"]
		return d
	var res: Dictionary = svc.load_from(_path("old"))
	assert_eq(calls, [0], "hook called once with the old version")
	assert_true(res["ok"])
	assert_eq(res["data"]["payload"]["credits"], 5.0)


func test_old_version_without_hook_fails() -> void:
	var old: Dictionary = svc.build(rng, gt)
	old["save_version"] = 0
	_write_raw(_path("nohook"), old)
	var res: Dictionary = svc.load_from(_path("nohook"))
	assert_push_error("needs migration but no hook")
	assert_false(res["ok"])
	assert_eq(res["error_key"], SaveService.ERR_NO_MIGRATION)


func test_bad_migration_result_fails() -> void:
	var old: Dictionary = svc.build(rng, gt)
	old["save_version"] = 0
	svc.migration_hook = func(d: Dictionary, _v: int) -> Dictionary: return d  # forgot to bump the version
	var res: Dictionary = svc.migrate(old)
	assert_push_error("migration from save_version 0 failed")
	assert_eq(res["error_key"], SaveService.ERR_MIGRATION_FAILED)


func test_newer_version_is_refused_without_hook_call() -> void:
	var newer: Dictionary = svc.build(rng, gt)
	newer["save_version"] = SaveService.SAVE_VERSION + 1
	var called: Array = []
	svc.migration_hook = func(d: Dictionary, v: int) -> Dictionary:
		called.append(v)
		return d
	var res: Dictionary = svc.migrate(newer)
	assert_push_error("is newer than this build")
	assert_false(res["ok"])
	assert_eq(res["error_key"], SaveService.ERR_TOO_NEW)
	assert_eq(called, [])


func test_corrupt_and_missing_files() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f: FileAccess = FileAccess.open(_path("bad"), FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var res: Dictionary = svc.load_from(_path("bad"))
	assert_push_error("is not a valid save file")
	assert_eq(res["error_key"], SaveService.ERR_CORRUPT)
	assert_eq(svc.load_from(_path("missing"))["error_key"], SaveService.ERR_IO)


func test_saves_autoload_slot_round_trip() -> void:
	var saves: Node = get_tree().root.get_node_or_null("Saves")
	var rng_node: Node = get_tree().root.get_node_or_null("Rng")
	assert_not_null(saves)
	assert_not_null(rng_node)
	if saves == null or rng_node == null:
		return
	var slot: int = 97
	var original_state: Dictionary = rng_node.rng.get_state()
	rng_node.new_career(424242)
	assert_true(saves.save_slot(slot, {"k": 1})["ok"])
	var next: int = rng_node.rng.next_int("events")
	rng_node.new_career(1)
	assert_true(saves.load_slot(slot)["ok"])
	assert_eq(rng_node.rng.career_seed, 424242)
	assert_eq(rng_node.rng.next_int("events"), next)
	DirAccess.remove_absolute(saves.slot_path(slot))
	rng_node.rng.set_state(original_state)
