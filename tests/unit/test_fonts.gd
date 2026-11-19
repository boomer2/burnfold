extends GutTest
## M0-12: Fusion Pixel 12px files, license, import settings, theme, per-language swap, boot rows.

const LANGS: Array[String] = ["en", "ko", "ja", "zh_Hans"]


func after_each() -> void:
	var node: Node = get_tree().root.get_node_or_null("L10n")
	if node != null:
		node.set_locale("en", false)


func test_font_files_and_license_present() -> void:
	for l: String in LANGS:
		assert_true(FileAccess.file_exists(UiFonts.font_path(l)), UiFonts.font_path(l))
	var ofl: String = FileAccess.get_file_as_string("res://fonts/OFL.txt")
	assert_string_contains(ofl, "SIL OPEN FONT LICENSE Version 1.1")
	assert_string_contains(ofl, "Fusion Pixel")
	for lic: String in ["ark-pixel/OFL.txt", "cubic-11/OFL.txt", "galmuri/LICENSE.txt"]:
		assert_true(FileAccess.file_exists("res://fonts/LICENSES/" + lic), lic)


func test_original_font_names_are_kept() -> void:
	for l: String in LANGS:
		var f: FontFile = UiFonts.load_font(l)
		assert_not_null(f)
		if f != null:
			assert_string_starts_with(f.get_font_name(), "Fusion Pixel 12px Prop")


func test_pixel_import_settings() -> void:
	for l: String in LANGS:
		var f: FontFile = UiFonts.load_font(l)
		assert_eq(f.antialiasing, TextServer.FONT_ANTIALIASING_NONE, l + " antialiasing")
		assert_eq(f.hinting, TextServer.HINTING_NONE, l + " hinting")
		assert_eq(f.subpixel_positioning, TextServer.SUBPIXEL_POSITIONING_DISABLED, l + " subpixel")
		assert_false(f.allow_system_fallback, l + " system fallback")
		assert_false(f.multichannel_signed_distance_field)


func test_project_theme_uses_fusion_pixel_12() -> void:
	assert_eq(ProjectSettings.get_setting("gui/theme/custom"), "res://game/ui/theme/default_theme.tres")
	var theme: Theme = ThemeDB.get_project_theme()
	assert_not_null(theme)
	if theme == null:
		return
	assert_eq(theme.default_font_size, 12)
	assert_string_starts_with((theme.default_font as FontFile).get_font_name(), "Fusion Pixel 12px Prop")
	assert_eq(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter"), 0, "Nearest")
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 640)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 360)


func test_language_switch_swaps_theme_font() -> void:
	var node: Node = get_tree().root.get_node_or_null("L10n")
	assert_not_null(node)
	if node == null:
		return
	var theme: Theme = ThemeDB.get_project_theme()
	for l: String in LANGS:
		node.set_locale(l, false)
		assert_eq(theme.default_font.resource_path, UiFonts.font_path(l), l)


func test_sample_text_has_glyphs_in_each_language_font() -> void:
	for l: String in LANGS:
		var f: FontFile = UiFonts.load_font(l)
		var s: String = Localization.text_in("UI_SAVE_BLOCKED_COMBAT", l)
		for i: int in s.length():
			assert_true(f.has_char(s.unicode_at(i)), "%s: '%s'" % [l, s[i]])


func test_boot_scene_shows_all_four_languages() -> void:
	var boot: Control = load("res://game/scenes/boot/boot.tscn").instantiate()
	add_child_autofree(boot)
	var rows: Node = boot.get_node("%Languages")
	assert_eq(rows.get_child_count(), 4)
	for l: String in LANGS:
		var row: Label = rows.get_node("Lang_" + l)
		assert_string_contains(row.text, Localization.text_in("UI_MENU_NEW_CAREER", l))
		assert_eq(row.get_theme_font("font").resource_path, UiFonts.font_path(l))
		assert_eq(row.get_theme_font_size("font_size"), 12)
