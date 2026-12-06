class_name AsfPortrait
extends RefCounted
## Agent Sprite Forge v0.7-style crew busts for the CQB HUD. A 32x32 PNG per crew look
## (captain, deckhand, human, turgan: majority cell readback, per-look locked palette, closed
## 1px outline) lives at res://art/portraits/crew_<look>.png, built by tools/asf_pixelize.py.
## The roster number is stamped on the chest at runtime (the PNGs carry none).
## Hostiles and the bounty target have busts too, picked by archetype: syndicate_thug ->
## foe_thug_0..3, station_guard -> foe_guard_0..2, turgan_bruiser -> foe_brute_0..2 (by unit id, so
## a squad of thugs does not share a face), and the bounty target -> wanted_0..2 (by the battle seed,
## so each contract can wear a different wanted face). Files are art/portraits/<look>.png (crew looks:
## crew_<look>.png). A look whose file is missing falls back to the 24x24 CrewPortraitPainter bust.
## Visual only.

## The 3x5 chest stencil, same cell and colour as the code painter's number (IsoHudStyle.DIGITS).
const NUM_ORIGIN: Vector2i = Vector2i(18, 24)
const NUM_COLOR: Color = Color8(64, 70, 80)

const DIR: String = "res://art/portraits/"
const SIZE: int = 32
## Crew looks that have a file (CrewPortraitPainter.LOOKS keys).
const CREW_LOOKS: Array[String] = ["captain", "deckhand", "human", "turgan"]
## Variants per hostile family (files foe_thug_0.png ... wanted_2.png).
const THUG_N: int = 4
const GUARD_N: int = 3
const BRUTE_N: int = 3
const WANTED_N: int = 3
## T1: the turret emplacement has one bust, foe_turret_0.png (tools/asf_turret_source.py).
const TURRET_LOOK: String = "foe_turret_0"

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func path_for(look: String) -> String:
	return DIR + ("crew_%s.png" % look if look in CREW_LOOKS else "%s.png" % look)


## Every look that has a file in the project (crew + hostile + wanted).
static func all_looks() -> Array[String]:
	var out: Array[String] = CREW_LOOKS.duplicate()
	for i: int in THUG_N:
		out.append("foe_thug_%d" % i)
	for i: int in GUARD_N:
		out.append("foe_guard_%d" % i)
	for i: int in BRUTE_N:
		out.append("foe_brute_%d" % i)
	for i: int in WANTED_N:
		out.append("wanted_%d" % i)
	out.append(TURRET_LOOK)
	return out


## `salt` is the battle seed (the wanted face follows it); everything else follows the unit.
static func look_for(u: CqbUnit, index: int, salt: int = 0) -> String:
	if u.side == CqbUnit.Side.ENEMY:
		if u.target:
			var face: String = CqbPlay.bounty_face()   # an accepted contract names the face; else the battle seed does
			return face if face != "" else "wanted_%d" % posmod(salt, WANTED_N)
		if u.turret:
			return TURRET_LOOK
		var by_id: int = absi(u.id.hash())
		if u.enemy_type == "station_guard":
			return "foe_guard_%d" % (by_id % GUARD_N)
		if u.enemy_type.begins_with("turgan") or u.species == "turgan":
			return "foe_brute_%d" % (by_id % BRUTE_N)
		return "foe_thug_%d" % (by_id % THUG_N)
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


## ASF bust (crew: with the roster number on the chest) when the look has a file, otherwise the
## code-painted 24x24 portrait.
static func for_unit(u: CqbUnit, index: int, salt: int = 0) -> Image:
	var look: String = look_for(u, index, salt)
	var img: Image = load_look(look)
	if img == null:
		return CqbIsoHud.portrait_for(u, index)
	if u.side == CqbUnit.Side.PLAYER:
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
