class_name IsoShipPainter
extends RefCounted
## ISO-1: a ship as an isometric cutaway slab board, painted into one image per panel.
## Cells of the hull are 2:1 tiles on a thick slab with visible side faces. Rooms are light
## tile groups (checkered so each cell reads), the back hull wall stands full height, room
## partitions and front edges are cut low, doors are gaps with an amber sill, and each room's
## machine is a block with its zone colour on top. Exterior modules (nacelles, pods, engines,
## radiators, turrets, antennas) are simple boxes and lines. Visual only; nothing here feeds
## the simulation. Palette, shapes and colours are Burnfold's own (grounded navy steel).
## SH (Space Haven-like target, Art-SH-1..12 in docs/ART_DIRECTION.md): dark navy room floors tinted
## per system, steel-blue walls with cyan light strips on top, amber door lamps, dense per-room
## equipment against the back walls, a lit hull edge and glowing engine rings. All drawn here.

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

## Player (cool steel) and enemy (warm, darker) palettes. ISO-era light set: still used by the CQB
## board painter (IsoCqbPainter); the ship board uses the SH set below.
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
## Art-SH-1: ship-board palettes (dark navy steel, cyan light strips; enemy warm plum and amber).
const PAL_SH_PLAYER: Dictionary = {
	"deck_a": Color8(30, 44, 64), "deck_b": Color8(27, 40, 59), "deck_line": Color8(30, 96, 120),
	"seam_dark": 0.62, "inset": Color8(255, 255, 255),
	"slab_l": Color8(78, 96, 128), "slab_r": Color8(46, 58, 86), "rim": Color8(148, 170, 196),
	"strip": Color8(70, 210, 240), "led": Color8(255, 190, 80),
	"wall_y": Color8(60, 78, 110), "wall_x": Color8(38, 48, 76), "cap": Color8(112, 134, 164),
	"part_y": Color8(30, 46, 78), "part_x": Color8(22, 32, 56), "part_cap": Color8(120, 214, 240),
	"cut": Color8(30, 46, 78), "stub_cap": Color8(60, 150, 190), "armor": Color8(50, 62, 86),
	"steel": Color8(84, 98, 124), "screen": Color8(110, 220, 240),
}
const PAL_SH_ENEMY: Dictionary = {
	"deck_a": Color8(50, 42, 54), "deck_b": Color8(46, 38, 50), "deck_line": Color8(96, 64, 70),
	"seam_dark": 0.62, "inset": Color8(255, 236, 220),
	"slab_l": Color8(98, 84, 92), "slab_r": Color8(64, 52, 62), "rim": Color8(168, 150, 150),
	"strip": Color8(240, 150, 70), "led": Color8(255, 110, 80),
	"wall_y": Color8(84, 70, 84), "wall_x": Color8(58, 46, 60), "cap": Color8(150, 128, 136),
	"part_y": Color8(52, 40, 56), "part_x": Color8(40, 30, 44), "part_cap": Color8(240, 160, 90),
	"cut": Color8(52, 40, 56), "stub_cap": Color8(190, 110, 70), "armor": Color8(74, 60, 66),
	"steel": Color8(100, 88, 96), "screen": Color8(240, 190, 90),
}
## Art-SH-2: room floors are dark plates tinted per system (player); enemy floors use the warm set.
const SYSTEM_FLOOR: Dictionary = {
	"bridge": Color8(40, 66, 104), "railgun_mount": Color8(44, 56, 74), "pdc": Color8(50, 54, 70),
	"torpedo_bay": Color8(50, 54, 70), "reactor": Color8(46, 42, 80), "main_drive": Color8(64, 52, 52),
	"radiators": Color8(44, 60, 72), "fold_drive": Color8(56, 44, 90), "life_support": Color8(28, 88, 90),
	"brig": Color8(74, 60, 70), "escape_pod": Color8(52, 64, 84), "medbay": Color8(150, 170, 182),
}
const SYSTEM_FLOOR_ENEMY: Dictionary = {
	"bridge": Color8(74, 56, 84), "railgun_mount": Color8(70, 60, 74), "pdc": Color8(70, 60, 74),
	"torpedo_bay": Color8(70, 60, 74), "reactor": Color8(96, 56, 70), "main_drive": Color8(80, 60, 60),
	"radiators": Color8(76, 62, 62), "fold_drive": Color8(82, 54, 92), "life_support": Color8(56, 76, 70),
	"brig": Color8(88, 74, 64), "escape_pod": Color8(70, 64, 70), "medbay": Color8(150, 140, 140),
}
## Art-SH-3: baked ambient light per system (a soft lerp toward this, strongest at the room centre).
const SYSTEM_GLOW: Dictionary = {
	"bridge": Color8(70, 130, 255), "reactor": Color8(110, 60, 200), "life_support": Color8(20, 140, 140),
	"main_drive": Color8(255, 130, 40), "fold_drive": Color8(150, 90, 230), "medbay": Color8(180, 220, 255),
	"railgun_mount": Color8(255, 120, 70), "pdc": Color8(255, 120, 70), "torpedo_bay": Color8(255, 120, 70),
	"radiators": Color8(255, 110, 60), "brig": Color8(255, 160, 90), "escape_pod": Color8(90, 170, 230),
}
const GLOW_MIX: float = 0.22
const DOOR_LAMP: Color = Color8(255, 170, 60)
const ENGINE_RING: Color = Color8(120, 220, 255)
const ENGINE_CORE: Color = Color8(230, 250, 255)
const ENGINE_RING_ENEMY: Color = Color8(255, 170, 90)

const OVERLAY_KINDS: Array[String] = ["turret", "antenna", "crate", "radiator"]
## ISO-2: room floors take this much of their zone colour.
const FLOOR_ZONE_MIX: float = 0.12
const WINDOW_PLAYER: Color = Color8(150, 214, 236)
const WINDOW_ENEMY: Color = Color8(236, 186, 104)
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
		"part": maxi(3, th / 2),
		"hull": maxi(6, (th * 5) / 4),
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
	var ext: Dictionary = ShipExterior.exterior_of(plan)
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
	var ext: Dictionary = ShipExterior.exterior_of(plan)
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
		var mr: Rect2 = ShipExterior.module_rect(m, true)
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

	## Alpha-blend `c` over what is there (used by hazard overlays).
	func put_a(x: int, y: int, c: Color) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		var i: int = (y * w + x) * 4
		var da: float = float(data[i + 3]) / 255.0
		if da <= 0.0:
			data[i] = c.r8
			data[i + 1] = c.g8
			data[i + 2] = c.b8
			data[i + 3] = c.a8
			return
		var dst: Color = Color8(data[i], data[i + 1], data[i + 2])
		var out: Color = dst.lerp(Color(c.r, c.g, c.b), c.a)
		data[i] = out.r8
		data[i + 1] = out.g8
		data[i + 2] = out.b8
		data[i + 3] = maxi(data[i + 3], c.a8)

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
## ISO-2: turrets are separate 8-direction sprites, so the board leaves them out unless
## `with_turrets` (sheets / tests).
static func paint(plan: Dictionary, tw: int, o: Vector2i, size: Vector2i, is_enemy: bool, radiators_deployed: bool = false, with_turrets: bool = false) -> Image:
	var key: String = "%s|%d|%d,%d|%d,%d|%s|%s|%s|%s" % [str(plan.get("id", "")), tw, o.x, o.y, size.x, size.y, is_enemy, radiators_deployed, with_turrets, omit_badges]
	if _cache.has(key):
		return _cache[key]
	var cv: _Canvas = _Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var pal: Dictionary = PAL_SH_ENEMY if is_enemy else PAL_SH_PLAYER
	var cells: Dictionary = hull_cells(plan)
	var doors: Dictionary = door_edges(plan)
	var mods: Array[Dictionary] = _modules(plan)
	var ext: Dictionary = ShipExterior.exterior_of(plan)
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
		if kind == "turret" and not with_turrets:
			continue
		if OVERLAY_KINDS.has(kind):
			overlay.append(m2)
			continue
		var mr: Rect2 = ShipExterior.module_rect(m2, radiators_deployed)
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
		_draw_dressing(cv, room, cells, doors, tw, o, h, pal, is_enemy)
	for room2: Dictionary in machines:
		_draw_machine(cv, room2, tw, o, h, is_enemy)
	overlay.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: Rect2 = ShipExterior.module_rect(a, false)
		var rb: Rect2 = ShipExterior.module_rect(b, false)
		return ra.get_center().x + ra.get_center().y < rb.get_center().x + rb.get_center().y)
	for m5: Dictionary in overlay:
		_draw_module(cv, m5, tw, o, h, pal, is_enemy, radiators_deployed)
	_outline(cv)
	# Art-SH-7: engine exhaust rings glow past the outline (soft, alpha-blended over space).
	for m6: Dictionary in mods:
		if str(m6.get("kind", "")) == "engine":
			_engine_glow(cv, m6, tw, o, h, is_enemy)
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
				col = (PATCH_TONE.get(str(t.get("tone", "")), col) as Color).darkened(0.45)
			"livery":
				col = livery.darkened(0.35)
				if str(t.get("style", "")) == "hazard" and (c.y % 2 == 0):
					col = Color8(30, 30, 30)
	return col


static func _draw_cell(cv: _Canvas, c: Vector2i, cells: Dictionary, doors: Dictionary, tints: Array[Dictionary], livery: Color, tw: int, o: Vector2i, h: Dictionary, pal: Dictionary, is_enemy: bool) -> void:
	var th: int = tw / 2
	var n: Vector2i = _n_screen(c, tw, o)
	var room: Dictionary = cells[c]
	var is_room: bool = not room.is_empty()
	var top: Color
	var sys_id: String = str(room.get("system", "")) if is_room else ""
	var par: bool = (c.x + c.y) % 2 == 0
	if is_room:
		var fl: Dictionary = SYSTEM_FLOOR_ENEMY if is_enemy else SYSTEM_FLOOR
		top = fl.get(sys_id, pal["deck_a"])
		if sys_id == "medbay":
			top = top if par else top.lerp(Color8(60, 80, 100), 0.16)
		elif not par:
			top = top.darkened(0.07)
		# Art-SH-3: baked ambient glow toward the room centre.
		var rr: Rect2 = Rect2(ShipLayout.rect(room))
		var dist: float = (Vector2(c) + Vector2(0.5, 0.5)).distance_to(rr.get_center()) / maxf(1.0, maxf(rr.size.x, rr.size.y) * 0.75)
		top = top.lerp(SYSTEM_GLOW.get(sys_id, top), GLOW_MIX * clampf(1.0 - dist, 0.0, 1.0))
	else:
		top = _deck_color(c, tints, livery, pal)
	var hs: int = _hash(c.x, c.y, 29 if is_enemy else 23)
	var hazard: bool = is_room and (sys_id == "main_drive" or sys_id == "reactor") and posmod(c.x - c.y, 4) == 0
	var inset_col: Color = (pal["deck_line"] as Color) if not is_room else top.lerp(pal["inset"], 0.08)
	var speck: bool = hs % 5 == 0
	var ins: int = maxi(1, th / 7)
	# Art-SH-2: each tile is a plate with a dark seam, a lighter inset rim and the odd speck;
	# corridor deck has a teal inset; engine-room plates carry amber hazard slashes.
	for r: int in th:
		var sp: Vector2i = Iso.row_span(r, tw)
		var inset_r: bool = r == ins or r == th - 1 - ins
		for x: int in range(sp.x, sp.y + 1):
			var col: Color = top
			if x == sp.x or x == sp.y:
				col = top.darkened(1.0 - float(pal["seam_dark"]))
			elif tw >= 16 and ((inset_r and x > sp.x + 1 and x < sp.y - 1) or ((x == sp.x + 2 or x == sp.y - 2) and r > ins and r < th - 1 - ins)):
				col = inset_col
			elif hazard and posmod(x - r * 2, 7) == 0 and r > ins and r < th - 1 - ins:
				col = Color8(170, 112, 46)
			elif speck and r == th / 2 and x == 0:
				col = top.lightened(0.25)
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
		# Art-SH-6: the hull edge carries a lit strip near the bottom and amber running lights.
		var led: bool = slab >= 5 and hs % 2 == 0 and (u == -th / 2 or u == th / 2 - 1)
		for k: int in range(1, slab + 1):
			var col2: Color = base
			if k == 1:
				col2 = pal["rim"]
			elif k == slab:
				col2 = base.darkened(0.35)
			elif k == slab - 2 and slab >= 5:
				col2 = (pal["strip"] as Color).darkened(0.0 if left else 0.3)
			elif u == -(th - 1) or u == 0:
				col2 = base.darkened(0.2)  # panel joint at each cell
			elif led and k == 2:
				col2 = pal["led"]
			cv.put(n.x + u, n.y + br + k, col2)
	_hull_walls(cv, c, cells, n, tw, h, pal, hs)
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
		if not cells.has(nb):
			continue  # Art-SH-4: the outer hull wall (_hull_walls) stands there
		var partition: bool = not other.is_empty()
		var hh: int = int(h["part"]) if partition else int(h["wall"])
		var door: bool = doors.has("%d,%d:%d,%d" % [c.x, c.y, nb.x, nb.y])
		var face: Color = (pal["wall_y"] if side == 0 else pal["wall_x"]) if not partition else (pal["part_y"] if side == 0 else pal["part_x"])
		var u0: int = 0 if side == 0 else -(th - 1)
		var u1: int = th - 2 if side == 0 else -1
		for u2: int in range(u0, u1 + 1):
			var tr: int = Iso.top_row(u2)
			var along: float = float(u2 - u0) / float(maxi(1, u1 - u0))
			if door and along > 0.22 and along < 0.78:
				cv.put(n.x + u2, n.y + tr, SILL)
				cv.put(n.x + u2, n.y + tr + 1, SILL.darkened(0.25))
				continue
			if door and (absf(along - 0.18) < 0.05 or absf(along - 0.82) < 0.05):
				# Door posts frame the gap so the opening reads at 1x.
				var ph: int = hh + 3
				for kp: int in ph:
					cv.put(n.x + u2, n.y + tr - kp, DOOR_LAMP if kp >= ph - 2 else (pal["steel"] as Color).darkened(0.1 if side == 0 else 0.35))
				continue
			for k2: int in hh:
				var col3: Color = face
				if k2 == hh - 1:
					col3 = pal["part_cap"] if partition else pal["cap"]
				elif partition and k2 == hh - 2:
					col3 = (pal["part_cap"] as Color).darkened(0.45)
				elif not partition and k2 == hh - 3:
					col3 = (pal["strip"] as Color).darkened(0.1 if side == 0 else 0.35)  # Art-SH-4: cyan light strip
				elif not partition and posmod(u2, 5) == 0 and k2 > 0:
					col3 = face.darkened(0.14)  # wall ribs
				elif not partition and k2 == hh - 3 and posmod(u2, 10) == 7:
					col3 = zone.lightened(0.45)  # small status lamp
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
				cv.put(n.x + u3, n.y + br2 - k3, pal["stub_cap"] if k3 == s - 1 else pal["cut"])


## Art-SH-4: the outer hull stands as a tall wall on the back edges of the board (steel panels, ribs,
## a light cap and the odd amber lamp) and a low lit lip on the front edges, so rooms read as a
## cutaway box with wall height. Back walls only hide what lies behind the hull.
static func _hull_walls(cv: _Canvas, c: Vector2i, cells: Dictionary, n: Vector2i, tw: int, h: Dictionary, pal: Dictionary, hs: int) -> void:
	var th: int = tw / 2
	var hh: int = int(h["hull"])
	for side: int in 2:
		var nb: Vector2i = c + (Vector2i(0, -1) if side == 0 else Vector2i(-1, 0))
		if cells.has(nb):
			continue
		var face: Color = pal["wall_y"] if side == 0 else pal["wall_x"]
		var u0: int = 0 if side == 0 else -(th - 1)
		var u1: int = th - 2 if side == 0 else -1
		for u: int in range(u0, u1 + 1):
			var tr: int = Iso.top_row(u)
			for k: int in hh:
				var col: Color = face
				if k == hh - 1:
					col = pal["rim"]
				elif k == hh - 2:
					col = pal["cap"]
				elif posmod(u, 6) == 0:
					col = face.darkened(0.18)  # panel ribs
				elif k == hh / 2 and posmod(u, 6) == 3:
					col = face.lightened(0.12)
				elif k == hh - 4 and hs % 3 == 0 and u == (u0 + u1) / 2:
					col = pal["led"]
				elif k == 0:
					col = face.darkened(0.3)
				cv.put(n.x + u, n.y + tr - k, col)
	for side2: int in 2:
		var nb2: Vector2i = c + (Vector2i(0, 1) if side2 == 0 else Vector2i(1, 0))
		if cells.has(nb2):
			continue
		var v0: int = -(th - 1) if side2 == 0 else 0
		var v1: int = -1 if side2 == 0 else th - 2
		for u2: int in range(v0, v1 + 1):
			var br: int = Iso.bottom_row(u2, tw)
			for k2: int in 3:
				cv.put(n.x + u2, n.y + br - k2, pal["strip"] if k2 == 2 else (pal["slab_l"] if side2 == 0 else pal["slab_r"]))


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


## Ring bands across a tube/box's long axis (container joints, nacelle frames).
static func _bands(cv: _Canvas, r: Rect2, z0: float, z1: float, tw: int, o: Vector2i, col: Color, step: float) -> void:
	var along_x: bool = r.size.x >= r.size.y
	var ln: float = r.size.x if along_x else r.size.y
	var n: int = int(ln / step)
	for i: int in range(1, n + 1):
		var t: float = float(i) * ln / float(n + 1)
		if along_x:
			var x: float = r.position.x + t
			cv.line(_p(Vector2(x, r.position.y), z1, tw, o), _p(Vector2(x, r.end.y), z1, tw, o), col)
			cv.line(_p(Vector2(x, r.end.y), z1, tw, o), _p(Vector2(x, r.end.y), z0, tw, o), col)
		else:
			var y: float = r.position.y + t
			cv.line(_p(Vector2(r.position.x, y), z1, tw, o), _p(Vector2(r.end.x, y), z1, tw, o), col)
			cv.line(_p(Vector2(r.end.x, y), z1, tw, o), _p(Vector2(r.end.x, y), z0, tw, o), col)


static func _draw_module(cv: _Canvas, m: Dictionary, tw: int, o: Vector2i, h: Dictionary, pal: Dictionary, is_enemy: bool, radiators_deployed: bool) -> void:
	var kind: String = str(m.get("kind", ""))
	var slab: float = float(h["slab"])
	var mh: float = float(h["module"])
	var glow: Color = GLOW_ENEMY if is_enemy else GLOW_PLAYER
	var r: Rect2 = ShipExterior.module_rect(m, kind == "radiator" and radiators_deployed)
	match kind:
		"nacelle":
			_tube(cv, r, -slab + 1.0, mh, tw, o, pal["slab_l"])
			_bands(cv, r, -slab + 1.0, mh, tw, o, pal["strip"], 0.9)
		"pod":
			var col: Color = POD_PAINT[absi(int(r.position.x * 7.0 + r.position.y * 13.0)) % POD_PAINT.size()]
			_tube(cv, r, -slab + 1.0, mh, tw, o, col.darkened(0.08) if is_enemy else col)
			_bands(cv, r, -slab + 1.0, mh, tw, o, Color8(30, 30, 34), 1.1)
		"engine":
			var bell: Color = (pal["slab_r"] as Color).lightened(0.1)
			_box(cv, r, -slab + 1.0, mh * 0.8, tw, o, bell.lightened(0.15), bell, bell.darkened(0.3))
			_bands(cv, r, -slab + 1.0, mh * 0.8, tw, o, bell.darkened(0.45), 0.35)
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
			# Lattice: zigzag across the beam.
			var steps: int = maxi(2, int(maxf(r.size.x, r.size.y) * 2.0))
			for i: int in steps:
				var t0: float = float(i) / float(steps)
				var t1: float = float(i + 1) / float(steps)
				var a0: Vector2 = Vector2(r.position.x + r.size.x * t0, r.position.y) if r.size.x >= r.size.y else Vector2(r.position.x, r.position.y + r.size.y * t0)
				var a1: Vector2 = Vector2(r.position.x + r.size.x * t1, r.end.y) if r.size.x >= r.size.y else Vector2(r.end.x, r.position.y + r.size.y * t1)
				cv.line(_p(a0, 1.0, tw, o), _p(a1, 1.0, tw, o), Color8(120, 124, 132))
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
			var dv: Vector2 = ShipExterior.dir_vec(str(m.get("dir", "e")))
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


# ---------------------------------------------------------------- dressing ----

## Art-SH-5: dense, non-interactive equipment along each room's back walls (the room's machine keeps
## its back corner; door cells stay clear). Kinds follow the room's zone; picks are hashed per cell
## so a board always looks the same. Visual only: picking and the sim ignore it.
static func _draw_dressing(cv: _Canvas, room: Dictionary, cells: Dictionary, doors: Dictionary, tw: int, o: Vector2i, h: Dictionary, pal: Dictionary, is_enemy: bool) -> void:
	if tw < 14:
		return
	var rc: Rect2i = ShipLayout.rect(room)
	var sys: String = str(room.get("system", ""))
	var zone: String = zone_of(sys)
	var rid: String = str(room.get("id", ""))
	var spots: Array[Dictionary] = []
	for y: int in range(rc.position.y, rc.end.y):
		for x: int in range(rc.position.x, rc.end.x):
			var c: Vector2i = Vector2i(x, y)
			var rel: Vector2i = c - rc.position
			if rel.x <= 1 and rel.y <= 1:
				continue  # the machine's corner
			if _near_door(c, doors):
				continue
			var back_y: bool = rel.y == 0 and str((cells.get(c + Vector2i(0, -1), {}) as Dictionary).get("id", "")) != rid
			var back_x: bool = rel.x == 0 and str((cells.get(c + Vector2i(-1, 0), {}) as Dictionary).get("id", "")) != rid
			if not back_y and not back_x:
				continue
			var hs: int = _hash(x, y, 41 if is_enemy else 37)
			if hs % 10 < 2:
				continue
			spots.append({"c": c, "along_x": back_y, "hs": hs})
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Iso.depth(a["c"]) < Iso.depth(b["c"]))
	for sp: Dictionary in spots:
		_prop(cv, sp["c"], bool(sp["along_x"]), int(sp["hs"]), zone, sys, tw, o, h, pal, is_enemy)


static func _near_door(c: Vector2i, doors: Dictionary) -> bool:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = c + d
		if doors.has("%d,%d:%d,%d" % [c.x, c.y, nb.x, nb.y]):
			return true
	return false


static func _prop(cv: _Canvas, c: Vector2i, along_x: bool, hs: int, zone: String, sys: String, tw: int, o: Vector2i, _h: Dictionary, pal: Dictionary, is_enemy: bool) -> void:
	var p: Vector2 = Vector2(c)
	var mh: float = machine_h(tw)
	var steel: Color = pal["steel"]
	var dark: Color = steel.darkened(0.4)
	var scr: Color = pal["screen"]
	# Footprint hugging the back wall: a strip along x (wall at y-) or along y (wall at x-).
	var fp: Rect2 = Rect2(p + Vector2(0.12, 0.08), Vector2(0.76, 0.34)) if along_x else Rect2(p + Vector2(0.08, 0.12), Vector2(0.34, 0.76))
	var pick: int = (hs / 10) % 3
	match zone:
		"command":
			# Console desk with a lit screen bank and keys.
			_box(cv, fp, 0.0, mh * 0.45, tw, o, steel.lightened(0.1), steel, dark)
			var sr: Rect2 = Rect2(fp.position, Vector2(fp.size.x, 0.1)) if along_x else Rect2(fp.position, Vector2(0.1, fp.size.y))
			_box(cv, sr, mh * 0.45, mh * 0.95, tw, o, dark, scr.darkened(0.15), scr.darkened(0.35))
			_dot(cv, fp.get_center(), mh * 0.47, tw, o, scr.lightened(0.4))
		"weapons":
			if pick == 0:
				_ammo_crate(cv, fp, mh, tw, o)
			else:
				# Ammo rack: low cabinet with amber feed lights.
				_box(cv, fp, 0.0, mh * 0.7, tw, o, steel.lightened(0.05), steel.darkened(0.1), dark)
				_dot(cv, fp.position + fp.size * Vector2(0.3, 1.0), mh * 0.45, tw, o, DOOR_LAMP)
				_dot(cv, fp.position + fp.size * Vector2(0.7, 1.0), mh * 0.45, tw, o, DOOR_LAMP)
		"engineering":
			if pick == 0 or sys == "reactor":
				# Coolant tank with an amber band.
				var tank_c: Color = Color8(46, 104, 116) if not is_enemy else Color8(104, 70, 84)
				_vcyl(cv, fp.get_center(), 0.2, 0.0, mh * 0.95, tw, o, tank_c, tank_c.lightened(0.3))
				_vcyl(cv, fp.get_center(), 0.205, mh * 0.5, mh * 0.6, tw, o, Color8(255, 170, 60), Color8(255, 170, 60))
			else:
				# Pipe cabinet with status LEDs.
				_box(cv, fp, 0.0, mh * 0.85, tw, o, steel, steel.darkened(0.15), dark)
				for k: int in 3:
					var t: float = 0.25 + 0.25 * float(k)
					var q: Vector2 = Vector2(fp.position.x + fp.size.x * t, fp.end.y) if along_x else Vector2(fp.end.x, fp.position.y + fp.size.y * t)
					_dot(cv, q, mh * 0.6, tw, o, Color8(120, 230, 140) if k != 1 else DOOR_LAMP)
		_:
			if sys == "brig" or sys == "escape_pod" or pick == 0:
				# Bunk: frame, coloured blanket, white pillow at the wall end.
				var blanket: Array[Color] = [Color8(70, 110, 190), Color8(190, 84, 70), Color8(110, 160, 90), Color8(200, 160, 70)]
				var bc: Color = blanket[hs % blanket.size()]
				var bed: Rect2 = Rect2(fp.position, Vector2(fp.size.x, minf(0.5, 1.0 - (fp.position.y - p.y)))) if along_x else Rect2(fp.position, Vector2(minf(0.5, 1.0 - (fp.position.x - p.x)), fp.size.y))
				_box(cv, bed, 0.0, mh * 0.3, tw, o, steel, steel.darkened(0.2), dark)
				_box(cv, bed.grow(-0.04), mh * 0.3, mh * 0.42, tw, o, bc, bc.darkened(0.25), bc.darkened(0.45))
				var pil: Rect2 = Rect2(bed.position + Vector2(0.04, 0.04), Vector2(0.18, bed.size.y - 0.08)) if along_x else Rect2(bed.position + Vector2(0.04, 0.04), Vector2(bed.size.x - 0.08, 0.18))
				_box(cv, pil, mh * 0.42, mh * 0.5, tw, o, Color8(226, 236, 244), Color8(170, 186, 204), Color8(116, 132, 156))
			elif pick == 1:
				# Tall locker with a light.
				var lk: Rect2 = Rect2(fp.position, Vector2(0.34, fp.size.y)) if along_x else Rect2(fp.position, Vector2(fp.size.x, 0.34))
				_box(cv, lk, 0.0, mh * 1.05, tw, o, steel.lightened(0.15), steel, dark)
				_dot(cv, lk.end, mh * 0.8, tw, o, scr)
			else:
				# Planter: a crate of greens.
				_box(cv, fp.grow(-0.08), 0.0, mh * 0.3, tw, o, Color8(162, 108, 62), Color8(122, 80, 48), Color8(90, 58, 38))
				_vcyl(cv, fp.get_center(), 0.16, mh * 0.3, mh * 0.6, tw, o, Color8(66, 140, 84), Color8(120, 200, 120))


static func _ammo_crate(cv: _Canvas, fp: Rect2, mh: float, tw: int, o: Vector2i) -> void:
	var hi: Color = Color8(212, 154, 90)
	_box(cv, fp, 0.0, mh * 0.45, tw, o, hi, Color8(162, 108, 62), Color8(108, 70, 46))
	var half: Rect2 = Rect2(fp.position, fp.size * Vector2(0.5, 1.0)) if fp.size.x > fp.size.y else Rect2(fp.position, fp.size * Vector2(1.0, 0.5))
	_box(cv, half.grow(-0.03), mh * 0.45, mh * 0.8, tw, o, hi.lightened(0.05), Color8(162, 108, 62), Color8(108, 70, 46))


## Art-SH-7: a bright ring + core on the engine's outward face, with a soft halo.
static func _engine_glow(cv: _Canvas, m: Dictionary, tw: int, o: Vector2i, h: Dictionary, is_enemy: bool) -> void:
	var r: Rect2 = ShipExterior.module_rect(m, false)
	var d: String = str(m.get("dir", "w"))
	var face: Vector2 = Vector2(r.position.x, r.get_center().y)
	if d == "e":
		face = Vector2(r.end.x, r.get_center().y)
	elif d == "n":
		face = Vector2(r.get_center().x, r.position.y)
	elif d == "s":
		face = Vector2(r.get_center().x, r.end.y)
	var mh: float = float(h["module"])
	var sc: Vector2 = _p(face, mh * 0.4, tw, o)
	var ring: Color = ENGINE_RING_ENEMY if is_enemy else ENGINE_RING
	var span: float = maxf(r.size.x, r.size.y) if d == "w" or d == "e" else r.size.x
	var rx: float = clampf(span * 0.5 * float(Iso.half_w(tw)) * 0.8, 3.0, float(tw) * 0.45)
	var ry: float = maxf(3.0, rx * 0.9)
	var halo: float = 1.9
	for y: int in range(floori(sc.y - ry * halo), ceili(sc.y + ry * halo) + 1):
		for x: int in range(floori(sc.x - rx * halo), ceili(sc.x + rx * halo) + 1):
			var dx: float = (float(x) + 0.5 - sc.x) / rx
			var dy: float = (float(y) + 0.5 - sc.y) / ry
			var q: float = sqrt(dx * dx + dy * dy)
			if q <= 0.45:
				cv.put_a(x, y, Color(ENGINE_CORE, 1.0))
			elif q <= 0.75:
				cv.put_a(x, y, Color(ENGINE_CORE.lerp(ring, (q - 0.45) / 0.3), 1.0))
			elif q <= 1.0:
				cv.put_a(x, y, Color(ring, 0.95))
			elif q <= halo:
				var a: float = 0.45 * pow(1.0 - (q - 1.0) / (halo - 1.0), 2.0)
				if a > 0.02:
					cv.put_a(x, y, Color(ring, a))


# ---------------------------------------------------------------- machines ----

const SCREEN_PLAYER: Color = Color8(110, 220, 230)
const SCREEN_ENEMY: Color = Color8(240, 190, 90)
const CORE_PLAYER: Color = Color8(130, 230, 255)
const CORE_ENEMY: Color = Color8(255, 196, 96)
const FOLD_CORE: Color = Color8(196, 140, 255)
const HEAT: Color = Color8(236, 92, 56)
const BADGE_BG: Color = Color8(24, 28, 34)
const BADGE_INK: Color = Color8(232, 236, 238)

## Burnfold's own 5x5 room badges (navy stencil set, drawn for this game).
const BADGE: Dictionary = {
	"bridge": [".###.", "#...#", "#.#.#", "#...#", ".###."],
	"railgun_mount": ["#####", ".....", "####.", ".....", "#####"],
	"pdc": ["..#..", ".....", "#.#.#", ".....", "..#.."],
	"reactor": ["..#..", ".###.", "##.##", ".###.", "..#.."],
	"main_drive": ["#.#..", ".#.#.", "..#.#", ".#.#.", "#.#.."],
	"radiators": ["#.#.#", "#.#.#", "#.#.#", "#.#.#", "#####"],
	"fold_drive": ["..#..", ".#.#.", "#...#", ".#.#.", "..#.."],
	"escape_pod": [".###.", "#...#", "#...#", ".###.", "#...#"],
	"brig": [".###.", ".#.#.", "#####", "##.##", "#####"],
	"life_support": ["..#..", "..#..", "#####", "..#..", "..#.."],
}
const MACHINE_SYSTEMS: Array[String] = ["bridge", "railgun_mount", "pdc", "reactor", "main_drive", "radiators", "fold_drive", "escape_pod", "brig", "life_support"]


static func _hash(x: int, y: int, s: int) -> int:
	var hsh: int = (x * 73856093) ^ (y * 19349663) ^ (s * 83492791)
	hsh = (hsh ^ (hsh >> 13)) * 1274126177
	return absi(hsh ^ (hsh >> 16)) & 0x7fffffff


## Vertical cylinder (plan circle radius `rad` around `c`), shaded left-lit; optional top colour.
static func _vcyl(cv: _Canvas, c: Vector2, rad: float, z0: float, z1: float, tw: int, o: Vector2i, body: Color, top: Color) -> void:
	var sc: Vector2 = _p(c, 0.0, tw, o)
	var a: float = rad * 1.4142 * float(Iso.half_w(tw))
	var b: float = rad * 1.4142 * float(Iso.half_h(tw))
	var x0: int = floori(sc.x - a)
	var x1: int = ceili(sc.x + a)
	for x: int in range(x0, x1 + 1):
		var dx: float = (float(x) + 0.5 - sc.x) / maxf(a, 0.5)
		if absf(dx) > 1.0:
			continue
		var ey: float = b * sqrt(maxf(0.0, 1.0 - dx * dx))
		var t: float = (dx + 1.0) * 0.5
		var col: Color = body.lightened(0.18 * (1.0 - t * 2.0)) if t < 0.5 else body.darkened(0.42 * (t - 0.5) * 2.0)
		var yb: int = floori(sc.y + ey - z0)
		var yt: int = floori(sc.y - ey - z1)
		var ytop_mid: int = floori(sc.y + ey - z1)
		for y: int in range(ytop_mid, yb + 1):
			cv.put(x, y, col)
		for y2: int in range(yt, ytop_mid):
			cv.put(x, y2, top if top.a > 0.0 else col.lightened(0.15))
		cv.put(x, yt, (top if top.a > 0.0 else col).lightened(0.25))


static func _line3(cv: _Canvas, a: Vector2, za: float, b: Vector2, zb: float, tw: int, o: Vector2i, c: Color) -> void:
	cv.line(_p(a, za, tw, o), _p(b, zb, tw, o), c)


static func _dot(cv: _Canvas, p: Vector2, z: float, tw: int, o: Vector2i, c: Color) -> void:
	var s: Vector2 = _p(p, z, tw, o)
	cv.put(floori(s.x), floori(s.y), c)


## Machine height scale (px) for a tile width.
static func machine_h(tw: int) -> float:
	return float(maxi(6, (tw * 2) / 5))


## Screen box (relative to the image) a room's machine + badge occupies: used for picking.
static func machine_screen_rect(room: Dictionary, tw: int, o: Vector2) -> Rect2:
	var p: Vector2 = Vector2(ShipLayout.rect(room).position)
	var mh: float = machine_h(tw)
	var a: Vector2 = o + Iso.to_screen(p, tw)
	var top: float = a.y - mh * 1.4 - 10.0
	return Rect2(a.x - float(Iso.half_w(tw)), top, float(tw), a.y + float(Iso.half_h(tw)) * 2.0 - top)


static var _mask_cache: Dictionary = {}


## Pixel-accurate hit test on a room's machine (and its badge). `local` is relative to the board
## origin. Used so tall machines are clickable instead of selecting whatever sits behind them.
static func machine_hit(room: Dictionary, tw: int, local: Vector2, is_enemy: bool = false) -> bool:
	var sys: String = str(room.get("system", ""))
	if sys == "":
		return false
	var rc: Rect2i = ShipLayout.rect(room)
	var key: String = "%s|%s|%d|%d" % [sys, rc.size, tw, int(is_enemy)]
	var o: Vector2i = Vector2i(tw + 4, 48)
	if not _mask_cache.has(key):
		var cv: _Canvas = _Canvas.new(tw * 2 + 8, 48 + tw + 8)
		draw_machine_at(cv, sys, Vector2.ZERO, rc.size, tw, o, is_enemy)
		_mask_cache[key] = cv.image()
	var img: Image = _mask_cache[key]
	var q: Vector2i = Vector2i((local - Iso.to_screen(Vector2(rc.position), tw)).floor()) + o
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return false
	return img.get_pixelv(q).a > 0.5


## One machine per room in its back corner: a distinct silhouette per system, zone colour on the
## working top, and a small badge above it.
static func _draw_machine(cv: _Canvas, room: Dictionary, tw: int, o: Vector2i, h: Dictionary, is_enemy: bool) -> void:
	var rc: Rect2i = ShipLayout.rect(room)
	draw_machine_at(cv, str(room.get("system", "")), Vector2(rc.position), rc.size, tw, o, is_enemy)


static func draw_machine_at(cv: _Canvas, sys: String, p: Vector2, room_size: Vector2i, tw: int, o: Vector2i, is_enemy: bool) -> void:
	var z: Color = ZONE[zone_of(sys)]
	var steel: Color = PAL_SH_ENEMY["steel"] if is_enemy else PAL_SH_PLAYER["steel"]
	var dark: Color = steel.darkened(0.35)
	var scr: Color = SCREEN_ENEMY if is_enemy else SCREEN_PLAYER
	var mh: float = machine_h(tw)
	var top_z: float = mh
	match sys:
		"bridge":
			var ylen: float = minf(1.8, float(room_size.y) - 0.25)
			# Back screen bank, then the command desk in front of it.
			_box(cv, Rect2(p + Vector2(0.1, 0.1), Vector2(0.18, ylen)), 0.0, mh * 1.15, tw, o, dark.lightened(0.1), dark, scr)
			for i: int in int(ylen * 3.0):
				_dot(cv, p + Vector2(0.28, 0.25 + float(i) * 0.33), mh * 0.8, tw, o, scr.lightened(0.4))
			_box(cv, Rect2(p + Vector2(0.4, 0.15), Vector2(0.45, ylen - 0.1)), 0.0, mh * 0.5, tw, o, z, steel, steel.darkened(0.3))
			_box(cv, Rect2(p + Vector2(0.4, 0.15), Vector2(0.12, ylen - 0.1)), mh * 0.5, mh * 0.62, tw, o, scr.darkened(0.2), dark, dark)
			top_z = mh * 1.15
		"railgun_mount":
			var xlen: float = minf(1.75, float(room_size.x) - 0.25)
			_box(cv, Rect2(p + Vector2(0.12, 0.28), Vector2(xlen, 0.44)), 0.0, mh * 0.42, tw, o, steel.lightened(0.1), steel, steel.darkened(0.3))
			_box(cv, Rect2(p + Vector2(0.12, 0.3), Vector2(xlen, 0.1)), mh * 0.42, mh * 0.62, tw, o, z, z.darkened(0.3), z.darkened(0.45))
			_box(cv, Rect2(p + Vector2(0.12, 0.6), Vector2(xlen, 0.1)), mh * 0.42, mh * 0.62, tw, o, z, z.darkened(0.3), z.darkened(0.45))
			_box(cv, Rect2(p + Vector2(0.1, 0.16), Vector2(0.42, 0.68)), 0.0, mh * 0.85, tw, o, steel.lightened(0.2), steel, dark)
			_line3(cv, p + Vector2(0.14, 0.84), mh * 0.4, p + Vector2(0.5, 0.84), mh * 0.4, tw, o, SILL)
			top_z = mh * 0.85
		"pdc":
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.34, 0.0, mh * 0.4, tw, o, steel, steel.lightened(0.15))
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.22, mh * 0.4, mh * 0.72, tw, o, steel.lightened(0.05), z)
			for i2: int in 3:
				var off: Vector2 = Vector2(0.0, -0.08 + 0.08 * float(i2))
				_line3(cv, p + Vector2(0.62, 0.5) + off, mh * 0.56, p + Vector2(1.0, 0.5) + off, mh * 0.56, tw, o, INK)
			top_z = mh * 0.72
		"reactor":
			var core: Color = CORE_ENEMY if is_enemy else CORE_PLAYER
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.38, 0.0, mh * 0.3, tw, o, dark, steel)
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.26, mh * 0.3, mh * 1.25, tw, o, core.darkened(0.15), core.lightened(0.3))
			for k: int in 3:
				_vcyl(cv, p + Vector2(0.5, 0.5), 0.28, mh * (0.5 + 0.25 * float(k)), mh * (0.54 + 0.25 * float(k)), tw, o, dark, dark)
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.32, mh * 1.25, mh * 1.38, tw, o, steel, z)
			top_z = mh * 1.38
		"main_drive":
			_box(cv, Rect2(p + Vector2(0.12, 0.12), Vector2(0.76, 0.76)), 0.0, mh * 0.9, tw, o, z, steel, steel.darkened(0.3))
			for k2: int in 3:
				var zz: float = mh * (0.2 + 0.2 * float(k2))
				_line3(cv, p + Vector2(0.22, 0.88), zz, p + Vector2(0.78, 0.88), zz, tw, o, HEAT if k2 != 1 else HEAT.lightened(0.3))
			_box(cv, Rect2(p + Vector2(0.3, 0.3), Vector2(0.4, 0.4)), mh * 0.9, mh * 1.05, tw, o, steel.lightened(0.2), steel, dark)
			top_z = mh * 1.05
		"radiators":
			_box(cv, Rect2(p + Vector2(0.12, 0.15), Vector2(0.76, 0.7)), 0.0, mh * 0.4, tw, o, steel.lightened(0.1), steel, dark)
			for f: int in 4:
				var fx: float = 0.18 + 0.18 * float(f)
				_box(cv, Rect2(p + Vector2(fx, 0.2), Vector2(0.07, 0.6)), mh * 0.4, mh * 0.95, tw, o, z, z.darkened(0.3), z.darkened(0.45))
				_dot(cv, p + Vector2(fx + 0.07, 0.8), mh * 0.6, tw, o, HEAT)
			top_z = mh * 0.95
		"fold_drive":
			_box(cv, Rect2(p + Vector2(0.1, 0.25), Vector2(0.8, 0.5)), 0.0, 2.0, tw, o, steel, dark, dark)
			_box(cv, Rect2(p + Vector2(0.12, 0.42), Vector2(0.14, 0.16)), 2.0, mh * 1.15, tw, o, steel.lightened(0.15), steel, dark)
			var pc: Vector2 = _p(p + Vector2(0.5, 0.5), mh * 0.6, tw, o)
			var rr: float = float(maxi(2, tw / 8))
			cv.poly(PackedVector2Array([pc + Vector2(0, -rr * 1.4), pc + Vector2(rr, 0), pc + Vector2(0, rr * 1.4), pc + Vector2(-rr, 0)]), FOLD_CORE)
			cv.put(floori(pc.x), floori(pc.y), FOLD_CORE.lightened(0.6))
			_box(cv, Rect2(p + Vector2(0.74, 0.42), Vector2(0.14, 0.16)), 2.0, mh * 1.15, tw, o, steel.lightened(0.15), steel, dark)
			_box(cv, Rect2(p + Vector2(0.12, 0.42), Vector2(0.76, 0.16)), mh * 1.0, mh * 1.15, tw, o, z, z.darkened(0.3), z.darkened(0.45))
			top_z = mh * 1.15
		"escape_pod":
			_box(cv, Rect2(p + Vector2(0.08, 0.08), Vector2(0.84, 0.84)), 0.0, 1.0, tw, o, SILL.darkened(0.2), dark, dark)
			_vcyl(cv, p + Vector2(0.5, 0.5), 0.32, 1.0, mh * 0.85, tw, o, Color8(196, 200, 204), z)
			_dot(cv, p + Vector2(0.82, 0.62), mh * 0.5, tw, o, scr)
			_dot(cv, p + Vector2(0.62, 0.82), mh * 0.5, tw, o, scr)
			top_z = mh * 0.85
		"brig":
			_box(cv, Rect2(p + Vector2(0.12, 0.12), Vector2(0.76, 0.76)), 0.0, 1.0, tw, o, dark.lightened(0.1), dark, dark)
			_box(cv, Rect2(p + Vector2(0.2, 0.2), Vector2(0.35, 0.25)), 1.0, mh * 0.3, tw, o, steel.lightened(0.2), steel, dark)
			var corners: Array[Vector2] = [Vector2(0.12, 0.12), Vector2(0.88, 0.12), Vector2(0.88, 0.88), Vector2(0.12, 0.88)]
			for i3: int in 4:
				var a2: Vector2 = p + corners[i3]
				var b2: Vector2 = p + corners[(i3 + 1) % 4]
				_line3(cv, a2, mh * 0.9, b2, mh * 0.9, tw, o, z)
				if i3 >= 1:
					for k3: int in 4:
						var q: Vector2 = a2.lerp(b2, float(k3) / 4.0)
						_line3(cv, q, 1.0, q, mh * 0.9, tw, o, steel.lightened(0.25))
			top_z = mh * 0.9
		"life_support":
			_box(cv, Rect2(p + Vector2(0.1, 0.1), Vector2(0.8, 0.8)), 0.0, 1.0, tw, o, steel, dark, dark)
			_vcyl(cv, p + Vector2(0.32, 0.32), 0.18, 1.0, mh * 1.05, tw, o, z.darkened(0.1), z.lightened(0.2))
			_line3(cv, p + Vector2(0.32, 0.32), mh * 0.5, p + Vector2(0.68, 0.68), mh * 0.5, tw, o, Color8(200, 204, 208))
			_vcyl(cv, p + Vector2(0.68, 0.68), 0.18, 1.0, mh * 0.85, tw, o, z.darkened(0.1), z.lightened(0.2))
			top_z = mh * 1.05
		_:
			_box(cv, Rect2(p + Vector2(0.18, 0.18), Vector2(0.64, 0.64)), 0.0, mh, tw, o, z, steel, dark)
	_badge(_badge_cv if _badge_cv != null else cv, sys, _p(p + Vector2(0.5, 0.5), top_z + 4.0 + float(tw) / 8.0, tw, o), z)


## ISO-3b: while set, machine badges go to this canvas instead (see badge_layer).
static var _badge_cv: _Canvas = null
## ISO-8e: when true, _badge is a no-op (enemy hull is painted without room badges).
static var omit_badges: bool = false


## ISO-3b: only the room badges, at the same pixels as in paint(), so the map can lay them over
## the bigger crew (a crew member standing in front of a machine must not hide its badge).
static func badge_layer(plan: Dictionary, tw: int, o: Vector2i, size: Vector2i, is_enemy: bool, only_id: String = "") -> Image:
	var key: String = "badges|%s|%d|%d,%d|%d,%d|%s|%s" % [str(plan.get("id", "")), tw, o.x, o.y, size.x, size.y, is_enemy, only_id]
	if _cache.has(key):
		return _cache[key]
	var scratch: _Canvas = _Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var out: _Canvas = _Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var h: Dictionary = heights(tw)
	_badge_cv = out
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		if only_id != "" and str((rv as Dictionary).get("id", "")) != only_id:
			continue
		_draw_machine(scratch, rv, tw, o, h, is_enemy)
	_badge_cv = null
	var img: Image = out.image()
	_cache[key] = img
	return img


## ISO-3b: one room's machine alone (same pixels as in paint()), cropped to its used rect, for a
## y-sorted sprite so taller crew standing behind it are covered. "rect" is in image coords.
static func machine_layer(room: Dictionary, tw: int, o: Vector2i, size: Vector2i, is_enemy: bool) -> Dictionary:
	var key: String = "machine|%s|%d|%d,%d|%d,%d|%s" % [str(room.get("id", "")), tw, o.x, o.y, size.x, size.y, is_enemy]
	if _cache.has(key):
		return _cache[key]
	var cv: _Canvas = _Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var scratch: _Canvas = _Canvas.new(1, 1)
	_badge_cv = scratch  # badges have their own top layer
	_draw_machine(cv, room, tw, o, heights(tw), is_enemy)
	_badge_cv = null
	var full: Image = cv.image()
	var used: Rect2i = full.get_used_rect()
	var out: Dictionary = {"image": full.get_region(used) if used.has_area() else null, "rect": used}
	_cache[key] = out
	return out


## ISO-4b: the same badge as a 9x9 HUD icon (ink rim included); null for unknown systems.
static func badge_icon(sys: String) -> Image:
	var key: String = "badge_icon|" + sys
	if _cache.has(key):
		return _cache[key]
	if not BADGE.has(sys):
		return null
	var cv: _Canvas = _Canvas.new(9, 9)
	_badge(cv, sys, Vector2(4, 4), ZONE[zone_of(sys)])
	cv.put(0, 0, INK)
	cv.put(8, 0, INK)
	cv.put(0, 8, INK)
	cv.put(8, 8, INK)
	var img: Image = cv.image()
	_cache[key] = img
	return img


## 7x7 room badge: zone border, dark plate, our own 5x5 glyph.
static func _badge(cv: _Canvas, sys: String, at: Vector2, z: Color) -> void:
	if omit_badges:
		return
	var rows: Array = BADGE.get(sys, [])
	if rows.is_empty():
		return
	var x0: int = floori(at.x) - 3
	var y0: int = floori(at.y) - 3
	for y: int in 7:
		for x: int in 7:
			var edge: bool = x == 0 or y == 0 or x == 6 or y == 6
			var col: Color = z if edge else BADGE_BG
			if not edge and str(rows[y - 1])[x - 1] == "#":
				col = BADGE_INK
			cv.put(x0 + x, y0 + y, col)
	for x2: int in range(-1, 8):
		cv.put(x0 + x2, y0 - 1, INK)
		cv.put(x0 + x2, y0 + 7, INK)
	for y2: int in range(0, 7):
		cv.put(x0 - 1, y0 + y2, INK)
		cv.put(x0 + 7, y0 + y2, INK)


## A sheet of all ten machines on single floor tiles (preview / tests).
static func machine_sheet(tw: int, is_enemy: bool) -> Image:
	var cols: int = 5
	var cw: int = tw * 2 + 8
	var ch: int = tw * 2 + 8
	var cv: _Canvas = _Canvas.new(cols * cw, 2 * ch)
	var fl: Dictionary = SYSTEM_FLOOR_ENEMY if is_enemy else SYSTEM_FLOOR
	for i: int in MACHINE_SYSTEMS.size():
		var sys: String = MACHINE_SYSTEMS[i]
		var o: Vector2i = Vector2i((i % cols) * cw + cw / 2, (i / cols) * ch + ch / 2 - tw / 4)
		for cy: int in 2:
			for cx: int in 2:
				var n: Vector2i = o + Vector2i((cx - cy) * Iso.half_w(tw), (cx + cy) * Iso.half_h(tw))
				for r: int in tw / 2:
					var sp: Vector2i = Iso.row_span(r, tw)
					for x: int in range(sp.x, sp.y + 1):
						var f: Color = fl.get(sys, Color8(40, 50, 70))
						cv.put(n.x + x, n.y + r, f if (cx + cy) % 2 == 0 else f.darkened(0.07))
		draw_machine_at(cv, sys, Vector2.ZERO, Vector2i(2, 2), tw, o, is_enemy)
	_outline(cv)
	return cv.image()


# ----------------------------------------------------------------- turrets ----

## Plan direction -> one of 8 indices (0 = +x, counting toward +y in 45 degree steps).
static func dir8(v: Vector2) -> int:
	if v.length_squared() < 0.000001:
		return 0
	return posmod(roundi(atan2(v.y, v.x) / (PI / 4.0)), 8)


static func dir8_vec(d: int) -> Vector2:
	var a: float = float(posmod(d, 8)) * PI / 4.0
	return Vector2(cos(a), sin(a))


static func data_dir8(m: Dictionary) -> int:
	return dir8(ShipExterior.dir_vec(str(m.get("dir", "e"))))


static var _turret_cache: Dictionary = {}


## A turret (base + barrels toward one of 8 plan directions) as its own sprite image.
## Returns {"image": Image, "anchor": Vector2i} where anchor is the turret centre at deck level.
static func turret_image(m: Dictionary, d: int, tw: int, is_enemy: bool) -> Dictionary:
	var key: String = "%s|%d|%d|%s" % [JSON.stringify(m), d, tw, is_enemy]
	if _turret_cache.has(key):
		return _turret_cache[key]
	var rr: float = float(m.get("r", 0.5))
	# Visual barrel length is capped so long guns stay inside the board (data len is unchanged).
	var ln: float = minf(float(m.get("len", 1.0)), 1.8)
	var barrels: int = clampi(int(m.get("barrels", 1)), 1, 3)
	var th2: float = float(heights(tw)["turret"]) + 1.0
	var u: Vector2 = dir8_vec(d)
	# Local plan space: turret at (0, 0). Bounds from the base ellipse and the barrel tip.
	var pts: Array[Vector2] = [Iso.to_screen(Vector2(-rr, -rr), tw), Iso.to_screen(Vector2(rr, rr), tw), Iso.to_screen(Vector2(rr, -rr), tw), Iso.to_screen(Vector2(-rr, rr), tw), Iso.to_screen(u * ln, tw)]
	var b: Rect2 = Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		b = b.expand(p)
	b = b.grow(3.0)
	b.position.y -= th2 + 3.0
	b.size.y += th2 + 3.0
	var size: Vector2i = Vector2i(ceili(b.size.x) + 1, ceili(b.size.y) + 1)
	var anchor: Vector2i = Vector2i(-floori(b.position.x), -floori(b.position.y))
	var cv: _Canvas = _Canvas.new(size.x, size.y)
	var steel: Color = Color8(104, 110, 120) if not is_enemy else Color8(112, 100, 88)
	var z: Color = ZONE["weapons"]
	var tip_front: bool = Iso.to_screen(u, tw).y >= 0.0
	var perp: Vector2 = Vector2(-u.y, u.x) * 0.13
	var draw_barrels: Callable = func() -> void:
		for k: int in barrels:
			var off: Vector2 = perp * (float(k) - float(barrels - 1) * 0.5) * 2.0
			var a: Vector2 = off + u * rr * 0.4
			var t: Vector2 = off + u * ln
			cv.line(_p(a, th2 - 2.0, tw, anchor), _p(t, th2 - 2.0, tw, anchor), INK)
			cv.line(_p(a, th2 - 1.0, tw, anchor), _p(t, th2 - 1.0, tw, anchor), steel.darkened(0.1))
			cv.line(_p(a, th2, tw, anchor), _p(t, th2, tw, anchor), steel.lightened(0.3))
			# Muzzle brake: a short dark collar at the tip.
			var mz0: Vector2 = _p(t - u * 0.18, th2 - 1.0, tw, anchor)
			var mz: Vector2 = _p(t, th2 - 1.0, tw, anchor)
			cv.line(mz0, mz, INK)
			cv.line(mz0 + Vector2(0, -1), mz + Vector2(0, -1), steel.darkened(0.4))
	if not tip_front:
		draw_barrels.call()
	_vcyl(cv, Vector2.ZERO, rr * 0.85, 0.0, th2 * 0.6, tw, anchor, steel.darkened(0.15), steel)
	_vcyl(cv, Vector2.ZERO, rr * 0.6, th2 * 0.6, th2, tw, anchor, steel, z)
	if tip_front:
		draw_barrels.call()
	_outline(cv)
	var out: Dictionary = {"image": cv.image(), "anchor": anchor}
	_turret_cache[key] = out
	return out


## 8-direction sheet for one turret (preview / tests).
static func turret_sheet(m: Dictionary, tw: int, is_enemy: bool) -> Image:
	var imgs: Array[Dictionary] = []
	var cw: int = 0
	var ch: int = 0
	for d: int in 8:
		var t: Dictionary = turret_image(m, d, tw, is_enemy)
		imgs.append(t)
		cw = maxi(cw, (t["image"] as Image).get_width())
		ch = maxi(ch, (t["image"] as Image).get_height())
	var sheet: Image = Image.create_empty(cw * 4, ch * 2, false, Image.FORMAT_RGBA8)
	for d2: int in 8:
		var im: Image = imgs[d2]["image"]
		var cell: Vector2i = Vector2i((d2 % 4) * cw, (d2 / 4) * ch)
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), cell + Vector2i((cw - im.get_width()) / 2, (ch - im.get_height()) / 2))
	return sheet


# ----------------------------------------------------------------- hazards ----

const FIRE_RED: Color = Color8(196, 52, 30)
const FIRE_ORANGE: Color = Color8(242, 136, 40)
const FIRE_YELLOW: Color = Color8(255, 220, 96)
const BREACH_HOLE: Color = Color8(6, 8, 14)
const BREACH_RIM: Color = Color8(170, 172, 176)
const VACUUM_STREAK: Color = Color(0.78, 0.9, 1.0, 0.75)
const HAZARD_FRAMES: int = 3

static var _hazard_cache: Dictionary = {}


## One cell of fire or breach, `tw` x `tw` px; the tile's N vertex sits at (tw/2, tw/2).
static func hazard_image(kind: String, frame: int, tw: int) -> Image:
	var key: String = "%s|%d|%d" % [kind, posmod(frame, HAZARD_FRAMES), tw]
	if _hazard_cache.has(key):
		return _hazard_cache[key]
	var cv: _Canvas = _Canvas.new(tw, tw)
	var th: int = tw / 2
	var n: Vector2i = Vector2i(tw / 2, tw / 2)
	var f: int = posmod(frame, HAZARD_FRAMES)
	if kind == "fire":
		# Scorch under the flames.
		for r: int in th:
			var sp: Vector2i = Iso.row_span(r, tw)
			for x: int in range(sp.x + 1, sp.y):
				if _hash(x, r, 5) % 3 != 0:
					cv.put_a(n.x + x, n.y + r, Color(0.05, 0.03, 0.02, 0.45))
		var tongues: Array[Vector2i] = [Vector2i(-th / 2, th / 2 + 1), Vector2i(0, th / 2 + 2), Vector2i(th / 2 - 1, th / 2)]
		for i: int in tongues.size():
			var base: Vector2i = n + tongues[i]
			var hgt: int = maxi(4, th / 2 + 2 + ((i + f) % 3) * 2 - (1 if i == 1 else 0))
			var wid: int = maxi(2, tw / 8)
			for k: int in hgt:
				var t: float = float(k) / float(hgt)
				var half: int = maxi(0, roundi(float(wid) * (1.0 - t * t)))
				var sway: int = roundi(sin(float(k + f * 2 + i) * 0.9) * (t * 1.5))
				for x2: int in range(-half, half + 1):
					var col: Color = FIRE_RED
					if t > 0.25 and absi(x2) < half:
						col = FIRE_ORANGE
					if t > 0.55 or (absi(x2) == 0 and t > 0.15):
						col = FIRE_YELLOW
					cv.put(base.x + x2 + sway, base.y - k, col)
			cv.put(base.x + ((f + i) % 3) - 1, base.y - hgt - 2, FIRE_YELLOW)
	else:
		# Breach: warning-tape tile edge, a torn hole showing stars, bent rim, air streaking in.
		for r2: int in th:
			var sp2: Vector2i = Iso.row_span(r2, tw)
			for x3: int in range(sp2.x, sp2.y + 1):
				var px: float = float(x3) / float(th)
				var py: float = (float(r2) - float(th) * 0.5 + 0.5) / float(th) * 2.0
				var d2: float = absf(px) + absf(py)
				var jag: float = float(_hash(x3, r2, 11) % 100) / 100.0 * 0.14
				var edge: bool = x3 <= sp2.x or x3 >= sp2.y
				if edge:
					var stripe: bool = ((x3 + r2 * 2 + f) / 2) % 2 == 0
					cv.put(n.x + x3, n.y + r2, Color8(255, 196, 64) if stripe else Color8(30, 26, 20))
				elif d2 < 0.66 - jag:
					var star: bool = _hash(x3 + f, r2, 23) % 23 == 0
					cv.put(n.x + x3, n.y + r2, Color8(200, 220, 255) if star else BREACH_HOLE)
				elif d2 < 0.8 - jag:
					cv.put(n.x + x3, n.y + r2, BREACH_RIM if (x3 + r2) % 2 == 0 else BREACH_RIM.darkened(0.35))
		# Streaks rush toward the hole (frame-shifted).
		for s: int in 4:
			var ang: float = float(s) * PI * 0.5 + 0.6
			var rad: float = float(th) * (0.95 - float(f) * 0.12)
			var sx: float = float(n.x) + cos(ang) * rad
			var sy: float = float(n.y + th / 2) + sin(ang) * rad * 0.5
			for k2: int in 3:
				var t2: float = float(k2) * 0.12
				cv.put_a(roundi(lerpf(sx, float(n.x), t2)), roundi(lerpf(sy, float(n.y + th / 2), t2)), VACUUM_STREAK)
	var img: Image = cv.image()
	_hazard_cache[key] = img
	return img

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
