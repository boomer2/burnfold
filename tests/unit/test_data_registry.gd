extends GutTest
## M0-04 DataRegistry tests: real data loads cleanly; fixtures prove errors are caught and reported
## as "file: key: reason".

const FIXTURES: String = "res://tests/fixtures"
const TMP_ROOT: String = "user://test_data_registry"

var reg: DataRegistry


func before_each() -> void:
	reg = DataRegistry.new()


## Copies res://data/*.json (+ cqb_maps/, ships/) to a temp dir, overlays the fixture folder, returns the temp dir path.
func _fixture_dir(name: String) -> String:
	var dst: String = TMP_ROOT.path_join(name)
	DirAccess.make_dir_recursive_absolute(dst)
	DirAccess.make_dir_recursive_absolute(dst.path_join(DataRegistry.MAP_DIR))
	DirAccess.make_dir_recursive_absolute(dst.path_join(DataRegistry.SHIP_DIR))
	for src_dir: String in ["res://data", FIXTURES.path_join(name)]:
		for sub: String in ["", DataRegistry.MAP_DIR, DataRegistry.SHIP_DIR]:
			if not DirAccess.dir_exists_absolute(src_dir.path_join(sub)):
				continue
			for file: String in DirAccess.get_files_at(src_dir.path_join(sub)):
				if file.ends_with(".json"):
					DirAccess.copy_absolute(src_dir.path_join(sub).path_join(file), dst.path_join(sub).path_join(file))
	return dst


func _has_error(part_a: String, part_b: String) -> bool:
	for e: String in reg.errors:
		if e.contains(part_a) and e.contains(part_b):
			return true
	return false


func test_real_data_loads_without_errors() -> void:
	var ok: bool = reg.load_dir("res://data")
	assert_true(ok, "errors: %s" % str(reg.errors))
	assert_eq(reg.errors.size(), 0)
	assert_eq(reg.categories().size(), 8, "eight item categories (M1-01: + cqb_weapons, cqb_enemies)")
	assert_false(reg.cqb_rules().is_empty())
	assert_false(reg.notoriety_rules().is_empty())


func test_typed_lookups_return_items() -> void:
	reg.load_dir("res://data")
	assert_eq(reg.weapon("rail_light")["system"], "railgun_mount")
	assert_eq(reg.ship_system("ecm")["id"], "ecm")
	assert_true(reg.species("turgan")["recruitable"])
	assert_eq(reg.contract("dead_or_alive")["outcome_multipliers"]["destroy"], 0.6)
	assert_eq(reg.faction("administration")["hostile_at_notoriety"], 50.0)
	assert_eq(reg.crew_trait("steady_hands")["desc_key"], "TRAIT_STEADY_HANDS_DESC")
	assert_eq(reg.cqb_rules()["recall_beacon"]["cost_cr"], 250.0)


func test_ids_and_has_item() -> void:
	reg.load_dir("res://data")
	assert_eq(reg.ids("weapons"), ["rail_heavy", "rail_light", "torpedo_emp", "torpedo_std"] as Array[String])
	assert_eq(reg.ids("ship_systems").size(), 17)
	assert_true(reg.has_item("factions", "quiet_hand"))
	assert_false(reg.has_item("factions", "nobody"))


func test_missing_id_lookup_reports_clear_error() -> void:
	reg.load_dir("res://data")
	var item: Dictionary = reg.get_item("weapons", "plasma_cannon")
	assert_true(item.is_empty())
	assert_push_error("weapons.json: id 'plasma_cannon' not found")


func test_unknown_category_reports_clear_error() -> void:
	reg.load_dir("res://data")
	assert_true(reg.get_item("spaceships", "x").is_empty())
	assert_push_error("unknown category 'spaceships'")


func test_malformed_json_is_reported() -> void:
	assert_false(reg.load_dir(_fixture_dir("data_malformed")))
	assert_true(_has_error("weapons.json: (file)", "invalid JSON"), str(reg.errors))


func test_bad_references_are_reported() -> void:
	assert_false(reg.load_dir(_fixture_dir("data_bad_ref")))
	assert_true(_has_error("weapons.json: rail_light.system", "unknown ship_systems id 'no_such_mount'"), str(reg.errors))
	assert_true(_has_error("contracts.json: issuers.no_such_faction", "unknown factions id"), str(reg.errors))


func test_missing_field_and_duplicate_id_are_reported() -> void:
	assert_false(reg.load_dir(_fixture_dir("data_missing_field")))
	assert_true(_has_error("factions.json: quiet_hand", "missing field 'kind'"), str(reg.errors))
	assert_true(_has_error("factions.json: reclaimers_guild", "duplicate id"), str(reg.errors))


func test_schema_version_and_confirmed_values_are_enforced() -> void:
	assert_false(reg.load_dir(_fixture_dir("data_bad_version")))
	assert_true(_has_error("cqb_rules.json: _meta.schema_version", "expected 2"), str(reg.errors))
	assert_true(_has_error("cqb_rules.json: recall_beacon.cost_cr", "must be 250"), str(reg.errors))


func test_missing_directory_reports_every_file() -> void:
	assert_false(reg.load_dir("res://tests/fixtures/does_not_exist"))
	assert_eq(reg.errors.size(), 13, str(reg.errors))  # 11 files + empty cqb_maps/ + empty ships/
	assert_true(_has_error("weapons.json: (file)", "missing file"))


## M0-05 dual path: Godot must report exactly the golden errors that tools/data_rules.py reports.
func test_every_fixture_matches_python_golden_list() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES.path_join("expected_errors.json")))
	var cases: int = 0
	for name: String in golden.keys():
		if name.begins_with("_comment"):
			continue
		cases += 1
		var dir: String = "res://data"
		if name == "_missing_dir":
			dir = FIXTURES.path_join("does_not_exist")
		elif name != "_real_data":
			dir = _fixture_dir(name)
		reg.load_dir(dir)
		assert_eq(_normalized(reg.errors), Array(golden[name]), name)
	assert_gte(cases, 8)


func test_every_fixture_folder_is_in_golden_list() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES.path_join("expected_errors.json")))
	for d: String in DirAccess.get_directories_at(FIXTURES):
		if d.begins_with("data_"):
			assert_true(golden.has(d), d + " missing from expected_errors.json")


func _normalized(errs: Array[String]) -> Array:
	var re: RegEx = RegEx.create_from_string("invalid JSON at line \\d+")
	var out: Array = []
	for e: String in errs:
		out.append(re.sub(e, "invalid JSON"))
	out.sort()
	return out


func test_data_autoload_is_loaded_and_valid() -> void:
	var data: Node = get_tree().root.get_node_or_null("Data")
	assert_not_null(data, "Data autoload present")
	if data != null:
		assert_true(data.registry.is_valid(), str(data.registry.errors))
		assert_true(data.has_item("contracts", "kill_only"))
