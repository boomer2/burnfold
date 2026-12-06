extends GutTest
## Station hub (rules S1-S5, draft) and save v3 with payload.bounty. No sim code is touched, so the golden
## summary_hash is unchanged.

const SLOT: int = 9
const BIG_SEED: int = 0x1234567890ABCDEF

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	get_node("/root/Saves").delete_slot(SLOT)
	get_node("/root/Saves").delete_slot(StationScreen.SAVE_SLOT)
	BountyCareer.current = null
	CqbPlay.bounty = {}
	CqbPlay.contract = "dead_or_alive"
	CqbPlay.seed_value = 5
	TranslationServer.set_locale("en")


func _played_career() -> BountyCareer:
	var career: BountyCareer = BountyCareer.ensure(reg, BIG_SEED)
	career.accept(str(career.board()[0]["id"]))
	career.settle("captured")
	career.notoriety = 12
	career.board()
	career.decline(str(career.board()[1]["id"]))
	career.accept(str(career.board()[0]["id"]))
	return career


# --- save v3 ---

func test_save_version_is_3_and_v1_v2_migrate_without_a_hook() -> void:
	assert_eq(SaveService.SAVE_VERSION, 3)
	var svc: SaveService = SaveService.new()
	var crew: Array = [{"id": "cap"}]
	var v2: Dictionary = {"save_version": 2, "payload": {"crew": crew, "x": 1}}
	var res: Dictionary = svc.migrate(v2)
	assert_true(res["ok"])
	assert_eq(int(res["data"]["save_version"]), 3)
	assert_eq(res["data"]["payload"]["x"], 1, "payload is untouched")
	assert_false(res["data"]["payload"].has("bounty"))
	var v1: Dictionary = svc.migrate({"save_version": 1, "payload": {"crew": [{"id": "cap"}]}})
	assert_eq(int(v1["data"]["save_version"]), 3)
	assert_eq(v1["data"]["payload"]["crew"][0]["implants_off"], [], "v1 still gets its v2 step")
	assert_false(svc.migrate({"save_version": 4, "payload": {}})["ok"], "newer saves are refused")
	assert_push_error("save_version 4 is newer")


func test_bounty_career_survives_a_save_round_trip_with_exact_numbers() -> void:
	var saves: Node = get_node("/root/Saves")
	var rng: Node = get_node("/root/Rng")
	rng.new_career(BIG_SEED)
	var before: BountyCareer = _played_career()
	assert_true(saves.save_career(SLOT)["ok"])
	BountyCareer.current = null
	rng.new_career(1)
	var res: Dictionary = saves.load_career(SLOT, reg)
	assert_true(res["ok"])
	assert_eq(int(res["data"]["save_version"]), 3)
	var after: BountyCareer = BountyCareer.current
	assert_eq(after.career_seed, BIG_SEED, "63-bit seed is stored as text, so no float rounding")
	assert_eq(rng.rng.career_seed, BIG_SEED)
	assert_eq([after.credits, after.notoriety, after.stop, after.successes], [before.credits, before.notoriety, before.stop, before.successes])
	assert_eq(after.accepted, before.accepted, "target, terms, seed, face and reward come back exactly")
	assert_eq(typeof(after.accepted["encounter_seed"]), TYPE_INT)
	assert_eq(typeof(after.accepted["reward_max"]), TYPE_INT)
	assert_eq(after.board_all(), before.board_all(), "the stop's board comes back as it was")
	assert_eq(after.board(), before.board(), "declined offers stay declined")
	assert_eq(after.declined, before.declined)
	assert_eq(after.history, before.history, "completed contracts")
	assert_eq(after.history[0]["outcome"], "captured")
	assert_eq(after.history[0].keys().size(), 7)
	# The next hunt is the saved one.
	CqbPlay.begin_bounty(after.accepted)
	assert_eq(CqbPlay.seed_value, int(before.accepted["encounter_seed"]))
	assert_eq(CqbPlay.bounty_face(), before.accepted["face"])


func test_a_saved_board_does_not_change_when_the_generator_would() -> void:
	var career: BountyCareer = BountyCareer.new(reg, 77)
	var d: Dictionary = career.to_dict()
	(d["board"] as Array)[0]["base_cr"] = 5   # as if an older generator had produced it
	var back: BountyCareer = BountyCareer.from_dict(reg, JSON.parse_string(JSON.stringify(d)))
	assert_eq(int(back.board()[0]["base_cr"]), 5)
	assert_eq(typeof(back.board()[0]["base_cr"]), TYPE_INT)


func test_old_saves_without_bounty_start_a_fresh_career_for_their_seed() -> void:
	var saves: Node = get_node("/root/Saves")
	get_node("/root/Rng").new_career(4242)
	assert_true(saves.save_slot(SLOT, {"crew": []})["ok"])   # what a v2 save carried
	BountyCareer.current = _played_career()
	var res: Dictionary = saves.load_career(SLOT, reg)
	assert_true(res["ok"])
	assert_eq(BountyCareer.current.career_seed, 4242)
	assert_eq(BountyCareer.current.credits, 300)
	assert_eq(BountyCareer.current.stop, 0)
	assert_false(BountyCareer.current.has_accepted())
	assert_false(saves.load_career(8, reg)["ok"], "an empty slot fails")


# --- station screen ---

func _station() -> StationScreen:
	var s: StationScreen = load("res://game/scenes/station/station_screen.tscn").instantiate() as StationScreen
	s.reg = reg
	s.career = BountyCareer.new(reg, 5)
	s.navigate = false
	add_child_autofree(s)
	return s


func _key(s: StationScreen, code: Key) -> void:
	var k: InputEventKey = InputEventKey.new()
	k.keycode = code
	k.pressed = true
	s._unhandled_key_input(k)


func test_station_layout_fits_640x360_and_names_the_stop_system() -> void:
	var s: StationScreen = _station()
	for e: int in StationScreen.ENTRY_KEYS.size():
		assert_true(StationScreen.SCREEN.encloses(s.menu_rect(e)), "entry %d on screen" % e)
		assert_lt(s.menu_rect(e).end.y, StationScreen.FOOT_R.position.y)
		assert_false(s.menu_rect(e).intersects(StationScreen.INFO_R))
	assert_true(StationScreen.SCREEN.encloses(s.back_rect()))
	var sys: Dictionary = s.career.stop_system()
	assert_true(sys.has("station_key"), "every system has a station name")
	assert_ne(s.station_name(), str(sys["station_key"]))
	assert_true(s.is_placeholder(StationScreen.Entry.SHIPYARD) and s.is_placeholder(StationScreen.Entry.MEDBAY))
	assert_eq(s.depart_label(), tr("UI_STATION_DEPART_SKIP"))


func test_menu_skips_greyed_entries_and_opens_the_board() -> void:
	var s: StationScreen = _station()
	for i: int in 8:
		_key(s, KEY_DOWN)
		assert_false(s.is_placeholder(s.selected), "never rests on a greyed entry")
	s.selected = StationScreen.Entry.BOARD
	_key(s, KEY_ENTER)
	assert_eq(s.last_scene, BountyScreen.SCENE)
	_key(s, KEY_ESCAPE)
	assert_eq(s.last_scene, CqbPlay.BOOT)
	s.last_scene = ""
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = s.menu_rect(StationScreen.Entry.SHIPYARD).get_center()
	s._gui_input(click)
	assert_eq(s.last_scene, "", "a greyed entry does nothing")


func test_depart_hunts_the_accepted_contract_or_moves_to_the_next_stop() -> void:
	var s: StationScreen = _station()
	var first: Array[Dictionary] = s.career.board()
	s.depart()
	assert_eq(s.career.stop, 1, "no contract: next stop")
	assert_ne(s.career.board()[0]["id"], first[0]["id"])
	assert_eq(s.last_scene, "")
	var c: Dictionary = s.career.board()[0]
	s.career.accept(str(c["id"]))
	s.depart()
	assert_eq(s.last_scene, CqbPlay.SCREEN)
	assert_eq(CqbPlay.bounty["id"], c["id"])
	assert_eq(CqbPlay.seed_value, int(c["encounter_seed"]))
	assert_eq(CqbPlay.contract, c["terms"])
	assert_eq(s.career.stop, 1, "the stop only moves when the hunt is settled")


func test_station_save_and_load_use_slot_2_and_report_back() -> void:
	var s: StationScreen = _station()
	s.saves = get_node("/root/Saves")
	s.load_game()
	assert_eq(s.note_key, "UI_STATION_LOAD_FAILED")
	get_node("/root/Rng").new_career(5)
	s.career.credits = 777
	BountyCareer.current = s.career
	s.save_game()
	assert_eq(s.note_key, "UI_STATION_SAVED")
	s.career.credits = 1
	s.load_game()
	assert_eq(s.note_key, "UI_STATION_LOADED")
	assert_eq(s.career.credits, 777)
	assert_eq(s.saves.peek_slot(2)["save_version"], 3)


func test_every_station_string_exists_in_all_four_languages() -> void:
	var doc: Dictionary = BountyBoard.load_data()
	var keys: Array[String] = ["UI_DEBUG_STATION", "UI_STATION_TITLE", "UI_STATION_SYSTEM", "UI_STATION_NOTORIETY", "UI_STATION_LICENSE",
			"UI_STATION_ACTIVE", "UI_STATION_NO_CONTRACT", "UI_STATION_DEPART_HUNT", "UI_STATION_DEPART_SKIP", "UI_STATION_SOON",
			"UI_STATION_SAVED", "UI_STATION_LOADED", "UI_STATION_LOAD_FAILED", "UI_STATION_SAVE_BLOCKED", "UI_STATION_HINT"]
	keys.append_array(StationScreen.ENTRY_KEYS)
	for sys: Dictionary in doc["systems"]:
		keys.append(str(sys["station_key"]))
	for lang: String in ["en", "ko", "ja", "zh_Hans"]:
		TranslationServer.set_locale(lang)
		for k: String in keys:
			assert_ne(tr(k), k, "%s has text in %s" % [k, lang])
