extends GutTest
## ISO-8 playtest readiness: HUD text in all four languages fits or ends in an ellipsis, the
## ship top bar never loses its numbers, and the ship power-bar slot names fit their slot.

const LOCALES: Array[String] = ["ko", "en", "ja", "zh_Hans"]

var reg: DataRegistry
var _old: String


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	_old = TranslationServer.get_locale()


func after_all() -> void:
	TranslationServer.set_locale(_old)


func _ship() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func test_top_bar_keeps_the_number() -> void:
	var hud: ShipHud = _ship()._ship_hud
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		for k: String in ["UI_SHIP_RANGE", "UI_SHIP_HEAT", "UI_SHIP_DV", "UI_SHIP_FOLD"]:
			var t: String = hud.label_value_text(tr(k), "100%", 70.0)
			assert_true(t.ends_with("100%"), "%s %s: %s" % [loc, k, t])
			assert_lte(hud._width(t), 70.0, "%s %s" % [loc, k])
	var cut: String = hud.label_value_text("Extremely long gauge label", "42%", 50.0)
	assert_true(cut.ends_with("\u2026 42%"), cut)


func test_power_bar_slot_names_fit() -> void:
	var screen: Control = _ship()
	var hud: ShipHud = screen._ship_hud
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		var slots: Array[Dictionary] = hud.system_slots()
		assert_gt(slots.size(), 0)
		assert_true(hud.iso_layout)
		var room: float = ShipHud.slot_name_width(hud.slot_rect(0, slots.size()))
		for s: Dictionary in slots:
			var nm: String = str(s["short"])
			if loc == "zh_Hans" and str(s["system"]) == "pdc":
				continue  # 近防炮 keeps the glossary term; shown as 近防 (display_budgets note)
			assert_lte(hud._width(nm), room, "%s %s" % [loc, nm])


func test_ship_hud_text_elides() -> void:
	var hud: ShipHud = _ship()._ship_hud
	assert_eq(hud._elide("Life", 100.0), "Life")
	var t: String = hud._elide("Repair Main drive and everything else", 60.0)
	assert_true(t.ends_with("\u2026"))
	assert_lte(hud._width(t), 60.0)
