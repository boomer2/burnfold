extends GutTest
## ISO-8b: ship board polish. Side-on work pose, breach alarm outline, crew frame pre-warm.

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


func test_work_pose_turns_side_on() -> void:
	assert_eq(ShipMapView.work_dir8(Vector2(-2, 0)), 3, "machine up-left: face screen left")
	assert_eq(ShipMapView.work_dir8(Vector2(0, -2)), 7, "machine up-right: face screen right")
	assert_eq(ShipMapView.work_dir8(Vector2(-1, -1), 0), 3)
	assert_eq(ShipMapView.work_dir8(Vector2(-1, -1), 1), 7)
	assert_eq(ShipMapView.work_dir8(Vector2(1, 0)), 0, "other directions are kept")
	# Side-on frames show more of the tool than the back view.
	var pal: Dictionary = IsoCrewPainter.PAL_PLAYER
	var tool_col: Color = pal["tool"]
	var back: int = _count(IsoCrewPainter.frame(false, 28, 5, "work", 0)["image"], tool_col)
	var side: int = maxi(_count(IsoCrewPainter.frame(false, 28, 3, "work", 0)["image"], tool_col),
		_count(IsoCrewPainter.frame(false, 28, 7, "work", 0)["image"], tool_col))
	assert_gt(side, back, "tool shows side-on")


func _count(img: Image, col: Color) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.5 and absf(c.r - col.r) + absf(c.g - col.g) + absf(c.b - col.b) < 0.15:
				n += 1
	return n


func test_breached_rooms_get_an_alarm_outline() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	assert_true(map.breach_outlines(false).is_empty())
	screen.combat.player_hazards.breach("life")
	var o: Array[PackedVector2Array] = map.breach_outlines(false)
	assert_eq(o.size(), 1)
	assert_eq(o[0].size(), 4)
	var area: Rect2 = map.area_for(false)
	for p: Vector2 in o[0]:
		assert_true(area.has_point(p), "outline inside the player panel %s" % p)
	assert_true(map.breach_outlines(true).is_empty(), "enemy ship not breached")


func test_crew_frames_are_prewarmed_a_few_per_frame() -> void:
	IsoCrewPainter.clear_cache()
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	assert_gt(map.warm_pending(), 0, "looks queued for pre-warm")
	var spr: IsoCrewSprite = null
	for k: Variant in map._crew_nodes.keys():
		if str(k).begins_with("player:"):
			spr = map._crew_nodes[k] as IsoCrewSprite
			break
	assert_not_null(spr)
	var before: int = IsoCrewPainter.warm(spr.is_enemy, spr.tw, spr.variant, 0)
	assert_gt(before, 0, "not everything painted in one go")
	for i: int in 1500:
		if map.warm_pending() == 0:
			break
		map._process(0.016)
	assert_eq(map.warm_pending(), 0)
	for anim: String in IsoCrewPainter.WARM_ANIMS:
		for d: int in IsoCrewPainter.DIRS:
			assert_true(IsoCrewPainter.has_frame(spr.is_enemy, spr.tw, d, anim, 0, spr.variant), "%s %d" % [anim, d])


func test_ship_plates_draw_above_machines_and_badges() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	var n: int = 0
	for k: Variant in map._crew_nodes.keys():
		var spr: IsoCrewSprite = map._crew_nodes[k] as IsoCrewSprite
		assert_eq(spr.tag_z, ShipMapView.TAG_Z)
		var layer: Node2D = spr.get_node_or_null("Tag") as Node2D
		assert_not_null(layer)
		assert_gt(layer.z_index, (map._player_world.get_node("Badges") as Node2D).z_index)
		n += 1
	assert_gt(n, 0)
	# CQB units keep the plate on the body (tag_z 0, no extra layer).
	var cqb: IsoCrewSprite = IsoCrewSprite.new()
	cqb.tag = 1
	assert_null(cqb.get_node_or_null("Tag"))
	cqb.free()
