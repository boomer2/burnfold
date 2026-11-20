extends GutTest
## M2-02: ship_rules and ship layouts load; confirmed tick rate and sparrow stats are locked;
## broken fixtures report the same errors as the Python golden list.

const FIXTURES: String = "res://tests/fixtures"


func test_ship_rules_tick_hz_is_ten() -> void:
	var reg: DataRegistry = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	assert_eq(int(reg.ship_rules()["tick_hz"]), 10)


func test_auto_pause_defaults_on_and_outcomes_exist() -> void:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	var flags: Dictionary = reg.ship_rules()["auto_pause"]
	assert_true(flags["default_on"])
	for k: String in ["weapon_charged", "fire_started", "torpedo_incoming"]:
		assert_true(flags.has(k))
	var outcomes: Dictionary = reg.ship_rules()["outcomes"]
	for k: String in ["escaped", "destroyed", "disabled"]:
		assert_true(outcomes.has(k), k)


func test_sparrow_confirmed_starting_stats() -> void:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	var ship: Dictionary = reg.ship("sparrow")
	assert_eq(int(ship["hull"]), 20)
	assert_eq(int(ship["reactor_power"]), 6)
	assert_eq(int(ship["crew_capacity"]), 3)
	assert_eq(int(ship["weapon_slots"]), 2)
	assert_eq(int(ship["brig_berths"]), 1)
	assert_eq(ship["name_key"], "UI_SHIP_SPARROW_NAME")


func test_smuggler_runner_has_visible_pdc_and_drives() -> void:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	assert_eq(reg.ship_ids(), ["smuggler_runner", "sparrow"] as Array[String])
	var ship: Dictionary = reg.ship("smuggler_runner")
	var systems: Array = []
	for entry: Variant in ship["systems"]:
		systems.append(str(entry["system"]))
	for need: String in ["pdc", "main_drive", "fold_drive"]:
		assert_true(need in systems, need)


func test_file_count_includes_ship_rules_and_two_ships() -> void:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	assert_eq(reg.file_count(), 14)
	assert_eq(int(reg.ship_rules()["tick_hz"]), 10)


func test_bad_ship_fixture_matches_python_golden() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES.path_join("expected_errors.json")))
	var want: Array = golden["data_bad_ship"]
	var reg: DataRegistry = DataRegistry.new()
	# Reuse the same overlay helper as test_data_registry.gd would; copy here to keep this test standalone.
	var dst: String = "user://test_ship_data/data_bad_ship"
	DirAccess.make_dir_recursive_absolute(dst)
	DirAccess.make_dir_recursive_absolute(dst.path_join(DataRegistry.MAP_DIR))
	DirAccess.make_dir_recursive_absolute(dst.path_join(DataRegistry.SHIP_DIR))
	for src_dir: String in ["res://data", FIXTURES.path_join("data_bad_ship")]:
		for sub: String in ["", DataRegistry.MAP_DIR, DataRegistry.SHIP_DIR]:
			if not DirAccess.dir_exists_absolute(src_dir.path_join(sub)):
				continue
			for file: String in DirAccess.get_files_at(src_dir.path_join(sub)):
				if file.ends_with(".json"):
					DirAccess.copy_absolute(src_dir.path_join(sub).path_join(file), dst.path_join(sub).path_join(file))
	reg.load_dir(dst)
	var got: Array = []
	for e: String in reg.errors:
		got.append(e)
	got.sort()
	assert_eq(got, want, str(reg.errors))
