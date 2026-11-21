class_name IsoCrewPainter
extends RefCounted
## ISO-3: iso crew sprites, painted in code at the board's tile width (no fractional scaling).
##
## Each crew member is a small set of boxes in a body frame (forward, right, up): boots, legs,
## torso, belt, pack, arms, helmet, visor. The model is turned to one of 8 plan directions,
## projected 2:1 iso, flat-shaded per face (lit from screen-left) and given a bold 1px ink outline.
## All art is original (Burnfold navy hardsuits); nothing is traced from another game.

const DIRS: int = 8
const ANIMS: Dictionary = {"idle": 2, "walk": 4, "work": 2}
const INK: Color = Color8(14, 16, 22)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.32)

## Player EVA trooper: cool-white hardsuit, red arm bands, dark visor with a cyan glint.
const PAL_PLAYER: Dictionary = {
	"suit": Color8(228, 234, 240), "suit2": Color8(104, 112, 126), "joint": Color8(78, 86, 98),
	"boot": Color8(58, 64, 74), "pack": Color8(150, 158, 168), "band": Color8(200, 46, 40),
	"visor": Color8(34, 52, 72), "glint": Color8(130, 214, 240), "mark": Color8(40, 44, 52),
	"belt": Color8(96, 104, 116),
}
## Enemy crew: dark suits with amber / orange / yellow accents, no red bands.
const PAL_ENEMY: Dictionary = {
	"suit": Color8(104, 96, 86), "suit2": Color8(58, 54, 50), "joint": Color8(44, 40, 38),
	"boot": Color8(36, 32, 30), "pack": Color8(62, 58, 54), "band": Color8(236, 150, 40),
	"visor": Color8(255, 196, 64), "glint": Color8(255, 236, 150), "mark": Color8(220, 110, 40),
	"belt": Color8(220, 110, 40),
}

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Height of a crew member in screen pixels for a tile width (28 -> 22, 20 -> 16).
static func body_h(tw: int) -> int:
	return int(round(float(tw) * 0.75))


## Image size and feet anchor for a tile width.
static func frame_size(tw: int) -> Vector2i:
	return Vector2i(tw + 4, body_h(tw) + tw / 2 + 6)


static func anchor(tw: int) -> Vector2i:
	var s: Vector2i = frame_size(tw)
	return Vector2i(s.x / 2, s.y - tw / 4 - 3)


## Body rect relative to the feet (for picking).
static func body_rect(tw: int) -> Rect2:
	var w: float = float(tw) * 0.42
	var h: float = float(body_h(tw)) + 1.0
	return Rect2(-w * 0.5, -h, w, h + 2.0)


## One frame: {"image": Image, "anchor": Vector2i}. `d` is the plan direction index (0 = +x,
## counting toward +y in 45 degree steps, as IsoShipPainter.dir8).
static func frame(is_enemy: bool, tw: int, d: int, anim: String, f: int) -> Dictionary:
	var n: int = int(ANIMS.get(anim, 1))
	var fi: int = posmod(f, n)
	var dd: int = posmod(d, DIRS)
	var key: String = "%d|%d|%d|%s|%d" % [int(is_enemy), tw, dd, anim, fi]
	if _cache.has(key):
		return _cache[key]
	var img: Image = _render(is_enemy, tw, dd, anim, fi)
	var out: Dictionary = {"image": img, "anchor": anchor(tw)}
	_cache[key] = out
	return out


## Sheet: rows = animations (idle, walk, work), columns = 8 directions x frames.
static func sheet(is_enemy: bool, tw: int) -> Image:
	var fs: Vector2i = frame_size(tw)
	var cols: int = DIRS * 4
	var img: Image = Image.create(cols * fs.x, 3 * fs.y, false, Image.FORMAT_RGBA8)
	var row: int = 0
	for anim: String in ["idle", "walk", "work"]:
		var col: int = 0
		for d: int in DIRS:
			for fi: int in int(ANIMS[anim]):
				var fr: Image = frame(is_enemy, tw, d, anim, fi)["image"]
				img.blend_rect(fr, Rect2i(Vector2i.ZERO, fs), Vector2i(col * fs.x, row * fs.y))
				col += 1
			col += 4 - int(ANIMS[anim])  # keep directions aligned across rows
		row += 1
	return img


# ---------------------------------------------------------------- model ----

## Boxes in the body frame: [centre_f, centre_r, half_f, half_r, z0, z1 (fractions of body_h),
## colour key, flags]. Returned per animation frame.
static func _parts(anim: String, f: int, is_enemy: bool) -> Array:
	var swing: float = 0.0
	var lift_l: float = 0.0
	var lift_r: float = 0.0
	var bob: float = 0.0
	if anim == "walk":
		swing = [1.0, 0.0, -1.0, 0.0][f]
		lift_l = 0.06 if f == 1 else 0.0
		lift_r = 0.06 if f == 3 else 0.0
		bob = 0.03 if f % 2 == 1 else 0.0
	elif anim == "idle":
		bob = 0.03 if f == 1 else 0.0
	var p: Array = []
	# Legs (dark undersuit) + boots; a walking stride moves them along forward.
	for side: int in [-1, 1]:
		var st: float = swing * float(side) * 0.09
		var lift: float = lift_l if side < 0 else lift_r
		p.append([st, 0.085 * float(side), 0.06, 0.042, lift, 0.12 + lift, "boot", 0])
		p.append([st * 0.8, 0.085 * float(side), 0.048, 0.04, 0.12 + lift, 0.42, "suit2", 0])
	var tz: float = -bob
	# Hips/belt, torso, chest mark (stencil plate), back pack.
	p.append([0.0, 0.0, 0.07, 0.12, 0.40 + tz, 0.47 + tz, "belt", 0])
	p.append([0.0, 0.0, 0.08, 0.12, 0.47 + tz, 0.74 + tz, "suit", 0])
	p.append([0.072, 0.035, 0.012, 0.035, 0.58 + tz, 0.67 + tz, "mark", 0])
	p.append([-0.115, 0.0, 0.045, 0.10, 0.48 + tz, 0.78 + tz, "pack", 0])
	# Arms: swing opposite the legs; work = both forearms forward at chest height.
	for side2: int in [-1, 1]:
		var r: float = 0.215 * float(side2)
		var a: float = 0.0 if anim == "work" else -swing * float(side2) * 0.08
		if anim == "work":
			var reach: float = 0.13 + (0.025 if f == 1 else 0.0)
			p.append([0.02, r, 0.042, 0.038, 0.52 + tz, 0.72 + tz, "suit2", 0])
			p.append([0.05 + reach * 0.5, r * 0.8, reach * 0.5 + 0.03, 0.034, 0.52 + tz, 0.59 + tz, "suit2", 0])
			p.append([0.07 + reach, r * 0.75, 0.03, 0.034, 0.50 + tz, 0.58 + tz, "joint", 0])
		else:
			p.append([a, r, 0.042, 0.038, 0.45 + tz, 0.72 + tz, "suit2", 0])
			p.append([a * 1.2, r, 0.038, 0.036, 0.39 + tz, 0.46 + tz, "joint", 0])
		# Shoulder pad with the arm band (player red, enemy amber).
		p.append([a * 0.5, r * 0.95, 0.06, 0.05, 0.70 + tz, 0.79 + tz, "suit", 0])
		p.append([a * 0.6, r * 1.0, 0.05, 0.045, 0.63 + tz, 0.70 + tz, "band", 0])
	# Neck ring, big helmet, visor on the front face; enemy crest lamp.
	p.append([0.0, 0.0, 0.05, 0.05, 0.74 + tz, 0.78 + tz, "joint", 0])
	p.append([0.01, 0.0, 0.11, 0.105, 0.78 + tz, 1.0 + tz, "suit", 0])
	p.append([0.115, 0.0, 0.012, 0.08, 0.83 + tz, 0.94 + tz, "visor", 1])
	if is_enemy:
		p.append([-0.02, 0.0, 0.03, 0.03, 1.0 + tz, 1.06 + tz, "band", 0])
	return p


# ---------------------------------------------------------------- raster ----

static func _render(is_enemy: bool, tw: int, d: int, anim: String, f: int) -> Image:
	var fs: Vector2i = frame_size(tw)
	var an: Vector2 = Vector2(anchor(tw))
	var img: Image = Image.create(fs.x, fs.y, false, Image.FORMAT_RGBA8)
	var pal: Dictionary = PAL_ENEMY if is_enemy else PAL_PLAYER
	var hgt: float = float(body_h(tw))
	# Widths read better a touch chunkier than true scale.
	var k: float = 1.45
	var ang: float = float(d) * PI / 4.0
	var fwd: Vector2 = Vector2(cos(ang), sin(ang))
	var rgt: Vector2 = Vector2(-fwd.y, fwd.x)
	var view: Vector2 = Vector2(1, 1).normalized()  # plan direction toward the viewer
	var light: Vector2 = Vector2(-1, 1).normalized()  # screen-left in plan space
	# Shadow ellipse under the feet.
	var rx: float = float(tw) * 0.22
	var ry: float = float(tw) * 0.11
	for y: int in range(int(an.y - ry) - 1, int(an.y + ry) + 2):
		for x: int in range(int(an.x - rx) - 1, int(an.x + rx) + 2):
			var dx: float = (float(x) + 0.5 - an.x) / rx
			var dy: float = (float(y) + 0.5 - an.y) / ry
			if dx * dx + dy * dy <= 1.0 and x >= 0 and y >= 0 and x < fs.x and y < fs.y:
				img.set_pixel(x, y, SHADOW)
	var parts: Array = _parts(anim, f, is_enemy)
	# Painter's order: far parts first (depth toward the viewer), then low before high.
	var order: Array = []
	for i: int in parts.size():
		var pr: Array = parts[i]
		var c: Vector2 = fwd * float(pr[0]) + rgt * float(pr[1])
		order.append([c.dot(view), float(pr[4]), i])
	order.sort_custom(func(a: Array, b: Array) -> bool:
		if absf(float(a[0]) - float(b[0])) > 0.01:
			return float(a[0]) < float(b[0])
		return float(a[1]) < float(b[1]))
	var body: Dictionary = {}  # opaque pixels (for the outline)
	for o: Array in order:
		var pr2: Array = parts[int(o[2])]
		var centre: Vector2 = fwd * float(pr2[0]) + rgt * float(pr2[1])
		var hf: Vector2 = fwd * float(pr2[2]) * k
		var hr: Vector2 = rgt * float(pr2[3]) * k
		var z0: float = float(pr2[4]) * hgt
		var z1: float = float(pr2[5]) * hgt
		var base: Color = pal[str(pr2[6])]
		# Side faces: +f, -f, +r, -r. Draw the ones facing the viewer, then the top.
		var faces: Array = [[hf, hr], [-hf, hr], [hr, hf], [-hr, hf]]
		for fc: Array in faces:
			var nrm: Vector2 = (fc[0] as Vector2)
			if nrm.normalized().dot(view) <= 0.02:
				continue
			var along: Vector2 = fc[1]
			var c0: Vector2 = centre + nrm
			var q: Array[Vector2] = [
				_proj(c0 - along, z0, tw, an), _proj(c0 + along, z0, tw, an),
				_proj(c0 + along, z1, tw, an), _proj(c0 - along, z1, tw, an)]
			var lit: float = nrm.normalized().dot(light)
			var col: Color = base.darkened(0.30 - 0.18 * lit) if lit < 0.5 else base.darkened(0.06)
			_fill(img, q, col, body)
		var top: Array[Vector2] = [
			_proj(centre - hf - hr, z1, tw, an), _proj(centre + hf - hr, z1, tw, an),
			_proj(centre + hf + hr, z1, tw, an), _proj(centre - hf + hr, z1, tw, an)]
		_fill(img, top, base.lightened(0.12), body)
	# Visor glint: one bright pixel on the visor when it faces the viewer.
	if fwd.dot(view) > 0.3:
		var g: Vector2 = _proj(fwd * (0.115 + 0.012 * k) + rgt * -0.04, 0.91 * hgt, tw, an)
		var gp: Vector2i = Vector2i(g.floor())
		if body.has(gp):
			img.set_pixelv(gp, pal["glint"])
	# Bold 1px ink outline around the body (not the shadow).
	var edge: Array[Vector2i] = []
	for kv: Variant in body.keys():
		var p: Vector2i = kv
		for nb: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var qn: Vector2i = p + nb
			if not body.has(qn) and qn.x >= 0 and qn.y >= 0 and qn.x < fs.x and qn.y < fs.y:
				edge.append(qn)
	for e: Vector2i in edge:
		img.set_pixelv(e, INK)
	return img


static func _proj(p: Vector2, z: float, tw: int, an: Vector2) -> Vector2:
	return an + Iso.to_screen(p, tw) - Vector2(0.0, z)


## Convex quad fill at pixel centres.
static func _fill(img: Image, q: Array[Vector2], col: Color, body: Dictionary) -> void:
	var lo: Vector2 = q[0]
	var hi: Vector2 = q[0]
	for v: Vector2 in q:
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	var area: float = 0.0
	for i: int in 4:
		area += q[i].cross(q[(i + 1) % 4])
	if absf(area) < 0.05:
		# Degenerate (edge-on) face: draw its outline points so thin parts don't vanish.
		for i2: int in 4:
			var a: Vector2 = q[i2]
			var b: Vector2 = q[(i2 + 1) % 4]
			var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
			for s: int in steps + 1:
				_put(img, Vector2i(a.lerp(b, float(s) / float(steps)).floor()), col, body)
		return
	var sgn: float = signf(area)
	for y: int in range(floori(lo.y), ceili(hi.y) + 1):
		for x: int in range(floori(lo.x), ceili(hi.x) + 1):
			var pt: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var inside: bool = true
			for j: int in 4:
				var e0: Vector2 = q[j]
				var e1: Vector2 = q[(j + 1) % 4]
				if (e1 - e0).cross(pt - e0) * sgn < -0.001:
					inside = false
					break
			if inside:
				_put(img, Vector2i(x, y), col, body)


static func _put(img: Image, p: Vector2i, col: Color, body: Dictionary) -> void:
	if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
		return
	img.set_pixelv(p, col)
	body[p] = true
