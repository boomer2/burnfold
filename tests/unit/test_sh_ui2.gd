extends GutTest
## SH-UI2: frameless HUD, weapon cards, and no cut-off text in any locale.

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


func test_no_text_is_cut_in_any_locale() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	assert_true(hud.iso_layout)
	# Worst case: weapons locked on, crew busy, a long log, radiators out.
	screen.combat.paused = true
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		screen.refresh()
		hud.log_lines = PackedStringArray([tr("UI_SHIP_LOG_POWER"), tr("UI_SHIP_LOG_AIM"), tr("UI_SHIP_LOG_RADIATORS"), tr("UI_SHIP_LOG_CREW"), tr("UI_PAUSE_WEAPON_CHARGED"), tr("UI_PAUSE_FIRE_STARTED")])
		hud.cut_count = -1
		hud.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_ne(hud.cut_count, -1, "the HUD drew (%s)" % loc)
		assert_eq(hud.cut_count, 0, "%s cut text: %s" % [loc, str(hud.cut_log)])


func test_every_slot_name_fits_its_card_or_chip() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		var slots: Array[Dictionary] = hud.system_slots()
		assert_gt(slots.size(), 0)
		for i: int in slots.size():
			var sr: Rect2 = hud.slot_rect(i, slots.size())
			var nm: String = str(slots[i]["short"])
			assert_lte(hud._width(nm), ShipHud.slot_name_room(sr, slots[i]), "%s %s" % [loc, nm])


func test_weapon_cards_are_the_weapons_and_the_pdc() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	var cards: Array[String] = []
	var chips: Array[String] = []
	for sl: Dictionary in hud.system_slots():
		if bool(sl["card"]):
			cards.append(str(sl["id"]))
		else:
			chips.append(str(sl["id"]))
	assert_eq(cards, ["rail_a", "rail_b", "pdc"] as Array[String])
	assert_true(chips.has("bridge") and chips.has("fold") and chips.has("life"), "other systems stay reachable as chips")
	# Every slot is clickable at its own centre, cards and chips alike, without overlaps.
	var slots: Array[Dictionary] = hud.system_slots()
	for i: int in slots.size():
		var sr: Rect2 = hud.slot_rect(i, slots.size())
		assert_eq(hud.system_at(sr.get_center()), str(slots[i]["id"]))
		for j: int in range(i + 1, slots.size()):
			assert_false(sr.intersects(hud.slot_rect(j, slots.size())), "%s overlaps %s" % [slots[i]["id"], slots[j]["id"]])
	assert_eq(hud.system_at(Vector2(100, 100)), "")


func test_weapon_icons_are_distinct_and_drawn() -> void:
	var seen: Dictionary = {}
	for kind: String in ["railgun", "torpedo", "emp", "pdc", "laser", "generic"]:
		var img: Image = ShipWeaponIcons.image(kind)
		assert_eq(img.get_size(), Vector2i(ShipWeaponIcons.W, ShipWeaponIcons.H))
		var opaque: int = 0
		for y: int in img.get_height():
			for x: int in img.get_width():
				if img.get_pixel(x, y).a > 0.5:
					opaque += 1
		assert_gt(opaque, 30, "%s has pixels" % kind)
		seen[hash(img.get_data())] = true
	assert_eq(seen.size(), 6, "six different icons")
	assert_eq(ShipWeaponIcons.kind_for("rail_light", "railgun_mount"), "railgun")
	assert_eq(ShipWeaponIcons.kind_for("torpedo_emp", "torpedo_bay"), "emp")
	assert_eq(ShipWeaponIcons.kind_for("", "pdc"), "pdc")


func test_log_wraps_instead_of_cutting() -> void:
	var hud: ShipHud = _screen()._ship_hud
	var lines: PackedStringArray = hud.wrap_text("Radiators toggled and everything else too", 100.0)
	assert_gt(lines.size(), 1)
	for l: String in lines:
		assert_lte(hud._width(l), 100.0, l)
	assert_eq(" ".join(lines), "Radiators toggled and everything else too")
	var cjk: PackedStringArray = hud.wrap_text("電力を変更しました電力を変更しました", 60.0)
	assert_gt(cjk.size(), 1)
	assert_eq("".join(cjk), "電力を変更しました電力を変更しました")


func test_hud_has_no_frame_images_and_still_clicks() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	assert_eq(screen.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	# Crew card, weapon card, chip.
	var ids: Array[String] = []
	for cid: String in screen.combat.player_crew.member_ids():
		ids.append(cid)
	assert_eq(hud.crew_at(ShipHudLayout.roster_card(1).get_center()), ids[1])
	var slots: Array[Dictionary] = hud.system_slots()
	assert_true(screen._click(hud.slot_rect(1, slots.size()).get_center()))
	assert_eq(screen.player_cursor, str(slots[1]["id"]))
	var chip: int = -1
	for i: int in slots.size():
		if str(slots[i]["id"]) == "life":
			chip = i
	assert_true(screen._click(hud.slot_rect(chip, slots.size()).get_center()))
	assert_eq(screen.player_cursor, "life")


func test_crew_card_task_line_fits_for_every_task_and_room() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	var room_w: float = ShipHudLayout.roster_card(0).size.x - 8.0
	var cell_w: float = floorf((ShipHudLayout.ISO_TARGET.size.x - 8.0) / 3.0) - 2.0
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		var verbs: Array[String] = []
		for task: String in ["idle", "repair", "extinguish", "seal"]:
			verbs.append(hud._task_verb({"task": task, "alive": true}))
		verbs.append(hud._task_verb({"task": "idle", "alive": false}))
		var wheres: Array[String] = []
		for ship: ShipState in [screen.combat.player, screen.combat.enemy]:
			for rid: String in ship.rooms.keys():
				wheres.append(hud._short_system(str(ship.rooms[rid].get("system", "")), rid))
		var worst_where: float = 0.0
		for w: String in wheres:
			worst_where = maxf(worst_where, hud._width(w))
		for v: String in verbs:
			assert_lte(hud._width(v) + 4.0 + 5.0 + worst_where, room_w, "%s card line %s" % [loc, v])
			assert_lte(hud._width(v), cell_w, "%s enemy cell %s" % [loc, v])
		assert_lte(hud._width(hud._task_verb({"task": "move", "alive": true})), cell_w, "%s move" % loc)
		assert_lte(hud._width(hud.crew_name({"captain": true}, 0)), room_w, loc)
		assert_lte(hud._width(tr("SPECIES_TURGAN_NAME")), room_w, loc)
