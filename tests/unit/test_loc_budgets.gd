extends GutTest
## M0-10 (Godot side): every string, with placeholders filled by worst-case samples, fits its pixel
## budget when drawn with its own language's Fusion Pixel 12px font (Font.get_string_size).
## Budgets: res://localization/display_budgets.json (same file tools/validate_data.py uses).

const BUDGETS: String = "res://localization/display_budgets.json"

var cfg: Dictionary


func before_all() -> void:
	cfg = JSON.parse_string(FileAccess.get_file_as_string(BUDGETS))


func _rows() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var f: FileAccess = FileAccess.open(Localization.STRINGS_CSV, FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var r: PackedStringArray = f.get_csv_line()
		if r.size() == 5 and r[0] != "":
			out.append(r)
	return out


func _units_for(key: String) -> int:
	for rule: Dictionary in cfg["rules"]:
		if RegEx.create_from_string(rule["match"]).search(key) != null:
			return int(rule["units"])
	return -1


func test_budget_file_is_valid() -> void:
	assert_eq(int(cfg["_meta"]["schema_version"]), 1)
	assert_eq(int(cfg["unit_px"]), 6, "full-width CJK char = 2 units = 12 px")
	assert_eq(int(cfg["font_size"]), UiFonts.SIZE)
	assert_gt((cfg["rules"] as Array).size(), 8)


func test_every_key_has_a_budget_rule() -> void:
	var none: Array[String] = []
	for r: PackedStringArray in _rows():
		if _units_for(r[0]) < 0:
			none.append(r[0])
	assert_eq(none, [] as Array[String])


func test_every_string_fits_its_pixel_budget_in_every_language() -> void:
	var langs: PackedStringArray = ["en", "ko", "ja", "zh_Hans"]
	var fonts: Array[Font] = []
	for l: String in langs:
		fonts.append(UiFonts.load_font(l))
	var unit_px: int = int(cfg["unit_px"])
	var size: int = int(cfg["font_size"])
	var over: Array[String] = []
	var checked: int = 0
	for r: PackedStringArray in _rows():
		var budget: int = _units_for(r[0]) * unit_px
		for i: int in langs.size():
			var text: String = Localization.format(r[i + 1], cfg["placeholder_samples"])
			var w: float = fonts[i].get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			checked += 1
			if w > budget:
				over.append("%s [%s]: %dpx > %dpx" % [r[0], langs[i], int(w), budget])
	assert_gt(checked, 250)
	assert_eq(over, [] as Array[String])


func test_measurement_catches_an_overflow() -> void:
	var f: Font = UiFonts.load_font("ko")
	var long_text: String = "게임을 완전히 끝내고 바탕 화면으로 돌아가기"
	var w: float = f.get_string_size(long_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	assert_gt(w, float(_units_for("UI_MENU_QUIT") * int(cfg["unit_px"])), "a 24-unit menu button cannot hold this")
	assert_eq(int(f.get_string_size("가", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x), 12, "full-width = 12 px")
