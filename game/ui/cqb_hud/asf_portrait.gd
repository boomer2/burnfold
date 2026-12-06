class_name AsfPortrait
extends RefCounted
## Agent Sprite Forge v0.7-style crew busts for the CQB HUD. A 32x32 PNG per crew look
## (captain, deckhand, human, turgan: majority cell readback, per-look locked palette, closed
## 1px outline) lives at res://art/portraits/crew_<look>.png, built by tools/asf_pixelize.py.
## The roster number is stamped on the chest at runtime (the PNGs carry none). Hostiles use
## "foe_*" looks, which have no file yet, so they keep the 24x24 CrewPortraitPainter bust,
## and so does any crew look whose file is missing. Visual only.

## The 3x5 chest stencil, same cell and colour as the code painter's number (IsoHudStyle.DIGITS).
const NUM_ORIGIN: Vector2i = Vector2i(18, 24)
const NUM_COLOR: Color = Color8(64, 70, 80)

const DIR: String = "res://art/portraits/"
const SIZE: int = 32
## Crew looks that have a file (CrewPortraitPainter.LOOKS keys).
const CREW_LOOKS: Array[String] = ["captain", "deckhand", "human", "turgan"]

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func path_for(look: String) -> String:
	return DIR + "crew_%s.png" % look


static func look_for(u: CqbUnit, index: int) -> String:
	if u.side == CqbUnit.Side.ENEMY:
		return "foe_turgan" if CqbIsoBoard.variant_for(u) == "turgan" else "foe_thug"
	return CrewPortraitPainter.look_for({"captain": u.captain, "species": u.species}, index)


## The pre-pixelized bust for `look`, or null when the file is not in the project.
static func load_look(look: String) -> Image:
	if _cache.has(look):
		return _cache[look]
	var path: String = path_for(look)
	var img: Image = null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			img = (res as Texture2D).get_image()
		elif res is Image:
			img = (res as Image).duplicate()
	_cache[look] = img
	return img


## ASF bust (with the roster number on the chest) when the look has a file, otherwise the
## code-painted 24x24 portrait.
static func for_unit(u: CqbUnit, index: int) -> Image:
	var look: String = look_for(u, index)
	var img: Image = load_look(look)
	if img == null:
		return CqbIsoHud.portrait_for(u, index)
	img = numbered(look, img, index + 1)
	if u.dead:
		return grey_dead(img)
	return img


## `src` with the chest number stamped (cached per look and number; the source is untouched).
static func numbered(look: String, src: Image, number: int) -> Image:
	var key: String = "%s#%d" % [look, number]
	if _cache.has(key):
		return _cache[key]
	var img: Image = Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	img.copy_from(src)
	var rows: Array = IsoHudStyle.DIGITS.get(str(number), [])
	for ry: int in rows.size():
		for rx: int in 3:
			if str(rows[ry])[rx] == "1":
				img.set_pixel(NUM_ORIGIN.x + rx, NUM_ORIGIN.y + ry, NUM_COLOR)
	_cache[key] = img
	return img


## Grey the bust and draw a dark slash, matching CrewPortraitPainter's fallen treatment,
## without mutating the cached source.
static func grey_dead(src: Image) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.copy_from(src)
	for y: int in h:
		for x: int in w:
			var c: Color = img.get_pixel(x, y)
			var l: float = c.get_luminance() * 0.6
			img.set_pixel(x, y, Color(l, l, l * 1.05))
	for i: int in range(3, mini(w, h) - 3):
		img.set_pixel(i, h - 1 - i, Color8(150, 40, 34))
		if i + 1 < w:
			img.set_pixel(i + 1, h - 1 - i, Color8(110, 30, 26))
	return img
