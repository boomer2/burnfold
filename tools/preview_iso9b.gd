extends SceneTree
## ISO-9b previews: painted PDC vs voxel-only vs hybrid (voxel body + pixel-line barrels),
## all 8 directions, at 1x (in-game 28px tile) and 3x nearest. Writes to --out=<dir>
## (default /workspace/art-dir/iso-9b).
## Usage: godot --headless --path . -s res://tools/preview_iso9b.gd -- [--out=DIR]

const TW: int = 28
const OUT_DEFAULT: String = "/workspace/art-dir/iso-9b"
const BG: Color = Color8(18, 20, 24)
const ROWS: Array[String] = ["painted", "voxel", "hybrid"]
## Row tags on the sheet's left edge (no text: painted = grey, voxel = blue, hybrid = orange).
const ROW_TAG: Array[Color] = [Color8(150, 150, 150), Color8(90, 150, 230), Color8(240, 150, 50)]


func _init() -> void:
	var out: String = OUT_DEFAULT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var frames: Array = []
	for r: int in ROWS.size():
		var row: Array[Dictionary] = []
		for d: int in 8:
			var fr: Dictionary = _frame(r, d)
			row.append(fr)
			var img: Image = fr["image"]
			img.save_png(out + "/pdc-%s-d%d-1x.png" % [ROWS[r], d])
			_scale(img, 3).save_png(out + "/pdc-%s-d%d-3x.png" % [ROWS[r], d])
		frames.append(row)
	var sheet: Image = _sheet(frames)
	sheet.save_png(out + "/pdc-compare-sheet-1x.png")
	_scale(sheet, 3).save_png(out + "/pdc-compare-sheet-3x.png")
	var ctx: Image = _context(frames)
	ctx.save_png(out + "/pdc-in-context-1x.png")
	_scale(ctx, 3).save_png(out + "/pdc-in-context-3x.png")
	print("[iso9b] wrote previews to ", out)
	quit()


func _frame(r: int, d: int) -> Dictionary:
	if r == 0:
		return IsoShipPainter.turret_image(IsoVoxelPainter.PDC, d, TW, false)
	if r == 1:
		return IsoVoxelPainter.turret_image(d, TW, false)
	return IsoHybridTurret.turret_image(d, TW, false)


## Grid: rows painted / voxel / hybrid, columns d0..d7. Every frame is placed by its anchor
## (deck centre), so the three rows line up on the same mount point.
func _sheet(frames: Array) -> Image:
	var left: int = 0
	var right: int = 0
	var up: int = 0
	var down: int = 0
	for row: Variant in frames:
		for fv: Variant in row:
			var fr: Dictionary = fv
			var img: Image = fr["image"]
			var an: Vector2i = fr["anchor"]
			left = maxi(left, an.x)
			right = maxi(right, img.get_width() - an.x)
			up = maxi(up, an.y)
			down = maxi(down, img.get_height() - an.y)
	var cw: int = left + right + 4
	var ch: int = up + down + 4
	var tag: int = 3
	var sheet: Image = Image.create(tag + 2 + cw * 8, ch * frames.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	for r: int in frames.size():
		sheet.fill_rect(Rect2i(0, r * ch + 2, tag, ch - 4), ROW_TAG[r])
		for d: int in 8:
			var fr2: Dictionary = frames[r][d]
			var im: Image = fr2["image"]
			var an2: Vector2i = fr2["anchor"]
			var at: Vector2i = Vector2i(tag + 2 + d * cw + 2 + left - an2.x, r * ch + 2 + up - an2.y)
			sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), at)
	return sheet


## The real Sparrow board at 28px with its PDC (hull edge, 4.0, -0.6), cropped around the
## turret: rows painted / voxel / hybrid, columns = four facings.
func _context(frames: Array) -> Image:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	var plan: Dictionary = reg.ship("sparrow")
	var ext: Rect2 = IsoShipPainter.extent(plan, TW)
	var o: Vector2i = Vector2i(-floori(ext.position.x) + 40, -floori(ext.position.y) + 40)
	var size: Vector2i = Vector2i(ceili(ext.size.x) + 80, ceili(ext.size.y) + 80)
	var board: Image = IsoShipPainter.paint(plan, TW, o, size, false)
	var pdc: Vector2 = Vector2(4.0, -0.6)
	for mv: Variant in ShipExterior.exterior_of(plan).get("modules", []):
		var md: Dictionary = mv
		if str(md.get("system", "")) == "pdc":
			pdc = Vector2(float(md.get("x", 0)), float(md.get("y", 0)))
	var pos: Vector2i = Vector2i((Vector2(o) + Iso.to_screen(pdc, TW)).floor())
	var crop: Vector2i = Vector2i(72, 52)
	var dirs: Array[int] = [0, 1, 3, 5]
	var out: Image = Image.create(dirs.size() * (crop.x + 2) + 2, frames.size() * (crop.y + 2) + 2, false, Image.FORMAT_RGBA8)
	out.fill(BG)
	for r: int in frames.size():
		for i: int in dirs.size():
			var tile: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			tile.fill(Color8(10, 12, 20))
			tile.blend_rect(board, Rect2i(Vector2i.ZERO, board.get_size()), Vector2i.ZERO)
			var fr: Dictionary = frames[r][dirs[i]]
			var im: Image = fr["image"]
			tile.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), pos - (fr["anchor"] as Vector2i))
			var src: Rect2i = Rect2i(pos - Vector2i(crop.x / 2, crop.y / 2 + 6), crop)
			out.blit_rect(tile, src, Vector2i(2 + i * (crop.x + 2), 2 + r * (crop.y + 2)))
	return out


func _scale(img: Image, n: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * n, img.get_height() * n, Image.INTERPOLATE_NEAREST)
	return out
