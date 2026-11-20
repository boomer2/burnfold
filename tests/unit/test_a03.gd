extends GutTest


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _pixel_diff(img: Image, ax: int, ay: int, bx: int, by: int, w: int, h: int) -> int:
	var diff: int = 0
	for y: int in h:
		for x: int in w:
			if img.get_pixel(ax + x, ay + y) != img.get_pixel(bx + x, by + y):
				diff += 1
	return diff


func _opaque_bbox_h(img: Image, x0: int, y0: int, w: int, h: int) -> int:
	var y_min: int = h
	var y_max: int = -1
	for y: int in h:
		for x: int in w:
			if img.get_pixel(x0 + x, y0 + y).a > 0.5:
				if y < y_min:
					y_min = y
				if y > y_max:
					y_max = y
	if y_max < y_min:
		return 0
	return y_max - y_min + 1


func test_a03_manifest_lists_new_anims() -> void:
	CharacterSprite.load_sheets()
	var meta: Dictionary = CharacterSprite.sheet_meta("soldier")
	for name: String in ["fire", "reload", "flinch", "kneel", "downed"]:
		assert_true((meta["animations"] as Dictionary).has(name), name)
	var anims: Dictionary = meta["animations"] as Dictionary
	assert_eq(int((anims["fire"] as Dictionary)["frames"]), 3)
	assert_eq(int((anims["reload"] as Dictionary)["frames"]), 6)
	assert_eq(int((anims["flinch"] as Dictionary)["frames"]), 2)
	assert_eq(int((anims["kneel"] as Dictionary)["frames"]), 2)
	assert_eq(int((anims["downed"] as Dictionary)["frames"]), 2)
	assert_eq(bool((anims["fire"] as Dictionary)["loop"]), false)
	assert_eq(bool((anims["downed"] as Dictionary)["loop"]), true)
	assert_true(meta.has("muzzle"))
	var muzzle: Dictionary = meta["muzzle"] as Dictionary
	assert_true(muzzle.has("E"))
	assert_eq((muzzle["E"] as Array).size(), 2)


func test_a03_e_fire_differs_from_aim() -> void:
	var img: Image = _sheet()
	var fw: int = 48
	var fh: int = 40
	# E is column 2. Aim is row 7, fire0 is row 8.
	var diff: int = _pixel_diff(img, fw * 2, fh * 7, fw * 2, fh * 8, fw, fh)
	assert_gt(diff, 8, "E fire0 should not be a copy of aim")


func test_a03_reload_frames_keep_a_rifle() -> void:
	var img: Image = _sheet()
	var fw: int = 48
	var fh: int = 40
	# E reload rows 11-16. Right half should keep some dark gunmetal (the rifle).
	for row: int in range(11, 17):
		var metal: int = 0
		for y: int in fh:
			for x: int in range(fw / 2, fw):
				var c: Color = img.get_pixel(fw * 2 + x, row * fh + y)
				if c.a < 0.5:
					continue
				var lu: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				var sat: float = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
				if lu <= 0.55 and sat <= 0.25:
					metal += 1
		assert_gt(metal, 8, "reload row %d is missing a rifle" % row)


func test_a03_downed_is_shorter_than_idle() -> void:
	var img: Image = _sheet()
	var fw: int = 48
	var fh: int = 40
	var idle_h: int = _opaque_bbox_h(img, fw * 2, 0, fw, fh)
	var down_h: int = _opaque_bbox_h(img, fw * 2, fh * 21, fw, fh)
	assert_gt(idle_h, 20)
	assert_gt(down_h, 6)
	assert_lt(down_h, idle_h - 6, "lying pose should be clearly shorter than idle")


func test_a03_muzzle_flash_sheet_exists() -> void:
	var tex: Texture2D = load("res://art/fx/muzzle_flash.png") as Texture2D
	assert_not_null(tex)
	var img: Image = tex.get_image()
	assert_eq(img.get_width(), 48)
	assert_eq(img.get_height(), 16)
	var opaque: int = 0
	for y: int in 16:
		for x: int in 16:
			if img.get_pixel(x, y).a > 0.5:
				opaque += 1
	assert_gt(opaque, 8, "first flash frame should be a visible star, not a dot")


func test_a03_oneshot_fire_stops_on_last_frame() -> void:
	var unit: CharacterSprite = CharacterSprite.new()
	add_child_autofree(unit)
	unit.setup("soldier", false)
	unit.set_facing_yaw(90.0)
	unit.play("fire")
	assert_eq(unit.loop, false)
	assert_almost_eq(unit.fps, 12.0, 0.01)
	# 3 frames at 12 fps = 0.25s; step well past that.
	for i: int in 40:
		unit._process(0.02)
	assert_eq(unit.frame_i, 2)
	assert_eq(unit.anim, "fire")


func test_a03_scene_builds() -> void:
	var packed: PackedScene = load("res://game/scenes/art/a03.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_eq(scene.TILE, 32)
	assert_gte((scene._firers as Array).size(), 2)
	assert_not_null(scene._reloader)
	assert_not_null(scene._downed)
	assert_gte((scene._flashes as Array).size(), 2)
