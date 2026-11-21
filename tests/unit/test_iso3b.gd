extends GutTest
## ISO-3b: bigger, chunkier crew (rounded raycast model, ~tw tall), weapon / tool, enemy accents, dead pose.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _box(img: Image) -> Rect2i:
	var r: Rect2i = Rect2i()
	var first: bool = true
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.9:
				var p: Rect2i = Rect2i(x, y, 1, 1)
				r = p if first else r.merge(p)
				first = false
	return r


func _count(img: Image, col: Color, tol: float) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var p: Color = img.get_pixel(x, y)
			if p.a > 0.9 and absf(p.r - col.r) < tol and absf(p.g - col.g) < tol and absf(p.b - col.b) < tol:
				n += 1
	return n


func _img(is_enemy: bool, tw: int, d: int, anim: String) -> Image:
	return IsoCrewPainter.frame(is_enemy, tw, d, anim, 0)["image"]


func test_crew_are_about_a_tile_tall_and_chunky() -> void:
	for tw: int in [28, 20]:
		for is_enemy: bool in [false, true]:
			var front: Rect2i = _box(_img(is_enemy, tw, 1, "idle"))
			assert_gte(front.size.y, int(float(tw) * 0.9), "height ~tw at %d (got %d)" % [tw, front.size.y])
			assert_lte(front.size.y, tw + 4)
			# Broad shoulders: the front view is at least half a tile wide.
			assert_gte(front.size.x, int(float(tw) * 0.5), "chunky width at %d (got %d)" % [tw, front.size.x])
			# Side views stay readable (not a sliver).
			var side: Rect2i = _box(_img(is_enemy, tw, 0, "idle"))
			assert_gte(side.size.x, int(float(tw) * 0.4), "side view width at %d (got %d)" % [tw, side.size.x])


func test_big_helmet_reads_from_the_top() -> void:
	# The upper third of the body (helmet + shoulders) is nearly as wide as the whole body.
	var img: Image = _img(false, 28, 1, "idle")
	var b: Rect2i = _box(img)
	var top_w: int = 0
	for y: int in range(b.position.y, b.position.y + b.size.y / 3):
		var lo: int = -1
		var hi: int = -1
		for x: int in range(b.position.x, b.end.x):
			if img.get_pixel(x, y).a > 0.9:
				if lo < 0:
					lo = x
				hi = x
		top_w = maxi(top_w, hi - lo + 1)
	assert_gte(float(top_w), float(b.size.x) * 0.6, "oversized helmet / shoulders (top %d of %d)" % [top_w, b.size.x])


func test_weapon_and_tool_are_visible() -> void:
	var pal: Dictionary = IsoCrewPainter.PAL_PLAYER
	assert_gt(_count(_img(false, 28, 1, "idle"), pal["gun"], 0.1), 2, "carbine visible in idle")
	var tip: int = 0
	for d: int in 8:
		tip += mini(1, _count(_img(false, 28, d, "work"), pal["tool"], 0.05))
	assert_gte(tip, 4, "lit tool tip visible from at least half the facings (got %d)" % tip)


func test_player_stencil_and_bands_enemy_accents() -> void:
	var p: Image = _img(false, 28, 1, "idle")
	assert_gt(_count(p, IsoCrewPainter.PAL_PLAYER["band"], 0.14), 3, "red arm bands")
	var e: Image = _img(true, 20, 1, "idle")
	assert_eq(_count(e, IsoCrewPainter.PAL_PLAYER["band"], 0.1), 0, "no red bands on enemies")
	# Strong amber accents (pads / bands / visor) even at 20 px.
	var amber: int = 0
	for y: int in e.get_height():
		for x: int in e.get_width():
			var c: Color = e.get_pixel(x, y)
			if c.a > 0.9 and c.r > 0.75 and c.g > 0.35 and c.b < 0.35:
				amber += 1
	assert_gte(amber, 12, "amber accents at 20 px (got %d)" % amber)


func test_enemy_is_not_a_dark_blob() -> void:
	var e: Image = _img(true, 20, 1, "idle")
	var lum: float = 0.0
	var n: int = 0
	var bright: int = 0
	for y: int in e.get_height():
		for x: int in e.get_width():
			var c: Color = e.get_pixel(x, y)
			if c.a > 0.9 and not c.is_equal_approx(IsoCrewPainter.INK):
				lum += c.get_luminance()
				n += 1
				if c.get_luminance() > 0.5:
					bright += 1
	assert_gt(n, 0)
	assert_gt(lum / float(n), 0.28, "enemy mean luminance")
	assert_gte(bright, 8, "bright rim / visor / pads")


func test_dead_pose_lies_flat() -> void:
	assert_true(IsoCrewPainter.ANIMS.has("dead"))
	for tw: int in [28, 20]:
		for d: int in [0, 2, 3]:
			var b: Rect2i = _box(_img(false, tw, d, "dead"))
			assert_gt(b.size.x, b.size.y, "dead %d/%d wider than tall (%s)" % [tw, d, b])
			assert_lte(b.size.y, int(float(tw) * 0.8))
	var sheet: Image = IsoCrewPainter.sheet(true, 20)
	assert_eq(sheet.get_height(), IsoCrewPainter.frame_size(20).y * 4, "idle / walk / work / dead rows")


func test_dead_crew_stay_on_the_deck_as_a_fallen_pose() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	var crew: ShipCrew = screen.combat.player_crew
	var m: Dictionary = crew._member("crew_b")
	crew._hurt(m, 999)
	map._process(0.0)
	var spr: IsoCrewSprite = map._crew_nodes["player:crew_b"] as IsoCrewSprite
	assert_true(spr.visible)
	assert_eq(spr.anim, "dead")
	assert_eq(str(spr.current()["anim"]), "dead")
	assert_lt(spr.body_rect().size.y, float(IsoCrewPainter.body_h(28)) * 0.6, "flat pick box")


func test_frame_has_room_for_the_bigger_body() -> void:
	for tw: int in [28, 20]:
		var fs: Vector2i = IsoCrewPainter.frame_size(tw)
		for anim: String in ["idle", "walk", "work", "dead"]:
			for d: int in 8:
				var img: Image = _img(true, tw, d, anim)
				var b: Rect2i = _box(img)
				assert_gt(b.position.x, 0, "not clipped left %d %s %d" % [tw, anim, d])
				assert_gt(b.position.y, 0, "not clipped top %d %s %d" % [tw, anim, d])
				assert_lt(b.end.x, fs.x, "not clipped right %d %s %d" % [tw, anim, d])


func test_badges_ride_above_the_taller_crew() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.0)
	var badges: Sprite2D = map._player_world.get_node_or_null("Badges") as Sprite2D
	assert_not_null(badges, "badge layer on the player board")
	assert_gt(badges.z_index, 0, "badges draw above crew (z 0)")
	var area: Rect2 = map.area_for(false)
	var board: Image = map.paint_panel(screen.combat.player, area, false)
	var layer: Image = map.badge_panel(screen.combat.player, area, false)
	# Every badge pixel matches the painted board underneath (same art, just lifted), except where a
	# later machine or overlay module covered it on the board.
	var n: int = 0
	var same: int = 0
	for y: int in layer.get_height():
		for x: int in layer.get_width():
			var c: Color = layer.get_pixel(x, y)
			if c.a > 0.5:
				n += 1
				if c.is_equal_approx(board.get_pixel(x, y)):
					same += 1
	assert_gt(n, 49 * 4, "several 7x7 badges")
	assert_gt(float(same), float(n) * 0.9, "badges are the board's own badges (%d / %d)" % [same, n])


func test_machines_are_y_sorted_with_crew() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.0)
	var n: int = 0
	for ch: Node in map._player_world.get_children():
		if ch is Sprite2D and ch.has_meta("machine_room"):
			var ms: Sprite2D = ch as Sprite2D
			assert_eq(ms.z_index, 0, "same layer as crew, so y-sort decides")
			n += 1
	assert_eq(n, screen.combat.player.rooms.size(), "one machine sprite per room")
	assert_true(map._player_world.y_sort_enabled)


func test_crew_prefer_cells_not_behind_another_machine() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	for is_enemy: bool in [false, true]:
		var ship: ShipState = screen.combat.enemy if is_enemy else screen.combat.player
		var plan: Dictionary = map._plan(ship)
		var machines: Dictionary = {}
		for rv: Variant in plan.get("rooms", []):
			machines[ShipLayout.rect(rv).position] = str((rv as Dictionary).get("id", ""))
		for rv2: Variant in plan.get("rooms", []):
			var src: Dictionary = rv2
			var slots: Array[Vector2i] = map._crew_slots(src, plan)
			assert_eq(slots.size(), map._iso_slots(src).size(), "same cells, reordered")
			var seen_hidden: bool = false
			for c: Vector2i in slots:
				var hid: bool = false
				for dv: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					if machines.has(c + dv) and str(machines[c + dv]) != str(src.get("id", "")):
						hid = true
				if hid:
					seen_hidden = true
				else:
					assert_false(seen_hidden, "open cells come before cells behind a machine (%s)" % src.get("id", ""))
