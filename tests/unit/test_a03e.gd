extends GutTest
## Art-03e: thinner front arm bands, painted S/N walk cycles.


const FW: int = 48
const FH: int = 40


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _is_strong_band(c: Color) -> bool:
	return c.a > 0.5 and c.r8 > 170 and c.g8 < 70 and c.b8 < 70


func test_a03e_front_bands_are_thin_but_readable() -> void:
	# S, SE, N, SW (and NE, NW): a wrap, not a 2px-tall red blob. Still at least 2 px total.
	var img: Image = _sheet()
	for row: int in [0, 1, 7]:  # idle, walk contact, aim
		for col: int in [0, 1, 3, 4, 5, 7]:
			var count: int = 0
			var tall: bool = false
			var wide: bool = false
			for y: int in FH - 1:
				for x: int in FW - 1:
					var c: Color = img.get_pixel(col * FW + x, row * FH + y)
					if _is_strong_band(c):
						count += 1
						if _is_strong_band(img.get_pixel(col * FW + x, row * FH + y + 1)):
							tall = true
						if _is_strong_band(img.get_pixel(col * FW + x + 1, row * FH + y)):
							wide = true
			assert_gte(count, 2, "row %d col %d: front band missing (%d px)" % [row, col, count])
			assert_false(tall, "row %d col %d: front band still a 2px-tall blob" % [row, col])
			# A 1x1 red dot is not a wrap; allow a shade neighbour, so width may be strong+shade.
			assert_true(count >= 2, "row %d col %d: band too small to read at 1x" % [row, col])


func test_a03e_sn_walk_sources_and_motion() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/units/manifest.json"))
	var s: Dictionary = data["sheets"]["soldier"]
	var srcs: Array = s["sources"]
	for n: String in ["eva_walkS_contact", "eva_walkS_passing", "eva_walkN_contact", "eva_walkN_passing"]:
		assert_true(srcs.has("art/source_ai/%s.jpg" % n), "%s missing from sources" % n)
		assert_true(FileAccess.file_exists("res://art/source_ai/%s.jpg" % n), "%s.jpg missing" % n)
	var img: Image = _sheet()
	for col: int in [0, 4]:
		var moved: int = 0
		for row: int in range(1, 7):
			var diff: int = 0
			for y: int in FH:
				for x: int in FW:
					if img.get_pixel(col * FW + x, y) != img.get_pixel(col * FW + x, row * FH + y):
						diff += 1
			if diff > 12:
				moved += 1
		assert_gte(moved, 4, "col %d S/N walk barely differs from idle" % col)
		# contact A (row 1) and contact B (row 4) swap the legs
		var d: int = 0
		for y: int in range(FH / 2, FH):
			for x: int in FW:
				if img.get_pixel(col * FW + x, 1 * FH + y) != img.get_pixel(col * FW + x, 4 * FH + y):
					d += 1
		assert_gt(d, 20, "col %d walk contact B should swap the legs" % col)
