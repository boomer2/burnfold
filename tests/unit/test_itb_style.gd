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


func _board(is_enemy: bool = false) -> Image:
	var tw: int = 28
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
