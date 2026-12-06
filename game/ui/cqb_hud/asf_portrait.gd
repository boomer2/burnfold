class_name AsfPortrait
extends RefCounted
## Agent Sprite Forge v0.7-style crew busts for the CQB HUD. A 32x32 PNG (majority
## cell readback, locked palette, closed 1px outline) lives at
## res://art/portraits/crew_<look>.png, built by tools/asf_pixelize.py. When the file
## is missing, the 24x24 CrewPortraitPainter bust is used instead. Visual only.

const DIR: String = "res://art/portraits/"
const SIZE: int = 32

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func path_for(look: String) -> String:
	return DIR + "crew_%s.png" % look


static func look_for(u: CqbUnit, index: int) -> String:
	if u.side == CqbUnit.Side.ENEMY:
		return "turgan" if CqbIsoBoard.variant_for(u) == "turgan" else "thug"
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


## ASF bust when the look has a file, otherwise the code-painted 24x24 portrait.
static func for_unit(u: CqbUnit, index: int) -> Image:
	var img: Image = load_look(look_for(u, index))
	if img == null:
		return CqbIsoHud.portrait_for(u, index)
	if u.dead:
		return grey_dead(img)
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
