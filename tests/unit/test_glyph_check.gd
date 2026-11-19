extends GutTest
## M0-11: every character in strings.csv exists in its language's Fusion Pixel font (Font.has_char).

const FIXTURE: String = "res://tests/fixtures/loc_missing_glyph/strings.csv"


func test_all_strings_are_drawable_in_their_language_font() -> void:
	assert_eq(GlyphCheck.audit_csv(), PackedStringArray())


func test_fixture_with_one_missing_character_fails() -> void:
	var problems: PackedStringArray = GlyphCheck.audit_csv(FIXTURE)
	assert_eq(problems.size(), 1, str(problems))
	if problems.size() == 1:
		assert_string_starts_with(problems[0], "UI_TEST_MISSING_GLYPH [zh_Hans]")
		assert_string_contains(problems[0], "U+20000")


func test_missing_chars_ignores_line_breaks_and_dedupes() -> void:
	var font: FontFile = UiFonts.load_font("ko")
	assert_eq(GlyphCheck.missing_chars("번폴드\n새 커리어\t", font), "")
	var rare: String = String.chr(0x20000)
	assert_eq(GlyphCheck.missing_chars("a" + rare + "b" + rare, font), rare)


func test_python_and_godot_checks_use_the_same_fonts() -> void:
	var py: String = FileAccess.get_file_as_string("res://tools/validate_data.py")
	for l: String in Localization.SUPPORTED:
		assert_string_contains(py, "\"%s\": \"%s\"" % [l, UiFonts.font_path(l).get_file()], l)


func test_validator_runs_in_ci() -> void:
	var ci: String = FileAccess.get_file_as_string("res://.github/workflows/ci.yml")
	assert_string_contains(ci, "pip install -r tools/requirements.txt")
	assert_string_contains(ci, "python3 tools/validate_data.py --strict")
	assert_string_contains(ci, "python3 -m unittest discover -s tools/tests")
	assert_string_contains(ci, "tools/import.sh", "fresh-checkout import must not log missing-import errors")
