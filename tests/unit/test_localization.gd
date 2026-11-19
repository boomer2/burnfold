extends GutTest
## M0-09 localization pipeline tests: CSV import, locale switching, en fallback, missing keys, {placeholders}.

const LANGS: Array[String] = ["en", "ko", "ja", "zh_Hans"]
const TEST_SETTINGS: String = "user://test_settings.cfg"

var loc: Localization
var _extra: Array[Translation] = []


func before_each() -> void:
	loc = Localization.new()
	TranslationServer.set_locale("en")


func after_each() -> void:
	for t: Translation in _extra:
		TranslationServer.remove_translation(t)
	_extra.clear()
	TranslationServer.set_locale("en")
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


func _csv_rows() -> Dictionary:
	var rows: Dictionary = {}
	var f: FileAccess = FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	var hdr: PackedStringArray = f.get_csv_line()
	while not f.eof_reached():
		var r: PackedStringArray = f.get_csv_line()
		if r.size() == hdr.size():
			var d: Dictionary = {}
			for i: int in range(1, hdr.size()):
				d[hdr[i]] = r[i]
			rows[r[0]] = d
	return rows


func _add(locale: String, msgs: Dictionary) -> void:
	var t: Translation = Translation.new()
	t.locale = locale
	for k: String in msgs:
		t.add_message(k, msgs[k])
	TranslationServer.add_translation(t)
	_extra.append(t)


func test_four_translations_are_registered() -> void:
	var paths: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	assert_eq(paths.size(), 4)
	for l: String in LANGS:
		assert_true(TranslationServer.has_translation_for_locale(l, true), "translation for " + l)
	assert_eq(ProjectSettings.get_setting("internationalization/locale/fallback"), "en")


func test_switching_shows_csv_text_in_each_language() -> void:
	var rows: Dictionary = _csv_rows()
	assert_gt(rows.size(), 60)
	for l: String in LANGS:
		assert_eq(loc.set_locale(l), l)
		assert_eq(TranslationServer.get_locale(), l)
		for key: String in ["UI_GAME_TITLE", "UI_MENU_CONTINUE", "UI_SAVE_BLOCKED_COMBAT"]:
			assert_eq(tr(key), rows[key][l], "%s [%s]" % [key, l])
			assert_eq(loc.text(key), rows[key][l])


func test_zh_hans_code_and_os_locale_mapping() -> void:
	assert_eq(Localization.match_supported("zh_Hans"), "zh_Hans")
	assert_eq(Localization.match_supported("zh_CN"), "zh_Hans")
	assert_eq(Localization.match_supported("zh"), "zh_Hans")
	assert_eq(Localization.match_supported("ko_KR"), "ko")
	assert_eq(Localization.match_supported("ja_JP"), "ja")
	assert_eq(Localization.match_supported("en_US"), "en")
	assert_eq(Localization.match_supported("fr_FR"), "")
	assert_eq(Localization.default_for_os("fr_FR"), "en")
	assert_eq(Localization.default_for_os("ko_KR"), "ko")


func test_every_csv_key_has_text_in_every_language() -> void:
	var keys: PackedStringArray = Localization.csv_keys()
	assert_eq(keys.size(), _csv_rows().size())
	var report: Dictionary = Localization.audit(keys)
	for l: String in LANGS:
		assert_eq(report[l], PackedStringArray(), "missing in " + l)


func test_missing_translation_falls_back_to_english() -> void:
	_add("en", {"TEST_ONLY_EN": "English only"})
	_add("ko", {"TEST_BOTH": "둘 다"})
	_add("en", {"TEST_BOTH": "Both"})
	loc.set_locale("ko")
	assert_eq(loc.text("TEST_ONLY_EN"), "English only")
	assert_eq(loc.text("TEST_BOTH"), "둘 다")
	assert_eq(Localization.missing_in("ko", PackedStringArray(["TEST_ONLY_EN", "TEST_BOTH"])), PackedStringArray(["TEST_ONLY_EN"]))
	assert_true(loc.missing_keys.is_empty(), "fallback text is not a missing key")


func test_unknown_key_is_detected_and_shown_as_key() -> void:
	assert_eq(loc.text("NOPE_NOT_A_KEY"), "NOPE_NOT_A_KEY")
	assert_push_warning("missing key 'NOPE_NOT_A_KEY'")
	loc.text("NOPE_NOT_A_KEY")
	assert_push_warning_count(1, "reported once, counted every time")
	assert_eq(loc.missing_keys.get("NOPE_NOT_A_KEY"), 2)


func test_placeholders_are_filled() -> void:
	loc.set_locale("ko")
	var rows: Dictionary = _csv_rows()
	assert_eq(loc.text("UI_NOTORIETY_VALUE", {"value": 7}), String(rows["UI_NOTORIETY_VALUE"]["ko"]).replace("{value}", "7"))
	assert_eq(Localization.format("{a} and {b}", {"a": "x"}), "x and {b}", "unknown placeholder stays visible")


func test_unsupported_locale_is_rejected() -> void:
	loc.set_locale("ja")
	assert_eq(loc.set_locale("fr"), "")
	assert_push_error("unsupported locale 'fr'")
	assert_eq(TranslationServer.get_locale(), "ja", "language unchanged")


func test_l10n_autoload_saves_and_restores_choice() -> void:
	var node: Node = get_tree().root.get_node_or_null("L10n")
	assert_not_null(node)
	if node == null:
		return
	var old_path: String = node.settings_path
	node.settings_path = TEST_SETTINGS
	watch_signals(node)
	assert_eq(node.set_locale("zh_CN"), "zh_Hans")
	assert_signal_emitted_with_parameters(node, "locale_changed", ["zh_Hans"])
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(TEST_SETTINGS), OK)
	assert_eq(cfg.get_value("general", "locale"), "zh_Hans")
	TranslationServer.set_locale("en")
	assert_eq(node.apply_saved_or_default(), "zh_Hans")
	assert_eq(TranslationServer.get_locale(), "zh_Hans")
	node.settings_path = old_path


func test_scenes_and_code_use_keys_not_display_text() -> void:
	var key_re: RegEx = RegEx.create_from_string("^[A-Z][A-Z0-9_]*$")
	var scene_re: RegEx = RegEx.create_from_string("^(text|tooltip_text|placeholder_text|title) = \"(.*)\"$")
	var code_re: RegEx = RegEx.create_from_string("\\.(text|tooltip_text|placeholder_text)\\s*=\\s*\"([^\"]*)\"\\s*(#.*)?$")
	var bad: Array[String] = []
	for path: String in _files("res://game"):
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i: int in lines.size():
			var line: String = lines[i].strip_edges()
			var m: RegExMatch = scene_re.search(line) if path.ends_with(".tscn") else code_re.search(line)
			if m != null and m.get_string(2) != "" and key_re.search(m.get_string(2)) == null:
				bad.append("%s:%d: %s" % [path, i + 1, line])
	assert_eq(bad, [] as Array[String], "use a strings.csv key (e.g. tr(\"UI_...\")) instead of display text")


func _files(dir: String) -> Array[String]:
	var out: Array[String] = []
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return out
	for f: String in d.get_files():
		if f.ends_with(".tscn") or f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub: String in d.get_directories():
		out.append_array(_files(dir.path_join(sub)))
	return out
