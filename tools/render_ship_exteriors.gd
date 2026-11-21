extends SceneTree
## A-12: writes each ship's painted exterior (stowed + deployed radiators) and a solid-black
## silhouette PNG at a fixed cell size, for art-direction boards.
##   godot --headless --path . -s res://tools/render_ship_exteriors.gd -- --out=/abs/dir [--cell=16]


func _init() -> void:
	var out_dir: String = ""
	var cell: int = 16
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--cell="):
			cell = a.substr(7).to_int()
	if out_dir == "":
		push_error("--out=DIR required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	for id: String in ["sparrow", "smuggler_runner"]:
		var plan: Dictionary = reg.ship(id)
		var b: Rect2 = ShipPainter.exterior_bounds(plan).grow(1.0)
		var size: Vector2i = Vector2i(ceili(b.size.x * cell), ceili(b.size.y * cell))
		var origin: Vector2i = Vector2i(roundi(-b.position.x * cell), roundi(-b.position.y * cell))
		for deployed: bool in [false, true]:
			var img: Image = ShipPainter.paint(plan, cell, origin, size, id != "sparrow", deployed)
			var tag: String = "%s-%s" % [id, "deployed" if deployed else "stowed"]
			img.save_png(out_dir.path_join(tag + ".png"))
			var sil: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
			for y: int in size.y:
				for x: int in size.x:
					var c: Color = img.get_pixel(x, y)
					# Drop shadow pixels are translucent; the ship itself is opaque.
					if c.a > 0.9:
						sil.set_pixel(x, y, Color(0, 0, 0, 1))
					else:
						sil.set_pixel(x, y, Color(1, 1, 1, 1))
			sil.save_png(out_dir.path_join(tag + "-silhouette.png"))
	quit()
