extends SceneTree
## ISO-6 previews from the painters (no scene): the props / cover sheet and the pose sheet.
## Usage: godot --headless --path . -s res://tools/render_iso6.gd -- --out-props=PATH.png
##        --out-poses=PATH.png [--scale=4]
## Props sheet rows: (1) cover 0-4 by room + the tall locker, (2) low rail pieces (straight,
## corner, T) and doors (low shut / low open / high shut), (3) back-wall fixtures, (4) row 1
## again on our own hull. Poses: player / enemy / Turgan in idle, reload x2, kneel, bound, down,
## then enemy portraits (thug, thug, bounty target, Turgan).

const BG: Color = Color(0.07, 0.075, 0.09)


func _arg(prefix: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _init() -> void:
	var s: int = _arg("--scale=", "4").to_int()
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	var g: CqbGrid = CqbBattle.create(reg, "m1_three_rooms", 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]).grid
	var tw: int = IsoCqbPainter.TW
	var cell: Vector2i = Vector2i(tw + 24, tw + 40)
	var rows: Array = []
	var r1: Array = []
	for v: int in 5:
		r1.append(_cover_variant(v, tw, IsoCqbPainter.HULL_FOE))
	r1.append(IsoCqbPainter.cover_image(Vector2i.ZERO, tw, "", IsoCqbPainter.HULL_FOE, true))
	rows.append(r1)
	var r2: Array = []
	for c: Vector2i in [Vector2i(5, 7), Vector2i(9, 2), Vector2i(29, 7), Vector2i(9, 7)]:
		r2.append(IsoCqbPainter.wall_image(g, c, tw))
	r2.append(IsoCqbPainter.door_image(g, Vector2i(9, 3), tw, false))
	r2.append(IsoCqbPainter.door_image(g, Vector2i(9, 3), tw, true))
	rows.append(r2)
	var r3: Array = []
	var seen: Dictionary = {}
	for y: int in g.height:
		for x: int in g.width:
			var c2: Vector2i = Vector2i(x, y)
			if not IsoCqbPainter.wall_is_high(g, c2):
				continue
			var art: Dictionary = IsoCqbPainter.wall_image(g, c2, tw)
			var fx: String = str(art.get("fixture", ""))
			if fx != "" and not seen.has(fx):
				seen[fx] = true
				r3.append(art)
	rows.append(r3)
	var r4: Array = []
	for v2: int in 5:
		r4.append(_cover_variant(v2, tw, IsoCqbPainter.HULL_OWN))
	r4.append(IsoCqbPainter.cover_image(Vector2i.ZERO, tw, "", IsoCqbPainter.HULL_OWN, true))
	rows.append(r4)
	_sheet(rows, cell, s, _arg("--out-props=", "user://iso6_props.png"))
	# Poses.
	var prow: Array = []
	var ptw: int = tw
	for who: Array in [[false, ""], [true, ""], [true, "turgan"]]:
		var row: Array = []
		for an: Array in [["idle", 0], ["reload", 0], ["reload", 1], ["kneel", 0], ["bound", 0], ["dead", 0]]:
			row.append(IsoCrewPainter.frame(bool(who[0]), ptw + (4 if str(who[1]) == "turgan" else 0), 1, str(an[0]), int(an[1]), str(who[1])))
		prow.append(row)
	var pr: Array = []
	for pv: Array in [["thug", 0], ["thug", 1], ["thug", 2], ["turgan", 0]]:
		pr.append({"image": CrewPortraitPainter.portrait(str(pv[0]), true, int(pv[1])), "anchor": Vector2i(12, 24)})
	prow.append(pr)
	_sheet(prow, Vector2i(IsoCrewPainter.frame_size(ptw + 4).x + 8, IsoCrewPainter.frame_size(ptw + 4).y + 4), s, _arg("--out-poses=", "user://iso6_poses.png"))
	quit()


func _cover_variant(v: int, tw: int, hull: String) -> Dictionary:
	for y: int in 40:
		for x: int in 40:
			for room: String in ["bridge", "crew_deck", "airlock"]:
				if IsoCqbPainter.cover_variant(Vector2i(x, y), room) == v:
					return IsoCqbPainter.cover_image(Vector2i(x, y), tw, room, hull)
	return IsoCqbPainter.cover_image(Vector2i.ZERO, tw, "", hull)


func _sheet(rows: Array, cell: Vector2i, s: int, out: String) -> void:
	var cols: int = 0
	for r: Array in rows:
		cols = maxi(cols, r.size())
	var img: Image = Image.create(cols * cell.x + 8, rows.size() * cell.y + 8, false, Image.FORMAT_RGBA8)
	img.fill(BG)
	for j: int in rows.size():
		var row: Array = rows[j]
		for i: int in row.size():
			var art: Dictionary = row[i]
			var pi: Image = art["image"]
			var an: Vector2i = art["anchor"]
			var at: Vector2i = Vector2i(4 + i * cell.x + cell.x / 2, 4 + j * cell.y + cell.y - 12) - an
			img.blend_rect(pi, Rect2i(Vector2i.ZERO, pi.get_size()), at)
	img.resize(img.get_width() * s, img.get_height() * s, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	print("sheet -> ", out)
