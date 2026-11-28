extends GutTest
## SR-7: the ITB-like art variant is opt-in, palette-bound, and never changes sim data.

var reg: DataRegistry
var plan: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	plan = reg.ship("sparrow")


func after_each() -> void:
	ItbStyle.set_enabled(false)
	Iso.itb = false


func _board(is_enemy: bool = false) -> Image:
	var tw: int = 32
	var ext: Rect2 = IsoShipPainter.extent(plan, tw)
	var o: Vector2i = Vector2i(int(-ext.position.x), int(-ext.position.y))
	return IsoShipPainter.paint(plan, tw, o, Vector2i(int(ext.size.x), int(ext.size.y)), is_enemy)


func test_default_is_off() -> void:
	assert_false(ItbStyle.enabled, "the pilot style is opt-in")


func test_board_pixels_are_all_palette_colours() -> void:
	ItbStyle.set_enabled(true)
	var img: Image = _board()
	var allowed: Dictionary = {}
	for c: Color in ItbStyle.palette():
		allowed[(c.r8 << 16) | (c.g8 << 8) | c.b8] = true
	var seen: int = 0
	var bad: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a8 == 0:
				continue
			seen += 1
			if not allowed.has((px.r8 << 16) | (px.g8 << 8) | px.b8):
				bad += 1
	assert_gt(seen, 1000, "the board has opaque pixels")
	assert_eq(bad, 0, "every opaque pixel is a palette colour")


func test_silhouette_uses_one_outline_colour() -> void:
	ItbStyle.set_enabled(true)
	var img: Image = _board()
	var outline_n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a8 != 0 and px.r8 == ItbStyle.OUTLINE.r8 and px.g8 == ItbStyle.OUTLINE.g8 and px.b8 == ItbStyle.OUTLINE.b8:
				outline_n += 1
	assert_gt(outline_n, 200, "the silhouette is outlined in the one near-black")


func test_style_is_a_variant_not_a_replacement() -> void:
	var before: Image = _board()
	ItbStyle.set_enabled(true)
	var itb: Image = _board()
	ItbStyle.set_enabled(false)
	var again: Image = _board()
	assert_ne(before.get_data(), itb.get_data(), "ITB art differs from the default")
	assert_eq(before.get_data(), again.get_data(), "turning it off restores the default pixels")


func test_panel_has_cut_corner_and_border() -> void:
	var img: Image = ItbStyle.panel_image(Vector2i(60, 30), Color.CYAN, {})
	assert_eq(img.get_pixel(0, 0).a8, 0, "top-left corner is cut")
	assert_eq(img.get_pixel(30, 0), ItbStyle.UI_BORDER, "1px steel-blue border")
	assert_eq(img.get_pixel(30, 15), ItbStyle.UI_FILL if 15 % 2 == 0 else ItbStyle.UI_FILL_2, "navy fill")


func test_itb_projection_is_3_to_4_and_default_stays_2_to_1() -> void:
	assert_eq(Iso.half_h(32), 8, "default 2:1")
	Iso.itb = true
	assert_eq(Iso.half_h(32), 12, "ITB 3:4: tile 32 x 24")
	assert_eq(Iso.tile_h(56), 42, "the 56 x 42 diamond")
	Iso.itb = false
	assert_eq(Iso.half_h(32), 8, "flag off again")


func test_itb_tiles_cover_the_plane_exactly_once() -> void:
	Iso.itb = true
	for tw: int in [16, 24, 32, 40, 48, 56, 64]:
		var cover: Dictionary = {}
		for cy: int in range(0, 4):
			for cx: int in range(0, 4):
				var n: Vector2i = Vector2i(Iso.to_screen(Vector2(cx, cy), tw))
				for r: int in Iso.tile_h(tw):
					var sp: Vector2i = Iso.row_span(r, tw)
					for x: int in range(sp.x, sp.y + 1):
						var k: Vector2i = n + Vector2i(x, r)
						cover[k] = int(cover.get(k, 0)) + 1
		var dup: int = 0
		var holes: int = 0
		for k2: Variant in cover.keys():
			if int(cover[k2]) > 1:
				dup += 1
		# Interior pixels of the 4 x 4 block (away from its ragged outer edge) have no holes.
		var c0: Vector2i = Vector2i(Iso.to_screen(Vector2(2, 2), tw))
		for dy: int in range(-Iso.half_h(tw) / 2, Iso.half_h(tw) / 2):
			for dx: int in range(-Iso.half_w(tw) / 2, Iso.half_w(tw) / 2):
				if not cover.has(c0 + Vector2i(dx, dy + Iso.half_h(tw))):
					holes += 1
		assert_eq(dup, 0, "no overlap at tw %d" % tw)
		assert_eq(holes, 0, "no gap at tw %d" % tw)


func test_itb_pick_round_trip_and_crew_frame() -> void:
	Iso.itb = true
	for tw: int in [24, 32, 48]:
		for cy: int in range(0, 6):
			for cx: int in range(0, 6):
				var cell: Vector2i = Vector2i(cx, cy)
				assert_eq(Iso.cell_at(Iso.cell_center(cell, tw), tw), cell, "centre of %s at tw %d picks itself" % [cell, tw])
	var fr: Dictionary = IsoCrewPainter.frame(false, 32, 1, "idle", 0)
	var img: Image = fr["image"]
	var opaque: int = 0
	var ink: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a > 0.9:
				opaque += 1
				if px.r8 == ItbStyle.OUTLINE.r8 and px.g8 == ItbStyle.OUTLINE.g8 and px.b8 == ItbStyle.OUTLINE.b8:
					ink += 1
	assert_gt(opaque, 400, "ITB crew frame has a body")
	assert_gt(ink, 60, "ITB crew has the near-black outline")
	assert_gt(IsoCrewPainter.body_h(32), Iso.tile_h(32), "ITB crew stands taller than a tile")
	Iso.itb = false
	assert_lt(IsoCrewPainter.body_h(32), 40, "default crew size unchanged")
