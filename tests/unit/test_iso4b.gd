extends GutTest
## ISO-4b: our own HUD frames, crew portraits + roster, target panel, board number tags.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func _count(img: Image, pred: Callable) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if pred.call(img.get_pixel(x, y)):
				n += 1
	return n


func test_iso_layout_has_roster_and_still_tiles() -> void:
	assert_false(ShipHudLayout.iso_any_overlap())
	var view: Rect2 = Rect2(Vector2.ZERO, Vector2(ShipHudLayout.VIEW))
	for r: Rect2 in ShipHudLayout.iso_rects():
		assert_true(view.encloses(r), "%s on screen" % r)
	for i: int in ShipHudLayout.ROSTER_CARDS:
		var c: Rect2 = ShipHudLayout.roster_card(i)
		assert_true(ShipHudLayout.ISO_ROSTER.encloses(c), "card %d inside the roster" % i)
		assert_gte(c.size.y, 30.0, "room for a 24px portrait")
	assert_true(ShipHudLayout.ISO_SYS.encloses(ShipHudLayout.sys_inner(true)))
	# A-08 (placeholder / top-down) bars are untouched.
	assert_eq(ShipHudLayout.sys_rect(false), ShipHudLayout.SYS)
	assert_eq(ShipHudLayout.log_rect(false), ShipHudLayout.LOG)
	assert_eq(ShipHudLayout.sys_inner(false), Rect2(8, 276, 448, 54))


func test_frame_plate_shapes() -> void:
	var img: Image = IsoHudStyle.frame_image(Vector2i(120, 40), IsoHudStyle.OWN, {"tab": 30, "hazard": true})
	assert_eq(img.get_size(), Vector2i(120, 40))
	# Chamfered top-left / bottom-right corners are cut; the other two are square.
	assert_eq(img.get_pixel(0, 0).a, 0.0)
	assert_eq(img.get_pixel(119, 39).a, 0.0)
	assert_eq(img.get_pixel(119, 0), IsoHudStyle.INK)
	assert_eq(img.get_pixel(0, 39), IsoHudStyle.INK)
	# Ink rim, lit top bevel, dark bottom bevel.
	assert_eq(img.get_pixel(60, 0), IsoHudStyle.INK)
	assert_eq(img.get_pixel(60, 1), IsoHudStyle.BEVEL_HI)
	assert_eq(img.get_pixel(60, 38), IsoHudStyle.BEVEL_LO)
	# Bright steel corner brackets and the tab's side accent.
	assert_eq(img.get_pixel(116, 2), IsoHudStyle.STEEL)
	assert_eq(img.get_pixel(3, 8), IsoHudStyle.OWN)
	assert_gt(_count(img, func(c: Color) -> bool: return c.is_equal_approx(IsoHudStyle.HAZARD_Y)), 10, "hazard tick")
	var hollow: Image = IsoHudStyle.frame_image(Vector2i(100, 60), IsoHudStyle.FOE, {"hollow": true})
	assert_eq(hollow.get_pixel(50, 30).a, 0.0, "board frames leave the board visible")


func test_portraits_are_distinct_and_on_palette() -> void:
	var looks: Array[String] = ["captain", "deckhand", "turgan"]
	var imgs: Array[Image] = []
	for i: int in looks.size():
		var img: Image = CrewPortraitPainter.portrait(looks[i], false, i + 1)
		assert_eq(img.get_size(), Vector2i(24, 24))
		var skin: Color = CrewPortraitPainter.LOOKS[looks[i]]["skin"]
		assert_gt(_count(img, func(c: Color) -> bool: return c.is_equal_approx(skin)), 12, "%s face shows (visor up)" % looks[i])
		assert_gt(_count(img, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.BAND)), 6, "red bands")
		assert_gt(_count(img, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.SUIT_P)), 20, "cool-white suit")
		imgs.append(img)
	for a: int in imgs.size():
		for b: int in range(a + 1, imgs.size()):
			var diff: int = 0
			for y: int in 24:
				for x: int in 24:
					if not imgs[a].get_pixel(x, y).is_equal_approx(imgs[b].get_pixel(x, y)):
						diff += 1
			assert_gt(diff, 40, "%s vs %s look different (%d px)" % [looks[a], looks[b], diff])
	var e: Image = CrewPortraitPainter.portrait("enemy", true, 0)
	assert_eq(_count(e, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.BAND)), 0, "no red bands on enemies")
	assert_gt(_count(e, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.AMBER) or c.is_equal_approx(CrewPortraitPainter.AMBER_HI)), 10, "amber pads / visor")
	assert_eq(_count(e, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.LOOKS["captain"]["skin"])), 0, "visor closed")
	var dead: Image = CrewPortraitPainter.portrait("captain", false, 1, true)
	assert_eq(_count(dead, func(c: Color) -> bool: return c.is_equal_approx(CrewPortraitPainter.BAND)), 0, "fallen portrait is greyed")


func test_roster_cards_click_to_select_crew() -> void:
	var screen: Control = _screen()
	screen.refresh()
	var hud: ShipHud = screen._ship_hud
	var ids: Array[String] = screen.combat.player_crew.member_ids()
	for i: int in ids.size():
		assert_eq(hud.crew_at(ShipHudLayout.roster_card(i).get_center()), ids[i])
	assert_eq(hud.crew_at(Vector2(2, 2)), "")
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = ShipHudLayout.roster_card(2).get_center()
	assert_true(screen.handle_event(ev))
	assert_eq(screen.selected_crew, ids[2])
	assert_eq(hud.selected_crew, ids[2])
	assert_eq(screen.player_cursor, str(screen.combat.player_crew.member(ids[2])["room"]))


func test_assign_prefers_the_selected_crew() -> void:
	var screen: Control = _screen()
	var ids: Array[String] = screen.combat.player_crew.member_ids()
	screen.select_crew(ids[2])
	screen.player_cursor = "drive"
	assert_eq(screen._idle_crew(), ids[2])
	screen._assign_crew()
	assert_ne(str(screen.combat.player_crew.member(ids[2])["task"]), "idle", "the picked crew member got the job")
	assert_eq(str(screen.combat.player_crew.member(ids[1])["task"]), "idle")


func test_board_number_tags_follow_the_roster() -> void:
	var screen: Control = _screen()
	var ids: Array[String] = screen.combat.player_crew.member_ids()
	screen.select_crew(ids[1])
	var map: ShipMapView = screen._map
	map._process(0.0)
	for i: int in ids.size():
		var spr: IsoCrewSprite = map._crew_nodes["player:%s" % ids[i]] as IsoCrewSprite
		assert_eq(spr.tag, i + 1)
		assert_eq(spr.tag_selected, i == 1)
		# The plate sits above the helmet.
		assert_lt(spr.tag_pos().y + 9.0, -float(IsoCrewPainter.body_h_v(spr.tw, spr.variant)) + 1.0)
	for k: Variant in map._crew_nodes.keys():
		if str(k).begins_with("enemy"):
			assert_eq((map._crew_nodes[k] as IsoCrewSprite).tag, 0, "no tags on enemies")


func test_target_panel_icons_and_strings() -> void:
	for sys: String in IsoShipPainter.MACHINE_SYSTEMS:
		var ic: Image = IsoShipPainter.badge_icon(sys)
		assert_not_null(ic, sys)
		assert_eq(ic.get_size(), Vector2i(9, 9))
	assert_null(IsoShipPainter.badge_icon("nope"))
	for key: String in ["UI_CREW_TASK_IDLE", "UI_CREW_TASK_MOVE", "UI_CREW_DEAD", "UI_CREW_NAME_CAPTAIN", "UI_CREW_NAME_DECKHAND", "UI_SHIP_LOG_TITLE", "UI_SHIP_GUN_IDLE"]:
		for loc: String in ["en", "ko"]:
			TranslationServer.set_locale(loc)
			assert_ne(tr(key), key, "%s translated (%s)" % [key, loc])
	TranslationServer.set_locale("en")
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	var m: Dictionary = screen.combat.player_crew.member(screen.combat.player_crew.member_ids()[0])
	assert_eq(hud.crew_name(m, 0), tr("UI_CREW_NAME_CAPTAIN"))
	assert_true(hud._task_text(m, screen.combat.player).begins_with(tr("UI_CREW_TASK_IDLE")))
	m["alive"] = false
	assert_eq(hud._task_text(m, screen.combat.player), tr("UI_CREW_DEAD"))
