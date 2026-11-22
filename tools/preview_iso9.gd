extends SceneTree
## Writes ISO-9 before/after and slice-review previews to --out=<dir> (default /workspace/art-dir/iso-9).

const TW: int = 28
const OUT_DEFAULT: String = "/workspace/art-dir/iso-9"


func _init() -> void:
	var out: String = OUT_DEFAULT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_sheet_pair(out)
	_ba(out, "pdc", true)
	_ba(out, "reactor", false)
	_slices(out)
	print("[iso9] wrote previews to ", out)
	quit()


func _sheet_pair(out: String) -> void:
	var now: Image = IsoShipPainter.turret_sheet(IsoVoxelPainter.PDC, TW, false)
	var vox: Image = IsoVoxelPainter.turret_sheet(TW, false)
	now.save_png(out + "/pdc-current-sheet-1x.png")
	vox.save_png(out + "/pdc-voxel-sheet-1x.png")
	_scale(now, 3).save_png(out + "/pdc-current-sheet-3x.png")
	_scale(vox, 3).save_png(out + "/pdc-voxel-sheet-3x.png")
	_beside(now, vox, 3).save_png(out + "/pdc-before-after-sheet-3x.png")


func _ba(out: String, kind: String, turret: bool) -> void:
	var dirs: Array = [0, 1, 2, 4] if turret else [0]
	for d: int in dirs:
		var a: Image
		var b: Image
		if turret:
			a = IsoShipPainter.turret_image(IsoVoxelPainter.PDC, d, TW, false)["image"]
			b = IsoVoxelPainter.turret_image(d, TW, false)["image"]
		else:
			a = _current_reactor()
			b = IsoVoxelPainter.machine_image(TW, false)["image"]
		var tag: String = kind if not turret else "%s-d%d" % [kind, d]
		a.save_png(out + "/%s-current-1x.png" % tag)
		b.save_png(out + "/%s-voxel-1x.png" % tag)
		_beside(a, b, 1).save_png(out + "/%s-before-after-1x.png" % tag)
		_beside(a, b, 3).save_png(out + "/%s-before-after-3x.png" % tag)


func _current_reactor() -> Image:
	# Crop the reactor cell (index 3) out of the machine sheet, dropping the floor as much as
	# the used rect of just that cell allows.
	var sheet: Image = IsoShipPainter.machine_sheet(TW, false)
	var cols: int = 5
	var cw: int = TW * 2 + 8
	var ch: int = TW * 2 + 8
	var i: int = IsoShipPainter.MACHINE_SYSTEMS.find("reactor")
	var cell: Image = sheet.get_region(Rect2i((i % cols) * cw, (i / cols) * ch, cw, ch))
	var used: Rect2i = cell.get_used_rect()
	return cell.get_region(used) if used.has_area() else cell


func _slices(out: String) -> void:
	for kind: String in ["pdc", "reactor"]:
		var grid: Image = IsoVoxelPainter.slice_grid(kind, 2)
		var exp: Image = IsoVoxelPainter.explode_image(kind, TW)
		grid.save_png(out + "/%s-slice-grid-1x.png" % kind)
		_scale(grid, 3).save_png(out + "/%s-slice-grid-3x.png" % kind)
		exp.save_png(out + "/%s-explode-1x.png" % kind)
		_scale(exp, 3).save_png(out + "/%s-explode-3x.png" % kind)
		# Combined review sheet: explode on top, slice grid under it.
		var g3: Image = _scale(grid, 3)
		var e3: Image = _scale(exp, 3)
		var w: int = maxi(g3.get_width(), e3.get_width()) + 16
		var h: int = e3.get_height() + g3.get_height() + 24
		var sheet: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		sheet.fill(Color8(18, 20, 24))
		sheet.blit_rect(e3, Rect2i(Vector2i.ZERO, e3.get_size()), Vector2i((w - e3.get_width()) / 2, 8))
		sheet.blit_rect(g3, Rect2i(Vector2i.ZERO, g3.get_size()), Vector2i((w - g3.get_width()) / 2, e3.get_height() + 16))
		sheet.save_png(out + "/%s-slice-review-3x.png" % kind)


func _scale(img: Image, n: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * n, img.get_height() * n, Image.INTERPOLATE_NEAREST)
	return out


func _beside(a: Image, b: Image, n: int) -> Image:
	var A: Image = _scale(a, n)
	var B: Image = _scale(b, n)
	var gap: int = 4 * n
	var w: int = A.get_width() + B.get_width() + gap + 8
	var h: int = maxi(A.get_height(), B.get_height()) + 8
	var out: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color8(18, 20, 24))
	var ya: int = (h - A.get_height()) / 2
	var yb: int = (h - B.get_height()) / 2
	out.blit_rect(A, Rect2i(Vector2i.ZERO, A.get_size()), Vector2i(4, ya))
	out.blit_rect(B, Rect2i(Vector2i.ZERO, B.get_size()), Vector2i(4 + A.get_width() + gap, yb))
	return out
