extends SceneTree
## ISO-3/3b preview: crew sheets (player/enemy, 28px and 20px), 8 directions x idle/walk/work/dead.
## Usage: godot --headless --path . -s res://tools/render_iso_crew.gd -- --out=DIR [--scale=4]
## Writes crew-sheet-8dir-<s>x.png (every frame) and crew-poses-<s>x.png (8 dirs: idle, walk 0,
## work 0, dead; player 28 / enemy 28 / player 20 / enemy 20).


func _arg(prefix: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _stack(rows: Array[Image]) -> Image:
	var w: int = 0
	var h: int = 0
	for r: Image in rows:
		w = maxi(w, r.get_width())
		h += r.get_height() + 4
	var img: Image = Image.create(w + 8, h + 4, false, Image.FORMAT_RGBA8)
	img.fill(Color8(176, 172, 160))
	var y: int = 4
	for r2: Image in rows:
		img.blend_rect(r2, Rect2i(Vector2i.ZERO, r2.get_size()), Vector2i(4, y))
		y += r2.get_height() + 4
	return img


func _init() -> void:
	var out: String = _arg("--out=", "user://iso3")
	var s: int = _arg("--scale=", "4").to_int()
	DirAccess.make_dir_recursive_absolute(out)
	var rows: Array[Image] = []
	var poses: Array[Image] = []
	for tw: int in [28, 20]:
		for is_enemy: bool in [false, true]:
			rows.append(IsoCrewPainter.sheet(is_enemy, tw))
			var fs: Vector2i = IsoCrewPainter.frame_size(tw)
			var p: Image = Image.create(fs.x * 8 * 4, fs.y, false, Image.FORMAT_RGBA8)
			var i: int = 0
			for anim: String in ["idle", "walk", "work", "dead"]:
				for d: int in 8:
					var fr: Image = IsoCrewPainter.frame(is_enemy, tw, d, anim, 0)["image"]
					p.blend_rect(fr, Rect2i(Vector2i.ZERO, fs), Vector2i(i * fs.x, 0))
					i += 1
			poses.append(p)
	var img: Image = _stack(rows)
	img.resize(img.get_width() * s, img.get_height() * s, Image.INTERPOLATE_NEAREST)
	img.save_png(out.path_join("crew-sheet-8dir-%dx.png" % s))
	var pimg: Image = _stack(poses)
	pimg.resize(pimg.get_width() * s, pimg.get_height() * s, Image.INTERPOLATE_NEAREST)
	pimg.save_png(out.path_join("crew-poses-%dx.png" % s))
	print("crew sheet -> ", out)
	quit()
