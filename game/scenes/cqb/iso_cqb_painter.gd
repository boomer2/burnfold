class_name IsoCqbPainter
extends RefCounted
## ISO-5: the CQB deck as a 2:1 isometric board, in the ship board's tile style (ISO-1/2).
## Floors (rooms, door sills, the exit hatch) are painted once into a board image. Walls, doors
## and cover are separate per-cell pieces so the screen can y-sort them with the units:
## outer back walls (the -x / -y boundary) stand full height, every other wall is a low cut sill.
## Visual only; nothing here feeds the simulation. Shapes and colours are Burnfold's own.

const TW: int = 40
const VOID: Color = Color(0.03, 0.035, 0.045)
const HAZARD_DARK: Color = Color8(30, 30, 30)
const LAMP_RED: Color = Color8(226, 64, 48)
const LAMP_GREEN: Color = Color8(96, 214, 120)
const SCREEN: Color = Color8(110, 220, 230)
const CRATE: Color = Color8(150, 132, 86)
const CONSOLE: Color = Color8(96, 104, 116)
const BARRIER: Color = Color8(120, 126, 134)
## Room id -> ship zone (floor tint and the stripe on the back wall).
const ROOM_ZONE: Dictionary = {"airlock": "engineering", "crew_deck": "support", "bridge": "command"}
const PIECE_WALL: String = "wall"
const PIECE_DOOR: String = "door"
const PIECE_COVER: String = "cover"

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Pixel heights for a tile width.
static func heights(tw: int) -> Dictionary:
	return {
		"wall_hi": maxi(8, (tw * 3) / 4),
		"wall_lo": maxi(3, tw / 5),
		"door": maxi(6, (tw * 5) / 8),
		"cover": maxi(4, (tw * 5) / 16),
		"slab": maxi(4, tw / 4 + 2),
	}


static func zone_color(room_id: String) -> Color:
	return IsoShipPainter.ZONE.get(str(ROOM_ZONE.get(room_id, "support")), IsoShipPainter.ZONE["support"])


## Full-height wall only where nothing walkable lies behind it (the -x / -y side), so a tall
## wall never hides a cell the camera should see; partitions and front edges are low sills.
static func wall_is_high(g: CqbGrid, c: Vector2i) -> bool:
	if g.kind_at(c) != CqbGrid.Kind.WALL:
		return false
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
		var n: Vector2i = c + d
		if g.in_bounds(n) and g.kind_at(n) != CqbGrid.Kind.WALL:
			return false
	return true


## Door panel runs along plan y when the walls continue above and below it.
static func door_along_y(g: CqbGrid, c: Vector2i) -> bool:
	var up: bool = g.in_bounds(c + Vector2i(0, -1)) and g.kind_at(c + Vector2i(0, -1)) == CqbGrid.Kind.WALL
	var dn: bool = g.in_bounds(c + Vector2i(0, 1)) and g.kind_at(c + Vector2i(0, 1)) == CqbGrid.Kind.WALL
	return up or dn


## The room a wall or door cell belongs to: the first room cell next to it.
static func room_near(g: CqbGrid, c: Vector2i) -> String:
	var rid: String = g.room_of(c)
	if rid != "":
		return rid
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1)]:
		if g.in_bounds(c + d):
			var r2: String = g.room_of(c + d)
			if r2 != "":
				return r2
	return ""


## Screen-space extent of the board (px, relative to plan (0, 0)) at tile width `tw`.
static func extent(g: CqbGrid, tw: int) -> Rect2:
	var h: Dictionary = heights(tw)
	var r: Rect2 = Rect2(Iso.to_screen(Vector2.ZERO, tw), Vector2.ZERO)
	for p: Vector2 in [Vector2(g.width, 0), Vector2(0, g.height), Vector2(g.width, g.height)]:
		r = r.expand(Iso.to_screen(p, tw))
	var up: float = float(int(h["wall_hi"]) + 3)
	return Rect2(r.position.x - 2.0, r.position.y - up, r.size.x + 4.0, r.size.y + up + float(h["slab"]) + 3.0)


## Diamond of a cell (screen, relative to plan (0, 0)); `inset` in cells shrinks it.
static func diamond(c: Vector2i, tw: int, inset: float = 0.0) -> PackedVector2Array:
	var p: Vector2 = Vector2(c)
	return PackedVector2Array([
		Iso.to_screen(p + Vector2(inset, inset), tw),
		Iso.to_screen(p + Vector2(1.0 - inset, inset), tw),
		Iso.to_screen(p + Vector2(1.0 - inset, 1.0 - inset), tw),
		Iso.to_screen(p + Vector2(inset, 1.0 - inset), tw),
	])


# ------------------------------------------------------------------- floor ----

## Floor board: every non-wall cell plus the slab sides on the front edges. `o` = pixel of
## plan (0, 0) inside the image (= -extent.position).
static func floor_image(g: CqbGrid, tw: int) -> Dictionary:
	var ext: Rect2 = extent(g, tw)
	var o: Vector2i = Vector2i(-int(ext.position.x), -int(ext.position.y))
	var size: Vector2i = Vector2i(int(ceil(ext.size.x)), int(ceil(ext.size.y)))
	var key: String = "floor|%s|%d|%d,%d" % [_grid_key(g), tw, size.x, size.y]
	if _cache.has(key):
		return _cache[key]
	var cv: IsoShipPainter._Canvas = IsoShipPainter._Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var pal: Dictionary = IsoShipPainter.PAL_PLAYER
	var h: Dictionary = heights(tw)
	var order: Array[Vector2i] = []
	for y: int in g.height:
		for x: int in g.width:
			order.append(Vector2i(x, y))
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Iso.depth(a) < Iso.depth(b))
	for c: Vector2i in order:
		var k: int = g.kind_at(c)
		if k != CqbGrid.Kind.WALL:
			_floor_cell(cv, g, c, k, tw, o, pal)
		_slab_sides(cv, g, c, tw, o, int(h["slab"]), pal)
	var out: Dictionary = {"image": cv.image(), "origin": o, "extent": ext}
	_cache[key] = out
	return out


static func _grid_key(g: CqbGrid) -> String:
	var s: String = "%dx%d:" % [g.width, g.height]
	for y: int in g.height:
		for x: int in g.width:
			s += str(g.kind_at(Vector2i(x, y)))
	return str(s.hash())


static func _floor_cell(cv: IsoShipPainter._Canvas, g: CqbGrid, c: Vector2i, k: int, tw: int, o: Vector2i, pal: Dictionary) -> void:
	var th: int = tw / 2
	var n: Vector2i = o + Vector2i((c.x - c.y) * Iso.half_w(tw), (c.x + c.y) * Iso.half_h(tw))
	var rid: String = room_near(g, c)
	var zone: Color = zone_color(rid)
	var top: Color = (pal["floor_a"] if (c.x + c.y) % 2 == 0 else pal["floor_b"] as Color).lerp(zone, IsoShipPainter.FLOOR_ZONE_MIX)
	if k == CqbGrid.Kind.DOOR:
		top = (pal["deck_a"] as Color)
	var hs: int = IsoShipPainter._hash(c.x, c.y, 41)
	var grate: bool = k == CqbGrid.Kind.FLOOR and hs % 5 == 0
	var bolt: bool = k == CqbGrid.Kind.FLOOR and hs % 7 == 3
	var along_y: bool = k == CqbGrid.Kind.DOOR and door_along_y(g, c)
	for r: int in th:
		var sp: Vector2i = Iso.row_span(r, tw)
		for x: int in range(sp.x, sp.y + 1):
			var col: Color = top
			if r < th / 2 and (x == sp.x or x == sp.y):
				col = pal["seam"]
			elif r >= th / 2 and (x == sp.x or x == sp.y):
				col = top.darkened(0.08)
			elif grate and r % 2 == 1 and r > 2 and r < th - 3 and x > sp.x + 3 and x < sp.y - 3:
				col = top.darkened(0.22)
			elif bolt and r == th / 2 and (x == -1 or x == 0):
				col = top.lightened(0.25)
			if k == CqbGrid.Kind.EXIT:
				col = _exit_px(x, r, th, sp, top)
			elif k == CqbGrid.Kind.DOOR:
				# Amber sill across the door: the band of the diamond that runs along the wall.
				var u: float = (float(x) / float(Iso.half_w(tw)) + float(r) / float(Iso.half_h(tw))) * 0.5
				var v: float = (float(r) / float(Iso.half_h(tw)) - float(x) / float(Iso.half_w(tw))) * 0.5
				var across: float = u if along_y else v
				if absf(across - 0.5) < 0.09:
					col = IsoShipPainter.SILL if posmod(x + r, 4) < 2 else IsoShipPainter.SILL.darkened(0.3)
			cv.put(n.x + x, n.y + r, col)


## Exit hatch: hazard-striped border and a dark round hatch with an amber ring.
static func _exit_px(x: int, r: int, th: int, sp: Vector2i, top: Color) -> Color:
	var cx: float = float(x) + 0.5
	var cy: float = (float(r) + 0.5 - float(th) * 0.5) * 2.0
	var rr: float = sqrt(cx * cx + cy * cy)
	var edge: int = mini(x - sp.x, sp.y - x)
	if edge <= 2:
		return IsoShipPainter.SILL if posmod(x + r * 2, 6) < 3 else HAZARD_DARK
	var rad: float = float(th) * 0.62
	if rr < rad - 2.0:
		return Color8(34, 38, 46) if posmod(int(cx + cy), 5) != 0 else Color8(48, 54, 62)
	if rr < rad:
		return IsoShipPainter.SILL
	return top.darkened(0.12)


static func _slab_sides(cv: IsoShipPainter._Canvas, g: CqbGrid, c: Vector2i, tw: int, o: Vector2i, slab: int, pal: Dictionary) -> void:
	var th: int = tw / 2
	var n: Vector2i = o + Vector2i((c.x - c.y) * Iso.half_w(tw), (c.x + c.y) * Iso.half_h(tw))
	var open_y: bool = not g.in_bounds(c + Vector2i(0, 1))
	var open_x: bool = not g.in_bounds(c + Vector2i(1, 0))
	if not open_x and not open_y:
		return
	var hs: int = IsoShipPainter._hash(c.x, c.y, 23)
	for u: int in range(-(th - 1), th - 1):
		var left: bool = u < 0
		if (left and not open_y) or (not left and not open_x):
			continue
		var br: int = Iso.bottom_row(u, tw)
		var base: Color = pal["slab_l"] if left else pal["slab_r"]
		var window: bool = hs % 2 == 0 and (u == -th / 2 or u == -th / 2 - 1 or u == th / 2 - 1 or u == th / 2 - 2)
		for kk: int in range(1, slab + 1):
			var col: Color = base
			if kk == 1:
				col = pal["rim"]
			elif kk == slab:
				col = base.darkened(0.35)
			elif u == -(th - 1) or u == 0:
				col = base.darkened(0.2)
			elif window and kk == slab / 2:
				col = IsoShipPainter.WINDOW_PLAYER.darkened(0.0 if left else 0.25)
			cv.put(n.x + u, n.y + br + kk, col)


# ------------------------------------------------------------------ pieces ----

## A piece image with its anchor: the pixel that sits on the cell centre (the sort point).
static func _piece_canvas(tw: int, up: int) -> Dictionary:
	var w: int = tw + 2
	var hgt: int = tw / 2 + up + 3
	var o: Vector2i = Vector2i(w / 2, up + 1)  # plan (0, 0) of the cell = its N vertex
	return {"cv": IsoShipPainter._Canvas.new(w, hgt), "o": o, "anchor": o + Vector2i(0, Iso.half_h(tw))}


## One wall cell: a block. High = outer back wall with ribs, a zone stripe and wall screens;
## low = a cut sill with a light cap.
static func wall_image(g: CqbGrid, c: Vector2i, tw: int) -> Dictionary:
	var high: bool = wall_is_high(g, c)
	var rid: String = room_near(g, c)
	var key: String = "wall|%d|%s|%s|%d" % [tw, high, rid, IsoShipPainter._hash(c.x, c.y, 7) % 6]
	if _cache.has(key):
		return _cache[key]
	var pal: Dictionary = IsoShipPainter.PAL_PLAYER
	var h: Dictionary = heights(tw)
	var hz: int = int(h["wall_hi"]) if high else int(h["wall_lo"])
	var pc: Dictionary = _piece_canvas(tw, hz)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var cell: Rect2 = Rect2(0, 0, 1, 1)
	if high:
		IsoShipPainter._box(cv, cell, 0.0, float(hz), tw, o, pal["cap"], pal["wall_y"], pal["wall_x"])
		var zone: Color = zone_color(rid)
		var var_i: int = IsoShipPainter._hash(c.x, c.y, 7) % 6
		# Ribs and a zone stripe on both visible faces.
		for t: float in [0.25, 0.75]:
			IsoShipPainter._line3(cv, Vector2(t, 1.0), 1.0, Vector2(t, 1.0), float(hz) - 1.0, tw, o, (pal["wall_y"] as Color).darkened(0.16))
			IsoShipPainter._line3(cv, Vector2(1.0, t), 1.0, Vector2(1.0, t), float(hz) - 1.0, tw, o, (pal["wall_x"] as Color).darkened(0.16))
		var zs: float = float(hz) * 0.45
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), zs, Vector2(1.0, 1.0), zs, tw, o, zone.darkened(0.1))
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), zs + 1.0, Vector2(1.0, 1.0), zs + 1.0, tw, o, zone.darkened(0.35))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), zs, Vector2(1.0, 1.0), zs, tw, o, zone.darkened(0.3))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), zs + 1.0, Vector2(1.0, 1.0), zs + 1.0, tw, o, zone.darkened(0.5))
		# Room fixtures on the faces: bridge screens, crew-deck lockers, airlock warning lamps.
		if rid == "bridge" and var_i % 2 == 0:
			_face_panel(cv, tw, o, hz, true, SCREEN.darkened(0.15), SCREEN.lightened(0.3))
		elif rid == "crew_deck" and var_i % 3 == 0:
			_face_panel(cv, tw, o, hz, true, (pal["wall_y"] as Color).darkened(0.3), (pal["cap"] as Color).darkened(0.1))
		elif rid == "airlock" and var_i % 3 == 1:
			IsoShipPainter._dot(cv, Vector2(0.5, 1.0), float(hz) - 4.0, tw, o, LAMP_RED)
			IsoShipPainter._dot(cv, Vector2(0.55, 1.0), float(hz) - 4.0, tw, o, LAMP_RED.lightened(0.3))
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, (pal["cap"] as Color).lightened(0.15))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, (pal["cap"] as Color).lightened(0.1))
	else:
		IsoShipPainter._box(cv, cell, 0.0, float(hz), tw, o, pal["cap"], pal["cut"], (pal["cut"] as Color).darkened(0.2))
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, IsoShipPainter.SILL.darkened(0.2))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, IsoShipPainter.SILL.darkened(0.35))
	# No ink ring: neighbouring wall pieces join into one run; a dark foot line grounds them.
	IsoShipPainter._line3(cv, Vector2(0.0, 1.0), 0.0, Vector2(1.0, 1.0), 0.0, tw, o, IsoShipPainter.INK)
	IsoShipPainter._line3(cv, Vector2(1.0, 0.0), 0.0, Vector2(1.0, 1.0), 0.0, tw, o, IsoShipPainter.INK)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"], "high": high}
	_cache[key] = out
	return out


## A recessed panel on the +y face of a high wall (screen or locker door).
static func _face_panel(cv: IsoShipPainter._Canvas, tw: int, o: Vector2i, hz: int, y_face: bool, body: Color, hi: Color) -> void:
	var z0: float = float(hz) * 0.55
	var z1: float = float(hz) - 3.0
	for i: int in 5:
		var z: float = z0 + (z1 - z0) * float(i) / 4.0
		var a: Vector2 = Vector2(0.3, 1.0) if y_face else Vector2(1.0, 0.3)
		var b: Vector2 = Vector2(0.7, 1.0) if y_face else Vector2(1.0, 0.7)
		IsoShipPainter._line3(cv, a, z, b, z, tw, o, hi if i == 4 or i == 0 else body)


## Door cell: two posts and (closed) a panel between them with hazard stripes; a lamp on a post
## reads red when shut, green when open.
static func door_image(g: CqbGrid, c: Vector2i, tw: int, open: bool) -> Dictionary:
	var along_y: bool = door_along_y(g, c)
	var key: String = "door|%d|%s|%s" % [tw, along_y, open]
	if _cache.has(key):
		return _cache[key]
	var pal: Dictionary = IsoShipPainter.PAL_PLAYER
	var h: Dictionary = heights(tw)
	var hz: int = int(h["door"])
	var pc: Dictionary = _piece_canvas(tw, hz + 2)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var t0: float = 0.36
	var t1: float = 0.64
	var post_a: Rect2 = Rect2(t0, 0.0, t1 - t0, 0.16) if along_y else Rect2(0.0, t0, 0.16, t1 - t0)
	var post_b: Rect2 = Rect2(t0, 0.84, t1 - t0, 0.16) if along_y else Rect2(0.84, t0, 0.16, t1 - t0)
	var panel: Rect2 = Rect2(0.43, 0.16, 0.14, 0.68) if along_y else Rect2(0.16, 0.43, 0.68, 0.14)
	var cap: Color = pal["cap"]
	IsoShipPainter._box(cv, post_a, 0.0, float(hz + 2), tw, o, cap, pal["wall_y"], pal["wall_x"])
	if not open:
		var body: Color = Color8(150, 156, 160)
		IsoShipPainter._box(cv, panel, 0.0, float(hz), tw, o, body.lightened(0.1), body, body.darkened(0.25))
		# Hazard chevrons along the panel's visible face.
		for i: int in 6:
			var s: float = 0.16 + 0.68 * (float(i) + 0.5) / 6.0
			var col: Color = IsoShipPainter.SILL if i % 2 == 0 else HAZARD_DARK
			for z: int in range(2, 5):
				if along_y:
					IsoShipPainter._dot(cv, Vector2(0.57, s), float(z), tw, o, col)
				else:
					IsoShipPainter._dot(cv, Vector2(s, 0.57), float(z), tw, o, col)
		var mid: float = float(hz) * 0.5
		if along_y:
			IsoShipPainter._line3(cv, Vector2(0.57, 0.5), 1.0, Vector2(0.57, 0.5), float(hz) - 1.0, tw, o, body.darkened(0.45))
			IsoShipPainter._line3(cv, Vector2(0.57, 0.2), mid, Vector2(0.57, 0.8), mid, tw, o, body.darkened(0.2))
		else:
			IsoShipPainter._line3(cv, Vector2(0.5, 0.57), 1.0, Vector2(0.5, 0.57), float(hz) - 1.0, tw, o, body.darkened(0.45))
			IsoShipPainter._line3(cv, Vector2(0.2, 0.57), mid, Vector2(0.8, 0.57), mid, tw, o, body.darkened(0.2))
	IsoShipPainter._box(cv, post_b, 0.0, float(hz + 2), tw, o, cap, pal["wall_y"], pal["wall_x"])
	var lamp: Color = LAMP_GREEN if open else LAMP_RED
	var lp: Vector2 = post_b.get_center()
	IsoShipPainter._dot(cv, lp, float(hz + 2), tw, o, lamp)
	IsoShipPainter._dot(cv, lp + Vector2(0.03, 0.03), float(hz + 2), tw, o, lamp.lightened(0.3))
	IsoShipPainter._outline(cv)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"]}
	_cache[key] = out
	return out


## Cover variant for a cell: 0 cargo crate, 1 low console, 2 steel barrier.
static func cover_variant(c: Vector2i) -> int:
	return IsoShipPainter._hash(c.x, c.y, 13) % 3


## Low cover block. All CQB cover is low in M1; the height reads below a crew member's chest.
static func cover_image(c: Vector2i, tw: int) -> Dictionary:
	var vi: int = cover_variant(c)
	var key: String = "cover|%d|%d" % [tw, vi]
	if _cache.has(key):
		return _cache[key]
	var h: Dictionary = heights(tw)
	var hz: int = int(h["cover"])
	var pc: Dictionary = _piece_canvas(tw, hz + 4)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var r: Rect2 = Rect2(0.14, 0.14, 0.72, 0.72)
	match vi:
		0:
			IsoShipPainter._box(cv, r, 0.0, float(hz), tw, o, CRATE.lightened(0.12), CRATE.darkened(0.15), CRATE.darkened(0.35))
			IsoShipPainter._bands(cv, r, 0.0, float(hz), tw, o, CRATE.darkened(0.45), 0.3)
			IsoShipPainter._line3(cv, Vector2(0.14, 0.86), float(hz), Vector2(0.86, 0.86), float(hz), tw, o, CRATE.lightened(0.3))
			IsoShipPainter._dot(cv, Vector2(0.75, 0.86), float(hz) * 0.5, tw, o, IsoShipPainter.SILL)
			IsoShipPainter._dot(cv, Vector2(0.86, 0.75), float(hz) * 0.5, tw, o, IsoShipPainter.SILL)
		1:
			IsoShipPainter._box(cv, r, 0.0, float(hz), tw, o, CONSOLE.lightened(0.15), CONSOLE.darkened(0.1), CONSOLE.darkened(0.3))
			IsoShipPainter._box(cv, Rect2(0.24, 0.3, 0.52, 0.4), float(hz), float(hz) + 3.0, tw, o, SCREEN.darkened(0.2), CONSOLE.darkened(0.2), CONSOLE.darkened(0.4))
			IsoShipPainter._line3(cv, Vector2(0.3, 0.4), float(hz) + 3.0, Vector2(0.7, 0.4), float(hz) + 3.0, tw, o, SCREEN.lightened(0.35))
		_:
			IsoShipPainter._box(cv, r, 0.0, float(hz), tw, o, BARRIER.lightened(0.14), BARRIER.darkened(0.12), BARRIER.darkened(0.32))
			for i: int in 4:
				var s: float = 0.14 + 0.72 * (float(i) + 0.5) / 4.0
				var col: Color = IsoShipPainter.SILL if i % 2 == 0 else HAZARD_DARK
				IsoShipPainter._line3(cv, Vector2(s, 0.86), 2.0, Vector2(s + 0.08, 0.86), float(hz) - 2.0, tw, o, col)
	IsoShipPainter._outline(cv)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"], "variant": vi}
	_cache[key] = out
	return out
