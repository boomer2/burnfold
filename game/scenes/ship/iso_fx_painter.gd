class_name IsoFxPainter
extends RefCounted
## ISO-8d: shot effects as small original pixel sprites, painted in code. One 7-colour heat ramp
## (white, yellow, orange, red, dark red, two smokes) and a dark outline on the fireball, flat
## pixels only (no alpha blending inside a sprite, fades are dithered), no lighting. Sizes follow
## the tile width `tw` (player ship 28px, enemy ship 20px, CQB 40px) so the same effect reads at
## every board scale. Every frame is a pure function of (kind, frame, tw, dir): no RNG autoload,
## no game state, so FX can never move the sim or its golden hash.
##
## Kinds: "flash" (muzzle flash, 4 frames, 8 screen directions), "spark" (hit spark, 6 frames),
## "glance" (a round skipping off or a PDC pop, 4 frames), "boom" (small explosion, 8 frames).
## Tracers are drawn line by line (`draw_tracer`).

const WHITE: Color = Color8(255, 248, 224)
const YELLOW: Color = Color8(255, 222, 110)
const ORANGE: Color = Color8(250, 146, 38)
const RED: Color = Color8(206, 66, 30)
const DKRED: Color = Color8(112, 34, 30)
const SMOKE_LT: Color = Color8(138, 132, 134)
const SMOKE: Color = Color8(84, 80, 88)
const INK: Color = Color8(28, 16, 22)

const FRAMES: Dictionary = {"flash": 4, "spark": 6, "glance": 4, "boom": 8}
const SECONDS: Dictionary = {"flash": 0.12, "spark": 0.30, "glance": 0.20, "boom": 0.48}

static var _tex: Dictionary = {}


static func frame_count(kind: String) -> int:
	return int(FRAMES.get(kind, 1))


## Frame index for an effect `t` seconds old.
static func frame_at(kind: String, t: float) -> int:
	var n: int = frame_count(kind)
	return clampi(int(t / float(SECONDS.get(kind, 0.2)) * float(n)), 0, n - 1)


## Heat 1 (white hot) .. 0 (cold) -> ramp colour.
static func heat(v: float) -> Color:
	if v > 0.82:
		return WHITE
	if v > 0.58:
		return YELLOW
	if v > 0.34:
		return ORANGE
	if v > 0.14:
		return RED
	return DKRED


## Stable pseudo-random 0..1 from three ints (a hash, not an RNG stream).
static func hash01(a: int, b: int, c: int) -> float:
	var h: int = ((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) & 0x7fffffff
	h = ((h >> 13) ^ h) * 1274126177 & 0x7fffffff
	return float(h % 1000) / 1000.0


## {"image": Image, "anchor": Vector2i} for one frame. The anchor is the effect's origin.
static func frame(kind: String, f: int, tw: int, dir8: int = 0) -> Dictionary:
	match kind:
		"flash":
			return _flash(f, tw, dir8)
		"spark":
			return _spark(f, tw, false)
		"glance":
			return _spark(f, tw, true)
		_:
			return _boom(f, tw)


static func texture(kind: String, f: int, tw: int, dir8: int = 0) -> Dictionary:
	var key: String = "%s|%d|%d|%d" % [kind, f, tw, dir8 if kind == "flash" else 0]
	if not _tex.has(key):
		var fr: Dictionary = frame(kind, f, tw, dir8)
		_tex[key] = {"tex": ImageTexture.create_from_image(fr["image"]), "anchor": fr["anchor"]}
	return _tex[key]


## Draw one frame with its origin at `pos` (whole pixels).
static func draw(ci: CanvasItem, kind: String, f: int, tw: int, pos: Vector2, dir8: int = 0) -> void:
	var t: Dictionary = texture(kind, f, tw, dir8)
	ci.draw_texture((t["tex"] as Texture2D), pos.floor() - Vector2(t["anchor"] as Vector2i))


# ------------------------------------------------------------------ canvas ----

static func _canvas(r: int) -> Image:
	return Image.create(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)


static func _put(img: Image, r: int, x: int, y: int, col: Color) -> void:
	var px: int = x + r
	var py: int = y + r
	if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
		img.set_pixel(px, py, col)


static func _has(img: Image, r: int, x: int, y: int) -> bool:
	var px: int = x + r
	var py: int = y + r
	if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
		return false
	return img.get_pixel(px, py).a > 0.5


## Dark outline: every empty pixel that touches a lit one (4-neighbourhood) becomes INK.
static func _outline(img: Image, r: int) -> void:
	var edge: Array[Vector2i] = []
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			if _has(img, r, x, y):
				continue
			if _has(img, r, x + 1, y) or _has(img, r, x - 1, y) or _has(img, r, x, y + 1) or _has(img, r, x, y - 1):
				edge.append(Vector2i(x, y))
	for p: Vector2i in edge:
		_put(img, r, p.x, p.y, INK)


static func _line(img: Image, r: int, a: Vector2, b: Vector2, col: Color) -> void:
	var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		_put(img, r, roundi(p.x), roundi(p.y), col)


## A ground ring (iso ellipse 2:1) `a` px half-width, drawn as an outline, optionally dithered.
static func _ring(img: Image, r: int, cx: int, cy: int, a: float, col: Color, dither: bool) -> void:
	if a < 1.5:
		return
	var b: float = a * 0.5
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			var e: float = pow(float(x - cx) / a, 2.0) + pow(float(y - cy) / b, 2.0)
			if absf(e - 1.0) < 0.2 + 0.6 / a and (not dither or (x + y) % 2 == 0):
				_put(img, r, x, y, col)


# ------------------------------------------------------------------- flash ----

## Muzzle flash: a hot tongue along the screen direction `dir8` (0 = right, clockwise in 45
## degree steps), a bright diamond at the barrel and a few sparks. 4 frames, shrinking.
static func _flash(f: int, tw: int, dir8: int) -> Dictionary:
	var k: float = [1.0, 0.82, 0.58, 0.32][clampi(f, 0, 3)]
	var length: float = maxf(4.0, float(tw) * 0.44) * k
	var w0: float = maxf(1.6, float(tw) * 0.085) * k
	var r: int = int(ceil(length * 1.25)) + 3
	var img: Image = _canvas(r)
	var ang: float = float(posmod(dir8, 8)) * PI / 4.0
	var dv: Vector2 = Vector2(cos(ang), sin(ang))
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			var p: Vector2 = Vector2(x, y)
			var t: float = p.dot(dv)
			var perp: float = absf(p.x * dv.y - p.y * dv.x)
			if t < -1.0 or t > length:
				continue
			var wt: float = w0 * (1.0 - maxf(t, 0.0) / length) + 0.4
			if perp <= wt:
				_put(img, r, x, y, heat(1.0 - (t / length) * 0.62 - perp / (w0 + 0.4) * 0.5))
	var r0: int = maxi(1, roundi(maxf(2.0, float(tw) * 0.09) * k))
	for y: int in range(-r0, r0 + 1):
		for x: int in range(-r0, r0 + 1):
			if absi(x) + absi(y) <= r0:
				_put(img, r, x, y, WHITE if absi(x) + absi(y) < r0 else YELLOW)
	if f < 3:
		for i: int in 3:
			var a2: float = ang + (hash01(i, f, tw) - 0.5) * 1.3
			var d: float = length * (0.75 + hash01(i, f + 7, tw) * 0.5)
			_put(img, r, roundi(cos(a2) * d), roundi(sin(a2) * d), YELLOW if i != 1 else ORANGE)
	return {"image": img, "anchor": Vector2i(r, r)}


# ------------------------------------------------------------------- spark ----

## Hit spark (or, `small`, a glance / PDC pop): white core, eight rays that detach into sparks,
## an iso ground ring. 6 frames (small: 4), over the effect's life.
static func _spark(f: int, tw: int, small: bool) -> Dictionary:
	var n: int = 4 if small else 6
	var fi: int = clampi(f, 0, n - 1)
	var t: float = float(fi) / float(n - 1)
	var rmax: float = float(tw) * (0.2 if small else 0.34)
	var r: int = int(ceil(rmax * 1.5)) + 3
	var img: Image = _canvas(r)
	if not small and fi >= 1:
		_ring(img, r, 0, 2, rmax * (0.4 + 0.7 * t), heat(0.34 - 0.3 * t), fi >= 4)
	var rc: int = maxi(0, roundi((1.0 - t) * maxf(2.0, float(tw) * (0.07 if small else 0.1))))
	for i: int in 8:
		var ang: float = float(i) * PI / 4.0 + 0.2
		var dv: Vector2 = Vector2(cos(ang), sin(ang) * 0.62)
		var long_ray: bool = i % 2 == 0
		var out: float = rmax * (0.3 + 0.7 * t) * (1.0 if long_ray else 0.62)
		var inn: float = out * (0.25 + 0.7 * t * t)
		var drop: float = t * t * float(tw) * 0.1
		var a: Vector2 = dv * inn + Vector2(0, drop)
		var b: Vector2 = dv * out + Vector2(0, drop)
		if t < 0.7:
			_line(img, r, a, b, heat(0.95 - t))
		else:
			_put(img, r, roundi(b.x), roundi(b.y), heat(0.6 - t * 0.3))
	for y: int in range(-rc, rc + 1):
		for x: int in range(-rc, rc + 1):
			if absi(x) + absi(y) <= rc:
				_put(img, r, x, y, WHITE if absi(x) + absi(y) < rc or rc == 0 else YELLOW)
	if rc == 0 and t < 0.9:
		_put(img, r, 0, 0, YELLOW)
	return {"image": img, "anchor": Vector2i(r, r)}


# -------------------------------------------------------------------- boom ----

## Small explosion: a fireball of five overlapping blobs that grows, rises and cools into
## smoke, a dark outline, an iso shock ring on the deck, a few debris pixels. 8 frames.
static func _boom(f: int, tw: int) -> Dictionary:
	var fi: int = clampi(f, 0, 7)
	var t: float = float(fi) / 7.0
	var rmax: float = float(tw) * 0.40
	var r: int = int(ceil(rmax * 1.5)) + 4
	var img: Image = _canvas(r)
	var grow: float = 0.3 + 0.7 * sin(minf(t / 0.45, 1.0) * PI * 0.5)
	var rad: float = rmax * (grow * (1.0 - maxf(0.0, t - 0.45) * 0.35))
	var rise: float = t * float(tw) * 0.22
	var cx: Array[float] = []
	var cy: Array[float] = []
	var cr: Array[float] = []
	for i: int in 5:
		var c0: Vector2 = Vector2.ZERO if i == 0 else Vector2(hash01(i, 1, tw) - 0.5, (hash01(i, 2, tw) - 0.5) * 0.8) * rad * 0.9
		cx.append(c0.x)
		cy.append(c0.y - rise - rad * 0.25)
		cr.append(rad * (0.78 if i == 0 else 0.42 + hash01(i, 3, tw) * 0.3))
	var cold: float = clampf((t - 0.5) / 0.5, 0.0, 1.0)
	for y: int in range(-r, r + 1):
		for x: int in range(-r, r + 1):
			var v: float = 0.0
			for i2: int in 5:
				if cr[i2] < 0.8:
					continue
				var d: float = Vector2(float(x) - cx[i2], (float(y) - cy[i2]) * 1.15).length()
				v = maxf(v, 1.0 - d / cr[i2])
			if v <= 0.0:
				continue
			if fi == 7 and (x + y) % 2 == 0:
				continue
			var hv: float = v * 1.15 - t * 0.55
			if cold > 0.0 and hv < 0.34 + cold * 0.3:
				_put(img, r, x, y, SMOKE_LT if (hv > 0.16 or y < cy[0] - rad * 0.3) else SMOKE)
			else:
				_put(img, r, x, y, heat(hv))
	_outline(img, r)
	# The shock ring goes under the fireball: only into pixels the fireball left empty.
	if fi >= 1 and fi <= 5:
		var under: Image = _canvas(r)
		_ring(under, r, 0, 3, rmax * (0.5 + 1.0 * t), heat(0.45 - t * 0.4), fi >= 4)
		for y2: int in range(-r, r + 1):
			for x2: int in range(-r, r + 1):
				if not _has(img, r, x2, y2) and _has(under, r, x2, y2):
					_put(img, r, x2, y2, under.get_pixel(x2 + r, y2 + r))
	if fi <= 6:
		for i3: int in 5:
			var ang: float = hash01(i3, 9, tw) * TAU
			var sp: float = rmax * (0.5 + 0.9 * t) * (0.7 + hash01(i3, 4, tw) * 0.5)
			var p: Vector2 = Vector2(cos(ang) * sp, sin(ang) * sp * 0.6 - t * rmax * 0.4 + t * t * float(tw) * 0.25)
			_put(img, r, roundi(p.x), roundi(p.y), YELLOW if i3 % 2 == 0 else ORANGE)
	return {"image": img, "anchor": Vector2i(r, r)}


# ------------------------------------------------------------------ tracer ----

## Whole pixels along the segment a..b (inclusive).
static func line_points(a: Vector2, b: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	var last: Vector2i = Vector2i(-99999, -99999)
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		var q: Vector2i = Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
		if q != last:
			out.append(q)
			last = q
	return out


## A tracer with its head at `head` and a tail trailing back toward `from`: white head, yellow
## body, orange then red tail, 1px. The tail fades by dither (`alpha` 1 .. 0), never by blending.
## Returns [{p: Vector2i, c: Color}] so the same pixels draw on a canvas and into preview images.
static func tracer_pixels(from: Vector2, head: Vector2, tw: int, alpha: float = 1.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if from.distance_to(head) < 0.5:
		return out
	var dir: Vector2 = (head - from).normalized()
	var tail_len: float = minf(from.distance_to(head), maxf(6.0, float(tw) * 0.55))
	var pts: Array[Vector2i] = line_points(head - dir * tail_len, head)
	var n: int = pts.size()
	for i: int in n:
		var u: float = float(i) / float(maxi(1, n - 1))   # 0 tail .. 1 head
		var p: Vector2i = pts[i]
		if alpha < 0.34 and (p.x + p.y) % 3 != 0:
			continue
		if alpha < 0.67 and (p.x + p.y) % 2 != 0:
			continue
		var col: Color = RED
		if u > 0.88:
			col = WHITE
		elif u > 0.6:
			col = YELLOW
		elif u > 0.3:
			col = ORANGE
		out.append({"p": p, "c": col})
	# A 2px head on the larger boards.
	if tw >= 24 and alpha > 0.5:
		var side: Vector2i = Vector2i(0, 1) if absf(dir.x) > absf(dir.y) else Vector2i(1, 0)
		out.append({"p": pts[n - 1] + side, "c": YELLOW})
	return out


static func draw_tracer(ci: CanvasItem, from: Vector2, head: Vector2, tw: int, alpha: float = 1.0) -> void:
	for px: Dictionary in tracer_pixels(from, head, tw, alpha):
		ci.draw_rect(Rect2(Vector2(px["p"] as Vector2i), Vector2.ONE), px["c"] as Color)
