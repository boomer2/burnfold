extends GutTest
## ISO-8: CQB polish. Arrow keys without zigzag, the Turgan's own silhouette, unit bodies hiding
## the path (dotted redraw), long HUD text cut with an ellipsis, and a dead-zone camera.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	# Art-QM-1: the top-down board is the default; these tests cover the old iso board.
	CqbMapView.force_iso = true
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	var squad: Array = [
		{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
		{"id": "gun", "species": "human", "weapon": "carbine"}]
	s.start_battle(reg, MAP, 5, squad, {"contract": "dead_or_alive",
		"enemies": [{"enemy": "turgan_bruiser", "cell": [7, 5]}]})
	s._select("cap")
	return s


func _bbox(img: Image) -> Rect2i:
	var r: Rect2i = Rect2i()
	var first: bool = true
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				r = Rect2i(x, y, 1, 1) if first else r.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
				first = false
	return r


func test_arrow_keys_take_one_fixed_axis_each() -> void:
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(1, 0)), Vector2i(1, 0), "right = down-right")
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 5), Vector2i(1, 0)), Vector2i(1, 0), "same from any cell")
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(0, 1)), Vector2i(0, 1), "down = down-left")
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(-1, 0)), Vector2i(-1, 0), "left = up-left")
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(0, -1)), Vector2i(0, -1), "up = up-right")
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i.ZERO), Vector2i.ZERO)
	# A diagonal input is that screen diagonal: up-right (-y), down-right (+x).
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(1, -1)), Vector2i(0, -1))
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(1, 1)), Vector2i(1, 0))
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(-1, 1)), Vector2i(0, 1))
	assert_eq(CqbIsoBoard.key_step(Vector2i(4, 4), Vector2i(-1, -1)), Vector2i(-1, 0))


func test_turgan_has_its_own_silhouette() -> void:
	for anim: String in ["idle", "aim", "walk"]:
		var base: Image = IsoCrewPainter.frame(true, 32, 1, anim, 0, "")["image"]
		var tg: Image = IsoCrewPainter.frame(true, 32, 1, anim, 0, "turgan")["image"]
		assert_ne(base.get_data(), tg.get_data(), anim)
		var bb: Rect2i = _bbox(base)
		var tb: Rect2i = _bbox(tg)
		assert_gt(tb.size.x, bb.size.x, "broader " + anim)
		assert_lt(tb.size.y, bb.size.y + 1, "hunched, not taller " + anim)
	# Crew art and the ship board are untouched by the variant.
	assert_eq(IsoCrewPainter.frame(false, 32, 1, "idle", 0, "turgan")["image"].get_data(),
		IsoCrewPainter.frame(false, 32, 1, "idle", 0, "")["image"].get_data())


func test_unit_bodies_hide_the_deck_behind_them() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = s.get_node("%MapView").iso_board()
	var spr: IsoCrewSprite = board._units["cap"] as IsoCrewSprite
	assert_not_null(spr.shown_image)
	var body: Vector2 = Vector2(-1, -1)
	var clear: Vector2 = Vector2(-1, -1)
	var img: Image = spr.shown_image
	for y: int in img.get_height():
		for x: int in img.get_width():
			var a: float = img.get_pixel(x, y).a
			var p: Vector2 = spr.position + spr.offset + Vector2(x, y) + Vector2(0.5, 0.5)
			if a > 0.9 and body.x < 0.0:
				body = p
			elif a == 0.0 and clear.x < 0.0:
				clear = p
	assert_gt(body.x, -1.0)
	assert_true(spr.covers(body))
	assert_false(spr.covers(clear))
	assert_true(board.occluded(body, spr.position.y - 10.0, true), "path behind the body is hidden")
	spr.visible = false
	assert_false(spr.covers(body), "a hidden sprite hides nothing")
	spr.visible = true


func test_long_text_ends_in_an_ellipsis() -> void:
	var c: Control = Control.new()
	add_child_autofree(c)
	assert_eq(CqbHudStyle.elide(c, "Kim", 200.0), "Kim")
	assert_eq(CqbHudStyle.elide(c, "Kim", -1.0), "Kim")
	var long: String = "Ensign Bartholomew Featherstonehaugh"
	var cut: String = CqbHudStyle.elide(c, long, 50.0)
	assert_true(cut.ends_with("\u2026"), cut)
	assert_lte(CqbHudStyle.text_width(c, cut), 50.0)
	assert_true(long.begins_with(cut.trim_suffix("\u2026")))
	var ko: String = CqbHudStyle.elide(c, "아주아주긴이름을가진대원입니다", 40.0)
	assert_true(ko.ends_with("\u2026"))
	assert_lte(CqbHudStyle.text_width(c, ko), 40.0)


func test_camera_holds_still_inside_the_dead_zone() -> void:
	var s: Control = _screen()
	var map: Control = s.get_node("%MapView")
	var board: CqbIsoBoard = map.iso_board()
	var view: Vector2 = Vector2(640, 360)
	map.settle()
	var start: Vector2 = board.position
	# A one-cell cursor nudge does not pan.
	s.cursor = s.cursor + Vector2i(1, 0)
	s.refresh()
	assert_eq(board.follow_target(view), start)
	# Revealing more deck does not re-centre while the focus is comfortable and the seen
	# area stays framed.
	for y: int in s.battle.grid.height:
		for x: int in s.battle.grid.width:
			s.seen_cells[Vector2i(x, y)] = true
	s.refresh()
	var t: Vector2 = board.follow_target(view)
	var centred: Vector2 = board.camera_offset(board.focus_point(), view)
	assert_lte(t.distance_to(start), centred.distance_to(start), "never a bigger pan than re-centring")
	var free: Rect2 = CqbIsoBoard.free_rect(view)
	var f: Vector2 = board.focus_point() + t
	assert_true(free.grow(1.0).has_point(f), "focus stays on screen")


func after_all() -> void:
	CqbMapView.force_iso = false
