extends SceneTree
## ISO-8d previews: the shot-FX sprite sheet (every effect and frame at 20 / 28 / 40px tiles on a
## deck tile) and an in-context still of the two ship boards mid-fight. Writes 1x and 3x PNGs to
## --out=<dir> (default /workspace/art-dir/iso-8d).
## Usage: godot --headless --path . -s res://tools/preview_iso8d.gd -- [--out=DIR]

const OUT_DEFAULT: String = "/workspace/art-dir/iso-8d"
const BG: Color = Color8(14, 18, 28)
const DECK: Color = Color8(52, 58, 72)
const DECK_EDGE: Color = Color8(84, 92, 110)
const TILES: Array[int] = [20, 28, 40]


func _init() -> void:
	var out: String = OUT_DEFAULT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var sheet: Image = _sheet()
	sheet.save_png(out + "/fx-sheet-1x.png")
	_scale(sheet, 3).save_png(out + "/fx-sheet-3x.png")
	var ctx: Image = _context()
	ctx.save_png(out + "/fx-in-context-1x.png")
	_scale(ctx, 3).save_png(out + "/fx-in-context-3x.png")
	# A closer crop of the enemy board (where the hits and the PDC pop land) at 5x.
	var crop: Image = ctx.get_region(Rect2i(200, 60, 440, 240))
	_scale(crop, 5).save_png(out + "/fx-in-context-crop-5x.png")
	var strip: Image = _shake_strip()
	strip.save_png(out + "/fx-shake-strip-1x.png")
	_scale(strip, 3).save_png(out + "/fx-shake-strip-3x.png")
	print("[iso8d] wrote previews to ", out)
	quit()


func _scale(img: Image, n: int) -> Image:
	var o: Image = img.duplicate()
	o.resize(img.get_width() * n, img.get_height() * n, Image.INTERPOLATE_NEAREST)
	return o


## An iso deck tile (diamond, tw wide) centred on `c`.
func _deck(img: Image, c: Vector2i, tw: int) -> void:
	for r: int in range(-tw / 4, tw / 4 + 1):
		var sp: Vector2i = Iso.row_span(r + tw / 4, tw)
		for x: int in range(sp.x, sp.y + 1):
			var edge: bool = x == sp.x or x == sp.y or r == -tw / 4 or r == tw / 4
			var px: Vector2i = c + Vector2i(x, r)
			if px.x >= 0 and px.y >= 0 and px.x < img.get_width() and px.y < img.get_height():
				img.set_pixelv(px, DECK_EDGE if edge else DECK)


func _blit(img: Image, fr: Dictionary, at: Vector2i) -> void:
	var im: Image = fr["image"]
	img.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), at - (fr["anchor"] as Vector2i))


func _put_tracer(img: Image, from: Vector2, head: Vector2, tw: int, alpha: float = 1.0) -> void:
	for px: Dictionary in IsoFxPainter.tracer_pixels(from, head, tw, alpha):
		var p: Vector2i = px["p"]
		if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
			img.set_pixelv(p, px["c"] as Color)


## Rows per tile size: muzzle flash in 8 directions, flash frames, hit spark, glance / pop,
## small explosion, and a tracer in three phases. Every cell has a deck tile under the origin.
func _sheet() -> Image:
	var rows: Array[Dictionary] = [
		{"kind": "flash", "n": 8, "by": "dir"},
		{"kind": "flash", "n": 4, "by": "frame"},
		{"kind": "spark", "n": 6, "by": "frame"},
		{"kind": "glance", "n": 4, "by": "frame"},
		{"kind": "boom", "n": 8, "by": "frame"},
		{"kind": "tracer", "n": 4, "by": "phase"},
	]
	var blocks: Array[Image] = []
	for tw: int in TILES:
		var cell: int = int(ceil(float(tw) * 1.5)) + 8
		var img: Image = Image.create(cell * 8 + 4, (cell + 2) * rows.size() + 4, false, Image.FORMAT_RGBA8)
		img.fill(BG)
		for ri: int in rows.size():
			var row: Dictionary = rows[ri]
			for i: int in int(row["n"]):
				var c: Vector2i = Vector2i(2 + i * cell + cell / 2, 2 + ri * (cell + 2) + cell / 2 + tw / 8)
				_deck(img, c, tw)
				match str(row["kind"]):
					"tracer":
						var a: Vector2 = Vector2(c) + Vector2(-float(cell) * 0.42, -float(cell) * 0.2)
						var b: Vector2 = Vector2(c) + Vector2(float(cell) * 0.42, float(cell) * 0.12)
						_put_tracer(img, a, a.lerp(b, [0.45, 0.8, 1.0, 1.0][i]), tw, [1.0, 1.0, 0.6, 0.3][i])
					"flash":
						var d: int = i if str(row["by"]) == "dir" else 1
						var f: int = 0 if str(row["by"]) == "dir" else i
						_blit(img, IsoFxPainter.frame("flash", f, tw, d), c)
					_:
						_blit(img, IsoFxPainter.frame(str(row["kind"]), i, tw), c)
		blocks.append(img)
	var w: int = 0
	var h: int = 0
	for b: Image in blocks:
		w += b.get_width() + 4
		h = maxi(h, b.get_height())
	var sheet: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	var x: int = 0
	for b2: Image in blocks:
		sheet.blit_rect(b2, Rect2i(Vector2i.ZERO, b2.get_size()), Vector2i(x, 0))
		x += b2.get_width() + 4
	return sheet


## The Sparrow (player, 28px) and a smuggler runner (enemy, 20px) side by side at 640x360 with a
## busy moment: a railgun shot in flight, a hit spark, a torpedo shot down by the enemy PDC, a
## heavy hit exploding, and an enemy muzzle flash.
func _context() -> Image:
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	var img: Image = Image.create(640, 360, false, Image.FORMAT_RGBA8)
	img.fill(BG)
	var anchors: Dictionary = {}
	var specs: Array[Dictionary] = [
		{"id": "sparrow", "tw": 28, "enemy": false, "area": Rect2(8, 60, 330, 280), "side": "player"},
		{"id": "smuggler_runner", "tw": 20, "enemy": true, "area": Rect2(366, 60, 266, 250), "side": "enemy"},
	]
	for sp: Dictionary in specs:
		var plan: Dictionary = reg.ship(str(sp["id"]))
		var tw: int = int(sp["tw"])
		var ext: Rect2 = IsoShipPainter.extent(plan, tw)
		var area: Rect2 = sp["area"]
		var origin: Vector2 = (area.position + (area.size - ext.size) * 0.5 - ext.position).floor()
		var board: Image = IsoShipPainter.paint(plan, tw, Vector2i(origin), Vector2i(640, 360), bool(sp["enemy"]))
		img.blend_rect(board, Rect2i(Vector2i.ZERO, board.get_size()), Vector2i.ZERO)
		var centers: Dictionary = {}
		for rv: Variant in plan.get("rooms", []):
			var src: Dictionary = rv
			var rc: Rect2i = ShipLayout.rect(src)
			centers[str(src.get("id", ""))] = origin + Iso.to_screen(Vector2(rc.position) + Vector2(rc.size) * 0.5, tw)
		anchors[str(sp["side"])] = centers
	var pc: Dictionary = anchors["player"]
	var ec: Dictionary = anchors["enemy"]
	var lift28: Vector2 = Vector2(0, 4)
	var lift20: Vector2 = Vector2(0, 3)
	var from: Vector2 = (pc.get("rail_a", pc.values()[0]) as Vector2) - lift28
	var to: Vector2 = (ec.get("drive", ec.values()[0]) as Vector2) - lift20
	var to2: Vector2 = (ec.get("bridge", ec.values()[0]) as Vector2) - lift20
	var boom_at: Vector2 = (ec.get("reactor", ec.values()[0]) as Vector2) - lift20
	var pdc: Vector2 = (ec.get("pdc", ec.values()[0]) as Vector2) - lift20
	# Railgun shot: muzzle flash, tracer part-way, hit spark on the drive.
	_blit(img, IsoFxPainter.frame("flash", 0, 28, IsoShipPainter.dir8(to - from)), Vector2i(from))
	_put_tracer(img, from, from.lerp(to, 0.55), 28)
	_blit(img, IsoFxPainter.frame("spark", 1, 20), Vector2i(to))
	# A second round skimming past (miss tracer, dithered).
	var from2: Vector2 = (pc.get("rail_b", from) as Vector2) - lift28
	_put_tracer(img, from2, from2.lerp(to2 + Vector2(10, -6), 0.8), 28, 0.6)
	# Torpedo shot down mid-flight: the enemy PDC flashes and bursts, a pop where it was.
	var tfrom: Vector2 = (pc.get("torpedo", from) as Vector2) - lift28
	var at: Vector2 = tfrom.lerp(pdc, 0.72)
	_put_tracer(img, tfrom, tfrom.lerp(at, 0.9), 28)
	_blit(img, IsoFxPainter.frame("flash", 0, 20, IsoShipPainter.dir8(at - pdc)), Vector2i(pdc))
	_put_tracer(img, pdc, pdc.lerp(at, 0.5), 20)
	_blit(img, IsoFxPainter.frame("glance", 1, 20), Vector2i(at))
	# A heavy hit: small explosion on the reactor.
	_blit(img, IsoFxPainter.frame("boom", 3, 20), Vector2i(boom_at))
	# The enemy fires back: flash and tracer toward the player's bridge.
	var efrom: Vector2 = (ec.get("rail_a", pdc) as Vector2) - lift20
	var eto: Vector2 = (pc.get("bridge", from) as Vector2) - lift28
	_blit(img, IsoFxPainter.frame("flash", 1, 20, IsoShipPainter.dir8(eto - efrom)), Vector2i(efrom))
	_put_tracer(img, efrom, efrom.lerp(eto, 0.3), 20)
	# And one on the player's board: spark + explosion at 28px.
	var hit28: Vector2 = (pc.get("life", from) as Vector2) - lift28
	_blit(img, IsoFxPainter.frame("boom", 4, 28), Vector2i(hit28))
	return img



## 12 frames, 20 ms apart (0..220 ms): a 28px explosion on a deck tile, shaken by BoardFeel
## after a punch. A 1px grey cross marks the unshaken origin. The first three cells are the
## hit-stop (the explosion holds frame 0); then it grows while the shake decays to rest.
func _shake_strip() -> Image:
	var feel: BoardFeel = BoardFeel.new()
	feel.enabled = true
	feel.punch()
	var tw: int = 28
	var cell: int = 56
	var n: int = 12
	var step: float = 0.02
	var img: Image = Image.create(2 + n * (cell + 2), cell + 4, false, Image.FORMAT_RGBA8)
	img.fill(BG)
	var boom_t: float = 0.12
	for i: int in n:
		var c: Vector2i = Vector2i(2 + i * (cell + 2) + cell / 2, 2 + cell / 2 + 4)
		var off: Vector2i = feel.offset()
		_deck(img, c + off, tw)
		# Unshaken origin cross (1px, so the jump is easy to see).
		for d: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4), Vector2i.ZERO]:
			var p: Vector2i = c + d
			if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
				img.set_pixelv(p, Color8(160, 168, 180))
		var fi: int = IsoFxPainter.frame_at("boom", boom_t)
		_blit(img, IsoFxPainter.frame("boom", fi, tw), c + off)
		# Tick in real time (shake decays during the stop); the explosion only advances after it.
		if feel.stop_left <= 0.0:
			boom_t += step
		feel.tick(step)
	return img
