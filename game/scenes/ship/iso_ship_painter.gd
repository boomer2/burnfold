class_name IsoShipPainter
extends RefCounted
## ISO-1: a ship as an isometric cutaway slab board, painted into one image per panel.
## Cells of the hull are 2:1 tiles on a thick slab with visible side faces. Rooms are light
## tile groups (checkered so each cell reads), the back hull wall stands full height, room
## partitions and front edges are cut low, doors are gaps with an amber sill, and each room's
## machine is a block with its zone colour on top. Exterior modules (nacelles, pods, engines,
## radiators, turrets, antennas) are simple boxes and lines. Visual only; nothing here feeds
## the simulation. Palette, shapes and colours are Burnfold's own (grounded navy steel).

const INK: Color = Color8(12, 14, 19)
const SILL: Color = Color8(222, 160, 54)
const GLOW_PLAYER: Color = Color8(120, 200, 255)
const GLOW_ENEMY: Color = Color8(255, 176, 84)
const RAD_HOT: Color = Color8(214, 84, 52)
const RAD_COLD: Color = Color8(92, 98, 108)

## Zone colours on machine tops (command / weapons / engineering / support).
const ZONE: Dictionary = {
	"command": Color8(84, 148, 214),
	"weapons": Color8(206, 72, 60),
	"engineering": Color8(230, 150, 52),
	"support": Color8(104, 178, 110),
}
const SYSTEM_ZONE: Dictionary = {
	"bridge": "command", "railgun_mount": "weapons", "pdc": "weapons", "torpedo_bay": "weapons",
	"reactor": "engineering", "main_drive": "engineering", "radiators": "engineering",
	"fold_drive": "engineering", "life_support": "support", "brig": "support",
	"escape_pod": "support", "medbay": "support",
}
const PATCH_TONE: Dictionary = {
	"rust": Color8(132, 74, 46), "primer": Color8(150, 128, 92), "bare": Color8(170, 172, 168), "navy": Color8(58, 72, 96),
}
const POD_PAINT: Array[Color] = [Color8(150, 74, 44), Color8(58, 104, 112), Color8(176, 138, 58), Color8(92, 96, 100), Color8(74, 90, 62)]

## Player (cool steel) and enemy (warm, darker) palettes.
const PAL_PLAYER: Dictionary = {
	"deck_a": Color8(112, 122, 134), "deck_b": Color8(104, 114, 126),
	"floor_a": Color8(190, 194, 192), "floor_b": Color8(172, 177, 176), "seam": Color8(150, 156, 158),
	"slab_l": Color8(74, 82, 94), "slab_r": Color8(52, 58, 68), "rim": Color8(150, 160, 170),
	"wall_y": Color8(126, 134, 146), "wall_x": Color8(94, 102, 114), "cap": Color8(196, 202, 208),
	"cut": Color8(62, 68, 78), "armor": Color8(88, 96, 108),
}
const PAL_ENEMY: Dictionary = {
	"deck_a": Color8(120, 106, 90), "deck_b": Color8(112, 98, 84),
	"floor_a": Color8(178, 170, 156), "floor_b": Color8(162, 154, 140), "seam": Color8(140, 132, 120),
	"slab_l": Color8(84, 70, 58), "slab_r": Color8(60, 50, 42), "rim": Color8(158, 142, 120),
	"wall_y": Color8(134, 120, 104), "wall_x": Color8(102, 90, 78), "cap": Color8(200, 188, 168),
	"cut": Color8(70, 60, 52), "armor": Color8(96, 84, 72),
}

const OVERLAY_KINDS: Array[String] = ["turret", "antenna", "crate", "radiator"]
const TINT_KINDS: Array[String] = ["armor", "patch", "livery"]

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Pixel heights for a tile width (all scale with the tile).
static func heights(tw: int) -> Dictionary:
	var th: int = tw / 2
	return {
		"slab": maxi(4, th / 2 + 2),
		"wall": maxi(5, th),
		"part": maxi(2, th / 4 + 1),
		"stub": maxi(2, th / 4),
		"machine": maxi(4, (th * 3) / 4),
		"module": maxi(3, th / 2),
		"turret": maxi(3, th / 3 + 1),
	}


static func zone_of(system_id: String) -> String:
	return str(SYSTEM_ZONE.get(system_id, "support"))


## Hull cells: every room cell, plus cells whose centre is inside the exterior outline (or a
## one-cell deck ring around the rooms for ships without an exterior). Value: room dict or {}.
static func hull_cells(plan: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var rooms: Array = plan.get("rooms", [])
	for rv: Variant in rooms:
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var r: Rect2i = ShipLayout.rect(rv)
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				out[Vector2i(x, y)] = rv
	var ext: Dictionary = ShipPainter.exterior_of(plan)
	if not ext.is_empty():
		var poly: PackedVector2Array = PackedVector2Array()
		for pv: Variant in ext["outline"]:
			var a: Array = pv
			poly.append(Vector2(float(a[0]), float(a[1])))
		var b: Rect2 = Rect2(poly[0], Vector2.ZERO)
		for p: Vector2 in poly:
			b = b.expand(p)
		for y2: int in range(floori(b.position.y), ceili(b.end.y)):
			for x2: int in range(floori(b.position.x), ceili(b.end.x)):
				var c: Vector2i = Vector2i(x2, y2)
				if not out.has(c) and Geometry2D.is_point_in_polygon(Vector2(x2 + 0.5, y2 + 0.5), poly):
					out[c] = {}
	else:
		var ring: Array[Vector2i] = []
		for k: Variant in out.keys():
			var c2: Vector2i = k
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var n: Vector2i = c2 + Vector2i(dx, dy)
					if not out.has(n):
						ring.append(n)
		for n2: Vector2i in ring:
			out[n2] = {}
	return out


## Door edges between linked rooms, both directions: "ax,ay:bx,by".
static func door_edges(plan: Dictionary) -> Dictionary:
	var doors: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var rid: String = str((rv as Dictionary).get("id", ""))
		for other: Variant in (rv as Dictionary).get("links", []):
			var anchor: Dictionary = ShipLayout.link_anchor(plan, rid, str(other))
			if not anchor.is_empty():
				var a: Vector2i = anchor.get("a_cell", Vector2i.ZERO)
				var b: Vector2i = anchor.get("b_cell", Vector2i.ZERO)
				doors["%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]] = true
				doors["%d,%d:%d,%d" % [b.x, b.y, a.x, a.y]] = true
	return doors


static func _modules(plan: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ext: Dictionary = ShipPainter.exterior_of(plan)
	for mv: Variant in ext.get("modules", []):
		if typeof(mv) == TYPE_DICTIONARY:
			out.append(mv)
	return out


## Screen-space extent of the whole board (px, relative to the plan origin) at tile width `tw`.
## Radiators count fully deployed so the fit never jumps when they unfold.
static func extent(plan: Dictionary, tw: int) -> Rect2:
	var h: Dictionary = heights(tw)
	var r: Rect2 = Rect2()
	var first: bool = true
	var pts: Array[Vector2] = []
	for k: Variant in hull_cells(plan).keys():
		var c: Vector2i = k
		pts.append(Vector2(c))
		pts.append(Vector2(c) + Vector2(1, 1))
		pts.append(Vector2(c) + Vector2(1, 0))
		pts.append(Vector2(c) + Vector2(0, 1))
	for m: Dictionary in _modules(plan):
		if TINT_KINDS.has(str(m.get("kind", ""))):
			continue
		var mr: Rect2 = ShipPainter._module_rect(m, true)
		pts.append(mr.position)
		pts.append(mr.end)
		pts.append(Vector2(mr.position.x, mr.end.y))
		pts.append(Vector2(mr.end.x, mr.position.y))
	for p: Vector2 in pts:
		var s: Vector2 = Iso.to_screen(p, tw)
		r = Rect2(s, Vector2.ZERO) if first else r.expand(s)
		first = false
	var up: float = float(maxi(int(h["wall"]), int(h["machine"])) + 3)
	return Rect2(r.position.x - 2.0, r.position.y - up, r.size.x + 4.0, r.size.y + up + float(h["slab"]) + 3.0)


## Largest tile width (multiple of 4, TW_MIN..TW_MAX) whose board fits `avail`.
static func fit_tw(plan: Dictionary, avail: Vector2) -> int:
	var tw: int = Iso.TW_MAX
	while tw > Iso.TW_MIN:
		var e: Rect2 = extent(plan, tw)
		if e.size.x <= avail.x and e.size.y <= avail.y:
			return tw
		tw -= 4
	return Iso.TW_MIN


# ------------------------------------------------------------------ canvas ----

class _Canvas:
	var w: int
	var h: int
	var data: PackedByteArray

	func _init(width: int, height: int) -> void:
		w = width
		h = height
		data = PackedByteArray()
		data.resize(w * h * 4)
		data.fill(0)

	func put(x: int, y: int, c: Color) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		var i: int = (y * w + x) * 4
		data[i] = c.r8
		data[i + 1] = c.g8
		data[i + 2] = c.b8
		data[i + 3] = 255

	func alpha(x: int, y: int) -> int:
		if x < 0 or y < 0 or x >= w or y >= h:
			return 0
		return data[(y * w + x) * 4 + 3]

	## Scanline fill (pixel centres) of a convex screen-space polygon.
	func poly(pts: PackedVector2Array, c: Color) -> void:
		var y0: int = h
		var y1: int = -1
		for p: Vector2 in pts:
			y0 = mini(y0, floori(p.y))
			y1 = maxi(y1, ceili(p.y))
		y0 = maxi(y0, 0)
		y1 = mini(y1, h - 1)
		var n: int = pts.size()
		for y: int in range(y0, y1 + 1):
			var fy: float = float(y) + 0.5
			var lo: float = 1.0e9
			var hi: float = -1.0e9
			for i: int in n:
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % n]
				if (a.y <= fy and b.y > fy) or (b.y <= fy and a.y > fy):
					var x: float = a.x + (fy - a.y) / (b.y - a.y) * (b.x - a.x)
					lo = minf(lo, x)
					hi = maxf(hi, x)
			if hi < lo:
				continue
			for x2: int in range(ceili(lo - 0.5), floori(hi - 0.5) + 1):
				put(x2, y, c)

	func line(a: Vector2, b: Vector2, c: Color) -> void:
		var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
		for i: int in steps + 1:
			var p: Vector2 = a.lerp(b, float(i) / float(steps))
			put(floori(p.x), floori(p.y), c)

	func image() -> Image:
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)


# ------------------------------------------------------------------- paint ----

## `o`: pixel position of plan point (0, 0) inside the image. Cached per plan/size/state.
static func paint(plan: Dictionary, tw: int, o: Vector2i, size: Vector2i, is_enemy: bool, radiators_deployed: bool = false) -> Image:
	var key: String = "%s|%d|%d,%d|%d,%d|%s|%s" % [str(plan.get("id", "")), tw, o.x, o.y, size.x, size.y, is_enemy, radiators_deployed]
	if _cache.has(key):
		return _cache[key]
	var cv: _Canvas = _Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var pal: Dictionary = PAL_ENEMY if is_enemy else PAL_PLAYER
	var cells: Dictionary = hull_cells(plan)
	var doors: Dictionary = door_edges(plan)
	var mods: Array[Dictionary] = _modules(plan)
	var ext: Dictionary = ShipPainter.exterior_of(plan)
	var livery: Color = Color.html(str(ext.get("livery", "#b0342e")))
	var tints: Array[Dictionary] = []
	for m: Dictionary in mods:
		if TINT_KINDS.has(str(m.get("kind", ""))):
			tints.append(m)
	var order: Array[Vector2i] = []
	for k: Variant in cells.keys():
		order.append(k)
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Iso.depth(a) < Iso.depth(b))
	# Ordered modules go in after the last cell that is fully behind them.
	var after: Dictionary = {}  # cell index -> Array of modules
	var overlay: Array[Dictionary] = []
	var early: Array[Dictionary] = []
	for m2: Dictionary in mods:
		var kind: String = str(m2.get("kind", ""))
		if TINT_KINDS.has(kind):
			continue
		if OVERLAY_KINDS.has(kind):
			overlay.append(m2)
			continue
		var mr: Rect2 = ShipPainter._module_rect(m2, radiators_deployed)
		var idx: int = -1
		for i: int in order.size():
			var c: Vector2i = order[i]
			var behind: bool = (float(c.y + 1) <= mr.position.y + 0.01 and float(c.x) < mr.end.x) or (float(c.x + 1) <= mr.position.x + 0.01 and float(c.y) < mr.end.y)
			if behind:
				idx = i
		if idx < 0:
			early.append(m2)
		else:
			if not after.has(idx):
				after[idx] = []
			(after[idx] as Array).append(m2)
	var h: Dictionary = heights(tw)
	for m3: Dictionary in early:
		_draw_module(cv, m3, tw, o, h, pal, is_enemy, radiators_deployed)
	for i2: int in order.size():
		_draw_cell(cv, order[i2], cells, doors, tints, livery, tw, o, h, pal, is_enemy)
		if after.has(i2):
			for m4: Variant in after[i2]:
				_draw_module(cv, m4, tw, o, h, pal, is_enemy, radiators_deployed)
	# Machines after the floor pass (each sits in its room's back corner, against the back walls).
	var machines: Array[Dictionary] = []
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) == TYPE_DICTIONARY:
			machines.append(rv)
	machines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Iso.depth(ShipLayout.rect(a).position) < Iso.depth(ShipLayout.rect(b).position))
	for room: Dictionary in machines:
		_draw_machine(cv, room, tw, o, h, is_enemy)
	overlay.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: Rect2 = ShipPainter._module_rect(a, false)
		var rb: Rect2 = ShipPainter._module_rect(b, false)
		return ra.get_center().x + ra.get_center().y < rb.get_center().x + rb.get_center().y)
	for m5: Dictionary in overlay:
		_draw_module(cv, m5, tw, o, h, pal, is_enemy, radiators_deployed)
	_outline(cv)
	var img: Image = cv.image()
	_cache[key] = img
	return img


static func _n_screen(c: Vector2i, tw: int, o: Vector2i) -> Vector2i:
	return o + Vector2i((c.x - c.y) * Iso.half_w(tw), (c.x + c.y) * Iso.half_h(tw))


static func _p(p: Vector2, z: float, tw: int, o: Vector2i) -> Vector2:
	return Vector2(o) + Iso.to_screen(p, tw) - Vector2(0.0, z)


static func _deck_color(c: Vector2i, tints: Array[Dictionary], livery: Color, pal: Dictionary) -> Color:
	var col: Color = pal["deck_a"] if (c.x + c.y) % 2 == 0 else pal["deck_b"]
	var centre: Vector2 = Vector2(c) + Vector2(0.5, 0.5)
	for t: Dictionary in tints:
		var r: Rect2 = Rect2(float(t.get("x", 0)), float(t.get("y", 0)), float(t.get("w", 0)), float(t.get("h", 0)))
		if not r.grow(0.15).has_point(centre):
			continue
		match str(t.get("kind", "")):
			"armor":
				col = (pal["armor"] as Color) if (c.x + c.y) % 2 == 0 else (pal["armor"] as Color).darkened(0.06)
			"patch":
				col = PATCH_TONE.get(str(t.get("tone", "")), col)
			"livery":
				col = livery
				if str(t.get("style", "")) == "hazard" and (c.y % 2 == 0):
					col = Color8(30, 30, 30)
	return col


static func _draw_cell(cv: _Canvas, c: Vector2i, cells: Dictionary, doors: Dictionary, tints: Array[Dictionary], livery: Color, tw: int, o: Vector2i, h: Dictionary, pal: Dictionary, is_enemy: bool) -> void:
	var th: int = tw / 2
	var n: Vector2i = _n_screen(c, tw, o)
	var room: Dictionary = cells[c]
	var is_room: bool = not room.is_empty()
	var top: Color
	if is_room:
		top = pal["floor_a"] if (c.x + c.y) % 2 == 0 else pal["floor_b"]
	else:
		top = _deck_color(c, tints, livery, pal)
	# Top face.
	for r: int in th:
		var sp: Vector2i = Iso.row_span(r, tw)
		for x: int in range(sp.x, sp.y + 1):
			var col: Color = top
			if is_room and r < th / 2 and (x == sp.x or x == sp.y):
				col = pal["seam"]  # tile seam on the back edges keeps every cell readable
			cv.put(n.x + x, n.y + r, col)
	# Slab side faces where the board ends.
	var slab: int = int(h["slab"])
	var open_y: bool = not cells.has(c + Vector2i(0, 1))
	var open_x: bool = not cells.has(c + Vector2i(1, 0))
	var side_tint: Color = top if not is_room else (pal["deck_a"] as Color)
	for u: int in range(-(th - 1), th - 1):
		var left: bool = u < 0
		if (left and not open_y) or (not left and not open_x):
			continue
		var br: int = Iso.bottom_row(u, tw)
		var base: Color = pal["slab_l"] if left else pal["slab_r"]
		if not is_room and side_tint != (pal["deck_a"] as Color) and side_tint != (pal["deck_b"] as Color):
			base = side_tint.darkened(0.35 if left else 0.5)  # livery / patch carries down the side
		for k: int in range(1, slab + 1):
			var col2: Color = base
			if k == 1:
				col2 = pal["rim"]
			elif k == slab:
				col2 = base.darkened(0.35)
			cv.put(n.x + u, n.y + br + k, col2)
	if not is_room:
		return
	# Walls: back edges stand (full height on the hull side, low partitions between rooms),
	# front edges are cut low so the room stays open to the camera.
	var rid: String = str(room.get("id", ""))
	var zone: Color = ZONE[zone_of(str(room.get("system", "")))]
	for side: int in 2:
		var nb: Vector2i = c + (Vector2i(0, -1) if side == 0 else Vector2i(-1, 0))
		var other: Dictionary = cells.get(nb, {})
		if not other.is_empty() and str(other.get("id", "")) == rid:
			continue
		var partition: bool = not other.is_empty()
		var hh: int = int(h["part"]) if partition else int(h["wall"])
		var door: bool = doors.has("%d,%d:%d,%d" % [c.x, c.y, nb.x, nb.y])
		var face: Color = pal["wall_y"] if side == 0 else pal["wall_x"]
		var u0: int = 0 if side == 0 else -(th - 1)
		var u1: int = th - 2 if side == 0 else -1
		for u2: int in range(u0, u1 + 1):
			var tr: int = Iso.top_row(u2)
			var along: float = float(u2 - u0) / float(maxi(1, u1 - u0))
			if door and along > 0.22 and along < 0.78:
				cv.put(n.x + u2, n.y + tr, SILL)
				cv.put(n.x + u2, n.y + tr + 1, SILL.darkened(0.25))
				continue
			for k2: int in hh:
				var col3: Color = face
				if k2 == hh - 1:
					col3 = pal["cap"]
				elif not partition and k2 == hh / 2:
					col3 = zone.darkened(0.15)  # zone stripe along the back hull wall
				elif k2 == 0:
					col3 = face.darkened(0.25)
				cv.put(n.x + u2, n.y + tr - k2, col3)
	for side2: int in 2:
		var nb2: Vector2i = c + (Vector2i(0, 1) if side2 == 0 else Vector2i(1, 0))
		var other2: Dictionary = cells.get(nb2, {})
		if not other2.is_empty():
			continue  # another room draws its back partition there
		var s: int = int(h["stub"])
		var v0: int = -(th - 1) if side2 == 0 else 0
		var v1: int = -1 if side2 == 0 else th - 2
		for u3: int in range(v0, v1 + 1):
			var br2: int = Iso.bottom_row(u3, tw)
			for k3: int in s:
				cv.put(n.x + u3, n.y + br2 - k3, pal["cap"] if k3 == s - 1 else pal["cut"])


static func _box(cv: _Canvas, r: Rect2, z0: float, z1: float, tw: int, o: Vector2i, top: Color, left: Color, right: Color) -> void:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	cv.poly(PackedVector2Array([_p(Vector2(x0, y1), z0, tw, o), _p(Vector2(x1, y1), z0, tw, o), _p(Vector2(x1, y1), z1, tw, o), _p(Vector2(x0, y1), z1, tw, o)]), left)
	cv.poly(PackedVector2Array([_p(Vector2(x1, y0), z0, tw, o), _p(Vector2(x1, y1), z0, tw, o), _p(Vector2(x1, y1), z1, tw, o), _p(Vector2(x1, y0), z1, tw, o)]), right)
	cv.poly(PackedVector2Array([_p(Vector2(x0, y0), z1, tw, o), _p(Vector2(x1, y0), z1, tw, o), _p(Vector2(x1, y1), z1, tw, o), _p(Vector2(x0, y1), z1, tw, o)]), top)


## A long box shaded like a cylinder: three strips across its short axis.
static func _tube(cv: _Canvas, r: Rect2, z0: float, z1: float, tw: int, o: Vector2i, base: Color) -> void:
	_box(cv, r, z0, z1, tw, o, base, base.darkened(0.3), base.darkened(0.45))
	var along_x: bool = r.size.x >= r.size.y
	var mid: Rect2 = Rect2(r.position.x, r.position.y + r.size.y * 0.3, r.size.x, r.size.y * 0.4) if along_x else Rect2(r.position.x + r.size.x * 0.3, r.position.y, r.size.x * 0.4, r.size.y)
	var hi: Color = base.lightened(0.22)
	cv.poly(PackedVector2Array([_p(mid.position, z1, tw, o), _p(Vector2(mid.end.x, mid.position.y), z1, tw, o), _p(mid.end, z1, tw, o), _p(Vector2(mid.position.x, mid.end.y), z1, tw, o)]), hi)


static func _draw_module(cv: _Canvas, m: Dictionary, tw: int, o: Vector2i, h: Dictionary, pal: Dictionary, is_enemy: bool, radiators_deployed: bool) -> void:
	var kind: String = str(m.get("kind", ""))
	var slab: float = float(h["slab"])
	var mh: float = float(h["module"])
	var glow: Color = GLOW_ENEMY if is_enemy else GLOW_PLAYER
	var r: Rect2 = ShipPainter._module_rect(m, kind == "radiator" and radiators_deployed)
	match kind:
		"nacelle":
			_tube(cv, r, -slab + 1.0, mh, tw, o, pal["deck_a"])
		"pod":
			var col: Color = POD_PAINT[absi(int(r.position.x * 7.0 + r.position.y * 13.0)) % POD_PAINT.size()]
			_tube(cv, r, -slab + 1.0, mh, tw, o, col.darkened(0.08) if is_enemy else col)
		"engine":
			var bell: Color = Color8(70, 74, 82)
			_box(cv, r, -slab + 1.0, mh * 0.8, tw, o, bell.lightened(0.15), bell, bell.darkened(0.3))
			# Exhaust glow on the outward face.
			var d: String = str(m.get("dir", "w"))
			var g: Rect2 = r
			if d == "w":
				g = Rect2(r.position.x - 0.12, r.position.y + r.size.y * 0.2, 0.12, r.size.y * 0.6)
			elif d == "e":
				g = Rect2(r.end.x, r.position.y + r.size.y * 0.2, 0.12, r.size.y * 0.6)
			_box(cv, g, -slab * 0.5, mh * 0.6, tw, o, glow.lightened(0.3), glow, glow.darkened(0.15))
		"truss":
			_box(cv, r, -2.0, 1.0, tw, o, Color8(80, 84, 92), Color8(54, 58, 64), Color8(40, 42, 48))
		"radiator":
			var hot: Color = RAD_HOT if radiators_deployed else RAD_COLD
			_box(cv, r, 0.0, 1.0, tw, o, hot, hot.darkened(0.3), hot.darkened(0.45))
			if radiators_deployed:
				# Fin ribs across the panel.
				var ribs: int = maxi(2, int(r.size.x * 2.0)) if r.size.x >= r.size.y else maxi(2, int(r.size.y * 2.0))
				for i: int in ribs:
					var t: float = (float(i) + 0.5) / float(ribs)
					if r.size.x >= r.size.y:
						cv.line(_p(Vector2(r.position.x + r.size.x * t, r.position.y), 1.0, tw, o), _p(Vector2(r.position.x + r.size.x * t, r.end.y), 1.0, tw, o), hot.darkened(0.4))
					else:
						cv.line(_p(Vector2(r.position.x, r.position.y + r.size.y * t), 1.0, tw, o), _p(Vector2(r.end.x, r.position.y + r.size.y * t), 1.0, tw, o), hot.darkened(0.4))
		"turret":
			var c: Vector2 = Vector2(float(m.get("x", 0)), float(m.get("y", 0)))
			var rr: float = float(m.get("r", 0.5))
			var th2: float = float(h["turret"])
			var steel: Color = Color8(96, 102, 112) if not is_enemy else Color8(108, 96, 84)
			_box(cv, Rect2(c - Vector2(rr, rr) * 0.8, Vector2(rr, rr) * 1.6), 0.0, th2, tw, o, steel.lightened(0.2), steel, steel.darkened(0.3))
			var dv: Vector2 = ShipPainter._dir_vec(str(m.get("dir", "e")))
			var tip: Vector2 = c + dv * float(m.get("len", 1.0))
			var barrels: int = int(m.get("barrels", 1))
			var perp: Vector2 = Vector2(-dv.y, dv.x) * 0.12
			for b: int in barrels:
				var off: Vector2 = perp * (float(b) - float(barrels - 1) * 0.5) * 2.0
				cv.line(_p(c + off, th2 - 1.0, tw, o), _p(tip + off, th2 - 1.0, tw, o), INK)
				cv.line(_p(c + off, th2, tw, o), _p(tip + off, th2, tw, o), steel.lightened(0.1))
		"antenna":
			var a: Vector2 = Vector2(float(m.get("x", 0)), float(m.get("y", 0)))
			var a2: Vector2 = Vector2(float(m.get("x2", a.x)), float(m.get("y2", a.y)))
			cv.line(_p(a, 0.0, tw, o), _p(a2, mh * 1.5, tw, o), Color8(170, 172, 176))
			cv.put(floori(_p(a2, mh * 1.5, tw, o).x), floori(_p(a2, mh * 1.5, tw, o).y), glow)
		"crate":
			var cc: Color = POD_PAINT[absi(int(r.position.x * 11.0 + r.position.y * 5.0)) % POD_PAINT.size()]
			_box(cv, r, 0.0, mh * 0.7, tw, o, cc.lightened(0.15), cc.darkened(0.2), cc.darkened(0.4))
		_:
			_box(cv, r, -slab + 1.0, mh, tw, o, pal["deck_a"], pal["slab_l"], pal["slab_r"])


## A placeholder machine block in the room's back corner, zone colour on top.
static func _draw_machine(cv: _Canvas, room: Dictionary, tw: int, o: Vector2i, h: Dictionary, is_enemy: bool) -> void:
	var rc: Rect2i = ShipLayout.rect(room)
	var sys: String = str(room.get("system", ""))
	var zone: Color = ZONE[zone_of(sys)]
	var base: Color = Color8(84, 90, 100) if not is_enemy else Color8(92, 84, 76)
	var mh: float = float(h["machine"])
	var p: Vector2 = Vector2(rc.position)
	var r: Rect2 = Rect2(p + Vector2(0.18, 0.18), Vector2(0.64, 0.64))
	match sys:
		"railgun_mount":
			r = Rect2(p + Vector2(0.15, 0.25), Vector2(minf(1.7, float(rc.size.x) - 0.3), 0.5))
			mh *= 0.7
		"bridge":
			r = Rect2(p + Vector2(0.15, 0.15), Vector2(0.7, minf(1.7, float(rc.size.y) - 0.3)))
			mh *= 0.55
		"reactor":
			mh *= 1.3
		"radiators", "brig":
			mh *= 0.6
	_box(cv, r, 0.0, mh, tw, o, zone, base, base.darkened(0.3))
	# Light strip on the front face so the block reads as a machine, not a crate.
	var a: Vector2 = _p(Vector2(r.position.x + r.size.x * 0.2, r.end.y), mh * 0.5, tw, o)
	var b: Vector2 = _p(Vector2(r.position.x + r.size.x * 0.8, r.end.y), mh * 0.5, tw, o)
	cv.line(a, b, zone.lightened(0.35))


## Bold 1px ink outline around everything (the board reads against space).
static func _outline(cv: _Canvas) -> void:
	var edge: Array[Vector2i] = []
	for y: int in cv.h:
		for x: int in cv.w:
			if cv.alpha(x, y) != 0:
				continue
			if cv.alpha(x - 1, y) != 0 or cv.alpha(x + 1, y) != 0 or cv.alpha(x, y - 1) != 0 or cv.alpha(x, y + 1) != 0:
				edge.append(Vector2i(x, y))
	for e: Vector2i in edge:
		cv.put(e.x, e.y, INK)
