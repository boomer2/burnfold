extends GutTest
## FTL-1: softer painted hull + flat rooms (light deck, dark bulkheads, amber door bars,
## wall console, stencilled Burnfold system glyph on the floor). Visual only.

var reg: DataRegistry
const TILE: int = 16
const O: Vector2i = Vector2i(60, 60)


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _img(id: String, enemy: bool = false) -> Image:
	return ShipPainter.paint(reg.ship(id), TILE, O, Vector2i(312, 220), enemy)


func _px(img: Image, cell: Vector2, off: Vector2i = Vector2i.ZERO) -> Color:
	return img.get_pixelv(O + Vector2i(int(cell.x * TILE), int(cell.y * TILE)) + off)


func test_room_floors_are_light_deck_paint() -> void:
	ShipPainter.clear_cache()
	var img: Image = _img("sparrow")
	# life room (7,2,3,3): a floor pixel away from walls, glyph and console.
	var c: Color = _px(img, Vector2(7.0, 4.0), Vector2i(5, 5))
	assert_gt(c.get_luminance(), 0.6, "light floor")
	var enemy: Image = _img("sparrow", true)
	assert_ne(_px(enemy, Vector2(7.0, 4.0), Vector2i(5, 5)), c, "enemy deck paint is warmer")


func test_bulkheads_are_dark_and_doors_are_amber_bars() -> void:
	ShipPainter.clear_cache()
	var img: Image = _img("sparrow")
	# Wall between life (x 7..9) and reactor (x 3..6) at x = 7, row 2 (no door there: link is via row 3?).
	var doors: Dictionary = ShipPainter.door_edges(reg.ship("sparrow"))
	assert_gt(doors.size(), 0)
	var found_bar: bool = false
	for k: Variant in doors.keys():
		var parts: PackedStringArray = str(k).split(":")
		var a: PackedStringArray = parts[0].split(",")
		var b: PackedStringArray = parts[1].split(",")
		var ca: Vector2 = Vector2(float(a[0]) + 0.5, float(a[1]) + 0.5)
		var cb: Vector2 = Vector2(float(b[0]) + 0.5, float(b[1]) + 0.5)
		var mid: Vector2 = (ca + cb) * 0.5
		for dy: int in range(-3, 4):
			for dx: int in range(-3, 4):
				if _px(img, mid, Vector2i(dx, dy)).is_equal_approx(ShipPainter.DOOR_BAR):
					found_bar = true
	assert_true(found_bar, "amber door bar on a linked wall")
	# An outer bulkhead: bridge top wall at y = 2 cells, x = 12.5.
	var wall: Color = _px(img, Vector2(12.5, 2.0))
	assert_lt(wall.get_luminance(), 0.25, "dark bulkhead")


func test_system_glyph_is_stencilled_on_the_floor() -> void:
	ShipPainter.clear_cache()
	var img: Image = _img("sparrow")
	# brig (7,5,2,2) glyph is a 9x9 frame of bars: count stencil pixels in the room centre.
	var centre: Vector2i = O + Vector2i(8 * TILE, 6 * TILE)
	var ink: int = 0
	for y: int in range(centre.y - 6, centre.y + 8):
		for x: int in range(centre.x - 5, centre.x + 5):
			if img.get_pixel(x, y).is_equal_approx(ShipPainter.STENCIL_P):
				ink += 1
	assert_gt(ink, 20, "stencilled brig glyph")
	assert_eq(ShipPainter.glyph_scale(16), 1)
	assert_eq(ShipPainter.glyph_scale(32), 2)
	for sys: String in ["bridge", "railgun_mount", "pdc", "reactor", "main_drive", "radiators", "fold_drive", "escape_pod", "brig", "life_support"]:
		assert_true(ShipPainter.GLYPHS.has(sys), sys)
		var rows: Array = ShipPainter.GLYPHS[sys]
		assert_eq(rows.size(), 9, sys)
		for r: Variant in rows:
			assert_eq(str(r).length(), 9, sys)


func test_soft_hull_has_no_hard_dither_noise() -> void:
	# The skin between the top edge and the rooms changes smoothly row to row.
	ShipPainter.clear_cache()
	var img: Image = _img("sparrow")
	var x: int = O.x + 2 * TILE + 5
	var prev: Color = img.get_pixel(x, O.y - 6)
	var jumps: int = 0
	for y: int in range(O.y - 5, O.y - 1):
		var c: Color = img.get_pixel(x, y)
		if absf(c.get_luminance() - prev.get_luminance()) > 0.2:
			jumps += 1
		prev = c
	assert_lte(jumps, 1)
