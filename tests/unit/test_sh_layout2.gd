extends GutTest
## SH-LAYOUT2: roster on top, boards side by side at one scale, log bottom-left,
## enemy crew drawn with the updated slim crew art (visual only).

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


func _diff(a: Image, b: Image) -> int:
	var n: int = 0
	for y: int in mini(a.get_height(), b.get_height()):
		for x: int in mini(a.get_width(), b.get_width()):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				n += 1
	return n


func test_layout_rows_roster_top_log_bottom() -> void:
	assert_false(ShipHudLayout.iso_any_overlap())
	assert_lt(ShipHudLayout.ISO_ROSTER.end.y, ShipHudLayout.ISO_PLAYER.position.y, "crew cards above the boards")
	assert_lt(ShipHudLayout.ISO_TARGET.end.y, ShipHudLayout.ISO_ENEMY.position.y, "target strip above the enemy board")
	assert_gte(ShipHudLayout.ISO_LOG.position.y, ShipHudLayout.ISO_PLAYER.end.y, "log below the boards")
	assert_eq(ShipHudLayout.ISO_LOG.position.x, 0.0, "log bottom-left")
	assert_eq(ShipHudLayout.ISO_PLAYER.end.x + 2.0, ShipHudLayout.ISO_ENEMY.position.x)
	assert_gte(ShipHudLayout.ISO_ENEMY.size.y, 200.0, "enemy board is a real board, not an inset")


func test_both_boards_share_one_tile_width_and_fit() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	var pm: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var em: Dictionary = map.view_metrics(screen.combat.enemy, map.area_for(true))
	assert_eq(int(pm["cell"]), int(em["cell"]))
	for pair: Array in [[pm, map.area_for(false)], [em, map.area_for(true)]]:
		var m: Dictionary = pair[0]
		var e: Rect2 = m["extent"]
		assert_true((pair[1] as Rect2).encloses(Rect2((m["origin"] as Vector2) + e.position, e.size)))


func test_enemy_crew_use_the_updated_crew_art() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	var n: int = 0
	for k: Variant in map._crew_nodes.keys():
		if not str(k).begins_with("enemy:"):
			continue
		var spr: IsoCrewSprite = map._crew_nodes[k] as IsoCrewSprite
		assert_true(spr.is_enemy)
		assert_true(IsoCrewPainter.is_work_suit(spr.variant), "%s uses the work-suit figure (was the old helmeted hardsuit)" % k)
		n += 1
	assert_gt(n, 1)


func test_enemy_figure_is_slim_and_tinted_not_the_old_hardsuit() -> void:
	var v: String = IsoCrewPainter.work_suit_variant(0, "deckhand")
	var old_img: Image = (IsoCrewPainter.frame(true, 24, 2, "idle", 0, "") as Dictionary)["image"]
	var new_img: Image = (IsoCrewPainter.frame(true, 24, 2, "idle", 0, v) as Dictionary)["image"]
	var player_img: Image = (IsoCrewPainter.frame(false, 24, 2, "idle", 0, v) as Dictionary)["image"]
	assert_gt(_diff(old_img, new_img), 20, "enemy no longer draws the old hardsuit")
	assert_gt(_diff(player_img, new_img), 20, "enemy stays distinguishable from the player's crew")
	var pe: Dictionary = IsoCrewPainter.work_suit_palette(v, true)
	var pp: Dictionary = IsoCrewPainter.work_suit_palette(v, false)
	assert_ne(pe["band"], pp["band"], "enemy band colour")
	assert_ne(pe["suit"], pp["suit"], "enemy suit tint")


func test_enemy_portrait_uses_bare_head_bust() -> void:
	var old_p: Image = CrewPortraitPainter.portrait("human", true, 0)
	var new_p: Image = CrewPortraitPainter.portrait("human", true, 0, false, 0)
	var player_p: Image = CrewPortraitPainter.portrait("human", false, 0, false, 0)
	assert_gt(_diff(old_p, new_p), 30, "enemy crew bust differs from the old helmet bust")
	assert_gt(_diff(player_p, new_p), 30, "enemy bust differs from the player bust")
	# CQB path (no suit index) keeps its look.
	assert_eq(_diff(old_p, CrewPortraitPainter.portrait("human", true, 0, false, -1)), 0)


func test_target_strip_and_log_text_fit_in_every_locale() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	assert_gt(hud.target_crew_cell_w(), 40.0)
	for loc: String in LOCALES:
		TranslationServer.set_locale(loc)
		screen.refresh()
		hud.log_lines = PackedStringArray([tr("UI_SHIP_LOG_POWER"), tr("UI_SHIP_LOG_AIM"), tr("UI_SHIP_LOG_RADIATORS"), tr("UI_SHIP_LOG_CREW")])
		hud.cut_count = -1
		hud.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_ne(hud.cut_count, -1, "the HUD drew (%s)" % loc)
		assert_eq(hud.cut_count, 0, "%s cut text: %s" % [loc, str(hud.cut_log)])


func test_alert_plate_sits_above_the_log_on_the_player_board() -> void:
	var screen: Control = _screen()
	var hud: ShipHud = screen._ship_hud
	screen.combat.player_hazards.ignite("life")
	screen.combat.player_hazards.breach("drive")
	screen.refresh()
	var r: Rect2 = hud.alert_rect()
	assert_false(r == Rect2())
	assert_lte(r.end.y, ShipHudLayout.ISO_LOG.position.y)
	assert_gte(r.position.y, ShipHudLayout.ISO_PLAYER.position.y)
	assert_lte(r.end.x, ShipHudLayout.ISO_PLAYER.end.x)
