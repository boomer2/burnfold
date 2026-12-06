class_name IsoCrewPainter
extends RefCounted
## ISO-3b: chunky iso crew, painted in code at the board's tile width (no fractional scaling).
##
## Each crew member is a small 3D model of rounded parts (ellipsoids and capsules: boots, short
## thick legs, hips, chest, pack, big shoulder pads, arms, gloves, an oversized helmet with a
## visor, and a carbine or a repair tool). For every pixel an orthographic ray is cast along the
## board's 2:1 iso view (30 degree elevation); the nearest part gives colour and a normal, which
## is toon-shaded in 3 tones. A bold 1px ink outline goes around the silhouette and thin dark
## lines where overlapping parts jump in depth. All art is original (Burnfold navy hardsuits).

const DIRS: int = 8
const ANIMS: Dictionary = {"idle": 2, "walk": 4, "work": 2, "dead": 1, "reload": 2, "kneel": 1, "bound": 1}
## ISO-6 CQB poses: "reload" (carbine up, off hand at the magazine), "kneel" (surrendered: on one
## knee, hands up, carbine on the deck) and "bound" (restrained: on one knee, hands behind).
const KNEEL_DROP: float = 5.0
const INK: Color = Color8(14, 16, 22)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.32)
## Model height in model units at tw 28 (helmet top); one unit is one screen pixel at tw 28.
const MODEL_TOP: float = 31.0

## Player EVA trooper: cool-white hardsuit, red arm bands, dark visor with a cyan glint,
## dark chest plate with a light "04" stencil.
const PAL_PLAYER: Dictionary = {
	"suit": Color8(222, 228, 236), "limb": Color8(150, 158, 170), "joint": Color8(70, 78, 92),
	"boot": Color8(52, 58, 70), "pack": Color8(140, 148, 160), "band": Color8(206, 44, 38),
	"visor": Color8(30, 46, 66), "glint": Color8(140, 222, 246), "plate": Color8(46, 52, 64),
	"stencil": Color8(232, 236, 240), "gun": Color8(58, 62, 70), "tool": Color8(240, 168, 52),
	"pad": Color8(232, 236, 242), "lamp": Color8(140, 222, 246),
}
## Enemy crew: dark suits with strong amber / orange accents, bright amber visor, no red bands.
const PAL_ENEMY: Dictionary = {
	"suit": Color8(112, 102, 92), "limb": Color8(76, 70, 64), "joint": Color8(48, 44, 42),
	"boot": Color8(38, 34, 32), "pack": Color8(70, 64, 58), "band": Color8(240, 150, 36),
	"visor": Color8(255, 200, 70), "glint": Color8(255, 240, 170), "plate": Color8(226, 112, 36),
	"stencil": Color8(40, 34, 30), "gun": Color8(44, 42, 40), "tool": Color8(255, 200, 70),
	"pad": Color8(236, 146, 40), "lamp": Color8(255, 214, 90),
}
## ISO-5: Turgan boarders (option A): big grey-green hardsuit, hazard-yellow pads and bands, amber
## visor. Picked with variant "turgan" (enemies only); ISO-8 gives them their own silhouette.
const PAL_TURGAN: Dictionary = {
	"suit": Color8(120, 132, 106), "limb": Color8(86, 96, 78), "joint": Color8(50, 56, 48),
	"boot": Color8(38, 42, 36), "pack": Color8(78, 86, 70), "band": Color8(226, 178, 44),
	"visor": Color8(255, 176, 64), "glint": Color8(255, 236, 170), "plate": Color8(226, 178, 44),
	"stencil": Color8(30, 30, 26), "gun": Color8(44, 42, 40), "tool": Color8(255, 200, 70),
	"pad": Color8(214, 168, 40), "lamp": Color8(255, 200, 80),
}
## SH-CREW: ship-screen work suits for the player crew, one per roster slot, in the same hue as
## the crew's number tag and HUD card (IsoHudStyle.TAG_COLORS: gold, sky, lime, violet). Coloured
## coverall, light grey helmet, dark harness, a white hi-vis band on each upper arm. Variant
## "suit_N" (player only); CQB never asks for it, so its looks are unchanged.
const WORK_SUIT_BASE: Array[Color] = [Color8(228, 140, 36), Color8(70, 142, 230), Color8(76, 178, 70), Color8(190, 92, 196)]
const WORK_HELMET: Color = Color8(208, 214, 222)
## SH-LAYOUT2: enemy ship crew use the same slim bare-headed work-suit figures as the player crew
## (same parts, same skin/hair looks) so both boards read as one art set. They stay apart by
## colour: dark rust / crimson / brown / plum coveralls, a hazard-amber band on each arm and no
## number tag, against the player's bright gold / sky / lime / violet with white bands.
const ENEMY_SUIT_BASE: Array[Color] = [Color8(150, 54, 44), Color8(122, 40, 66), Color8(124, 74, 42), Color8(88, 54, 96)]
const ENEMY_BAND: Color = Color8(244, 176, 40)
const VARIANTS: Array[String] = ["", "turgan", "suit_0", "suit_1", "suit_2", "suit_3"]


## SH-CREW2: work-suit crew are slim, bare-headed figures (no helmet, pack or carbine): thin
## dark trousers, a coloured work shirt with sleeves, bare hands, a visible head with the crew
## member's own skin and hair (the HUD portrait looks). About 70% of the hardsuit height.
const SLIM_TOP: float = 22.0
## Skin / hair / trousers per portrait look (CrewPortraitPainter.LOOKS keys).
const SLIM_LOOKS: Dictionary = {
	"captain": {"skin": Color8(196, 150, 118), "hair": Color8(168, 170, 172), "style": "crop"},
	"deckhand": {"skin": Color8(236, 196, 166), "hair": Color8(170, 74, 40), "style": "side"},
	"turgan": {"skin": Color8(124, 146, 112), "hair": Color8(88, 108, 80), "style": "none"},
	"human": {"skin": Color8(150, 104, 76), "hair": Color8(36, 30, 28), "style": "short"},
}


## Work-suit variant name for roster slot `i` (wraps round the four colours), optionally with
## the crew member's look ("suit_0_captain").
static func work_suit_variant(i: int, look: String = "") -> String:
	var v: String = "suit_%d" % posmod(i, WORK_SUIT_BASE.size())
	return v if look.is_empty() else "%s_%s" % [v, look]


static func work_suit_look(variant: String) -> String:
	var bits: PackedStringArray = variant.split("_")
	return bits[2] if bits.size() > 2 and SLIM_LOOKS.has(bits[2]) else "human"


## Height in screen px of a crew look (slim work-suit figures are shorter than hardsuits).
static func body_h_v(tw: int, variant: String) -> int:
	if is_work_suit(variant):
		return int(round(SLIM_TOP * cos(ELEV) * float(tw) / 28.0)) + 1
	return body_h(tw)


static func body_rect_v(tw: int, variant: String) -> Rect2:
	if not is_work_suit(variant):
		return body_rect(tw)
	var w: float = float(tw) * 0.4
	var h: float = float(body_h_v(tw, variant))
	return Rect2(-w * 0.5, -h, w, h + 2.0)


static func is_work_suit(variant: String) -> bool:
	return variant.begins_with("suit_")


## Palette for a work-suit variant: PAL_PLAYER with the suit parts recoloured.
static func work_suit_palette(variant: String, is_enemy: bool = false) -> Dictionary:
	var i: int = clampi(int(variant.split("_")[1]), 0, WORK_SUIT_BASE.size() - 1)
	var base: Color = ENEMY_SUIT_BASE[i] if is_enemy else WORK_SUIT_BASE[i]
	var pal: Dictionary = PAL_PLAYER.duplicate()
	pal["suit"] = base
	pal["limb"] = base.darkened(0.22)
	pal["pad"] = base.lightened(0.12)
	pal["joint"] = Color8(44, 48, 58)
	pal["pack"] = Color8(66, 72, 84)
	pal["plate"] = Color8(40, 44, 54)
	pal["band"] = ENEMY_BAND if is_enemy else Color8(236, 240, 244)
	pal["stencil"] = base.lightened(0.35)
	pal["helmet"] = WORK_HELMET
	var lk: Dictionary = SLIM_LOOKS[work_suit_look(variant)]
	pal["skin"] = lk["skin"]
	pal["hair"] = lk["hair"]
	pal["trousers"] = Color8(46, 52, 66)
	pal["boot"] = Color8(26, 28, 34)
	return pal
## Colour keys drawn without toon shading (they glow).
const EMISSIVE: Array[String] = ["glint", "lamp", "tool"]

static var _cache: Dictionary = {}

const ELEV: float = PI / 6.0  # 2:1 iso = 30 degree camera elevation


static func clear_cache() -> void:
	_cache.clear()


## Crew height in screen pixels (helmet top to the soles) for a tile width.
static func body_h(tw: int) -> int:
	return int(round(MODEL_TOP * cos(ELEV) * float(tw) / 28.0)) + 1


static func frame_size(tw: int) -> Vector2i:
	return Vector2i(tw + 16, body_h(tw) + tw / 2 + 8)


static func anchor(tw: int) -> Vector2i:
	var s: Vector2i = frame_size(tw)
	return Vector2i(s.x / 2, s.y - tw / 4 - 3)


## Body rect relative to the feet (for picking).
static func body_rect(tw: int) -> Rect2:
	var w: float = float(tw) * 0.55
	var h: float = float(body_h(tw))
	return Rect2(-w * 0.5, -h, w, h + 2.0)


static func _key(is_enemy: bool, tw: int, d: int, anim: String, f: int, variant: String) -> String:
	var key: String = "%d|%d|%d|%s|%d" % [int(is_enemy), tw, posmod(d, DIRS), anim, posmod(f, int(ANIMS.get(anim, 1)))]
	if variant != "":
		key += "|" + variant
	return key


static func has_frame(is_enemy: bool, tw: int, d: int, anim: String, f: int, variant: String = "") -> bool:
	return _cache.has(_key(is_enemy, tw, d, anim, f, variant))


## ISO-8: animations a ship fight uses, in the order they are pre-painted.
const WARM_ANIMS: Array[String] = ["idle", "work", "walk", "dead"]


## ISO-8: paint uncached frames of one look (side, size, variant) until `budget_usec` is spent
## (always at least one), so later pose changes do not stall a frame. Returns how many frames
## of that look are still unpainted (0 = done).
static func warm(is_enemy: bool, tw: int, variant: String, budget_usec: int) -> int:
	var t0: int = Time.get_ticks_usec()
	var painted: bool = false
	var left: int = 0
	for anim: String in WARM_ANIMS:
		for d: int in DIRS:
			for fi: int in int(ANIMS[anim]):
				if has_frame(is_enemy, tw, d, anim, fi, variant):
					continue
				if painted and Time.get_ticks_usec() - t0 >= budget_usec:
					left += 1
					continue
				frame(is_enemy, tw, d, anim, fi, variant)
				painted = true
	return left


static func frame(is_enemy: bool, tw: int, d: int, anim: String, f: int, variant: String = "") -> Dictionary:
	var n: int = int(ANIMS.get(anim, 1))
	var fi: int = posmod(f, n)
	var dd: int = posmod(d, DIRS)
	var key: String = _key(is_enemy, tw, dd, anim, fi, variant)
	if _cache.has(key):
		return _cache[key]
	var out: Dictionary = {"image": _render(is_enemy, tw, dd, anim, fi, variant), "anchor": anchor(tw)}
	_cache[key] = out
	return out


## Sheet: rows = idle, walk, work, dead; columns = 8 directions x 4 frame slots.
static func sheet(is_enemy: bool, tw: int) -> Image:
	var fs: Vector2i = frame_size(tw)
	var img: Image = Image.create(DIRS * 4 * fs.x, 4 * fs.y, false, Image.FORMAT_RGBA8)
	var row: int = 0
	for anim: String in ["idle", "walk", "work", "dead"]:
		for d: int in DIRS:
			for fi: int in int(ANIMS[anim]):
				var fr: Image = frame(is_enemy, tw, d, anim, fi)["image"]
				img.blend_rect(fr, Rect2i(Vector2i.ZERO, fs), Vector2i((d * 4 + fi) * fs.x, row * fs.y))
		row += 1
	return img


# ---------------------------------------------------------------- model ----
# Body frame: +x forward, +y the crew member's left, +z up; units = screen px at tw 28.
# Part: [kind ("e" ellipsoid | "c" capsule), a: Vector3 (centre / end 1), b: Vector3 (radii /
# end 2), r (capsule radius), colour key, group id (for inner lines)].

static func _parts(anim: String, f: int, is_enemy: bool, variant: String = "") -> Array:
	var p: Array = []
	var swing: float = 0.0
	var bob: float = 0.0
	if anim == "walk":
		swing = [1.0, 0.0, -1.0, 0.0][f]
		bob = 0.8 if f % 2 == 1 else 0.0
	elif anim == "idle":
		bob = 0.7 if f == 1 else 0.0
	var kneel: bool = anim == "kneel" or anim == "bound"
	if kneel:
		bob = KNEEL_DROP
	var up: Vector3 = Vector3(0, 0, -bob)
	# Boots and short thick legs.
	for s: int in [-1, 1]:
		if kneel:
			var hip: Vector3 = Vector3(0, 3.0 * s, 5.0)
			if s < 0:
				# Knee down on the deck, shin back, boot toes behind.
				var knee: Vector3 = Vector3(3.2, 3.0 * s, 1.8)
				p.append(["c", hip, knee, 2.3, "limb", 1])
				p.append(["c", knee, Vector3(-3.0, 3.0 * s, 1.5), 2.1, "limb", 1])
				p.append(["e", Vector3(-4.4, 3.0 * s, 1.6), Vector3(2.2, 2.1, 1.6), 0.0, "boot", 1])
			else:
				# Knee up, shin down to a flat boot in front.
				var knee2: Vector3 = Vector3(4.4, 3.0 * s, 6.2)
				p.append(["c", hip, knee2, 2.3, "limb", 2])
				p.append(["c", knee2, Vector3(4.4, 3.0 * s, 2.4), 2.1, "limb", 2])
				p.append(["e", Vector3(5.2, 3.0 * s, 1.8), Vector3(3.2, 2.2, 1.8), 0.0, "boot", 2])
			continue
		var st: float = swing * float(s) * 2.6
		var lift: float = 1.2 if (anim == "walk" and ((f == 1 and s < 0) or (f == 3 and s > 0))) else 0.0
		p.append(["e", Vector3(st + 1.0, 3.0 * s, 1.8 + lift), Vector3(3.4, 2.3, 1.9), 0.0, "boot", 1 + (s + 1) / 2])
		p.append(["c", Vector3(st * 0.9, 3.0 * s, 3.0 + lift), Vector3(st * 0.35, 3.0 * s, 9.5), 2.3, "limb", 1 + (s + 1) / 2])
	# Hips, chest, chest plate + stencil, pack.
	p.append(["e", Vector3(0, 0, 10.5) + up, Vector3(3.2, 4.6, 2.4), 0.0, "joint", 3])
	p.append(["e", Vector3(0, 0, 15.5) + up, Vector3(3.9, 5.4, 5.0), 0.0, "suit", 3])
	p.append(["e", Vector3(3.3, 0, 15.0) + up, Vector3(1.0, 2.6, 2.4), 0.0, "plate", 3])
	p.append(["e", Vector3(4.1, 0.9, 15.4) + up, Vector3(0.35, 0.45, 1.2), 0.0, "stencil", 3])
	p.append(["e", Vector3(4.1, -0.9, 15.4) + up, Vector3(0.35, 0.45, 1.2), 0.0, "stencil", 3])
	p.append(["e", Vector3(-4.0, 0, 16.5) + up, Vector3(2.4, 4.2, 4.6), 0.0, "pack", 4])
	# Arms, gloves, shoulder pads with the band, and the carbine or the tool.
	for s2: int in [-1, 1]:
		var sh: Vector3 = Vector3(0, 6.0 * s2, 18.5) + up
		var hand: Vector3
		if anim == "work":
			var reach: float = 1.0 if f == 1 else 0.0
			hand = Vector3(6.2 + reach, 2.6 * s2, 14.0 - reach)
		elif anim == "kneel":
			# Hands up beside the helmet.
			hand = Vector3(1.4, 6.6 * s2, 27.0) + up
		elif anim == "bound":
			# Hands together behind the back.
			hand = Vector3(-5.0, 1.4 * s2, 11.5) + up
		elif anim == "reload":
			# Gun hand on the grip; the off hand brings the magazine up to the well.
			if s2 < 0:
				hand = Vector3(3.6, -1.6, 13.4) + up
			else:
				hand = Vector3(4.8, 2.4, 9.8) if f == 0 else Vector3(4.6, 1.0, 12.2)
		elif anim == "walk":
			hand = Vector3(-swing * float(s2) * 2.4 + 1.0, 6.4 * s2, 11.5) + up
		else:
			# Carbine at the ready: both hands in front of the chest.
			hand = Vector3(4.2, (3.6 if s2 > 0 else -1.6), 13.2) + up
		var elbow: Vector3 = sh.lerp(hand, 0.5) + Vector3(-0.6, 0.9 * s2, -0.5)
		p.append(["c", sh, elbow, 2.0, "limb", 5 + (s2 + 1) / 2])
		p.append(["c", elbow, hand, 1.8, "limb", 5 + (s2 + 1) / 2])
		p.append(["e", hand, Vector3(1.6, 1.6, 1.6), 0.0, "joint", 5 + (s2 + 1) / 2])
		p.append(["e", sh + Vector3(0, 0.4 * s2, 0.6), Vector3(3.3, 3.0, 2.7), 0.0, "pad", 7])
		p.append(["c", sh + Vector3(0, 0.3 * s2, -2.2), sh + Vector3(0, 0.3 * s2, -3.6), 2.25, "band", 7])
	if anim == "work":
		# Repair tool (cutter): body in the hands, bright tip forward; the tip flickers.
		p.append(["c", Vector3(5.4, 0, 13.6), Vector3(9.0, 0, 13.0), 1.2, "gun", 8])
		p.append(["e", Vector3(9.8, 0, 12.9), Vector3(1.0 + 0.4 * float(f), 1.0, 1.0), 0.0, "tool", 8])
	elif anim == "kneel":
		# Carbine dropped on the deck in front.
		p.append(["c", Vector3(8.6, -3.6, 1.0), Vector3(10.4, 3.6, 1.0), 1.05, "gun", 8])
	elif anim == "bound":
		pass
	elif anim == "reload":
		# Carbine tilted muzzle-up; the magazine (a dark block) rides in the off hand.
		p.append(["c", Vector3(2.6, -2.6, 12.0) + up, Vector3(5.2, 1.2, 20.0) + up, 1.05, "gun", 8])
		var mh: Vector3 = Vector3(4.8, 2.4, 9.8) if f == 0 else Vector3(4.6, 1.0, 12.2)
		p.append(["e", mh + Vector3(0.4, -0.2, 1.6), Vector3(0.9, 0.9, 1.9), 0.0, "plate", 8])
	elif anim != "dead":
		# Carbine across the chest, muzzle forward-left.
		p.append(["c", Vector3(2.8, -3.4, 12.6) + up, Vector3(6.6, 3.8, 15.6) + up, 1.05, "gun", 8])
		p.append(["c", Vector3(4.0, -0.6, 12.2) + up, Vector3(4.0, -0.6, 10.6) + up, 0.9, "gun", 8])
	# Neck ring, oversized helmet, visor with a glint, crest lamp.
	p.append(["e", Vector3(0, 0, 21.0) + up, Vector3(2.6, 2.6, 1.4), 0.0, "joint", 9])
	p.append(["e", Vector3(0.2, 0, 25.6) + up, Vector3(5.0, 4.9, 4.9), 0.0, "suit", 9])
	p.append(["e", Vector3(3.6, 0, 25.4) + up, Vector3(2.2, 3.7, 2.0), 0.0, "visor", 9])
	p.append(["e", Vector3(5.5, -1.4, 26.2) + up, Vector3(0.5, 0.7, 0.6), 0.0, "glint", 9])
	p.append(["e", Vector3(-0.8, 0, 30.3) + up, Vector3(1.2 if is_enemy else 0.8, 1.0, 0.9), 0.0, "lamp", 9])
	if is_enemy and variant == "turgan":
		return _turganize(p, anim, up)
	return p


## SH-CREW2: slim bare-headed figure. Same body frame and units as _parts; walk swings the thin
## legs and arms, work holds a cutter forward (bright flickering tip), dead lies flat.
static func _slim_parts(anim: String, f: int, style: String) -> Array:
	var p: Array = []
	var swing: float = 0.0
	var bob: float = 0.0
	if anim == "walk":
		swing = [1.0, 0.0, -1.0, 0.0][f]
		bob = 0.5 if f % 2 == 1 else 0.0
	elif anim == "idle":
		bob = 0.4 if f == 1 else 0.0
	var up: Vector3 = Vector3(0, 0, -bob)
	# Thin legs in dark trousers, small shoes.
	for s: int in [-1, 1]:
		var st: float = swing * float(s) * 2.0
		var lift: float = 0.9 if (anim == "walk" and ((f == 1 and s < 0) or (f == 3 and s > 0))) else 0.0
		p.append(["e", Vector3(st + 0.6, 1.5 * s, 0.9 + lift), Vector3(1.8, 1.2, 0.9), 0.0, "boot", 1 + (s + 1) / 2])
		p.append(["c", Vector3(st * 0.8, 1.5 * s, 1.6 + lift), Vector3(st * 0.2, 1.5 * s, 8.4) + up, 1.25, "trousers", 1 + (s + 1) / 2])
	# Work shirt torso (narrow), a darker belt, the hi-vis band across the chest.
	p.append(["e", Vector3(0, 0, 8.6) + up, Vector3(1.8, 2.5, 1.2), 0.0, "trousers", 3])
	p.append(["e", Vector3(0, 0, 11.6) + up, Vector3(1.9, 2.8, 3.2), 0.0, "suit", 3])
	p.append(["e", Vector3(1.2, 0, 12.6) + up, Vector3(0.8, 2.6, 0.45), 0.0, "band", 3])
	# Arms: coloured sleeve, darker forearm, bare hand.
	for s2: int in [-1, 1]:
		var sh: Vector3 = Vector3(0, 3.2 * s2, 13.8) + up
		var hand: Vector3
		if anim == "work":
			var reach: float = 0.8 if f == 1 else 0.0
			hand = Vector3(4.2 + reach, 1.4 * s2, 11.0 - reach * 0.5) + up
		elif anim == "walk":
			hand = Vector3(-swing * float(s2) * 2.0 + 0.3, 3.6 * s2, 8.6) + up
		else:
			hand = Vector3(0.4, 3.5 * s2, 8.4) + up
		var elbow: Vector3 = sh.lerp(hand, 0.5) + Vector3(-0.4, 0.4 * s2, -0.2)
		p.append(["c", sh, elbow, 1.0, "suit", 5 + (s2 + 1) / 2])
		p.append(["c", elbow, hand, 0.9, "limb", 5 + (s2 + 1) / 2])
		p.append(["e", hand, Vector3(0.9, 0.9, 0.9), 0.0, "skin", 5 + (s2 + 1) / 2])
	if anim == "work":
		p.append(["c", Vector3(4.0, 0, 11.4) + up, Vector3(7.0, 0, 11.0) + up, 0.9, "gun", 8])
		p.append(["e", Vector3(7.6, 0, 10.9) + up, Vector3(0.8 + 0.4 * float(f), 0.8, 0.8), 0.0, "tool", 8])
	# Neck, head (skin) and hair; the hair covers the back and top so the face shows the facing.
	p.append(["c", Vector3(0, 0, 14.6) + up, Vector3(0, 0, 16.0) + up, 0.9, "skin", 9])
	p.append(["e", Vector3(0.2, 0, 18.4) + up, Vector3(2.5, 2.3, 2.7), 0.0, "skin", 9])
	match style:
		"crop":
			p.append(["e", Vector3(-0.5, 0, 19.6) + up, Vector3(2.4, 2.45, 1.9), 0.0, "hair", 10])
		"side":
			p.append(["e", Vector3(-0.4, 0, 19.7) + up, Vector3(2.65, 2.55, 2.1), 0.0, "hair", 10])
			p.append(["e", Vector3(1.6, 1.3, 20.0) + up, Vector3(1.2, 1.3, 0.9), 0.0, "hair", 10])
		"short":
			p.append(["e", Vector3(-0.6, 0, 19.4) + up, Vector3(2.55, 2.5, 2.3), 0.0, "hair", 10])
		_:
			# Turgan: bare scalp with a low brow ridge.
			p.append(["e", Vector3(1.9, 0, 19.2) + up, Vector3(0.7, 2.2, 0.6), 0.0, "hair", 10])
	return p


## ISO-8: Turgan boarders (option A) get their own silhouette on the shared rig: a broad,
## hunched torso with a back hump, huge hazard pads, thick limbs, a low small helmet sunk
## between the shoulders with a slit visor and jaw guards (tusks), and a stubby shotgun.
static func _turganize(src: Array, anim: String, up: Vector3) -> Array:
	var out: Array = []
	for pr: Array in src:
		var q: Array = pr.duplicate()
		var g: int = int(q[5])
		var key: String = str(q[4])
		match g:
			1, 2:
				if str(q[0]) == "c":
					q[3] = float(q[3]) * 1.22
				else:
					q[2] = (q[2] as Vector3) * Vector3(1.1, 1.2, 1.0)
				q[1] = (q[1] as Vector3) * Vector3(1.0, 1.15, 1.0)
				if str(q[0]) == "c":
					q[2] = (q[2] as Vector3) * Vector3(1.0, 1.15, 1.0)
			3:
				# Broad, hunched chest: wider, deeper, leaning forward.
				var c: Vector3 = q[1]
				q[1] = Vector3(c.x * 1.15 + 0.9, c.y * 1.2, c.z)
				q[2] = (q[2] as Vector3) * Vector3(1.18, 1.24, 1.0)
			4:
				# Back hump (armoured pack).
				q[1] = (q[1] as Vector3) + Vector3(-0.6, 0, 1.4)
				q[2] = (q[2] as Vector3) * Vector3(1.25, 1.25, 1.2)
			5, 6:
				var y_scale: float = 1.18
				q[1] = (q[1] as Vector3) * Vector3(1.0, y_scale, 1.0)
				if str(q[0]) == "c":
					q[2] = (q[2] as Vector3) * Vector3(1.0, y_scale, 1.0)
					q[3] = float(q[3]) * 1.3
				else:
					q[2] = (q[2] as Vector3) * 1.3
			7:
				# Huge hazard pads.
				q[1] = (q[1] as Vector3) * Vector3(1.0, 1.2, 1.0)
				if str(q[0]) == "c":
					q[2] = (q[2] as Vector3) * Vector3(1.0, 1.2, 1.0)
					q[3] = float(q[3]) * 1.25
				else:
					q[2] = (q[2] as Vector3) * Vector3(1.3, 1.3, 1.25)
			8:
				pass
			9:
				# Low, small helmet sunk between the pads, pushed forward.
				if key == "lamp":
					continue
				var hc: Vector3 = q[1]
				q[1] = Vector3(hc.x + 1.4, hc.y, hc.z - 3.4)
				if key == "suit":
					q[2] = (q[2] as Vector3) * Vector3(0.92, 0.88, 0.8)
				elif key == "visor":
					# Slit visor.
					q[1] = (q[1] as Vector3) + Vector3(0.4, 0, 0.4)
					q[2] = Vector3(1.6, 3.4, 0.9)
		if g == 8 and not ["work", "kneel", "reload"].has(anim) and key == "gun":
			continue
		out.append(q)
	# Jaw guards ("tusks") under the visor.
	for s: int in [-1, 1]:
		out.append(["c", Vector3(4.4, 1.9 * float(s), 20.4) + up, Vector3(5.6, 2.3 * float(s), 22.0) + up, 0.75, "band", 9])
	if not ["work", "kneel", "reload", "dead", "bound"].has(anim):
		# Stubby shotgun across the chest: thick short barrel, pump grip, stock.
		out.append(["c", Vector3(3.6, -3.6, 12.6) + up, Vector3(7.4, 2.6, 14.6) + up, 1.45, "gun", 8])
		out.append(["c", Vector3(5.4, -0.6, 12.4) + up, Vector3(6.6, 1.2, 13.0) + up, 1.6, "joint", 8])
		out.append(["c", Vector3(2.4, -4.6, 12.0) + up, Vector3(0.8, -5.4, 11.2) + up, 1.3, "gun", 8])
	return out


# ---------------------------------------------------------------- raster ----

static func _render(is_enemy: bool, tw: int, d: int, anim: String, f: int, variant: String = "") -> Image:
	var fs: Vector2i = frame_size(tw)
	var an: Vector2 = Vector2(anchor(tw))
	var img: Image = Image.create(fs.x, fs.y, false, Image.FORMAT_RGBA8)
	var pal: Dictionary = PAL_ENEMY if is_enemy else PAL_PLAYER
	if is_enemy and variant == "turgan":
		pal = PAL_TURGAN
	# SH-LAYOUT2: enemies may wear work suits too (ship board); CQB never asks for them.
	var work: bool = is_work_suit(variant)
	if work:
		pal = work_suit_palette(variant, is_enemy)
	var k: float = float(tw) / 28.0
	var dead: bool = anim == "dead"
	var parts: Array = _parts("idle" if dead else anim, 0 if dead else f, is_enemy, variant)
	if dead:
		parts = _parts("dead", 0, is_enemy, variant)
	if work:
		parts = _slim_parts("dead" if dead else anim, 0 if dead else f, str(SLIM_LOOKS[work_suit_look(variant)]["style"]))
	# Camera basis in world space (x, y plan, z up): right R, screen-down Y, toward-camera V.
	var R: Vector3 = Vector3(1, -1, 0).normalized()
	var Y: Vector3 = Vector3(sin(ELEV) / sqrt(2.0), sin(ELEV) / sqrt(2.0), -cos(ELEV))
	var V: Vector3 = Vector3(cos(ELEV) / sqrt(2.0), cos(ELEV) / sqrt(2.0), sin(ELEV))
	var L: Vector3 = (V * 0.55 - R * 0.65 + Vector3(0, 0, 0.55)).normalized()
	# World -> body: undo yaw (and the fall for the dead pose: lying on the back, feet forward).
	var yaw: float = float(d) * PI / 4.0
	var to_world: Basis = Basis(Vector3(0, 0, 1), yaw)
	if dead:
		to_world = to_world * Basis(Vector3(0, 1, 0), -PI / 2.0)
	var to_body: Basis = to_world.inverse()
	var dir_b: Vector3 = to_body * (-V)
	var lift: Vector3 = Vector3(6.0, 0, -15.0) if dead else Vector3.ZERO  # dead: lie on the back, centred on the cell
	if dead and work:
		lift = Vector3(4.5, 0, -10.5)
	# Shadow under the feet.
	var rx: float = float(tw) * (0.42 if dead else 0.26)
	if work:
		rx = float(tw) * (0.34 if dead else 0.19)
	var ry: float = rx * 0.5
	for y: int in range(int(an.y - ry) - 1, int(an.y + ry) + 2):
		for x: int in range(int(an.x - rx) - 1, int(an.x + rx) + 2):
			var dx: float = (float(x) + 0.5 - an.x) / rx
			var dy: float = (float(y) + 0.5 - an.y) / ry
			if dx * dx + dy * dy <= 1.0 and x >= 0 and y >= 0 and x < fs.x and y < fs.y:
				img.set_pixel(x, y, SHADOW)
	var depth: Dictionary = {}
	var group: Dictionary = {}
	for py: int in fs.y:
		for px: int in fs.x:
			var sx: float = (float(px) + 0.5 - an.x) / k
			var sy: float = (float(py) + 0.5 - an.y) / k
			var o_w: Vector3 = R * sx + Y * sy + V * 80.0
			var o: Vector3 = to_body * o_w - lift
			var best_t: float = INF
			var best: int = -1
			var best_n: Vector3 = Vector3.ZERO
			for i: int in parts.size():
				var pr: Array = parts[i]
				var hit: Vector4 = _hit_e(o, dir_b, pr[1], pr[2]) if str(pr[0]) == "e" else _hit_c(o, dir_b, pr[1], pr[2], float(pr[3]))
				if hit.w > 0.0 and hit.w < best_t:
					best_t = hit.w
					best = i
					best_n = Vector3(hit.x, hit.y, hit.z)
			if best < 0:
				continue
			var key: String = str(parts[best][4])
			if work and key == "suit" and int(parts[best][5]) == 9:
				key = "helmet"  # work suits: light helmet over the coloured coverall
			var base: Color = pal[key]
			var col: Color = base
			if not EMISSIVE.has(key) and not (is_enemy and key == "visor"):
				var nw: Vector3 = (to_world * best_n).normalized()
				var ndl: float = nw.dot(L)
				if ndl > 0.55:
					col = base.lightened(0.16)
				elif ndl < 0.08:
					col = base.darkened(0.32)
			img.set_pixel(px, py, col)
			depth[Vector2i(px, py)] = best_t
			group[Vector2i(px, py)] = int(parts[best][5])
	# Inner lines: where neighbouring pixels belong to different parts and jump in depth,
	# darken the farther one.
	var dark: Array[Vector2i] = []
	for kv: Variant in depth.keys():
		var p: Vector2i = kv
		for nb: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var q: Vector2i = p + nb
			if depth.has(q) and int(group[q]) != int(group[p]) and float(depth[p]) - float(depth[q]) > 2.2:
				dark.append(p)
				break
	for p2: Vector2i in dark:
		img.set_pixelv(p2, img.get_pixelv(p2).darkened(0.5))
	# Bold 1px ink outline around the silhouette.
	var edge: Array[Vector2i] = []
	for kv2: Variant in depth.keys():
		var p3: Vector2i = kv2
		for nb2: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q2: Vector2i = p3 + nb2
			if not depth.has(q2) and q2.x >= 0 and q2.y >= 0 and q2.x < fs.x and q2.y < fs.y:
				edge.append(q2)
	for e: Vector2i in edge:
		img.set_pixelv(e, INK)
	return img


## Ray / axis-aligned ellipsoid. Returns (normal.xyz, t) with t < 0 on a miss.
static func _hit_e(o: Vector3, d: Vector3, c: Vector3, r: Vector3) -> Vector4:
	var oc: Vector3 = (o - c) / r
	var dd: Vector3 = d / r
	var a: float = dd.dot(dd)
	var b: float = oc.dot(dd)
	var cc: float = oc.dot(oc) - 1.0
	var h: float = b * b - a * cc
	if h < 0.0:
		return Vector4(0, 0, 0, -1)
	var t: float = (-b - sqrt(h)) / a
	var p: Vector3 = o + d * t - c
	var n: Vector3 = Vector3(p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z)).normalized()
	return Vector4(n.x, n.y, n.z, t)


## Ray / capsule (segment a-b, radius ra). Returns (normal.xyz, t) with t < 0 on a miss.
static func _hit_c(ro: Vector3, rd: Vector3, pa: Vector3, pb: Vector3, ra: float) -> Vector4:
	var ba: Vector3 = pb - pa
	var oa: Vector3 = ro - pa
	var baba: float = ba.dot(ba)
	var bard: float = ba.dot(rd)
	var baoa: float = ba.dot(oa)
	var rdoa: float = rd.dot(oa)
	var oaoa: float = oa.dot(oa)
	var a: float = baba - bard * bard
	var b: float = baba * rdoa - baoa * bard
	var c: float = baba * oaoa - baoa * baoa - ra * ra * baba
	var h: float = b * b - a * c
	var t: float = -1.0
	if h >= 0.0 and absf(a) > 1e-6:
		t = (-b - sqrt(h)) / a
		var y: float = baoa + t * bard
		if y > 0.0 and y < baba:
			var p: Vector3 = ro + rd * t
			var n: Vector3 = (p - pa - ba * clampf((p - pa).dot(ba) / baba, 0.0, 1.0)) / ra
			return Vector4(n.x, n.y, n.z, t)
	# Caps.
	var best: Vector4 = Vector4(0, 0, 0, -1)
	for cp: Vector3 in [pa, pb]:
		var oc: Vector3 = ro - cp
		var bb: float = rd.dot(oc)
		var cc: float = oc.dot(oc) - ra * ra
		var hh: float = bb * bb - cc
		if hh > 0.0:
			var tt: float = -bb - sqrt(hh)
			if best.w < 0.0 or tt < best.w:
				var n2: Vector3 = (ro + rd * tt - cp) / ra
				best = Vector4(n2.x, n2.y, n2.z, tt)
	return best
