extends GutTest
## Art-03d: new idle/walk paintings, strong arm bands, gunmetal backpack, S muzzle,
## contact shadow + red floor bounce.

const FW: int = 48
const FH: int = 40
const A03 := preload("res://game/scenes/art/a03.tscn")


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _is_band(c: Color) -> bool:
	return c.a > 0.5 and c.r8 > 170 and c.g8 < 70 and c.b8 < 70


func test_a03d_arm_bands_strong_and_two_px_tall() -> void:
	# A-03e: the 2px-tall rule is kept for side views (E/W). Front/oblique are tested in test_a03e.
	var img: Image = _sheet()
	for row: int in [0, 1, 2, 3, 4, 5, 6, 7, 11]:  # idle, walk, aim, reload
		for col: int in [2, 6]:
			var count: int = 0
			var tall: bool = false
			for y: int in FH - 1:
				for x: int in FW:
					var c: Color = img.get_pixel(col * FW + x, row * FH + y)
					if _is_band(c):
						count += 1
						if _is_band(img.get_pixel(col * FW + x, row * FH + y + 1)):
							tall = true
			assert_gte(count, 4, "row %d col %d: arm band too small (%d px)" % [row, col, count])
			assert_true(tall, "row %d col %d: arm band not 2px tall" % [row, col])


func _pack_stats(img: Image, col: int, rect: Rect2i) -> Vector2:
	var sum: float = 0.0
	var white: int = 0
	var n: int = 0
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var c: Color = img.get_pixel(col * FW + x, y)
			if c.a < 0.5:
				continue
			n += 1
			sum += c.v
			if c.v > 0.85:
				white += 1
	return Vector2(sum / maxf(1.0, float(n)), float(white) / maxf(1.0, float(n)))


func test_a03d_backpack_is_gunmetal_not_white() -> void:
	# N, NE and E idle: the pack box is dark gunmetal (the NE/N concepts painted it white).
	var img: Image = _sheet()
	for spec: Array in [[4, Rect2i(16, 10, 16, 14)], [3, Rect2i(24, 8, 16, 14)], [2, Rect2i(10, 8, 12, 12)],
			[4, Rect2i(16, 7 * FH + 18, 16, 12)]]:  # last: N aim (row 7)
		var st: Vector2 = _pack_stats(img, int(spec[0]), spec[1] as Rect2i)
		assert_lt(st.x, 0.55, "col %d pack too bright (v %.2f)" % [spec[0], st.x])
		assert_lt(st.y, 0.2, "col %d pack has too much white (%.2f)" % [spec[0], st.y])


func test_a03d_walk_frames_move() -> void:
	var img: Image = _sheet()
	for col: int in 8:
		var moved: int = 0
		for row: int in range(1, 7):
			var diff: int = 0
			for y: int in FH:
				for x: int in FW:
					if img.get_pixel(col * FW + x, y) != img.get_pixel(col * FW + x, row * FH + y):
						diff += 1
			if diff > 12:
				moved += 1
		assert_gte(moved, 4, "col %d walk barely differs from idle" % col)
	# E contact A (row 1) and contact B (row 4) are different legs, not one pose twice.
	var d: int = 0
	for y: int in range(FH / 2, FH):
		for x: int in FW:
			if img.get_pixel(2 * FW + x, 1 * FH + y) != img.get_pixel(2 * FW + x, 4 * FH + y):
				d += 1
	assert_gt(d, 20, "E walk contact B should swap the legs")


func test_a03d_manifest_sources_and_muzzle() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/units/manifest.json"))
	var s: Dictionary = data["sheets"]["soldier"]
	assert_eq(String(s.get("backpack", "")), "gunmetal")
	var srcs: Array = s["sources"]
	for n: String in ["eva_idle_S", "eva_idle_SE", "eva_idle_E", "eva_idle_NE", "eva_idle_N",
			"eva_walkE_contact", "eva_walkE_passing"]:
		assert_true(srcs.has("art/source_ai/%s.jpg" % n), "%s missing from sources" % n)
		assert_true(FileAccess.file_exists("res://art/source_ai/%s.jpg" % n), "%s.jpg missing" % n)
	var m: Dictionary = s["muzzle"]
	# S fires at the camera: flash on the barrel line at hip height, not beside the shins.
	assert_lte(absi(int(m["S"][0])), 4)
	assert_lte(int(m["S"][1]), -12)
	for d: String in ["SE", "SW"]:
		assert_lte(int(m[d][1]), -17, "%s flash too low" % d)


func test_a03d_floor_bounce_on_standing_troopers() -> void:
	var scene: Control = A03.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	var standing: int = 0
	for u: CharacterSprite in scene._units:
		var fb: PointLight2D = u.get_node_or_null("FloorBounce") as PointLight2D
		if u == scene._downed:
			assert_null(fb, "downed trooper should not get a floor bounce")
			continue
		standing += 1
		assert_not_null(fb, "standing trooper missing floor bounce")
		assert_eq(fb.range_item_cull_mask, scene.UNIT_LIGHT_LAYER)
		assert_lte(fb.energy, 0.5, "floor bounce must stay subtle (no pink legs)")
	assert_gt(standing, 3)
	assert_eq(scene.RED_ON_UNITS, 0.3)
