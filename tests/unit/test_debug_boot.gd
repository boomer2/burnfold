extends GutTest
## M0-16 debug boot screen: build/version, data status, seed, save slot, language switch, font preview,
## integer scaling. Language switching must never produce characters the font cannot draw.

const TEST_SETTINGS: String = "user://test_debug_boot_settings.cfg"
const SLOT: int = 96

var boot: Control
var _rng_state: Dictionary
var _old_settings: String


func before_each() -> void:
	_rng_state = _rng().rng.get_state()
	_old_settings = _l10n().settings_path
	_l10n().settings_path = TEST_SETTINGS
	_saves().delete_slot(SLOT)
	boot = load("res://game/scenes/boot/boot.tscn").instantiate()
	boot.debug_slot = SLOT
	add_child_autofree(boot)


func after_each() -> void:
	_l10n().set_locale("en", false)
	_l10n().settings_path = _old_settings
	_rng().rng.set_state(_rng_state)
	_saves().delete_slot(SLOT)
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


func _rng() -> Node:
	return get_tree().root.get_node("Rng")


func _l10n() -> Node:
	return get_tree().root.get_node("L10n")


func _saves() -> Node:
	return get_tree().root.get_node("Saves")


func _text(name: String) -> String:
	return (boot.get_node("%" + name) as Control).get("text")


func test_shows_build_data_and_seed() -> void:
	assert_string_contains(_text("Build"), str(ProjectSettings.get_setting("application/config/version")))
	assert_string_contains(_text("Build"), "4.7.2")
	var reg: DataRegistry = get_tree().root.get_node("Data").registry
	assert_eq(reg.file_count(), 14)  # 11 data files + 1 CQB map + 2 ships (M2-02)
	assert_gt(reg.item_count(), 30)
	assert_eq(_text("Data"), Localization.format(tr("UI_DEBUG_DATA_OK"), {"files": reg.file_count(), "items": reg.item_count()}))
	assert_string_contains(_text("SeedLabel"), str(_rng().rng.career_seed))
	assert_string_contains(_text("Display"), "640x360")


func test_new_seed_button_starts_a_new_career_seed() -> void:
	_rng().new_career(5)
	boot.refresh()
	assert_string_contains(_text("SeedLabel"), ": 5")
	(boot.get_node("%NewSeed") as Button).pressed.emit()
	assert_ne(_rng().rng.career_seed, 5)
	assert_string_contains(_text("SeedLabel"), str(_rng().rng.career_seed))


func test_save_and_load_test_buttons_round_trip_the_seed() -> void:
	assert_eq(_text("SlotLabel"), Localization.format(tr("UI_DEBUG_SLOT_EMPTY"), {"slot": SLOT}))
	_rng().new_career(777)
	(boot.get_node("%SaveButton") as Button).pressed.emit()
	assert_eq(_text("SaveStatus"), tr("UI_DEBUG_SAVE_OK"))
	assert_string_contains(_text("SlotLabel"), "777")
	_rng().new_career(1)
	(boot.get_node("%LoadButton") as Button).pressed.emit()
	assert_eq(_text("SaveStatus"), tr("UI_DEBUG_LOAD_OK"))
	assert_eq(_rng().rng.career_seed, 777)
	assert_string_contains(_text("SeedLabel"), "777")


func test_load_of_empty_slot_reports_failure() -> void:
	(boot.get_node("%LoadButton") as Button).pressed.emit()
	assert_eq(_text("SaveStatus"), Localization.format(tr("UI_DEBUG_FAILED"), {"error": SaveService.ERR_IO}))


func test_language_buttons_switch_all_text_and_every_glyph_draws() -> void:
	var buttons: Node = boot.get_node("%LangButtons")
	assert_eq(buttons.get_child_count(), 4)
	for l: String in Localization.SUPPORTED:
		(buttons.get_node("Lang_" + l) as Button).pressed.emit()
		assert_eq(TranslationServer.get_locale(), l)
		assert_true((buttons.get_node("Lang_" + l) as Button).button_pressed, l + " button shows as selected")
		assert_string_starts_with(_text("Title"), Localization.text_in("UI_GAME_TITLE", l))
		assert_string_contains(_text("SaveButton"), Localization.text_in("UI_DEBUG_SAVE", l))
		var bad: Array[String] = []
		for c: Node in boot.find_children("*", "Control", true, false):
			var t: Variant = c.get("text")
			if t is String and t != "":
				var miss: String = GlyphCheck.missing_chars(t, (c as Control).get_theme_font("font"))
				if miss != "":
					bad.append("%s [%s]: %s" % [c.name, l, miss])
		assert_eq(bad, [] as Array[String], "no tofu after switching to " + l)
		var need: Vector2 = (boot.get_node("Margin") as Control).get_combined_minimum_size()
		assert_lte(need.x, 640.0, l + " fits 640 wide")
		assert_lte(need.y, 360.0, l + " fits 360 high")
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TEST_SETTINGS), OK)
	assert_eq(cfg.get_value("general", "locale"), "zh_Hans", "choice is saved")


func test_language_names_use_their_own_language_and_font() -> void:
	var expected: Dictionary = {"en": "English", "ko": "한국어", "ja": "日本語", "zh_Hans": "简体中文"}
	for l: String in expected:
		var b: Button = boot.get_node("%LangButtons").get_node("Lang_" + l)
		assert_eq(b.text, expected[l])
		assert_eq(b.get_theme_font("font").resource_path, UiFonts.font_path(l))


func test_integer_scale_for_common_screens() -> void:
	assert_eq(DisplayScale.integer_scale(Vector2i(1280, 720)), 2)
	assert_eq(DisplayScale.integer_scale(Vector2i(1280, 800)), 2, "Steam Deck")
	assert_eq(DisplayScale.letterbox(Vector2i(1280, 800)), Vector2i(0, 40), "Steam Deck: 40 px bars top and bottom")
	assert_eq(DisplayScale.integer_scale(Vector2i(1920, 1080)), 3)
	assert_eq(DisplayScale.integer_scale(Vector2i(2560, 1600)), 4)
	assert_eq(DisplayScale.integer_scale(Vector2i(800, 600)), 1)
	assert_eq(DisplayScale.integer_scale(Vector2i(320, 200)), 1, "never below 1")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/scale_mode"), "integer")


func test_save_peek_reads_slot_without_applying() -> void:
	var svc: SaveService = SaveService.new()
	var path: String = _saves().slot_path(SLOT)
	assert_false(svc.peek(path)["exists"])
	_rng().new_career(4242)
	_saves().save_slot(SLOT)
	_rng().new_career(1)
	var info: Dictionary = svc.peek(path)
	assert_true(info["ok"])
	assert_eq(info["career_seed"], "4242")
	assert_eq(info["save_version"], SaveService.SAVE_VERSION)
	assert_eq(_rng().rng.career_seed, 1, "peek does not change the game")


func test_every_key_used_by_the_boot_screen_exists() -> void:
	var src: String = FileAccess.get_file_as_string("res://game/scenes/boot/boot.gd")
	var re: RegEx = RegEx.create_from_string("\"(UI_[A-Z0-9_]+)\"")
	var missing: Array[String] = []
	var found: int = 0
	for m: RegExMatch in re.search_all(src):
		found += 1
		if not Localization.has_key(m.get_string(1), "en"):
			missing.append(m.get_string(1))
	assert_gt(found, 12)
	assert_eq(missing, [] as Array[String])
