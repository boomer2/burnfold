class_name QmCrewPainter
extends RefCounted
## Art-QM-6: CQB characters from a part / palette table, drawn as 3/4 slice-stacked figures.
## A character is one row: body / skin / hair + hair_style / suit / gear (+ gear_col) / weapon,
## optional gloves and helmet. New characters only swap parts or colours. Every part is a flat
## footprint (local space: facing +x, y down, 1 unit = 1 game px) with a bottom and top height;
## stacking its slices gives the 3/4 look, and rotating the footprints gives all 8 facings.
## Visual only. Ported from the approved mockup generator (art-dir quasimorph-style/qm_parts.py).

const SIZE: int = 24
## Feet (the cell centre) inside the frame.
const ANCHOR: Vector2i = Vector2i(12, 17)
const GROUND: float = 0.78   # ground-plane squash (3/4 view)
const ZK: float = 0.72       # screen px per unit of height
const SLICE: float = 0.5
const INK: Color = Color8(10, 12, 18)
const POSES: Array[String] = ["idle", "dead", "kneel"]

const SKIN: Dictionary = {
	"tan": Color8(196, 140, 98), "light": Color8(232, 188, 156), "dark": Color8(120, 78, 52),
	"turgan": Color8(132, 162, 116), "pale": Color8(210, 200, 190),
}
const HAIR: Dictionary = {
	"dark": Color8(46, 32, 26), "red": Color8(170, 70, 36), "blond": Color8(220, 186, 104),
	"white": Color8(214, 216, 220), "black": Color8(22, 22, 28), "teal": Color8(60, 180, 170),
}
## Hunter suits use the ship crew's work-suit colours (IsoCrewPainter.WORK_SUIT_BASE, PR #70/#71).
const SUIT_TRIM: Dictionary = {
	"suit_0": Color8(250, 236, 200), "suit_1": Color8(226, 236, 250), "suit_2": Color8(222, 240, 210),
	"suit_3": Color8(240, 220, 244), "rust": Color8(60, 56, 52), "oxblood": Color8(170, 150, 120),
	"grey": Color8(190, 196, 204),
}
const SUIT_BASE: Dictionary = {
	"rust": Color8(150, 62, 46), "oxblood": Color8(104, 38, 44), "grey": Color8(110, 116, 126),
}
const GEAR: Dictionary = {"olive": Color8(92, 98, 66), "black": Color8(40, 42, 48), "tan": Color8(150, 128, 90)}
const HELMET: Dictionary = {"red": Color8(168, 52, 40), "grey": Color8(120, 126, 136), "white": Color8(220, 224, 230)}
const METAL: Color = Color8(64, 70, 80)
const BOOT: Color = Color8(30, 32, 38)
const VISOR: Color = Color8(24, 40, 56)
const GLINT: Color = Color8(120, 230, 255)
## Weapon part: length, width, two-handed.
const WEAPON: Dictionary = {
	"pistol": [3.0, 1.4, false], "carbine": [7.5, 1.4, true], "shotgun": [6.5, 2.0, true], "cutter": [4.5, 1.8, false],
}
const BODIES: Array[String] = ["slim", "heavy"]
const HAIR_STYLES: Array[String] = ["none", "crop", "side", "mohawk", "long", "helmet"]
const GEARS: Array[String] = ["none", "pack", "tank"]

## The part table. Rows 1-4 are hunters (suit by roster slot), the rest swap parts or colours.
const CHARS: Dictionary = {
	"hunter_captain": {"body": "slim", "skin": "tan", "hair": "dark", "hair_style": "crop", "suit": "suit_0", "gear": "pack", "weapon": "carbine"},
	"hunter_deckhand": {"body": "slim", "skin": "light", "hair": "red", "hair_style": "side", "suit": "suit_1", "gear": "none", "weapon": "pistol"},
	"hunter_turgan": {"body": "heavy", "skin": "turgan", "hair_style": "none", "suit": "suit_2", "gear": "tank", "gear_col": "black", "weapon": "shotgun"},
	"hunter_violet": {"body": "slim", "skin": "dark", "hair": "white", "hair_style": "long", "suit": "suit_3", "gear": "pack", "gear_col": "tan", "weapon": "cutter"},
	"pirate_heavy": {"body": "heavy", "skin": "pale", "hair_style": "helmet", "helmet": "red", "suit": "rust", "gear": "pack", "gear_col": "black", "weapon": "carbine", "gloves": "black"},
	"pirate_raider": {"body": "slim", "skin": "pale", "hair": "teal", "hair_style": "mohawk", "suit": "oxblood", "gear": "none", "weapon": "pistol"},
	"pirate_grunt": {"body": "slim", "skin": "tan", "hair_style": "helmet", "helmet": "grey", "suit": "grey", "gear": "tank", "gear_col": "black", "weapon": "shotgun", "gloves": "black"},
	"turgan_brute": {"body": "heavy", "skin": "turgan", "hair_style": "none", "suit": "rust", "gear": "tank", "gear_col": "black", "weapon": "shotgun"},
	"bounty_mark": {"body": "slim", "skin": "dark", "hair": "white", "hair_style": "long", "suit": "oxblood", "gear": "pack", "gear_col": "tan", "weapon": "pistol"},
}

static var _cache: Dictionary = {}


## Row `id` of the part table (empty when unknown).
static func look(id: String) -> Dictionary:
	return CHARS.get(id, {}) as Dictionary


## A new look from `base` with some parts or colours swapped (Art-QM-6).
static func swap(base: Dictionary, parts: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate()
	for k: Variant in parts.keys():
		out[k] = parts[k]
	return out


## Facing 0..7 (0 = east, clockwise on screen: 1 = SE, 2 = S ... 6 = N, 7 = NE) of a plan vector.
static func dir_of(v: Vector2) -> int:
	if v.length() < 0.001:
		return 0
	return posmod(roundi(atan2(v.y, v.x) / (PI / 4.0)), 8)


static func suit_color(key: String) -> Color:
	if key.begins_with("suit_"):
		var i: int = clampi(int(key.split("_")[1]), 0, IsoCrewPainter.WORK_SUIT_BASE.size() - 1)
		return IsoCrewPainter.WORK_SUIT_BASE[i]
	return SUIT_BASE.get(key, Color8(110, 116, 126)) as Color


static func palette(c: Dictionary) -> Dictionary:
	var base: Color = suit_color(str(c.get("suit", "grey")))
	var gloves: Variant = c.get("gloves", null)
	return {
		"suit": base, "trim": SUIT_TRIM.get(str(c.get("suit", "grey")), Color8(190, 196, 204)),
		"skin": SKIN.get(str(c.get("skin", "tan")), SKIN["tan"]),
		"hair": HAIR.get(str(c.get("hair", "dark")), HAIR["dark"]),
		"gear": GEAR.get(str(c.get("gear_col", "olive")), GEAR["olive"]),
		"metal": METAL, "boot": BOOT, "legs": Color(base.r * 0.55, base.g * 0.55, base.b * 0.55),
		"helmet": HELMET.get(str(c.get("helmet", "grey")), HELMET["grey"]), "visor": VISOR, "glint": GLINT, "eye": INK,
		"hand": SKIN.get(str(c.get("skin", "tan")), SKIN["tan"]) if gloves == null else GEAR.get(str(gloves), GEAR["black"]),
	}


# ------------------------------------------------------------ part shapes ----

static func _ell(cx: float, cy: float, rx: float, ry: float, n: int = 14) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		var a: float = TAU * float(i) / float(n)
		pts.append(Vector2(cx + rx * cos(a), cy + ry * sin(a)))
	return pts


static func _cap(r: float, a0: float, a1: float, cx: float = 0.2, n: int = 10) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n + 1:
		var a: float = deg_to_rad(a0 + (a1 - a0) * float(i) / float(n))
		pts.append(Vector2(cx + r * cos(a), r * sin(a)))
	return pts


static func _bar(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var d: Vector2 = b - a
	var l: float = maxf(0.001, d.length())
	var nrm: Vector2 = Vector2(-d.y, d.x) / l * w * 0.5
	return PackedVector2Array([a + nrm, b + nrm, b - nrm, a - nrm])


static func _p(pts: PackedVector2Array, z0: float, z1: float, key: String) -> Dictionary:
	return {"pts": pts, "z0": z0, "z1": z1, "key": key}


static func _hair(style: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var top: Dictionary = _p(_ell(0.2, 0, 2.0, 2.0), 15.0, 15.6, "hair")
	match style:
		"crop":
			out = [_p(_cap(2.15, 75, 285), 13.0, 15.6, "hair"), top]
		"side":
			out = [_p(_cap(2.2, 45, 300), 12.5, 15.6, "hair"), top, _p(_ell(1.3, -1.3, 0.9, 0.8), 14.2, 15.6, "hair")]
		"mohawk":
			out = [_p(_bar(Vector2(-2.0, 0), Vector2(1.4, 0), 1.2), 14.5, 16.6, "hair")]
		"long":
			out = [_p(_cap(2.2, 60, 300), 11.5, 15.6, "hair"), top, _p(_ell(-2.4, 0, 1.2, 1.4), 9.5, 14.0, "hair")]
		"helmet":
			out = [_p(_ell(0.2, 0, 2.5, 2.5), 11.2, 16.0, "helmet"), _p(_cap(2.6, -55, 55), 12.6, 14.6, "visor")]
		_:
			pass
	return out


## Every part of look `c` in local space, back to front within a height.
static func parts(c: Dictionary, pose: String = "idle") -> Array[Dictionary]:
	var heavy: bool = str(c.get("body", "slim")) == "heavy"
	var ry: float = 4.0 if heavy else 3.1
	var p: Array[Dictionary] = []
	for s: float in [-1.0, 1.0]:
		p.append(_p(_ell(0.5, s * 1.4, 1.4, 1.0), 0.0, 1.5, "boot"))
		p.append(_p(_ell(0.1, s * 1.3, 1.0, 0.9), 1.5, 6.2, "legs"))
	p.append(_p(_ell(-0.2, 0, 2.6 if heavy else 2.0, ry), 6.0, 11.0, "suit"))
	p.append(_p(_ell(-0.2, 0, 2.7 if heavy else 2.1, ry + 0.1), 6.4, 7.0, "gear"))
	match str(c.get("gear", "none")):
		"pack":
			p.append(_p(PackedVector2Array([Vector2(-4.0, -2.2), Vector2(-1.8, -2.2), Vector2(-1.8, 2.2), Vector2(-4.0, 2.2)]), 6.6, 11.2, "gear"))
		"tank":
			for s2: float in [-1.0, 1.0]:
				p.append(_p(_ell(-3.0, s2 * 1.3, 1.2, 1.1), 6.4, 12.0, "gear"))
		_:
			pass
	var pr: float = 1.5 if heavy else 1.0
	for s3: float in [-1.0, 1.0]:
		p.append(_p(_ell(0.0, s3 * (ry - 0.2), pr, pr), 9.6, 11.2, "trim"))
	var w: Array = WEAPON.get(str(c.get("weapon", "pistol")), WEAPON["pistol"])
	var ln: float = float(w[0])
	var armed: bool = pose == "idle"
	if armed:
		p.append(_p(_bar(Vector2(0.0, ry - 0.4), Vector2(3.4, 1.0), 1.6), 8.6, 10.0, "suit"))
		p.append(_p(_ell(3.5, 1.0, 0.8, 0.8), 8.8, 10.0, "hand"))
		if bool(w[2]):
			p.append(_p(_bar(Vector2(0.0, -(ry - 0.4)), Vector2(4.6, 0.6), 1.6), 8.6, 10.0, "suit"))
			p.append(_p(_ell(4.7, 0.6, 0.8, 0.8), 8.8, 10.0, "hand"))
		else:
			p.append(_p(_bar(Vector2(0.0, -(ry - 0.2)), Vector2(0.6, -(ry + 0.2)), 1.6), 6.0, 10.4, "suit"))
		p.append(_p(_bar(Vector2(2.6, 0.9), Vector2(2.6 + ln, 0.9), float(w[1])), 9.2, 10.2, "metal"))
		p.append(_p(_ell(2.6 + ln, 0.9, 0.5, 0.5), 9.4, 10.2, "glint"))
	else:
		# Unarmed poses (down, kneeling): arms at the sides.
		for s4: float in [-1.0, 1.0]:
			p.append(_p(_bar(Vector2(0.0, s4 * (ry - 0.2)), Vector2(0.8, s4 * (ry + 0.2)), 1.6), 6.4, 10.4, "suit"))
	p.append(_p(_ell(0.1, 0, 0.9, 0.9), 10.8, 11.8, "skin"))
	p.append(_p(_ell(0.2, 0, 2.0, 2.0), 11.6, 15.2, "skin"))
	for s5: float in [-1.0, 1.0]:
		p.append(_p(_ell(2.0, s5 * 0.8, 0.35, 0.35), 13.2, 13.8, "eye"))
	p.append_array(_hair(str(c.get("hair_style", "none"))))
	return p


# --------------------------------------------------------------- render ----

## Frame of look `c` facing `dir` (0..7) in `pose` ("idle", "dead", "kneel"). Returns
## {"image": Image (SIZE x SIZE RGBA), "anchor": ANCHOR (feet)}. Cached per look, dir and pose.
static func frame(c: Dictionary, dir: int, pose: String = "idle") -> Dictionary:
	var key: String = "%s|%d|%s" % [str(c), posmod(dir, 8), pose]
	if _cache.has(key):
		return _cache[key]
	var out: Dictionary = {"image": render(c, posmod(dir, 8), pose), "anchor": ANCHOR}
	_cache[key] = out
	return out


static func render(c: Dictionary, dir: int, pose: String = "idle") -> Image:
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var th: float = float(dir) * PI / 4.0
	var ct: float = cos(th)
	var st: float = sin(th)
	var ox: float = float(SIZE) * 0.5
	var oy: float = float(SIZE) * 0.72
	var pal: Dictionary = palette(c)
	var dead: bool = pose == "dead"
	var zmul: float = 0.18 if dead else (0.78 if pose == "kneel" else 1.0)
	var entries: Array[Array] = []
	var all_parts: Array[Dictionary] = parts(c, pose)
	for i: int in all_parts.size():
		var part: Dictionary = all_parts[i]
		var pts: PackedVector2Array = part["pts"]
		var z0: float = float(part["z0"]) * zmul
		var z1: float = float(part["z1"]) * zmul
		var cen: Vector2 = Vector2.ZERO
		for q: Vector2 in pts:
			cen += q
		cen /= float(pts.size())
		var depth: float = cen.x * st + cen.y * ct
		# Slices of one part that land on the same screen row are drawn once (same mask).
		var by_row: Dictionary = {}
		var z: float = z0
		while z < z1 - 0.000001:
			var shift_x: float = -z * 6.0 if dead else 0.0
			var row: int = roundi(z * ZK)
			var t: float = (z - z0) / maxf(0.01, z1 - z0)
			var is_top: bool = z + SLICE >= z1 - 0.000001
			var k: String = "%d|%d" % [row, roundi(shift_x)]
			by_row[k] = [z, i, depth, row, shift_x, t, is_top]
			z += SLICE
		for v: Variant in by_row.values():
			entries.append(v as Array)
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		if not is_equal_approx(float(a[0]), float(b[0])):
			return float(a[0]) < float(b[0])
		if not is_equal_approx(float(a[2]), float(b[2])):
			return float(a[2]) < float(b[2])
		return int(a[1]) < int(b[1]))
	for e: Array in entries:
		var part2: Dictionary = all_parts[int(e[1])]
		var col: Color = pal[str(part2["key"])]
		var f: float = 0.62 + 0.30 * float(e[5])
		var sc: Color = Color(col.r * f, col.g * f, col.b * f, 1.0)
		if bool(e[6]):
			sc = Color(minf(1.0, col.r * 1.08 + 0.03), minf(1.0, col.g * 1.08 + 0.03), minf(1.0, col.b * 1.08 + 0.03), 1.0)
		var sp: PackedVector2Array = PackedVector2Array()
		for q2: Vector2 in (part2["pts"] as PackedVector2Array):
			var lx: float = q2.x + float(e[4])
			var ly: float = q2.y
			sp.append(Vector2(ox + (lx * ct - ly * st), oy + (lx * st + ly * ct) * GROUND - float(e[3])))
		_fill(img, sp, sc)
	_outline(img)
	return img


## Fill a polygon by pixel centres (even-odd rule).
static func _fill(img: Image, pts: PackedVector2Array, col: Color) -> void:
	var lo: Vector2 = pts[0]
	var hi: Vector2 = pts[0]
	for q: Vector2 in pts:
		lo = lo.min(q)
		hi = hi.max(q)
	var x0: int = maxi(0, floori(lo.x))
	var x1: int = mini(SIZE - 1, ceili(hi.x))
	var y0: int = maxi(0, floori(lo.y))
	var y1: int = mini(SIZE - 1, ceili(hi.y))
	var n: int = pts.size()
	for y: int in range(y0, y1 + 1):
		var py: float = float(y) + 0.5
		for x: int in range(x0, x1 + 1):
			var px: float = float(x) + 0.5
			var inside: bool = false
			var j: int = n - 1
			for i: int in n:
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[j]
				if (a.y > py) != (b.y > py) and px < (b.x - a.x) * (py - a.y) / (b.y - a.y) + a.x:
					inside = not inside
				j = i
			if inside:
				img.set_pixel(x, y, col)


## One-pixel ink outline round the figure (4-neighbours).
static func _outline(img: Image) -> void:
	var edge: Array[Vector2i] = []
	for y: int in SIZE:
		for x: int in SIZE:
			if img.get_pixel(x, y).a > 0.5:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < SIZE and n.y < SIZE and img.get_pixelv(n).a > 0.5:
					edge.append(Vector2i(x, y))
					break
	for e: Vector2i in edge:
		img.set_pixelv(e, INK)


## Look for a CQB unit: crew by roster slot (suit colour = ship crew slot colour; a Turgan
## crew member swaps body and skin), enemies by their type.
static func look_for_unit(u: CqbUnit, slot: int) -> Dictionary:
	var gun: String = _weapon_part(u.weapon)
	if u.side != CqbUnit.Side.ENEMY:
		var ids: Array[String] = ["hunter_captain", "hunter_deckhand", "hunter_turgan", "hunter_violet"]
		var base: Dictionary = look(ids[posmod(slot, ids.size())])
		var sw: Dictionary = {"suit": "suit_%d" % posmod(slot, 4), "weapon": gun}
		if u.species == "turgan":
			sw.merge({"body": "heavy", "skin": "turgan", "hair_style": "none"}, true)
		elif str(base.get("skin", "")) == "turgan":
			sw.merge({"body": "slim", "skin": "dark", "hair": "black", "hair_style": "crop"}, true)
		return swap(base, sw)
	var id: String = "pirate_raider"
	if u.target:
		id = "bounty_mark"
	elif u.species == "turgan" or u.enemy_type.begins_with("turgan"):
		id = "turgan_brute"
	elif u.enemy_type.contains("guard"):
		id = "pirate_grunt"
	return swap(look(id), {"weapon": gun})


static func _weapon_part(w: String) -> String:
	if w.contains("shotgun"):
		return "shotgun"
	if w.contains("carbine") or w.contains("rifle"):
		return "carbine"
	return "pistol"
