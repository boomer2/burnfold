extends GutTest
## ISO-9b: hybrid PDC (voxel body + hand-placed 1px barrel lines). Visual only; not on the board.

const TW: int = 28


func before_each() -> void:
	IsoHybridTurret.clear_cache()


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


## Barrel and shade pixels of one frame, in the final image's coordinates.
func _tube_px(d: int) -> Dictionary:
	var fr: Dictionary = IsoHybridTurret.turret_image(d, TW, false)
	var body: Dictionary = IsoVoxelPainter.turret_body_image(d, TW, false)
	var shift: Vector2i = (fr["anchor"] as Vector2i) - (body["anchor"] as Vector2i)
	var out: Dictionary = {}
	for b: int in IsoHybridTurret.BARRELS:
		out[b] = []
	var lines: Array[PackedVector2Array] = IsoHybridTurret.barrel_lines(d, TW)
	var shades: Array[PackedVector2Array] = IsoHybridTurret.shade_lines(d, TW)
	for b2: int in lines.size():
		for p: Vector2 in lines[b2]:
			(out[b2] as Array).append(Vector2i(p) + shift)
		if not shades.is_empty():
			for p2: Vector2 in shades[b2]:
				(out[b2] as Array).append(Vector2i(p2) + shift)
	return out


func test_eight_frames_with_anchor_and_distinct_from_voxel_and_painted() -> void:
	for d: int in 8:
		var fr: Dictionary = IsoHybridTurret.turret_image(d, TW, false)
		var img: Image = fr["image"]
		assert_gt(_opaque(img), 60, "dir %d has a silhouette" % d)
		var an: Vector2i = fr["anchor"]
		assert_true(Rect2i(Vector2i.ZERO, img.get_size()).has_point(an), "anchor inside frame %d" % d)
		assert_ne(img.get_data(), IsoVoxelPainter.turret_image(d, TW, false)["image"].get_data())
		assert_ne(img.get_data(), IsoShipPainter.turret_image(IsoVoxelPainter.PDC, d, TW, false)["image"].get_data())
	assert_same(IsoHybridTurret.turret_image(3, TW, false), IsoHybridTurret.turret_image(3, TW, false), "cached")


func test_body_has_no_barrel_voxels_and_iso9_model_is_unchanged() -> void:
	# The ISO-9 voxel-only PDC still carries its barrels (21 model units forward of the axis).
	var full: Dictionary = IsoVoxelPainter.slices("pdc")
	var reach: int = 0
	for k: Variant in full.keys():
		reach = maxi(reach, (k as Vector3i).x)
	assert_gt(reach, int(20.0 / IsoVoxelPainter.VOX) - 2, "ISO-9 voxel barrels still there")
	var body: Image = IsoVoxelPainter.turret_body_image(0, TW, false)["image"]
	var vox: Image = IsoVoxelPainter.turret_image(0, TW, false)["image"]
	assert_lt(body.get_width(), vox.get_width(), "body-only frame is narrower than the voxel gun")


func test_barrels_are_crisp_one_pixel_lines_in_palette_colours() -> void:
	var pal: Dictionary = IsoVoxelPainter.PAL_PLAYER
	var allowed: Array[Color] = [pal["steel_hi"], pal["steel"], pal["steel_lo"]]
	for d: int in 8:
		var img: Image = IsoHybridTurret.turret_image(d, TW, false)["image"]
		var tubes: Dictionary = _tube_px(d)
		var step: Vector2i = IsoHybridTurret.TABLE[d]["step"]
		var lines: Array[PackedVector2Array] = IsoHybridTurret.barrel_lines(d, TW)
		for b: int in lines.size():
			var line: PackedVector2Array = lines[b]
			# One pixel per step along the major axis: no doubled pixels, no gaps.
			for i: int in range(1, line.size()):
				var dv: Vector2i = Vector2i(line[i] - line[i - 1])
				if absi(step.x) == 2:
					assert_eq(dv.x, signi(step.x), "dir %d stairs advance one column" % d)
					assert_true(absi(dv.y) <= 1, "dir %d stairs" % d)
				else:
					assert_eq(dv, step, "dir %d straight run" % d)
		# Visible tube pixels are exact palette colours (no AA blends).
		var seen: int = 0
		for b2: Variant in tubes.keys():
			for p: Variant in tubes[b2]:
				var c: Color = img.get_pixelv(p)
				if c.a < 0.5:
					continue
				var ok: bool = false
				for a: Color in allowed:
					if c.is_equal_approx(a):
						ok = true
				if c.is_equal_approx(IsoVoxelPainter.INK) or IsoHybridTurret.barrels_behind(d):
					ok = true  # behind: body pixels may cover the root
				assert_true(ok, "dir %d tube pixel %s is a palette colour" % [d, str(p)])
				seen += 1
		assert_gt(seen, 9, "dir %d shows its tubes" % d)


func test_three_tubes_never_touch() -> void:
	# Bright tube lines never touch, not even at a corner. The diagonal shade line sits in the
	# one-pixel ink gap; it may meet the next tube only at a corner, never along an edge.
	var n8: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	var n4: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d: int in 8:
		var hi: Array[PackedVector2Array] = IsoHybridTurret.barrel_lines(d, TW)
		var tubes: Dictionary = _tube_px(d)
		var shift: Vector2i = Vector2i((tubes[0] as Array)[0]) - Vector2i(hi[0][0])
		for a: int in IsoHybridTurret.BARRELS:
			for b: int in range(a + 1, IsoHybridTurret.BARRELS):
				var hb: Dictionary = {}
				for p: Vector2 in hi[b]:
					hb[Vector2i(p) + shift] = true
				var all_b: Dictionary = {}
				for p3: Variant in tubes[b]:
					all_b[p3] = true
				for p2: Vector2 in hi[a]:
					for nb: Vector2i in n8:
						assert_false(hb.has(Vector2i(p2) + shift + nb), "dir %d bright lines %d/%d touch" % [d, a, b])
				for p4: Variant in tubes[a]:
					for nb2: Vector2i in n4:
						assert_false(all_b.has((p4 as Vector2i) + nb2), "dir %d tubes %d/%d share an edge" % [d, a, b])


func test_roots_sit_on_the_body_mount() -> void:
	for d: int in 8:
		var body: Image = IsoVoxelPainter.turret_body_image(d, TW, false)["image"]
		var m: Vector2i = IsoHybridTurret.mount_pixel(d, TW)
		var hit: bool = false
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var q: Vector2i = m + Vector2i(dx, dy)
				if Rect2i(Vector2i.ZERO, body.get_size()).has_point(q) and body.get_pixelv(q).a > 0.5:
					hit = true
		assert_true(hit, "dir %d barrel root touches the voxel body" % d)


func test_mounts_follow_the_voxel_camera_without_jitter() -> void:
	# Every root lands within one pixel of the projected mount point (same camera as the body),
	# opposite yaws mirror in x within the one-pixel raster bias, and tube lengths of opposite
	# yaws match (the back view's hand-tuned +2 is on top of this).
	for d: int in 8:
		var body: Dictionary = IsoVoxelPainter.turret_body_image(d, TW, false)
		var an: Vector2 = body["anchor_f"]
		var want: Vector2 = an + IsoVoxelPainter.project(Vector3(IsoHybridTurret.MOUNT_X, 0.0, IsoHybridTurret.MOUNT_Z), d, TW)
		var got: Vector2i = IsoHybridTurret.mount_pixel(d, TW)
		assert_true(absf(float(got.x) + 0.5 - want.x) <= 1.0 and absf(float(got.y) + 0.5 - want.y) <= 1.0, "dir %d root on the projected mount" % d)
	for d2: int in 4:
		var a: Dictionary = IsoVoxelPainter.turret_body_image(d2, TW, false)
		var b: Dictionary = IsoVoxelPainter.turret_body_image(d2 + 4, TW, false)
		var ma: Vector2i = IsoHybridTurret.mount_pixel(d2, TW) - (a["anchor"] as Vector2i)
		var mb: Vector2i = IsoHybridTurret.mount_pixel(d2 + 4, TW) - (b["anchor"] as Vector2i)
		assert_true(absi(ma.x + mb.x) <= 2, "dir %d/%d mount x mirrors (%s vs %s)" % [d2, d2 + 4, str(ma), str(mb)])
		assert_eq(IsoHybridTurret.barrel_len(d2, TW), IsoHybridTurret.barrel_len(d2 + 4, TW), "dir %d/%d same projected length" % [d2, d2 + 4])


func test_back_views_hide_roots_behind_the_body() -> void:
	for d: int in 8:
		var behind: bool = IsoHybridTurret.barrels_behind(d)
		assert_eq(behind, d >= 4 and d <= 6, "dir %d draw order" % d)
	var fr: Dictionary = IsoHybridTurret.turret_image(5, TW, false)
	var img: Image = fr["image"]
	var tubes: Dictionary = _tube_px(5)
	var root: Vector2i = (tubes[1] as Array)[0]
	assert_ne(img.get_pixelv(root), IsoVoxelPainter.PAL_PLAYER["steel_hi"], "back root covered by the head")


func test_enemy_palette_and_not_on_the_board() -> void:
	var p: Image = IsoHybridTurret.turret_image(1, TW, false)["image"]
	var e: Image = IsoHybridTurret.turret_image(1, TW, true)["image"]
	assert_eq(p.get_size(), e.get_size())
	assert_ne(p.get_data(), e.get_data())
	var src := FileAccess.open("res://game/scenes/ship/ship_map_view.gd", FileAccess.READ)
	var text: String = src.get_as_text()
	src.close()
	assert_false(text.contains("IsoHybridTurret"), "hybrid not wired into the ship board")
	assert_false(text.contains("IsoVoxelPainter"), "voxel painter not wired into the ship board")
