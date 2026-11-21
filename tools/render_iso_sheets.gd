extends SceneTree
## ISO-2 preview sheets: all 10 machines, the 8 turret directions, fire/breach frames.
## Usage: godot --headless --path . -s res://tools/render_iso_sheets.gd -- --out=DIR [--scale=4]


func _arg(prefix: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _up(img: Image, s: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * s, img.get_height() * s, Image.INTERPOLATE_NEAREST)
	return out


func _on_bg(img: Image) -> Image:
	var bg: Image = Image.create(img.get_width() + 8, img.get_height() + 8, false, Image.FORMAT_RGBA8)
	bg.fill(Color8(14, 18, 28))
	bg.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(4, 4))
	return bg


func _init() -> void:
	var out: String = _arg("--out=", "user://iso2")
	var s: int = _arg("--scale=", "4").to_int()
	DirAccess.make_dir_recursive_absolute(out)
	var tw: int = 20
	# Machines: player row set above enemy row set.
	var mp: Image = IsoShipPainter.machine_sheet(tw, false)
	var me: Image = IsoShipPainter.machine_sheet(tw, true)
	var both: Image = Image.create(mp.get_width(), mp.get_height() * 2 + 4, false, Image.FORMAT_RGBA8)
	both.blend_rect(mp, Rect2i(Vector2i.ZERO, mp.get_size()), Vector2i.ZERO)
	both.blend_rect(me, Rect2i(Vector2i.ZERO, me.get_size()), Vector2i(0, mp.get_height() + 4))
	_up(_on_bg(both), s).save_png(out.path_join("machine-sheet-%dx.png" % s))
	# Turrets: railgun (player) and PDC (enemy), 8 directions each.
	var rail: Dictionary = {"kind": "turret", "x": 0, "y": 0, "r": 0.55, "dir": "e", "len": 5, "barrels": 2, "system": "railgun_mount"}
	var pdc: Dictionary = {"kind": "turret", "x": 0, "y": 0, "r": 0.45, "dir": "n", "len": 3, "barrels": 3, "system": "pdc"}
	var t1: Image = IsoShipPainter.turret_sheet(rail, tw, false)
	var t2: Image = IsoShipPainter.turret_sheet(pdc, tw, true)
	var tt: Image = Image.create(maxi(t1.get_width(), t2.get_width()), t1.get_height() + t2.get_height() + 4, false, Image.FORMAT_RGBA8)
	tt.blend_rect(t1, Rect2i(Vector2i.ZERO, t1.get_size()), Vector2i.ZERO)
	tt.blend_rect(t2, Rect2i(Vector2i.ZERO, t2.get_size()), Vector2i(0, t1.get_height() + 4))
	_up(_on_bg(tt), s).save_png(out.path_join("turret-8dir-%dx.png" % s))
	# Hazards: 3 fire frames, 3 breach frames, each on a deck tile.
	var hz: Image = Image.create(6 * (tw + 4), tw + 4, false, Image.FORMAT_RGBA8)
	for i: int in 6:
		var kind: String = "fire" if i < 3 else "breach"
		var tile: Image = Image.create(tw, tw, false, Image.FORMAT_RGBA8)
		for r: int in tw / 2:
			var sp: Vector2i = Iso.row_span(r, tw)
			for x: int in range(sp.x, sp.y + 1):
				tile.set_pixel(tw / 2 + x, tw / 2 + r, Color8(176, 172, 160) if (x + r) % 4 != 0 else Color8(150, 146, 136))
		tile.blend_rect(IsoShipPainter.hazard_image(kind, i % 3, tw), Rect2i(0, 0, tw, tw), Vector2i.ZERO)
		hz.blend_rect(tile, Rect2i(0, 0, tw, tw), Vector2i(i * (tw + 4) + 2, 2))
	_up(_on_bg(hz), s).save_png(out.path_join("hazard-frames-%dx.png" % s))
	print("sheets -> ", out)
	quit()
