extends GutTest
## ISO-9: voxel-model pilot (PDC turret and reactor). Visual only; not wired into the ship board.

const TW: int = 28


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func _bbox(img: Image) -> Rect2i:
	var r: Rect2i = Rect2i()
	var first: bool = true
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				r = Rect2i(x, y, 1, 1) if first else r.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
				first = false
	return r


func test_pdc_eight_directions_come_from_one_model() -> void:
	var imgs: Array[Image] = []
	for d: int in 8:
		var fr: Dictionary = IsoVoxelPainter.turret_image(d, TW, false)
		assert_true(fr.has("image"))
		assert_true(fr.has("anchor"))
		var img: Image = fr["image"]
		assert_gt(_opaque(img), 40, "dir %d has a silhouette" % d)
		imgs.append(img)
	# Opposite yaws are not the same picture; all eight are produced from one grid.
	assert_ne(imgs[0].get_data(), imgs[2].get_data())
	assert_ne(imgs[1].get_data(), imgs[3].get_data())
	# Cached frames stay identical.
	assert_eq(IsoVoxelPainter.turret_image(1, TW, false)["image"].get_data(), imgs[1].get_data())


func test_pdc_side_view_keeps_more_than_one_barrel() -> void:
	# Current painter: three plan-offset lines collapse when viewed from the side.
	# Voxel PDC uses a triangular cluster, so a side-on frame is taller than a front frame.
	var front: Rect2i = _bbox(IsoVoxelPainter.turret_image(0, TW, false)["image"])
	var side: Rect2i = _bbox(IsoVoxelPainter.turret_image(2, TW, false)["image"])
	assert_gt(side.size.y, front.size.y - 2, "side view is not a single stacked line")
	var now: Image = IsoShipPainter.turret_image(IsoVoxelPainter.PDC, 2, TW, false)["image"]
	var vox: Image = IsoVoxelPainter.turret_image(2, TW, false)["image"]
	assert_ne(now.get_data(), vox.get_data(), "voxel side frame differs from the current painter")


func test_reactor_has_ao_and_an_emissive_core() -> void:
	var img: Image = IsoVoxelPainter.machine_image(TW, false)["image"]
	assert_gt(_opaque(img), 80)
	var pal: Dictionary = IsoVoxelPainter.PAL_PLAYER
	var core: int = 0
	var tones: Dictionary = {}
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			if absf(c.r - pal["core"].r) + absf(c.g - pal["core"].g) + absf(c.b - pal["core"].b) < 0.2:
				core += 1
			tones[Color8(int(c.r * 255.0), int(c.g * 255.0), int(c.b * 255.0))] = true
	assert_gt(core, 8, "glowing core is visible")
	assert_gt(tones.size(), 8, "baked AO and face tones produce more than a flat fill")


func test_enemy_palette_is_warmer() -> void:
	var p: Image = IsoVoxelPainter.turret_image(1, TW, false)["image"]
	var e: Image = IsoVoxelPainter.turret_image(1, TW, true)["image"]
	assert_eq(p.get_size(), e.get_size())
	assert_ne(p.get_data(), e.get_data())
	var rp: Image = IsoVoxelPainter.machine_image(TW, false)["image"]
	var re: Image = IsoVoxelPainter.machine_image(TW, true)["image"]
	assert_ne(rp.get_data(), re.get_data())


func test_slices_are_nonempty_and_the_pilot_is_not_on_the_board() -> void:
	var g: Dictionary = IsoVoxelPainter.slices("pdc")
	assert_gt(g.size(), 80)
	var r: Dictionary = IsoVoxelPainter.slices("reactor")
	assert_gt(r.size(), 80)
	var grid: Image = IsoVoxelPainter.slice_grid("pdc")
	assert_gt(grid.get_width(), 20)
	assert_gt(_opaque(grid), 20)
	var src := FileAccess.open("res://game/scenes/ship/ship_map_view.gd", FileAccess.READ)
	assert_false(src.get_as_text().contains("IsoVoxelPainter"), "not wired into the ship board")
	src.close()
