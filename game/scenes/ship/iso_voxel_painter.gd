class_name IsoVoxelPainter
extends RefCounted
## ISO-9 voxel-model pilot. One PDC turret and one reactor machine, built as a grid of unit
## cubes (round parts placed in polar coordinates) and drawn with the same 2:1 iso camera as
## IsoCrewPainter (a per-pixel inverse-mapped ray). Lighting is baked voxel AO plus a fixed
## tone per world-facing cube face; there is no dynamic light (ISO rule 11).
##
## This painter is not wired into the ship board. Call it from tests and the ISO-9 preview
## script only. All art is original (Burnfold navy steel).

const ELEV: float = PI / 6.0
const INK: Color = Color8(14, 16, 22)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.32)
## Edge length of one voxel in model units (1 unit = 1 screen px at tile width 28).
const VOX: float = 0.5
const DIRS: int = 8

## PDC used for the pilot: three barrels (the current painter collapses them in side views).
## Visual size matches IsoShipPainter.turret_image at r 0.45, len 1.0 (data len is unchanged).
const PDC: Dictionary = {"r": 0.45, "len": 1.0, "barrels": 3, "system": "pdc"}
const MACHINE: String = "reactor"

const PAL_PLAYER: Dictionary = {
	"steel": Color8(104, 110, 120), "steel_hi": Color8(150, 158, 168), "steel_lo": Color8(70, 76, 86),
	"zone": Color8(206, 72, 60), "dark": Color8(46, 50, 58), "muzzle": Color8(36, 38, 44),
	"core": Color8(130, 230, 255), "cap": Color8(196, 202, 208), "ring": Color8(58, 62, 72),
	"eng": Color8(230, 150, 52),
}
const PAL_ENEMY: Dictionary = {
	"steel": Color8(112, 100, 88), "steel_hi": Color8(158, 142, 120), "steel_lo": Color8(76, 66, 56),
	"zone": Color8(230, 150, 52), "dark": Color8(48, 40, 34), "muzzle": Color8(36, 32, 28),
	"core": Color8(255, 196, 96), "cap": Color8(200, 188, 168), "ring": Color8(62, 52, 44),
	"eng": Color8(230, 150, 52),
}
const EMISSIVE: Array[String] = ["core"]
## World-axis face tones (top, +x, -x, +y, -y, bottom). Lit as if from above and slightly +x.
const FACE_TONE: Dictionary = {
	Vector3i(0, 0, 1): 1.12, Vector3i(0, 0, -1): 0.32,
	Vector3i(1, 0, 0): 0.82, Vector3i(-1, 0, 0): 0.48,
	Vector3i(0, 1, 0): 0.58, Vector3i(0, -1, 0): 0.95,
}

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


# --------------------------------------------------------------- public API ----

## PDC turret toward plan direction `d` (0 = +x, 45 degree steps toward +y).
static func turret_image(d: int, tw: int, is_enemy: bool) -> Dictionary:
	var key: String = "pdc|%d|%d|%s" % [posmod(d, DIRS), tw, is_enemy]
	if _cache.has(key):
		return _cache[key]
	var g: Dictionary = _pdc_grid()
	var out: Dictionary = _render(g, tw, posmod(d, DIRS), is_enemy, true)
	_cache[key] = out
	return out


static func turret_sheet(tw: int, is_enemy: bool) -> Image:
	return _sheet(true, tw, is_enemy)


## ISO-9b: the PDC body only (pedestal, head and a short breech block, no barrel voxels), for
## the hybrid turret whose barrels are hand-placed pixel lines (IsoHybridTurret). Same camera,
## light and size as `turret_image`. Also returns the exact float anchor so callers can project
## model points with `project` and land on the same pixels as the body.
static func turret_body_image(d: int, tw: int, is_enemy: bool) -> Dictionary:
	var key: String = "pdc_body|%d|%d|%s" % [posmod(d, DIRS), tw, is_enemy]
	if _cache.has(key):
		return _cache[key]
	var out: Dictionary = _render(_pdc_body_grid(), tw, posmod(d, DIRS), is_enemy, true)
	_cache[key] = out
	return out


## Screen offset (px, from the render anchor) of a body-space model point at yaw `d`.
static func project(p: Vector3, d: int, tw: int) -> Vector2:
	var cam: Array[Vector3] = _basis()
	var w: Vector3 = Basis(Vector3(0, 0, 1), float(posmod(d, DIRS)) * PI / 4.0) * p
	return Vector2(w.dot(cam[0]), w.dot(cam[1])) * (float(tw) / 28.0)


## Reactor machine, facing the default board yaw (back-corner pose, no spin).
static func machine_image(tw: int, is_enemy: bool) -> Dictionary:
	var key: String = "reactor|%d|%s" % [tw, is_enemy]
	if _cache.has(key):
		return _cache[key]
	var out: Dictionary = _render(_reactor_grid(), tw, 0, is_enemy, false)
	_cache[key] = out
	return out


## Occupied voxels of a model, for the slice review sheet. Values are colour keys.
static func slices(kind: String) -> Dictionary:
	return _pdc_grid() if kind == "pdc" else _reactor_grid()


# ----------------------------------------------------------------- builder ----

## Put a voxel at the cube whose min corner is (ix, iy, iz) * VOX.
static func _put(g: Dictionary, ix: int, iy: int, iz: int, key: String) -> void:
	g[Vector3i(ix, iy, iz)] = key


## Axis-aligned box in model units (min inclusive, max exclusive), filled with `key`.
static func _box(g: Dictionary, a: Vector3, b: Vector3, key: String) -> void:
	var x0: int = floori(minf(a.x, b.x) / VOX)
	var y0: int = floori(minf(a.y, b.y) / VOX)
	var z0: int = floori(minf(a.z, b.z) / VOX)
	var x1: int = ceili(maxf(a.x, b.x) / VOX)
	var y1: int = ceili(maxf(a.y, b.y) / VOX)
	var z1: int = ceili(maxf(a.z, b.z) / VOX)
	for iz: int in range(z0, z1):
		for iy: int in range(y0, y1):
			for ix: int in range(x0, x1):
				_put(g, ix, iy, iz, key)


## Cylinder (or ring when `r_in` > 0) along `axis` ("x"/"y"/"z") through centre `c`.
## `h0`/`h1` are the extents along the axis. Round parts are placed by polar distance.
static func _cyl(g: Dictionary, axis: String, c: Vector3, r: float, h0: float, h1: float, key: String, r_in: float = 0.0) -> void:
	var r2: float = r * r
	var ri2: float = r_in * r_in
	var lo: float = minf(h0, h1)
	var hi: float = maxf(h0, h1)
	var pad: float = r + VOX
	var minp: Vector3 = c - Vector3(pad, pad, pad)
	var maxp: Vector3 = c + Vector3(pad, pad, pad)
	if axis == "x":
		minp.x = lo
		maxp.x = hi
	elif axis == "y":
		minp.y = lo
		maxp.y = hi
	else:
		minp.z = lo
		maxp.z = hi
	var x0: int = floori(minp.x / VOX)
	var y0: int = floori(minp.y / VOX)
	var z0: int = floori(minp.z / VOX)
	var x1: int = ceili(maxp.x / VOX)
	var y1: int = ceili(maxp.y / VOX)
	var z1: int = ceili(maxp.z / VOX)
	for iz: int in range(z0, z1):
		for iy: int in range(y0, y1):
			for ix: int in range(x0, x1):
				var p: Vector3 = Vector3((float(ix) + 0.5) * VOX, (float(iy) + 0.5) * VOX, (float(iz) + 0.5) * VOX)
				var along: float
				var rad2: float
				if axis == "x":
					along = p.x
					rad2 = (p.y - c.y) * (p.y - c.y) + (p.z - c.z) * (p.z - c.z)
				elif axis == "y":
					along = p.y
					rad2 = (p.x - c.x) * (p.x - c.x) + (p.z - c.z) * (p.z - c.z)
				else:
					along = p.z
					rad2 = (p.x - c.x) * (p.x - c.x) + (p.y - c.y) * (p.y - c.y)
				if along >= lo and along < hi and rad2 <= r2 and rad2 >= ri2:
					_put(g, ix, iy, iz, key)


## 3-barrel PDC. Barrels sit in a triangle so a side view still shows more than one tube
## (the current painter offsets them only in plan, so they stack into one line from the side).
static func _pdc_grid() -> Dictionary:
	var g: Dictionary = {}
	# Pedestal and rotating head, in model units (deck at z = 0, forward = +x).
	# Size matches IsoShipPainter at r 0.45, tw 28: base ~25px across, body ~7 model units tall.
	_cyl(g, "z", Vector3.ZERO, 12.0, 0.0, 3.0, "steel_lo")
	_cyl(g, "z", Vector3.ZERO, 10.0, 3.0, 4.0, "dark")
	_cyl(g, "z", Vector3.ZERO, 9.0, 4.0, 7.0, "steel")
	_cyl(g, "z", Vector3.ZERO, 7.5, 7.0, 8.5, "zone")
	# Triangular cluster: one barrel up, two down, so a side view still shows two tubes.
	var cluster: Vector3 = Vector3(3.0, 0.0, 6.0)
	var rad: float = 4.2
	var barrels: Array[Vector3] = [
		cluster + Vector3(0.0, 0.0, rad),
		cluster + Vector3(0.0, rad * 0.866, -rad * 0.5),
		cluster + Vector3(0.0, -rad * 0.866, -rad * 0.5),
	]
	for c: Vector3 in barrels:
		_cyl(g, "x", c, 1.45, 4.0, 20.0, "steel")
		_cyl(g, "x", c, 1.45, 17.5, 18.5, "dark")
		_cyl(g, "x", c, 1.1, 18.5, 21.0, "muzzle")
		_cyl(g, "x", c, 0.6, 19.5, 21.0, "dark")
	return g


## ISO-9b body: pedestal, head and a breech block where the barrel lines start. No barrel
## voxels: at 28px they turn to mush, so IsoHybridTurret draws them as pixel lines. Footprint
## and height follow the painted PDC (IsoShipPainter.turret_image at r 0.45: base about 0.38
## tile, head about 0.27 tile, 6px tall) so the barrels keep the painted length past the body.
static func _pdc_body_grid() -> Dictionary:
	var g: Dictionary = {}
	_cyl(g, "z", Vector3.ZERO, 8.5, 0.0, 2.5, "steel_lo")
	_cyl(g, "z", Vector3.ZERO, 7.5, 2.5, 3.5, "dark")
	_cyl(g, "z", Vector3.ZERO, 6.5, 3.5, 6.0, "steel")
	_cyl(g, "z", Vector3.ZERO, 5.5, 6.0, 7.5, "zone")
	_box(g, Vector3(3.0, -3.0, 3.5), Vector3(8.0, 3.0, 6.5), "dark")
	return g


## Reactor: glowing core, three restraint rings, steel skirt and a zone-coloured cap.
static func _reactor_grid() -> Dictionary:
	var g: Dictionary = {}
	# Engineering-orange cap (reactor zone), cyan core between three restraint rings.
	_cyl(g, "z", Vector3.ZERO, 11.0, 0.0, 4.0, "steel_lo")
	_cyl(g, "z", Vector3.ZERO, 7.2, 4.0, 20.0, "core")
	for k: int in 3:
		var z: float = 7.0 + 4.4 * float(k)
		_cyl(g, "z", Vector3.ZERO, 8.6, z, z + 1.4, "ring", 6.4)
	_cyl(g, "z", Vector3.ZERO, 9.0, 20.0, 21.5, "steel")
	_cyl(g, "z", Vector3.ZERO, 6.5, 21.5, 23.5, "eng")
	for i: int in 4:
		var a: float = (float(i) + 0.5) * PI * 0.5
		var f: Vector3 = Vector3(cos(a) * 9.0, sin(a) * 9.0, 0.0)
		_box(g, f + Vector3(-1.2, -1.2, 0.0), f + Vector3(1.2, 1.2, 4.5), "steel_hi")
	return g


# ----------------------------------------------------------------- render ----

static func _basis() -> Array[Vector3]:
	var R: Vector3 = Vector3(1, -1, 0).normalized()
	var Y: Vector3 = Vector3(sin(ELEV) / sqrt(2.0), sin(ELEV) / sqrt(2.0), -cos(ELEV))
	var V: Vector3 = Vector3(cos(ELEV) / sqrt(2.0), cos(ELEV) / sqrt(2.0), sin(ELEV))
	return [R, Y, V]


static func _bounds(g: Dictionary) -> AABB:
	var first: bool = true
	var b: AABB = AABB()
	for k: Variant in g.keys():
		var c: Vector3i = k
		var p: Vector3 = Vector3(c) * VOX
		var box: AABB = AABB(p, Vector3(VOX, VOX, VOX))
		b = box if first else b.merge(box)
		first = false
	return b


static func _render(g: Dictionary, tw: int, d: int, is_enemy: bool, with_shadow: bool) -> Dictionary:
	var pal: Dictionary = PAL_ENEMY if is_enemy else PAL_PLAYER
	var k: float = float(tw) / 28.0
	var cam: Array[Vector3] = _basis()
	var R: Vector3 = cam[0]
	var Y: Vector3 = cam[1]
	var V: Vector3 = cam[2]
	var yaw: float = float(d) * PI / 4.0
	var to_world: Basis = Basis(Vector3(0, 0, 1), yaw)
	var to_body: Basis = to_world.inverse()
	var dir_b: Vector3 = to_body * (-V)
	var aabb: AABB = _bounds(g)
	# Screen box of the eight AABB corners, plus a 2px outline pad and a shadow disc.
	var min_s: Vector2 = Vector2.ZERO
	var max_s: Vector2 = Vector2.ZERO
	var first: bool = true
	for i: int in 8:
		var c: Vector3 = aabb.position + aabb.size * Vector3(float(i & 1), float((i >> 1) & 1), float((i >> 2) & 1))
		var w: Vector3 = to_world * c
		var s: Vector2 = Vector2(w.dot(R), w.dot(Y)) * k
		min_s = s if first else min_s.min(s)
		max_s = s if first else max_s.max(s)
		first = false
	min_s -= Vector2(3, 3)
	max_s += Vector2(3, 3)
	if with_shadow:
		max_s.y = maxf(max_s.y, 4.0 * k)
		min_s.y = minf(min_s.y, -4.0 * k)
	var size: Vector2i = Vector2i(ceili(max_s.x - min_s.x) + 1, ceili(max_s.y - min_s.y) + 1)
	var an: Vector2 = Vector2(-min_s.x, -min_s.y)
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	if with_shadow:
		var rx: float = 6.4 * k
		var ry: float = rx * 0.5
		for sy: int in range(int(an.y - ry) - 1, int(an.y + ry) + 2):
			for sx: int in range(int(an.x - rx) - 1, int(an.x + rx) + 2):
				var dx: float = (float(sx) + 0.5 - an.x) / rx
				var dy: float = (float(sy) + 0.5 - an.y) / ry
				if dx * dx + dy * dy <= 1.0 and sx >= 0 and sy >= 0 and sx < size.x and sy < size.y:
					img.set_pixel(sx, sy, SHADOW)
	var ao: Dictionary = _bake_ao(g)
	var depth: Dictionary = {}
	for py: int in size.y:
		for px: int in size.x:
			var sx: float = (float(px) + 0.5 - an.x) / k
			var sy: float = (float(py) + 0.5 - an.y) / k
			var o_w: Vector3 = R * sx + Y * sy + V * 80.0
			var o: Vector3 = to_body * o_w
			var hit: Dictionary = _ray(g, o, dir_b)
			if hit.is_empty():
				continue
			var key: String = str(hit["key"])
			var base: Color = pal[key]
			var col: Color = base
			if not EMISSIVE.has(key):
				var fn: Vector3i = hit["face"]
				var nw: Vector3 = (to_world * Vector3(fn)).normalized()
				var face: Vector3i = _snap_face(nw)
				var tone: float = float(FACE_TONE.get(face, 0.7))
				var occ: float = float((ao.get(hit["cell"], {}) as Dictionary).get(fn, 0.0))
				col = _mix_tone(base, tone).darkened(occ * 0.28)
			img.set_pixel(px, py, col)
			depth[Vector2i(px, py)] = float(hit["t"])
	var edge: Array[Vector2i] = []
	for kv: Variant in depth.keys():
		var p: Vector2i = kv
		for nb: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + nb
			if not depth.has(q) and q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y:
				edge.append(q)
	for e: Vector2i in edge:
		img.set_pixelv(e, INK)
	return {"image": img, "anchor": Vector2i(roundi(an.x), roundi(an.y)), "anchor_f": an}


static func _mix_tone(base: Color, tone: float) -> Color:
	if tone >= 1.0:
		return base.lightened(clampf((tone - 1.0) * 2.0, 0.0, 0.25))
	if tone >= 0.7:
		return base.lerp(base.darkened(0.12), (1.0 - tone) / 0.3)
	return base.darkened(clampf((0.7 - tone) * 1.4, 0.0, 0.45))


static func _snap_face(n: Vector3) -> Vector3i:
	var ax: float = absf(n.x)
	var ay: float = absf(n.y)
	var az: float = absf(n.z)
	if az >= ax and az >= ay:
		return Vector3i(0, 0, 1 if n.z >= 0.0 else -1)
	if ax >= ay:
		return Vector3i(1 if n.x >= 0.0 else -1, 0, 0)
	return Vector3i(0, 1 if n.y >= 0.0 else -1, 0)


## For each occupied voxel, AO on each exposed face: share of the 8 around-face neighbours
## that are filled (0 = open, 1 = fully boxed in). Hidden faces are omitted.
static func _bake_ao(g: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var faces: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
		Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
	for kv: Variant in g.keys():
		var c: Vector3i = kv
		var rec: Dictionary = {}
		for f: Vector3i in faces:
			if g.has(c + f):
				continue
			var u: Vector3i = Vector3i(0, 1, 0) if f.x != 0 else (Vector3i(0, 0, 1) if f.y != 0 else Vector3i(1, 0, 0))
			var v: Vector3i = Vector3i(f.y * u.z - f.z * u.y, f.z * u.x - f.x * u.z, f.x * u.y - f.y * u.x)
			var n: int = 0
			for du: int in [-1, 1]:
				for dv: int in [-1, 1]:
					if g.has(c + f + u * du + v * dv) or g.has(c + u * du + v * dv):
						n += 1
			rec[f] = float(n) / 8.0
		out[c] = rec
	return out


## First voxel hit along `o` + t `d` (body space). Empty on a miss.
static func _ray(g: Dictionary, o: Vector3, d: Vector3) -> Dictionary:
	var aabb: AABB = _bounds(g).grow(VOX * 0.01)
	var t_enter: float = 0.0
	var t_exit: float = 1e8
	for a: int in 3:
		if absf(d[a]) < 1e-8:
			if o[a] < aabb.position[a] or o[a] >= aabb.end[a]:
				return {}
			continue
		var inv: float = 1.0 / d[a]
		var t0: float = (aabb.position[a] - o[a]) * inv
		var t1: float = (aabb.end[a] - o[a]) * inv
		if t0 > t1:
			var tmp: float = t0
			t0 = t1
			t1 = tmp
		t_enter = maxf(t_enter, t0)
		t_exit = minf(t_exit, t1)
		if t_enter > t_exit:
			return {}
	# Amanatides & Woo walk in voxel index space.
	var p: Vector3 = o + d * (t_enter + 1e-4)
	var ix: int = floori(p.x / VOX)
	var iy: int = floori(p.y / VOX)
	var iz: int = floori(p.z / VOX)
	var sx: int = 1 if d.x >= 0.0 else -1
	var sy: int = 1 if d.y >= 0.0 else -1
	var sz: int = 1 if d.z >= 0.0 else -1
	var t_delta: Vector3 = Vector3(
		VOX / maxf(1e-8, absf(d.x)),
		VOX / maxf(1e-8, absf(d.y)),
		VOX / maxf(1e-8, absf(d.z)))
	var next_b: Vector3 = Vector3(
		(float(ix + (1 if sx > 0 else 0)) * VOX - o.x) / (d.x if absf(d.x) > 1e-8 else 1e8),
		(float(iy + (1 if sy > 0 else 0)) * VOX - o.y) / (d.y if absf(d.y) > 1e-8 else 1e8),
		(float(iz + (1 if sz > 0 else 0)) * VOX - o.z) / (d.z if absf(d.z) > 1e-8 else 1e8))
	if absf(d.x) < 1e-8:
		next_b.x = 1e8
	if absf(d.y) < 1e-8:
		next_b.y = 1e8
	if absf(d.z) < 1e-8:
		next_b.z = 1e8
	var face: Vector3i = Vector3i.ZERO
	var t: float = t_enter
	var guard: int = 0
	while t <= t_exit and guard < 512:
		guard += 1
		var cell: Vector3i = Vector3i(ix, iy, iz)
		if g.has(cell):
			return {"key": g[cell], "cell": cell, "face": face if face != Vector3i.ZERO else Vector3i(0, 0, 1), "t": t}
		if next_b.x < next_b.y and next_b.x < next_b.z:
			t = next_b.x
			next_b.x += t_delta.x
			ix += sx
			face = Vector3i(-sx, 0, 0)
		elif next_b.y < next_b.z:
			t = next_b.y
			next_b.y += t_delta.y
			iy += sy
			face = Vector3i(0, -sy, 0)
		else:
			t = next_b.z
			next_b.z += t_delta.z
			iz += sz
			face = Vector3i(0, 0, -sz)
	return {}


static func _sheet(turret: bool, tw: int, is_enemy: bool) -> Image:
	var imgs: Array[Image] = []
	var cw: int = 0
	var ch: int = 0
	if turret:
		for d: int in DIRS:
			var im: Image = turret_image(d, tw, is_enemy)["image"]
			imgs.append(im)
			cw = maxi(cw, im.get_width())
			ch = maxi(ch, im.get_height())
	else:
		var im2: Image = machine_image(tw, is_enemy)["image"]
		imgs.append(im2)
		cw = im2.get_width()
		ch = im2.get_height()
	var cols: int = mini(4, imgs.size())
	var rows: int = int(ceili(float(imgs.size()) / float(cols)))
	var sheet: Image = Image.create(cw * cols, ch * rows, false, Image.FORMAT_RGBA8)
	for i: int in imgs.size():
		var im3: Image = imgs[i]
		var cell: Vector2i = Vector2i((i % cols) * cw, (i / cols) * ch)
		sheet.blit_rect(im3, Rect2i(Vector2i.ZERO, im3.get_size()),
			cell + Vector2i((cw - im3.get_width()) / 2, (ch - im3.get_height()) / 2))
	return sheet


## Top-down occupancy of every z-slice, packed left to right, for the review sheet.
static func slice_grid(kind: String, cell: int = 3) -> Image:
	var g: Dictionary = slices(kind)
	var mn: Vector3i = Vector3i.ZERO
	var mx: Vector3i = Vector3i.ZERO
	var first: bool = true
	for k: Variant in g.keys():
		var c: Vector3i = k
		mn = c if first else Vector3i(mini(mn.x, c.x), mini(mn.y, c.y), mini(mn.z, c.z))
		mx = c if first else Vector3i(maxi(mx.x, c.x), maxi(mx.y, c.y), maxi(mx.z, c.z))
		first = false
	var w: int = (mx.x - mn.x + 1) * cell
	var h: int = (mx.y - mn.y + 1) * cell
	var raw: int = mx.z - mn.z + 1
	var cols: int = mini(12, raw)
	var img: Image = Image.create(cols * (w + 2) + 2, h + 4, false, Image.FORMAT_RGBA8)
	img.fill(Color8(18, 20, 24))
	var pal: Dictionary = PAL_PLAYER
	for col_i: int in cols:
		var z0: int = mn.z + int(floor(float(col_i) * float(raw) / float(cols)))
		var z1: int = mn.z + int(floor(float(col_i + 1) * float(raw) / float(cols)))
		var ox: int = 2 + col_i * (w + 2)
		for iy: int in range(mn.y, mx.y + 1):
			for ix: int in range(mn.x, mx.x + 1):
				var key: String = ""
				for iz: int in range(z0, maxi(z0 + 1, z1)):
					var k2: Variant = g.get(Vector3i(ix, iy, iz), "")
					if str(k2) != "":
						key = str(k2)
				if key == "":
					continue
				var col: Color = pal[key]
				var px: int = ox + (ix - mn.x) * cell
				var py: int = 2 + (mx.y - iy) * cell
				for dy: int in cell:
					for dx: int in cell:
						if px + dx < img.get_width() and py + dy < img.get_height():
							img.set_pixel(px + dx, py + dy, col)
	return img


## Exploded side-on layers: each z-slab is drawn with the iso camera, shifted up the page.
static func explode_image(kind: String, tw: int = 28) -> Image:
	var g: Dictionary = slices(kind)
	var mn_z: int = 0
	var mx_z: int = 0
	var firstz: bool = true
	for k0: Variant in g.keys():
		var c0: Vector3i = k0
		mn_z = c0.z if firstz else mini(mn_z, c0.z)
		mx_z = c0.z if firstz else maxi(mx_z, c0.z)
		firstz = false
	var slabs: int = mini(6, mx_z - mn_z + 1)
	var zs: Dictionary = {}
	for k: Variant in g.keys():
		var c: Vector3i = k
		var si: int = int(floor(float(c.z - mn_z) * float(slabs) / float(mx_z - mn_z + 1)))
		if not zs.has(si):
			zs[si] = {}
		# Explode: sit this slab on the deck so the camera can see it.
		var lifted: Vector3i = Vector3i(c.x, c.y, c.z - (mn_z + si * int(ceili(float(mx_z - mn_z + 1) / float(slabs)))))
		(zs[si] as Dictionary)[lifted] = g[c]
	var keys: Array = zs.keys()
	keys.sort()
	var layers: Array[Dictionary] = []
	var cw: int = 0
	var ch: int = 0
	for z: Variant in keys:
		var fr: Dictionary = _render(zs[z], tw, 0 if kind != "pdc" else 1, false, false)
		layers.append(fr)
		cw = maxi(cw, (fr["image"] as Image).get_width())
		ch = maxi(ch, (fr["image"] as Image).get_height())
	var gap: int = maxi(6, ch / 5)
	var img: Image = Image.create(cw + 4, layers.size() * gap + ch + 4, false, Image.FORMAT_RGBA8)
	img.fill(Color8(18, 20, 24))
	for i: int in layers.size():
		var im: Image = layers[i]["image"]
		# Low z (the deck) sits at the bottom of the sheet.
		var at: Vector2i = Vector2i(2 + (cw - im.get_width()) / 2, 2 + (layers.size() - 1 - i) * gap)
		img.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), at)
	return img
