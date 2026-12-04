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


func test_work_suit_frames_differ_from_the_white_suit_but_keep_its_shape() -> void:
	var white: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0)["image"]
	var gold: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0, "suit_0")["image"]
	var blue: Image = IsoCrewPainter.frame(false, 32, 1, "idle", 0, "suit_1")["image"]
	assert_ne(white.get_data(), gold.get_data())
	assert_ne(gold.get_data(), blue.get_data())
	assert_eq(white.get_size(), gold.get_size())
	var same_alpha: bool = true
	for y: int in white.get_height():
		for x: int in white.get_width():
			if (white.get_pixel(x, y).a > 0.5) != (gold.get_pixel(x, y).a > 0.5):
				same_alpha = false
	assert_true(same_alpha, "same silhouette, only colours change")
	assert_eq(IsoCrewPainter.work_suit_variant(5), "suit_1")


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
