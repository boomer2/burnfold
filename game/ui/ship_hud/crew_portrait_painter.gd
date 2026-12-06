class_name CrewPortraitPainter
extends RefCounted
## ISO-4b crew portraits: our own 24x24 pixel busts painted in code. Player crew wear the
## cool-white hardsuit with red shoulder bands and the helmet open (visor raised) so faces show;
## every member has its own face (skin, hair, brows, features) and a chest number. Enemies wear
## dark suits with amber pads and a closed visor glowing amber. Shading is 3-tone from the upper
## left with a 1px ink outline, over a dim CRT backing. Nothing is traced from any game.

const SIZE: int = 24
const INK: Color = Color8(10, 11, 14)

## Looks by key. "skin", "skin_lo", "hair", "brow", "hair_style" (short / side / crop / none),
## "feature" (beard / freckles / scar / turgan / none), "eyes".
const LOOKS: Dictionary = {
	"captain": {"skin": Color8(196, 150, 118), "skin_lo": Color8(150, 108, 84), "hair": Color8(168, 170, 172),
		"brow": Color8(120, 120, 122), "hair_style": "crop", "feature": "beard", "eyes": Color8(30, 26, 26)},
	"deckhand": {"skin": Color8(236, 196, 166), "skin_lo": Color8(196, 150, 124), "hair": Color8(170, 74, 40),
		"brow": Color8(130, 52, 30), "hair_style": "side", "feature": "freckles", "eyes": Color8(34, 52, 60)},
	"turgan": {"skin": Color8(124, 146, 112), "skin_lo": Color8(88, 108, 80), "hair": Color8(96, 116, 88),
		"brow": Color8(70, 86, 62), "hair_style": "none", "feature": "turgan", "eyes": Color8(246, 186, 60)},
	"human": {"skin": Color8(150, 104, 76), "skin_lo": Color8(112, 74, 54), "hair": Color8(36, 30, 28),
		"brow": Color8(28, 22, 20), "hair_style": "short", "feature": "scar", "eyes": Color8(24, 20, 20)},
}

const SUIT_P: Color = Color8(222, 228, 236)
const SUIT_P_LO: Color = Color8(160, 168, 182)
const SUIT_P_HI: Color = Color8(248, 250, 252)
const BAND: Color = Color8(206, 44, 38)
const COLLAR: Color = Color8(64, 70, 80)
const VISOR_UP: Color = Color8(30, 46, 66)
const GLINT: Color = Color8(140, 222, 246)
const PAD_IN: Color = Color8(44, 48, 56)

const SUIT_E: Color = Color8(96, 88, 80)
const SUIT_E_LO: Color = Color8(62, 56, 50)
const SUIT_E_HI: Color = Color8(130, 120, 108)
const AMBER: Color = Color8(240, 150, 36)
const AMBER_HI: Color = Color8(255, 210, 90)
const VISOR_E: Color = Color8(40, 28, 18)
## ISO-6: Turgan boarders (option A) in the CQB HUD: grey-green hardsuit, hazard-yellow pads,
## tusks showing under the visor's chin guard.
const SUIT_T: Color = Color8(120, 132, 106)
const SUIT_T_LO: Color = Color8(84, 94, 74)
const SUIT_T_HI: Color = Color8(156, 168, 138)
const HAZARD_T: Color = Color8(226, 178, 44)
const TUSK: Color = Color8(236, 226, 196)

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Look key for a ship crew member: the captain, then the species / roster slot.
static func look_for(m: Dictionary, index: int) -> String:
	if bool(m.get("captain", false)):
		return "captain"
	if str(m.get("species", "human")) == "turgan":
		return "turgan"
	return "deckhand" if index <= 1 else "human"


## A 24x24 bust. `variant` picks the enemy helmet (0 slit, 1 twin lenses, 2 crest) or the chest
## number for player crew. `dead` greys it out and draws a dark slash.
## SH-CREW: `suit` >= 0 paints the player's shoulders in that ship work-suit colour
## (IsoCrewPainter.WORK_SUIT_BASE); -1 keeps the white hardsuit (CQB HUD).
static func portrait(look: String, is_enemy: bool, variant: int = 0, dead: bool = false, suit: int = -1) -> Image:
	var key: String = "%s|%s|%d|%s" % [look, is_enemy, variant, dead]
	if suit >= 0:
		key += "|suit%d" % suit
	if _cache.has(key):
		return _cache[key]
	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	# CRT backing with scanlines (tinted by side).
	var bg: Color = Color8(18, 34, 40) if not is_enemy else Color8(40, 26, 14)
	for y: int in SIZE:
		for x: int in SIZE:
			img.set_pixel(x, y, bg if y % 2 == 0 else bg.darkened(0.25))
	var mask: Array[bool] = []
	mask.resize(SIZE * SIZE)
	mask.fill(false)
	if is_enemy and suit >= 0:
		_paint_enemy_crew(img, mask, look, suit)
	elif is_enemy:
		_paint_enemy(img, mask, variant, look == "turgan")
	else:
		_paint_player(img, mask, look, variant, suit)
	_outline(img, mask)
	if dead:
		for y2: int in SIZE:
			for x2: int in SIZE:
				var c: Color = img.get_pixel(x2, y2)
				var l: float = c.get_luminance() * 0.6
				img.set_pixel(x2, y2, Color(l, l, l * 1.05))
		for i: int in range(3, SIZE - 3):
			img.set_pixel(i, SIZE - 1 - i, Color8(150, 40, 34))
			img.set_pixel(i + 1, SIZE - 1 - i, Color8(110, 30, 26))
	_cache[key] = img
	return img


static func _ell(x: int, y: int, cx: float, cy: float, rx: float, ry: float) -> float:
	var dx: float = (float(x) + 0.5 - cx) / rx
	var dy: float = (float(y) + 0.5 - cy) / ry
	return dx * dx + dy * dy


## 3-tone sphere shading, light from the upper left.
static func _tone(x: int, y: int, cx: float, cy: float, rx: float, ry: float, base: Color, lo: Color, hi: Color) -> Color:
	var nx: float = (float(x) + 0.5 - cx) / rx
	var ny: float = (float(y) + 0.5 - cy) / ry
	var nz: float = sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
	var ndl: float = -0.55 * nx - 0.5 * ny + 0.67 * nz
	if ndl > 0.72:
		return hi
	if ndl < 0.22:
		return lo
	return base


static func _px(img: Image, mask: Array[bool], x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
		return
	img.set_pixel(x, y, c)
	mask[y * SIZE + x] = true


static func _paint_shoulders(img: Image, mask: Array[bool], base: Color, lo: Color, hi: Color, pad: Color) -> void:
	for y: int in range(15, SIZE):
		for x: int in SIZE:
			if _ell(x, y, 12.0, 26.5, 12.6, 8.6) <= 1.0:
				_px(img, mask, x, y, _tone(x, y, 12.0, 22.0, 13.0, 9.0, base, lo, hi))
	# Shoulder pads / bands on both sides.
	for y2: int in range(19, SIZE):
		for x2: int in [1, 2, 3, 20, 21, 22]:
			if mask[y2 * SIZE + x2]:
				_px(img, mask, x2, y2, pad if y2 > 19 else pad.lightened(0.25))


static func _paint_player(img: Image, mask: Array[bool], look: String, number: int, suit: int = -1) -> void:
	var lk: Dictionary = LOOKS.get(look, LOOKS["human"])
	var turgan: bool = str(lk["feature"]) == "turgan"
	if suit >= 0:
		var sb: Color = IsoCrewPainter.WORK_SUIT_BASE[posmod(suit, IsoCrewPainter.WORK_SUIT_BASE.size())]
		_paint_shoulders(img, mask, sb, sb.darkened(0.3), sb.lightened(0.25), Color8(236, 240, 244))
	else:
		_paint_shoulders(img, mask, SUIT_P, SUIT_P_LO, SUIT_P_HI, BAND)
	# Collar ring.
	for y: int in range(16, 21):
		for x: int in range(4, 20):
			if _ell(x, y, 12.0, 18.6, 7.0, 2.2) <= 1.0:
				_px(img, mask, x, y, COLLAR if y >= 18 else COLLAR.lightened(0.2))
	# Chest number stencil (dark, 3x5) on the right chest.
	var rows: Array = IsoHudStyle.DIGITS.get(str(number), [])
	for ry: int in rows.size():
		for rx: int in 3:
			if str(rows[ry])[rx] == "1":
				_px(img, mask, 15 + rx, 19 + ry, COLLAR)
	if suit >= 0:
		_paint_bare_head(img, mask, lk, turgan)
		return
	# Helmet shell (open): white sphere, raised visor on top, dark padding rim round the face.
	var hcx: float = 12.0
	var hcy: float = 10.4
	var hrx: float = 8.8 if not turgan else 9.6
	var hry: float = 9.0
	var fcy: float = 12.6
	var frx: float = 5.3 if not turgan else 6.4
	var fry: float = 6.2 if not turgan else 6.6
	for y2: int in range(0, 20):
		for x2: int in SIZE:
			if _ell(x2, y2, hcx, hcy, hrx, hry) > 1.0:
				continue
			var c: Color = _tone(x2, y2, hcx, hcy, hrx, hry, SUIT_P, SUIT_P_LO, SUIT_P_HI)
			if y2 >= 2 and y2 <= 4 and _ell(x2, y2, hcx, hcy, hrx - 1.4, hry) <= 1.0:
				c = VISOR_UP
				if y2 == 3 and (x2 == 8 or x2 == 9):
					c = GLINT
			_px(img, mask, x2, y2, c)
	# Face opening.
	for y3: int in range(5, 20):
		for x3: int in SIZE:
			var e: float = _ell(x3, y3, hcx, fcy, frx, fry)
			if e > 1.0:
				continue
			var col: Color = lk["skin"]
			if e > 0.72:
				col = PAD_IN
			elif float(x3) + 0.5 > hcx + frx * 0.45 or float(y3) > fcy + fry * 0.62:
				col = lk["skin_lo"]
			_px(img, mask, x3, y3, col)
	_paint_face(img, mask, lk, hcx, fcy, frx, fry)


## SH-CREW2 (ship work suits): no helmet, the bare head with hair on top, same face features.
static func _paint_bare_head(img: Image, mask: Array[bool], lk: Dictionary, turgan: bool) -> void:
	var hcx: float = 12.0
	var hcy: float = 11.4
	var hrx: float = 6.4 if not turgan else 7.2
	var hry: float = 7.4
	var style: String = str(lk["hair_style"])
	for y: int in range(2, 20):
		for x: int in SIZE:
			if _ell(x, y, hcx, hcy, hrx, hry) > 1.0:
				continue
			var c: Color = lk["skin"] if float(x) + 0.5 <= hcx + hrx * 0.45 and float(y) <= hcy + hry * 0.6 else lk["skin_lo"]
			var top: float = (float(y) + 0.5 - (hcy - hry)) / (2.0 * hry)
			var hair: bool = false
			match style:
				"short":
					hair = top < 0.26 or (top < 0.5 and absf(float(x) + 0.5 - hcx) > hrx * 0.82)
				"crop":
					hair = top < 0.18
				"side":
					hair = top < 0.28 or (top < 0.55 and float(x) + 0.5 < hcx - hrx * 0.7)
			if hair:
				c = lk["hair"] if (x + y) % 3 != 0 else lk["hair"].darkened(0.2)
			_px(img, mask, x, y, c)
	_paint_face(img, mask, lk, hcx, 12.6, 5.3, 6.2)


static func _skin_px(img: Image, x: int, y: int, lk: Dictionary) -> bool:
	var c: Color = img.get_pixel(x, y)
	return c.is_equal_approx(lk["skin"]) or c.is_equal_approx(lk["skin_lo"])


static func _paint_face(img: Image, mask: Array[bool], lk: Dictionary, cx: float, cy: float, rx: float, ry: float) -> void:
	var hair: Color = lk["hair"]
	var style: String = str(lk["hair_style"])
	var top: int = int(cy - ry) + 1
	# Hair fringe inside the opening.
	for y: int in range(top, top + 3):
		for x: int in range(int(cx - rx), int(cx + rx) + 1):
			if not _skin_px(img, x, y, lk):
				continue
			var put: bool = false
			match style:
				"short":
					put = y <= top + 1
				"crop":
					put = y == top
				"side":
					put = y <= top + 1 or (y == top + 2 and x <= int(cx) - 1)
				_:
					put = false
			if put:
				_px(img, mask, x, y, hair if (x + y) % 3 != 0 else hair.darkened(0.2))
	var ey: int = int(cy) - 1
	var exl: int = int(cx) - 3
	var exr: int = int(cx) + 1
	var feat: String = str(lk["feature"])
	if feat == "turgan":
		# Heavy brow ridge across, small glowing eyes under it, nostril slits, wide jaw with tusks.
		for x2: int in range(int(cx - rx) + 1, int(cx + rx)):
			if _skin_px(img, x2, ey - 1, lk):
				_px(img, mask, x2, ey - 1, lk["brow"])
		_px(img, mask, exl, ey, lk["eyes"])
		_px(img, mask, exr + 1, ey, lk["eyes"])
		_px(img, mask, int(cx) - 1, ey + 2, lk["skin_lo"].darkened(0.35))
		_px(img, mask, int(cx) + 1, ey + 2, lk["skin_lo"].darkened(0.35))
		for x3: int in range(int(cx) - 3, int(cx) + 4):
			_px(img, mask, x3, ey + 4, Color8(52, 60, 46))
		_px(img, mask, int(cx) - 3, ey + 3, Color8(236, 232, 214))
		_px(img, mask, int(cx) + 3, ey + 3, Color8(236, 232, 214))
		return
	# Brows, eyes (2px: lid + iris), nose shade, mouth.
	for d: int in 2:
		_px(img, mask, exl + d, ey - 1, lk["brow"])
		_px(img, mask, exr + d, ey - 1, lk["brow"])
	_px(img, mask, exl + 1, ey, lk["eyes"])
	_px(img, mask, exr, ey, lk["eyes"])
	_px(img, mask, exl, ey, Color8(232, 228, 220))
	_px(img, mask, exr + 1, ey, Color8(232, 228, 220))
	_px(img, mask, int(cx), ey + 2, lk["skin_lo"])
	for x4: int in range(int(cx) - 1, int(cx) + 2):
		_px(img, mask, x4, ey + 4, Color8(120, 62, 54) if feat != "beard" else Color8(96, 56, 48))
	match feat:
		"beard":
			for y5: int in range(ey + 3, int(cy + ry)):
				for x5: int in range(int(cx - rx) + 1, int(cx + rx)):
					if _skin_px(img, x5, y5, lk) and (y5 >= ey + 5 or x5 <= int(cx) - 2 or x5 >= int(cx) + 2 or y5 == ey + 3):
						_px(img, mask, x5, y5, lk["hair"] if (x5 + y5) % 2 == 0 else lk["hair"].darkened(0.25))
		"freckles":
			_px(img, mask, exl, ey + 2, lk["skin_lo"])
			_px(img, mask, exr + 1, ey + 2, lk["skin_lo"])
			_px(img, mask, exl + 1, ey + 3, lk["skin_lo"])
		"scar":
			_px(img, mask, exr + 1, ey - 2, Color8(214, 160, 140))
			_px(img, mask, exr + 2, ey + 1, Color8(214, 160, 140))
			_px(img, mask, exr + 2, ey + 2, Color8(214, 160, 140))


## SH-LAYOUT2: ship-screen enemy crew: the same bare-headed bust as the player's, in the enemy
## ship's work-suit colour (IsoCrewPainter.ENEMY_SUIT_BASE) with a hazard-amber shoulder band and
## no chest number. The closed-helmet bust (`_paint_enemy`) stays for the CQB HUD.
static func _paint_enemy_crew(img: Image, mask: Array[bool], look: String, suit: int) -> void:
	var lk: Dictionary = LOOKS.get(look, LOOKS["human"])
	var sb: Color = IsoCrewPainter.ENEMY_SUIT_BASE[posmod(suit, IsoCrewPainter.ENEMY_SUIT_BASE.size())]
	_paint_shoulders(img, mask, sb, sb.darkened(0.3), sb.lightened(0.25), IsoCrewPainter.ENEMY_BAND)
	for y: int in range(16, 21):
		for x: int in range(4, 20):
			if _ell(x, y, 12.0, 18.6, 7.0, 2.2) <= 1.0:
				_px(img, mask, x, y, Color8(44, 40, 36) if y >= 18 else Color8(70, 62, 56))
	_paint_bare_head(img, mask, lk, str(lk["feature"]) == "turgan")


static func _paint_enemy(img: Image, mask: Array[bool], variant: int, turgan: bool = false) -> void:
	var suit: Color = SUIT_T if turgan else SUIT_E
	var suit_lo: Color = SUIT_T_LO if turgan else SUIT_E_LO
	var suit_hi: Color = SUIT_T_HI if turgan else SUIT_E_HI
	_paint_shoulders(img, mask, suit, suit_lo, suit_hi, HAZARD_T if turgan else AMBER)
	for y: int in range(16, 21):
		for x: int in range(4, 20):
			if _ell(x, y, 12.0, 18.6, 7.0, 2.2) <= 1.0:
				_px(img, mask, x, y, Color8(44, 40, 36))
	var hcx: float = 12.0
	var hcy: float = 10.4
	for y2: int in range(0, 20):
		for x2: int in SIZE:
			if _ell(x2, y2, hcx, hcy, 8.8, 9.0) > 1.0:
				continue
			_px(img, mask, x2, y2, _tone(x2, y2, hcx, hcy, 8.8, 9.0, suit, suit_lo, suit_hi))
	# Closed visor plate.
	for y3: int in range(7, 18):
		for x3: int in SIZE:
			if _ell(x3, y3, hcx, 12.4, 6.0, 5.4) <= 1.0:
				_px(img, mask, x3, y3, VISOR_E)
	match posmod(variant, 3):
		0:  # glowing slit
			for x4: int in range(7, 17):
				_px(img, mask, x4, 11, AMBER)
				_px(img, mask, x4, 12, AMBER_HI if x4 >= 9 and x4 <= 14 else AMBER)
		1:  # twin lenses
			for d: Vector2i in [Vector2i(8, 11), Vector2i(9, 11), Vector2i(8, 12), Vector2i(9, 12), Vector2i(14, 11), Vector2i(15, 11), Vector2i(14, 12), Vector2i(15, 12)]:
				_px(img, mask, d.x, d.y, AMBER_HI)
			_px(img, mask, 12, 14, AMBER)
		_:  # crest + slit
			for x5: int in range(9, 15):
				_px(img, mask, x5, 12, AMBER_HI)
			for y6: int in range(1, 7):
				_px(img, mask, 12, y6, AMBER)
				_px(img, mask, 11, y6, AMBER.darkened(0.25))
	# Breather grille.
	for x6: int in [10, 12, 14]:
		_px(img, mask, x6, 15, Color8(84, 74, 62))
	if turgan:
		# Hazard stripe across the brow and two tusks curling up past the chin guard.
		for x7: int in range(6, 18):
			if _ell(x7, 5, hcx, hcy, 8.8, 9.0) <= 1.0:
				_px(img, mask, x7, 5, HAZARD_T if (x7 / 2) % 2 == 0 else Color8(40, 36, 30))
		for t: Vector2i in [Vector2i(7, 17), Vector2i(7, 16), Vector2i(6, 15), Vector2i(16, 17), Vector2i(16, 16), Vector2i(17, 15)]:
			_px(img, mask, t.x, t.y, TUSK)


static func _outline(img: Image, mask: Array[bool]) -> void:
	var edge: Array[Vector2i] = []
	for y: int in SIZE:
		for x: int in SIZE:
			if mask[y * SIZE + x]:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < SIZE and ny < SIZE and mask[ny * SIZE + nx]:
					edge.append(Vector2i(x, y))
					break
	for p: Vector2i in edge:
		img.set_pixel(p.x, p.y, INK)


## Preview sheet: player looks (numbered 1-4) and enemy variants, alive and fallen.
static func sheet() -> Image:
	var looks: Array[String] = ["captain", "deckhand", "turgan", "human"]
	var img: Image = Image.create((SIZE + 2) * 4 + 2, (SIZE + 2) * 4 + 2, false, Image.FORMAT_RGBA8)
	img.fill(Color8(8, 9, 12))
	for i: int in 4:
		img.blit_rect(portrait(looks[i], false, i + 1), Rect2i(0, 0, SIZE, SIZE), Vector2i(2 + i * (SIZE + 2), 2))
		img.blit_rect(portrait(looks[i], false, i + 1, true), Rect2i(0, 0, SIZE, SIZE), Vector2i(2 + i * (SIZE + 2), 2 + (SIZE + 2)))
	for j: int in 3:
		img.blit_rect(portrait("enemy", true, j), Rect2i(0, 0, SIZE, SIZE), Vector2i(2 + j * (SIZE + 2), 2 + 2 * (SIZE + 2)))
		img.blit_rect(portrait("enemy", true, j, true), Rect2i(0, 0, SIZE, SIZE), Vector2i(2 + j * (SIZE + 2), 2 + 3 * (SIZE + 2)))
	return img
