extends GutTest
## SH-UI3: speed/pause buttons, fire/breach alerts, readable chips, tooltips (visual only).

const LOCALES: Array[String] = ["en", "ko", "ja", "zh_Hans"]

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	TranslationServer.set_locale("en")


func _screen() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func test_speed_cluster_fits_with_top_fields_in_every_locale() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		screen.refresh()
		var used: float = 3.0
		var labels: Array[String] = [
			tr("UI_SHIP_PLAYER"), tr("UI_SHIP_ENEMY"), tr("UI_SHIP_POWER"),
			tr("UI_SHIP_RANGE"), tr("UI_SHIP_HEAT"), tr("UI_SHIP_DV"), tr("UI_SHIP_FOLD"),
		]
		var worsts: Array[String] = ["99/99", "99/99", "9/9", "999", "100%", "99", "100%"]
		for i: int in labels.size():
			used += hud._width("%s %s" % [labels[i], worsts[i]]) + 10.0
		var cluster: Rect2 = ShipHudLayout.speed_cluster()
		assert_gt(cluster.position.x, used, "%s top fields collide with the speed cluster" % loc)
		assert_eq(ShipHudLayout.speed_at(cluster.get_center()), "2")
		assert_eq(ShipHudLayout.speed_at(ShipHudLayout.speed_button("pause").get_center()), "pause")
		assert_eq(ShipHudLayout.speed_at(ShipHudLayout.speed_button("1").get_center()), "1")
		assert_eq(ShipHudLayout.speed_at(ShipHudLayout.speed_button("3").get_center()), "3")
		assert_eq(ShipHudLayout.speed_at(Vector2(8, 8)), "")


func test_speed_and_pause_buttons_are_clickable() -> void:
	var screen: Control = _screen()
	assert_true(screen.combat.paused)
	assert_eq(screen.playback_speed, 1)
	assert_true(screen._click(ShipHudLayout.speed_button("2").get_center()))
	assert_eq(screen.playback_speed, 2)
	assert_true(screen.combat.paused)
	assert_true(screen._click(ShipHudLayout.speed_button("pause").get_center()))
	assert_false(screen.combat.paused)
	assert_true(screen._click(ShipHudLayout.speed_button("3").get_center()))
	assert_eq(screen.playback_speed, 3)
	assert_false(screen.combat.paused)


func test_playback_speed_only_changes_wall_clock_step() -> void:
	var screen: Control = _screen()
	screen.combat.apply({"op": "resume"})
	var hz: int = screen.combat.tick_hz
	var ticks0: int = screen.combat.ticks
	screen.live = true
	screen.playback_speed = 3
	screen._accum = 0.0
	screen._process(1.0 / float(hz))  # one 1x step of time → three 3x ticks
	assert_eq(screen.combat.ticks, ticks0 + 3)
	screen.playback_speed = 1
	screen._process(1.0 / float(hz))
	assert_eq(screen.combat.ticks, ticks0 + 4)


func test_alerts_list_fire_and_breach_and_clicks_select_the_room() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	assert_eq(hud.alert_items().size(), 0)
	assert_eq(hud.alert_rect(), Rect2())
	assert_eq(hud.alert_at(Vector2(20, 280)), "")
	screen.combat.player_hazards.ignite("life")
	screen.combat.player_hazards.breach("drive")
	screen.refresh()
	var items: Array[Dictionary] = hud.alert_items()
	assert_eq(items.size(), 2)
	assert_eq(str(items[0]["kind"]), "fire")
	assert_eq(str(items[0]["room"]), "life")
	assert_eq(str(items[1]["kind"]), "breach")
	assert_eq(str(items[1]["room"]), "drive")
	var r: Rect2 = hud.alert_rect()
	assert_false(r == Rect2())
	assert_true(r.position.y >= ShipHudLayout.ISO_TOP.end.y)
	assert_true(r.end.y <= ShipHudLayout.ISO_ROSTER.position.y)
	# First row is fire → life.
	var fire_at: Vector2 = Vector2(r.position.x + 20.0, r.position.y + 16.0 + 6.0)
	assert_eq(hud.alert_at(fire_at), "life")
	assert_true(screen._click(fire_at))
	assert_eq(screen.player_cursor, "life")
	var breach_at: Vector2 = Vector2(r.position.x + 20.0, r.position.y + 16.0 + 13.0 + 6.0)
	assert_eq(hud.alert_at(breach_at), "drive")
	assert_true(screen._click(breach_at))
	assert_eq(screen.player_cursor, "drive")


func test_chips_are_two_rows_and_show_power_without_overlap() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	assert_eq(ShipHudLayout.CHIP_ROWS, 2)
	var slots: Array[Dictionary] = hud.system_slots()
	var chips: Array[Rect2] = []
	for i: int in slots.size():
		if bool(slots[i]["card"]):
			continue
		var sr: Rect2 = hud.slot_rect(i, slots.size())
		chips.append(sr)
		assert_gte(sr.size.y, 24.0, "chip is tall enough for a name + power row")
		assert_lte(hud._width(str(slots[i]["short"])), ShipHud.slot_name_room(sr, slots[i]), str(slots[i]["short"]))
	assert_gte(chips.size(), 6)
	for i: int in chips.size():
		for j: int in range(i + 1, chips.size()):
			assert_false(chips[i].intersects(chips[j]), "chips overlap")


func test_tooltips_stay_on_screen_and_prefer_not_covering_the_anchor() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	screen.combat.player_hazards.ignite("life")
	screen.refresh()
	# A weapon card, a chip, a speed button, an alert.
	var anchors: Array[Rect2] = [
		ShipHudLayout.speed_button("pause"),
		ShipHudLayout.weapon_card(0, 3),
		hud.alert_rect(),
	]
	var life_i: int = -1
	var slots: Array[Dictionary] = hud.system_slots()
	for i: int in slots.size():
		if str(slots[i]["id"]) == "life":
			life_i = i
	assert_ne(life_i, -1)
	anchors.append(hud.slot_rect(life_i, slots.size()))
	var view: Rect2 = Rect2(0, 0, 640, 360)
	for a: Rect2 in anchors:
		var tip: Dictionary = hud.hover_tip(a.get_center())
		assert_false(tip.is_empty(), "tooltip at %s" % str(a))
		assert_gt((tip["lines"] as PackedStringArray).size(), 0)
		hud.debug_hover = a.get_center()
		hud.cut_count = -1
		hud.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(hud.cut_count, 0, "tooltip must not count as cut text: %s" % str(hud.cut_log))
		var box: Rect2 = hud._tooltip_rect(tip["rect"] as Rect2, Vector2(80, 28))
		assert_true(view.encloses(box) or view.grow(0.5).encloses(box), "tooltip off screen %s" % str(box))


func test_no_new_text_is_cut_with_alerts_in_any_locale() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	screen.combat.paused = true
	screen.combat.player_hazards.ignite("life")
	screen.combat.player_hazards.breach("drive")
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		screen.refresh()
		hud.log_lines = PackedStringArray([tr("UI_SHIP_LOG_POWER"), tr("UI_SHIP_LOG_AIM"), tr("UI_PAUSE_FIRE_STARTED")])
		hud.cut_count = -1
		hud.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(hud.cut_count, 0, "%s cut text: %s" % [loc, str(hud.cut_log)])
