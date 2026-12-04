extends GutTest
## SH-CREW: ship-screen player crew wear coloured work suits that match their tag / HUD card.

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


func test_suit_colours_follow_the_tag_colours_and_differ() -> void:
	assert_eq(IsoCrewPainter.WORK_SUIT_BASE.size(), IsoHudStyle.TAG_COLORS.size())
	for i: int in IsoCrewPainter.WORK_SUIT_BASE.size():
		var s: Color = IsoCrewPainter.WORK_SUIT_BASE[i]
		var t: Color = IsoHudStyle.TAG_COLORS[i]
		var dh: float = absf(s.h - t.h)
		assert_lt(minf(dh, 1.0 - dh), 0.08, "suit %d has its tag's hue" % i)
		# Reads on the dark navy floors: clearly brighter than the floor.
		assert_gt(s.get_luminance(), 0.3, "suit %d is bright enough" % i)
		for j: int in range(i + 1, IsoCrewPainter.WORK_SUIT_BASE.size()):
			var o: Color = IsoCrewPainter.WORK_SUIT_BASE[j]
			var dj: float = absf(s.h - o.h)
			assert_gt(minf(dj, 1.0 - dj), 0.08, "suits %d and %d differ" % [i, j])


func _bbox(img: Image) -> Rect2i:
	var r: Rect2i = Rect2i()
	var first: bool = true
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				var px: Rect2i = Rect2i(x, y, 1, 1)
				r = px if first else r.merge(px)
				first = false
	return r


func test_work_suit_crew_are_slim_bare_headed_figures() -> void:
	var white: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0)["image"]
	var gold: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0, "suit_0_captain")["image"]
	var blue: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0, "suit_1_deckhand")["image"]
	assert_ne(gold.get_data(), blue.get_data())
	var wb: Rect2i = _bbox(white)
	var gb: Rect2i = _bbox(gold)
	assert_lte(float(gb.size.y), float(wb.size.y) * 0.8, "noticeably shorter (%s vs %s)" % [gb, wb])
	assert_lte(float(gb.size.x), float(wb.size.x) * 0.8, "noticeably thinner (%s vs %s)" % [gb, wb])
	assert_gte(gb.size.y, 18, "still readable at 32px tiles")
	# The head shows skin and the look's hair (no helmet colour anywhere).
	var pal: Dictionary = IsoCrewPainter.work_suit_palette("suit_0_captain")
	var skin: int = 0
	var helmet: int = 0
	for y: int in gold.get_height():
		for x: int in gold.get_width():
			var c: Color = gold.get_pixel(x, y)
			if c.a < 0.5:
				continue
			for t: Color in [pal["skin"], (pal["skin"] as Color).lightened(0.16), (pal["skin"] as Color).darkened(0.2)]:
				if c.is_equal_approx(t):
					skin += 1
			if c.is_equal_approx(IsoCrewPainter.WORK_HELMET):
				helmet += 1
	assert_gt(skin, 6, "visible face / hands")
	assert_eq(helmet, 0, "bare-headed")
	assert_eq(IsoCrewPainter.work_suit_variant(5), "suit_1")
	assert_eq(IsoCrewPainter.work_suit_variant(0, "captain"), "suit_0_captain")
	assert_eq(IsoCrewPainter.work_suit_look("suit_2_turgan"), "turgan")
	assert_eq(IsoCrewPainter.work_suit_look("suit_2"), "human")
	# Every ship pose renders (walk, work, dead) and the tag / pick box follow the shorter body.
	for anim: String in ["walk", "work", "dead"]:
		assert_gt(_bbox(IsoCrewPainter.frame(false, 32, 3, anim, 1, "suit_2_turgan")["image"]).size.x, 6, anim)
	assert_lt(IsoCrewPainter.body_h_v(32, "suit_0_captain"), IsoCrewPainter.body_h(32))
	assert_eq(IsoCrewPainter.body_h_v(32, ""), IsoCrewPainter.body_h(32))


func test_captain_gold_stands_off_the_yellow_cursor() -> void:
	var gold: Color = IsoCrewPainter.WORK_SUIT_BASE[0]
	var cursor: Color = ShipMapView.ISO_PLAYER_CURSOR
	assert_gt(absf(gold.h - cursor.h), 0.03, "gold shifted toward orange")
	var img: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0, "suit_0_captain")["image"]
	var ink: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(IsoCrewPainter.INK):
				ink += 1
	assert_gt(ink, 20, "dark outline round the figure")


func test_ship_board_dresses_player_crew_by_roster_slot() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	var ids: Array[String] = map.crew_ids_of("player")
	assert_gt(ids.size(), 0)
	for k: Variant in map._crew_nodes.keys():
		var spr: IsoCrewSprite = map._crew_nodes[k] as IsoCrewSprite
		if spr == null:
			continue
		if str(k).begins_with("player:"):
			var i: int = ids.find(str(k).substr(7))
			assert_eq(spr.variant, IsoCrewPainter.work_suit_variant(i), str(k))
		else:
			assert_false(IsoCrewPainter.is_work_suit(spr.variant), "enemies keep their suits")


func test_cqb_looks_and_portraits_are_unchanged_by_default() -> void:
	# CQB never passes a suit: the default portrait has no suit key and differs from a suited one.
	var plain: Image = CrewPortraitPainter.portrait("human", false, 1, false)
	var suited: Image = CrewPortraitPainter.portrait("human", false, 1, false, 0)
	assert_ne(plain.get_data(), suited.get_data())
	assert_eq(CrewPortraitPainter.portrait("human", false, 1, false, -1), plain)
	assert_eq(IsoCrewPainter.work_suit_palette("suit_2")["helmet"], IsoCrewPainter.WORK_HELMET)
	assert_false(IsoCrewPainter.PAL_PLAYER.has("helmet"), "the shared white palette is untouched")


func test_selected_crew_get_a_ring_on_the_ship_board() -> void:
	var spr: IsoCrewSprite = IsoCrewSprite.new()
	add_child_autofree(spr)
	spr.tw = 32
	assert_eq(spr.ring_points().size(), 0)
	spr.tag_selected = true
	assert_gt(spr.ring_points().size(), 20)
	spr.tag_z = 6
	assert_not_null(spr.get_node_or_null("Ring"))
