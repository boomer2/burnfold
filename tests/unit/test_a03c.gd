extends GutTest
## Art-03c: cool-white suit, per-direction aim/downed paintings, light layers.

const FW: int = 48
const FH: int = 40


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _frame_diff(img: Image, col_a: int, row_a: int, col_b: int, row_b: int) -> int:
	var diff: int = 0
	for y: int in FH:
		for x: int in FW:
			if img.get_pixel(col_a * FW + x, row_a * FH + y) != img.get_pixel(col_b * FW + x, row_b * FH + y):
				diff += 1
	return diff


func _is_skin(c: Color) -> bool:
	# Warm, mid-saturated, not dark: what read as flesh under red light in A-03b.
	return c.a > 0.5 and c.v > 0.35 and c.s > 0.15 and c.s < 0.65 and c.h > 0.02 and c.h < 0.13


func test_a03c_suit_has_no_skin_tones() -> void:
	var img: Image = _sheet()
	for row: int in [0, 7]:
		for col: int in 8:
			var skin: int = 0
			var lit: int = 0
			for y: int in FH:
				for x: int in FW:
					var c: Color = img.get_pixel(col * FW + x, row * FH + y)
					if c.a > 0.5 and c.v > 0.35:
						lit += 1
						if _is_skin(c):
							skin += 1
			assert_gt(lit, 40, "row %d col %d is empty" % [row, col])
			assert_lt(float(skin) / float(lit), 0.03, "row %d col %d has skin tones" % [row, col])


func test_a03c_suit_is_cool_white() -> void:
	var img: Image = _sheet()
	# Brightest quarter of E idle pixels should lean blue (b >= r).
	var px: Array[Color] = []
	for y: int in FH:
		for x: int in FW:
			var c: Color = img.get_pixel(2 * FW + x, y)
			if c.a > 0.5:
				px.append(c)
	px.sort_custom(func(a: Color, b: Color) -> bool: return a.v > b.v)
	var n: int = maxi(1, px.size() / 4)
	var r: float = 0.0
	var b: float = 0.0
	for i: int in n:
		r += px[i].r
		b += px[i].b
	assert_gt(b / float(n), 0.75, "suit highlights should be near white")
	assert_gte(b, r, "suit highlights should be cool, not warm")


func test_a03c_non_ew_aim_is_its_own_painting() -> void:
	var img: Image = _sheet()
	for col: int in [0, 1, 3, 4]:
		assert_gt(_frame_diff(img, col, 0, col, 7), 60, "aim col %d is still idle" % col)


func test_a03c_north_muzzle_is_above_shoulders() -> void:
	CharacterSprite.load_sheets()
	var muzzle: Dictionary = CharacterSprite.sheet_meta("soldier")["muzzle"] as Dictionary
	for d: String in ["N", "NE", "NW"]:
		var off: Array = muzzle[d] as Array
		assert_lt(int(off[1]), -30, "%s muzzle should sit up by the helmet" % d)
		assert_gt(absi(int(off[0])), 1, "%s muzzle should be beside the helmet, not on it" % d)
	assert_gt(int((muzzle["NE"] as Array)[0]), 0)
	assert_lt(int((muzzle["NW"] as Array)[0]), 0)


func test_a03c_downed_paintings_differ() -> void:
	var img: Image = _sheet()
	# S (head down) / N (face down) / NE are separate paintings, not rotations of one.
	assert_gt(_frame_diff(img, 0, 21, 4, 21), 60)
	assert_gt(_frame_diff(img, 3, 21, 4, 21), 60)
	# W mirrors E.
	var same: int = 0
	for y: int in FH:
		for x: int in FW:
			if img.get_pixel(2 * FW + x, 21 * FH + y) == img.get_pixel(6 * FW + (FW - 1 - x), 21 * FH + y):
				same += 1
	assert_gt(same, FW * FH - 40, "W downed should mirror E")


func test_a03c_floor_plate_exists() -> void:
	StackSprite.load_sheets()
	assert_true(StackSprite.sheet_ids().has("floor_plate"))


func test_a03c_units_on_own_light_layer() -> void:
	var packed: PackedScene = load("res://game/scenes/art/a03.tscn")
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	for u: CharacterSprite in scene._units:
		assert_eq(u.light_mask, scene.UNIT_LIGHT_LAYER)
	var red_full: int = 0
	var red_rim: int = 0
	for n: Node in scene.find_children("*", "PointLight2D", true, false):
		var l: PointLight2D = n as PointLight2D
		if l != scene._distress and l.color.r > 0.9 and l.color.g < 0.3 and l.get_parent() == scene._world:
			if l.range_item_cull_mask == scene.UNIT_LIGHT_LAYER:
				red_rim += 1
				assert_lt(l.energy, 0.5, "red rim on units should be weak")
			elif (l.range_item_cull_mask & scene.UNIT_LIGHT_LAYER) == 0:
				red_full += 1
	assert_gte(red_full, 3)
	assert_eq(red_rim, red_full)
