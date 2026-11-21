extends GutTest
## ISO-3: iso crew sprites painted per tile width (8 directions, idle / walk / work; ISO-3b adds dead).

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


func _has_colour(img: Image, col: Color, tol: float = 0.02) -> bool:
	for y: int in img.get_height():
		for x: int in img.get_width():
			var p: Color = img.get_pixel(x, y)
			if p.a > 0.9 and absf(p.r - col.r) < tol and absf(p.g - col.g) < tol and absf(p.b - col.b) < tol:
				return true
	return false


## Opaque (body + outline) bounding box, shadow excluded.
func _body_box(img: Image) -> Rect2i:
	var r: Rect2i = Rect2i()
	var first: bool = true
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.9:
				var p: Rect2i = Rect2i(x, y, 1, 1)
				r = p if first else r.merge(p)
				first = false
	return r


func test_frames_are_native_per_tile_width() -> void:
	for tw: int in [28, 20]:
		for is_enemy: bool in [false, true]:
			var fr: Dictionary = IsoCrewPainter.frame(is_enemy, tw, 1, "idle", 0)
			var img: Image = fr["image"]
			assert_eq(img.get_size(), IsoCrewPainter.frame_size(tw))
			var box: Rect2i = _body_box(img)
			var want: int = IsoCrewPainter.body_h(tw)
			assert_between(box.size.y, want - 3, want + 4, "body height ~ %d px at tw %d (got %d)" % [want, tw, box.size.y])
			# Feet sit on the anchor row (within the outline / shadow band).
			var an: Vector2i = fr["anchor"]
			assert_between(box.end.y, an.y - 1, an.y + 4)
	# ISO-3b: crew are about one tile width tall (was 21 / 15 in ISO-3).
	assert_eq(IsoCrewPainter.body_h(28), 28)
	assert_eq(IsoCrewPainter.body_h(20), 20)


func test_eight_directions_and_three_animations_differ() -> void:
	for is_enemy: bool in [false, true]:
		var seen: Dictionary = {}
		for d: int in 8:
			seen[hash(IsoCrewPainter.frame(is_enemy, 28, d, "idle", 0)["image"].get_data())] = true
		assert_eq(seen.size(), 8, "8 distinct facings")
		var w: Dictionary = {}
		for f: int in 4:
			w[hash(IsoCrewPainter.frame(is_enemy, 28, 1, "walk", f)["image"].get_data())] = true
		assert_gte(w.size(), 3, "walk cycle moves")
		var idle: int = hash(IsoCrewPainter.frame(is_enemy, 28, 1, "idle", 0)["image"].get_data())
		var work: int = hash(IsoCrewPainter.frame(is_enemy, 28, 1, "work", 0)["image"].get_data())
		assert_ne(idle, work, "work pose differs from idle")
	var sheet: Image = IsoCrewPainter.sheet(false, 20)
	assert_eq(sheet.get_width(), IsoCrewPainter.frame_size(20).x * 32)


func test_palettes_and_outline() -> void:
	var p: Image = IsoCrewPainter.frame(false, 28, 1, "idle", 0)["image"]
	var e: Image = IsoCrewPainter.frame(true, 28, 1, "idle", 0)["image"]
	assert_true(_has_colour(p, IsoCrewPainter.PAL_PLAYER["band"], 0.12), "player red arm bands")
	assert_true(_has_colour(p, IsoCrewPainter.PAL_PLAYER["suit"], 0.15), "cool-white suit")
	assert_false(_has_colour(e, IsoCrewPainter.PAL_PLAYER["band"], 0.12), "no red bands on enemies")
	assert_true(_has_colour(e, IsoCrewPainter.PAL_ENEMY["band"], 0.12), "amber accents on enemies")
	# Bold ink outline: the top-most and side-most opaque pixels are ink.
	for img: Image in [p, e]:
		var box: Rect2i = _body_box(img)
		var top_ink: bool = false
		for x: int in range(box.position.x, box.end.x):
			if img.get_pixel(x, box.position.y).is_equal_approx(IsoCrewPainter.INK):
				top_ink = true
		assert_true(top_ink, "ink outline on top")


func test_board_uses_iso_crew_at_board_tile_width() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	var n: int = 0
	for k: Variant in map._crew_nodes.keys():
		var node: Node = map._crew_nodes[k]
		assert_true(node is IsoCrewSprite, "%s is an iso crew sprite" % k)
		var spr: IsoCrewSprite = node as IsoCrewSprite
		assert_eq(spr.scale, Vector2.ONE, "no fractional scaling")
		assert_eq(spr.tw, 20 if str(k).begins_with("enemy") else 28)
		assert_not_null(spr.texture)
		n += 1
	assert_gt(n, 1)
	for ch: Node in map._player_world.get_children():
		assert_false(ch is CharacterSprite, "no 2D CQB sprites on the iso board")


func test_topdown_keeps_character_sprites() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map.iso = false
	map._rebuild()
	map._process(0.0)
	for k: Variant in map._crew_nodes.keys():
		assert_true(map._crew_nodes[k] is CharacterSprite)


func test_walk_faces_the_move_then_rests() -> void:
	var spr: IsoCrewSprite = IsoCrewSprite.new()
	add_child_autofree(spr)
	spr.tw = 28
	spr.dir8 = 1
	spr.go_to(Vector2(100, 100))
	assert_false(spr.is_walking())
	# Screen down-right = plan +x = direction 0.
	spr.go_to(Vector2(100, 100) + Iso.to_screen(Vector2(2, 0), 28))
	assert_true(spr.is_walking())
	var c: Dictionary = spr.current()
	assert_eq(str(c["anim"]), "walk")
	assert_eq(int(c["dir"]), 0)
	spr.step(1.0)
	assert_false(spr.is_walking())
	assert_eq(spr.position, Vector2(100, 100) + Iso.to_screen(Vector2(2, 0), 28))
	assert_eq(str(spr.current()["anim"]), "idle")
	assert_eq(int(spr.current()["dir"]), 1)


func test_repair_crew_work_facing_the_machine() -> void:
	var screen: Control = _screen()
	screen.prepare_demo_battle(40)
	var map: ShipMapView = screen._map
	map._process(0.0)
	var found: bool = false
	for mv: Variant in screen.combat.player_crew.state_dict().get("members", []):
		var m: Dictionary = mv
		if str(m.get("task", "")) == "repair" and str(m.get("room", "")) == str(m.get("target", "")):
			var spr: IsoCrewSprite = map._crew_nodes["player:%s" % m["id"]] as IsoCrewSprite
			assert_eq(spr.anim, "work")
			# The machine is in the room's back corner: the crew faces back (-x, -y or between).
			assert_true([4, 5, 6].has(spr.dir8), "faces the machine, got %d" % spr.dir8)
			found = true
	assert_true(found, "a crew member is repairing in the demo battle")


func test_clicking_a_crew_body_selects_its_room() -> void:
	var screen: Control = _screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	for k: Variant in map._crew_nodes.keys():
		if not str(k).begins_with("player"):
			continue
		var spr: IsoCrewSprite = map._crew_nodes[k] as IsoCrewSprite
		var head: Vector2 = spr.position + Vector2(0.0, -float(IsoCrewPainter.body_h(spr.tw)) + 3.0)
		assert_eq(str(map.room_at(head).get("room", "")), str(spr.get_meta("room")))
