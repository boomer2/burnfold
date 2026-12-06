extends GutTest
## M1-01: CQB data schema v2 (rules, personal weapons, enemies, maps) and the confirmed M1 decisions
## (Stefan, GDD v1.2.9): stance AP table, Turgan trait, 8-way movement without corner cutting.

const FIXTURES: String = "res://tests/fixtures"
const TMP_ROOT: String = "user://test_cqb_data"

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _stance(id: String) -> Dictionary:
	for st: Dictionary in reg.cqb_rules()["stances"]["items"]:
		if str(st["id"]) == id:
			return st
	return {}


func test_lookups_for_weapons_enemies_and_maps() -> void:
	assert_eq(reg.ids("cqb_weapons"), ["carbine", "pistol", "sentry_gun", "shotgun", "stun_pistol"] as Array[String])
	assert_true(bool(reg.cqb_weapon("stun_pistol")["nonlethal"]))
	assert_eq(str(reg.cqb_enemy("turgan_bruiser")["species"]), "turgan")
	assert_eq(reg.cqb_map_ids(), ["m1_three_rooms"] as Array[String])
	assert_eq((reg.cqb_map("m1_three_rooms")["rooms"] as Array).size(), 3)


func test_unknown_map_reports_clear_error() -> void:
	assert_eq(reg.cqb_map("nope"), {})
	assert_push_error("cqb_maps/nope.json not loaded")


func test_stance_table_is_the_confirmed_q1_table() -> void:
	assert_eq(int(reg.cqb_rules()["_meta"]["schema_version"]), 2)
	var want: Dictionary = {"stealth": [2, 1], "normal": [3, 2], "sprint": [4, 3]}
	for id: String in want.keys():
		assert_eq(int(_stance(id)["ap_per_turn"]), int(want[id][0]), id + " AP")
		assert_eq(int(_stance(id)["cells_per_ap"]), int(want[id][1]), id + " cells per AP")
	assert_eq(int(_stance("sprint")["accuracy_pct"]), -20, "GDD ch.9: sprint -20% accuracy")
	assert_true(bool(reg.cqb_rules()["stances"]["change_only_at_turn_start"]))
	assert_false(reg.cqb_rules().has("action_points"), "v1 flat AP block is gone")


func test_turgan_trait_and_movement_are_the_confirmed_q2_q4_rules() -> void:
	var mods: Dictionary = reg.species("turgan")["modifiers"]
	assert_eq(int(mods["first_part_injury_ignored_per_battle"]), 1)
	assert_eq(int(mods["move_cells_per_ap_delta"]), -1)
	assert_eq(int(mods["max_hp"]), 0)
	assert_false(mods.has("move_ap_cost_mult"))
	var mv: Dictionary = reg.cqb_rules()["movement"]
	assert_true(bool(mv["diagonal"]))
	assert_false(bool(mv["corner_cutting"]))


func test_every_cqb_name_key_is_translated_in_every_language() -> void:
	var keys: Array[String] = []
	for cat: String in ["cqb_weapons", "cqb_enemies"]:
		for id: String in reg.ids(cat):
			keys.append(str(reg.get_item(cat, id)["name_key"]))
	for st: Dictionary in reg.cqb_rules()["stances"]["items"]:
		keys.append(str(st["name_key"]))
	keys.append(str(reg.cqb_map("m1_three_rooms")["name_key"]))
	for lang: String in ["en", "ko", "ja", "zh_Hans"]:
		var t: Translation = TranslationServer.get_translation_object(lang)
		for k: String in keys:
			assert_ne(String(t.get_message(k)), "", "%s [%s]" % [k, lang])


func test_map_fits_the_640x360_screen_and_uses_the_legend() -> void:
	var grid: Dictionary = reg.cqb_rules()["grid"]
	var m: Dictionary = reg.cqb_map("m1_three_rooms")
	var rows: Array = m["rows"]
	var cell: int = int(grid["cell_px"])
	assert_lte((rows[0] as String).length() * cell, 640)
	assert_lte(rows.size() * cell, 360)
	var exits: int = 0
	for r: String in rows:
		for ch: String in r:
			assert_true((grid["legend"] as Dictionary).has(ch), ch)
			if str(grid["legend"].get(ch)) == "exit":
				exits += 1
	assert_gte(exits, 1)
	var plain: int = 0
	for sp: Dictionary in m["spawns"]["enemies"]:
		plain += 1 if str(sp.get("requires", "")) == "" else 0   # R22: the turret spawn waits for its switch
	assert_eq(plain, 3, "M1 slice: 1 vs 3 enemies")


func test_bad_cqb_fixture_reports_confirmed_rule_breaks() -> void:
	var bad: DataRegistry = DataRegistry.new()
	assert_false(bad.load_dir(_fixture_dir("data_bad_cqb")))
	for part: String in ["stances.sprint: must be ap_per_turn 4, cells_per_ap 3", "movement: must be diagonal true",
			"turgan.modifiers: must be", "body_parts: ids", "turgan_bruiser.weapon: unknown cqb_weapons id 'laser_rifle'",
			"syndicate_thug.species: unknown crew_species id 'vogon'"]:
		assert_true(_has(bad.errors, part), part + " in " + str(bad.errors))


func test_bad_cqb_fixture_reports_map_shape_errors() -> void:
	var bad: DataRegistry = DataRegistry.new()
	bad.load_dir(_fixture_dir("data_bad_cqb"))
	for part: String in ["m1_three_rooms.json: rows: no exit cell", "walkable cells not connected",
			"unknown cell 'X' at x=8", "unknown cqb_enemies id 'space_pirate'", "cell [2, 2] used twice",
			"patrol[1]: cell [14, 2] is not walkable", "rooms.bridge: rect outside map",
			"bad_rows.json: rows[2]: length 3 != 5", "bad_rows.json: id: 'wrong_id' must match"]:
		assert_true(_has(bad.errors, part), part + " in " + str(bad.errors))


func _has(errs: Array[String], part: String) -> bool:
	for e: String in errs:
		if e.contains(part):
			return true
	return false


func _fixture_dir(name: String) -> String:
	var dst: String = TMP_ROOT.path_join(name)
	DirAccess.make_dir_recursive_absolute(dst.path_join(DataRegistry.MAP_DIR))
	for src_dir: String in ["res://data", FIXTURES.path_join(name)]:
		for sub: String in ["", DataRegistry.MAP_DIR]:
			if not DirAccess.dir_exists_absolute(src_dir.path_join(sub)):
				continue
			for file: String in DirAccess.get_files_at(src_dir.path_join(sub)):
				if file.ends_with(".json"):
					DirAccess.copy_absolute(src_dir.path_join(sub).path_join(file), dst.path_join(sub).path_join(file))
	return dst
