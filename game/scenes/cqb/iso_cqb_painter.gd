class_name IsoCqbPainter
extends RefCounted
## ISO-5: the CQB deck as a 2:1 isometric board, in the ship board's tile style (ISO-1/2).
## Floors (rooms, door sills, the exit hatch) are painted once into a board image. Walls, doors
## and cover are separate per-cell pieces so the screen can y-sort them with the units:
## outer back walls (the -x / -y boundary) stand full height, every other wall is a low cut sill.
## ISO-6: low walls are thin rails on a dark footing that join their neighbours (and the door
## posts) into one bulkhead line; back walls carry room fixtures; cover follows the room; the
## deck takes the boarded ship's hull palette ("foe" by default, "own" for our ship).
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
## ISO-6: whose hull the deck is. Bounty boardings happen on the other ship.
const HULL_FOE: String = "foe"
const HULL_OWN: String = "own"
## ISO-6: cover variants by room (0 crate, 1 low console, 2 steel barrier, 3 chart table,
## 4 mess bench); other rooms pick from 0-2. 5 is the tall locker (high cover).
const ROOM_COVER: Dictionary = {"bridge": [1, 3], "crew_deck": [4, 0], "airlock": [2, 0]}
const COVER_LOCKER: int = 5
const LIFE_SUPPORT: Color = Color8(104, 178, 110)
const TANK: Color = Color8(214, 206, 190)

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Pixel heights for a tile width.
static func heights(tw: int) -> Dictionary:
	return {
		"wall_hi": maxi(8, (tw * 3) / 4),
		"wall_lo": maxi(3, tw / 4),
		"footing": maxi(1, tw / 20),
		"door": maxi(6, (tw * 5) / 8),
		"door_lo": maxi(5, (tw * 3) / 8),
		"cover": maxi(4, (tw * 5) / 16),
		"cover_hi": maxi(6, (tw * 5) / 8),
		"slab": maxi(4, tw / 4 + 2),
	}


## ISO-6: deck palette for a hull ("foe" = the boarded ship, warm and darker; "own" = ours).
static func palette(hull: String) -> Dictionary:
	return IsoShipPainter.PAL_PLAYER if hull == HULL_OWN else IsoShipPainter.PAL_ENEMY


## ISO-6: rail thickness (plan units) of low walls and door posts; centred in the cell.
const RAIL_T0: float = 0.34
const RAIL_T1: float = 0.66


## ISO-6: which of the four plan neighbours a low wall / door joins (walls and doors in bounds).
static func wall_links(g: CqbGrid, c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]:
		var n: Vector2i = c + d
		if g.in_bounds(n) and (g.kind_at(n) == CqbGrid.Kind.WALL or g.kind_at(n) == CqbGrid.Kind.DOOR):
			out.append(d)
	return out


## ISO-6: a door stands full height only between high walls; in a low partition it is a low
## gate whose posts carry on the partition rail.
static func door_is_high(g: CqbGrid, c: Vector2i) -> bool:
	var along_y: bool = door_along_y(g, c)
	var a: Vector2i = c + (Vector2i(0, -1) if along_y else Vector2i(-1, 0))
	var b: Vector2i = c + (Vector2i(0, 1) if along_y else Vector2i(1, 0))
	return (g.in_bounds(a) and wall_is_high(g, a)) and (g.in_bounds(b) and wall_is_high(g, b))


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
static func floor_image(g: CqbGrid, tw: int, hull: String = HULL_FOE) -> Dictionary:
	var ext: Rect2 = extent(g, tw)
	var o: Vector2i = Vector2i(-int(ext.position.x), -int(ext.position.y))
	var size: Vector2i = Vector2i(int(ceil(ext.size.x)), int(ceil(ext.size.y)))
	var key: String = "floor|%s|%d|%d,%d|%s" % [_grid_key(g), tw, size.x, size.y, hull]
	if _cache.has(key):
		return _cache[key]
	var cv: IsoShipPainter._Canvas = IsoShipPainter._Canvas.new(maxi(1, size.x), maxi(1, size.y))
	var pal: Dictionary = palette(hull)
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
				col = (IsoShipPainter.WINDOW_PLAYER if pal == IsoShipPainter.PAL_PLAYER else IsoShipPainter.WINDOW_ENEMY).darkened(0.0 if left else 0.25)
			cv.put(n.x + u, n.y + br + kk, col)


# ------------------------------------------------------------------ pieces ----

## A piece image with its anchor: the pixel that sits on the cell centre (the sort point).
static func _piece_canvas(tw: int, up: int, pad: int = 0) -> Dictionary:
	var w: int = tw + 2 + pad * 2
	var hgt: int = tw / 2 + up + 3 + pad
	var o: Vector2i = Vector2i(w / 2, up + 1)  # plan (0, 0) of the cell = its N vertex
	return {"cv": IsoShipPainter._Canvas.new(w, hgt), "o": o, "anchor": o + Vector2i(0, Iso.half_h(tw))}


static func _opens(g: CqbGrid, n: Vector2i) -> bool:
	return g.in_bounds(n) and g.kind_at(n) != CqbGrid.Kind.WALL


## One wall cell. High = outer back wall with ribs, a zone stripe and (ISO-6) a room fixture on
## the face that looks into the room. Low (ISO-6) = a dark footing with a thin rail along the
## bulkhead line, joined to the neighbouring walls and door posts, zone stripe under the cap.
static func wall_image(g: CqbGrid, c: Vector2i, tw: int, hull: String = HULL_FOE) -> Dictionary:
	var high: bool = wall_is_high(g, c)
	var rid: String = room_near(g, c)
	var var_i: int = IsoShipPainter._hash(c.x, c.y, 7) % 6
	var face_y: bool = _opens(g, c + Vector2i(0, 1))
	var face_x: bool = _opens(g, c + Vector2i(1, 0))
	var links: Array[Vector2i] = []
	if not high:
		links = wall_links(g, c)
	var key: String = "wall|%d|%s|%s|%d|%s|%s|%s|%s" % [tw, high, rid, var_i, face_y, face_x, str(links), hull]
	if _cache.has(key):
		return _cache[key]
	var pal: Dictionary = palette(hull)
	var h: Dictionary = heights(tw)
	var hz: int = int(h["wall_hi"]) if high else int(h["wall_lo"])
	var pc: Dictionary = _piece_canvas(tw, hz, 8 if high else 0)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var cell: Rect2 = Rect2(0, 0, 1, 1)
	var zone: Color = zone_color(rid)
	var fixture: String = ""
	if high:
		IsoShipPainter._box(cv, cell, 0.0, float(hz), tw, o, pal["cap"], pal["wall_y"], pal["wall_x"])
		# Ribs and a zone stripe on both visible faces.
		for t: float in [0.25, 0.75]:
			IsoShipPainter._line3(cv, Vector2(t, 1.0), 1.0, Vector2(t, 1.0), float(hz) - 1.0, tw, o, (pal["wall_y"] as Color).darkened(0.16))
			IsoShipPainter._line3(cv, Vector2(1.0, t), 1.0, Vector2(1.0, t), float(hz) - 1.0, tw, o, (pal["wall_x"] as Color).darkened(0.16))
		var zs: float = float(hz) * 0.45
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), zs, Vector2(1.0, 1.0), zs, tw, o, zone.darkened(0.1))
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), zs + 1.0, Vector2(1.0, 1.0), zs + 1.0, tw, o, zone.darkened(0.35))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), zs, Vector2(1.0, 1.0), zs, tw, o, zone.darkened(0.3))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), zs + 1.0, Vector2(1.0, 1.0), zs + 1.0, tw, o, zone.darkened(0.5))
		IsoShipPainter._line3(cv, Vector2(0.0, 1.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, (pal["cap"] as Color).lightened(0.15))
		IsoShipPainter._line3(cv, Vector2(1.0, 0.0), float(hz), Vector2(1.0, 1.0), float(hz), tw, o, (pal["cap"] as Color).lightened(0.1))
		fixture = _fixture(cv, tw, o, hz, rid, var_i, face_y, face_x, pal)
	else:
		var ft: float = float(h["footing"])
		var cut: Color = pal["cut"]
		IsoShipPainter._box(cv, cell, 0.0, ft, tw, o, cut.darkened(0.1), cut.darkened(0.3), cut.darkened(0.45))
		for r: Rect2 in rail_rects(links):
			IsoShipPainter._box(cv, r, ft, float(hz), tw, o, pal["cap"], pal["wall_y"], pal["wall_x"])
			var zz: float = float(hz) - 3.0
			IsoShipPainter._line3(cv, Vector2(r.position.x, r.end.y), zz, Vector2(r.end.x, r.end.y), zz, tw, o, zone.darkened(0.1))
			IsoShipPainter._line3(cv, Vector2(r.end.x, r.position.y), zz, Vector2(r.end.x, r.end.y), zz, tw, o, zone.darkened(0.35))
			IsoShipPainter._line3(cv, Vector2(r.position.x, r.end.y), float(hz), Vector2(r.end.x, r.end.y), float(hz), tw, o, (pal["cap"] as Color).lightened(0.2))
	# No ink ring: neighbouring wall pieces join into one run; a dark foot line grounds them.
	IsoShipPainter._line3(cv, Vector2(0.0, 1.0), 0.0, Vector2(1.0, 1.0), 0.0, tw, o, IsoShipPainter.INK)
	IsoShipPainter._line3(cv, Vector2(1.0, 0.0), 0.0, Vector2(1.0, 1.0), 0.0, tw, o, IsoShipPainter.INK)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"], "high": high, "fixture": fixture}
	_cache[key] = out
	return out


## ISO-6: the rail of a low wall as boxes drawn back to front: arms toward -x / -y, the centre
## post, then arms toward +x / +y (they never overlap, so faces stay clean at joints).
static func rail_rects(links: Array[Vector2i]) -> Array[Rect2]:
	var t0: float = RAIL_T0
	var t1: float = RAIL_T1
	var out: Array[Rect2] = []
	if links.has(Vector2i(-1, 0)):
		out.append(Rect2(0.0, t0, t0, t1 - t0))
	if links.has(Vector2i(0, -1)):
		out.append(Rect2(t0, 0.0, t1 - t0, t0))
	out.append(Rect2(t0, t0, t1 - t0, t1 - t0))
	if links.has(Vector2i(1, 0)):
		out.append(Rect2(t1, t0, 1.0 - t1, t1 - t0))
	if links.has(Vector2i(0, 1)):
		out.append(Rect2(t0, t1, t1 - t0, 1.0 - t1))
	return out


## A box standing out of the room-facing wall face: `a`..`b` along the face, `d` deep.
static func _face_box(cv: IsoShipPainter._Canvas, tw: int, o: Vector2i, y_face: bool, a: float, b: float, d: float,
		z0: float, z1: float, top: Color, left: Color, right: Color) -> Rect2:
	var r: Rect2 = Rect2(a, 1.0, b - a, d) if y_face else Rect2(1.0, a, d, b - a)
	IsoShipPainter._box(cv, r, z0, z1, tw, o, top, left, right)
	return r


## ISO-6 room fixtures on back walls (all decoration on wall cells, never on walkable ones):
## bridge screen banks with a desk, crew-deck life support units and lockers, airlock oxygen
## tanks and warning lamps. Returns the fixture id ("" = plain wall).
static func _fixture(cv: IsoShipPainter._Canvas, tw: int, o: Vector2i, hz: int, rid: String, var_i: int,
		face_y: bool, face_x: bool, pal: Dictionary) -> String:
	if not face_y and not face_x:
		return ""
	var fy: bool = face_y
	var fhz: float = float(hz)
	var steel: Color = pal["wall_y"]
	match rid:
		"bridge":
			if var_i % 2 == 0:
				_face_panel(cv, tw, o, hz, fy, SCREEN.darkened(0.15), SCREEN.lightened(0.3))
				var desk: Color = CONSOLE
				var r: Rect2 = _face_box(cv, tw, o, fy, 0.14, 0.86, 0.2, 0.0, fhz * 0.32, desk.lightened(0.2), desk, desk.darkened(0.3))
				var zt: float = fhz * 0.32
				if fy:
					IsoShipPainter._line3(cv, Vector2(0.22, 1.08), zt, Vector2(0.78, 1.08), zt, tw, o, SCREEN.lightened(0.2))
					IsoShipPainter._dot(cv, Vector2(0.3, 1.14), zt, tw, o, LAMP_GREEN)
					IsoShipPainter._dot(cv, Vector2(0.7, 1.14), zt, tw, o, LAMP_RED)
				else:
					IsoShipPainter._line3(cv, Vector2(1.08, 0.22), zt, Vector2(1.08, 0.78), zt, tw, o, SCREEN.lightened(0.2))
					IsoShipPainter._dot(cv, Vector2(1.14, 0.3), zt, tw, o, LAMP_GREEN)
				return "screen_bank" if r.size.x > 0.0 else ""
			if var_i == 3:
				_face_panel(cv, tw, o, hz, fy, SCREEN.darkened(0.3), SCREEN)
				return "status_screen"
		"crew_deck":
			if var_i % 3 == 0:
				var ls: Color = Color8(150, 160, 156)
				_face_box(cv, tw, o, fy, 0.14, 0.86, 0.18, 0.0, fhz * 0.62, ls.lightened(0.15), ls.darkened(0.05), ls.darkened(0.3))
				# Fan grille on the front face, a green status lamp and a support-green band.
				var zc: float = fhz * 0.32
				for i: int in 8:
					var ang: float = float(i) * TAU / 8.0
					var u: float = 0.5 + cos(ang) * 0.16
					var zz: float = zc + sin(ang) * fhz * 0.12
					if fy:
						IsoShipPainter._dot(cv, Vector2(u, 1.18), zz, tw, o, ls.darkened(0.55))
					else:
						IsoShipPainter._dot(cv, Vector2(1.18, u), zz, tw, o, ls.darkened(0.55))
				var zb: float = fhz * 0.55
				if fy:
					IsoShipPainter._line3(cv, Vector2(0.14, 1.18), zb, Vector2(0.86, 1.18), zb, tw, o, LIFE_SUPPORT)
					IsoShipPainter._dot(cv, Vector2(0.5, 1.18), zc, tw, o, LIFE_SUPPORT.lightened(0.3))
				else:
					IsoShipPainter._line3(cv, Vector2(1.18, 0.14), zb, Vector2(1.18, 0.86), zb, tw, o, LIFE_SUPPORT)
					IsoShipPainter._dot(cv, Vector2(1.18, 0.5), zc, tw, o, LIFE_SUPPORT.lightened(0.3))
				return "life_support"
			if var_i % 3 == 1:
				for span: Vector2 in [Vector2(0.1, 0.48), Vector2(0.52, 0.9)]:
					_face_box(cv, tw, o, fy, span.x, span.y, 0.12, 0.0, fhz - 5.0, steel.lightened(0.25), steel.darkened(0.02), steel.darkened(0.25))
					var mid: float = (span.x + span.y) * 0.5
					for zv: float in [fhz - 9.0, fhz - 11.0]:
						if fy:
							IsoShipPainter._line3(cv, Vector2(mid - 0.08, 1.12), zv, Vector2(mid + 0.08, 1.12), zv, tw, o, steel.darkened(0.45))
						else:
							IsoShipPainter._line3(cv, Vector2(1.12, mid - 0.08), zv, Vector2(1.12, mid + 0.08), zv, tw, o, steel.darkened(0.45))
				return "lockers"
		"airlock":
			if var_i % 3 == 1:
				for span2: Vector2 in [Vector2(0.16, 0.38), Vector2(0.42, 0.64)]:
					_face_box(cv, tw, o, fy, span2.x, span2.y, 0.16, 0.0, fhz * 0.6, TANK.lightened(0.1), TANK.darkened(0.1), TANK.darkened(0.35))
					var m2: float = (span2.x + span2.y) * 0.5
					var zb2: float = fhz * 0.42
					if fy:
						IsoShipPainter._line3(cv, Vector2(span2.x, 1.16), zb2, Vector2(span2.y, 1.16), zb2, tw, o, IsoShipPainter.SILL)
						IsoShipPainter._dot(cv, Vector2(m2, 1.08), fhz * 0.6 + 1.0, tw, o, IsoShipPainter.INK)
					else:
						IsoShipPainter._line3(cv, Vector2(1.16, span2.x), zb2, Vector2(1.16, span2.y), zb2, tw, o, IsoShipPainter.SILL)
						IsoShipPainter._dot(cv, Vector2(1.08, m2), fhz * 0.6 + 1.0, tw, o, IsoShipPainter.INK)
				var lp: Vector2 = Vector2(0.78, 1.0) if fy else Vector2(1.0, 0.78)
				IsoShipPainter._dot(cv, lp, fhz - 4.0, tw, o, LAMP_RED)
				IsoShipPainter._dot(cv, lp + Vector2(0.05, 0.0), fhz - 4.0, tw, o, LAMP_RED.lightened(0.3))
				return "oxygen_tanks"
			if var_i % 3 == 2:
				var lp2: Vector2 = Vector2(0.5, 1.0) if fy else Vector2(1.0, 0.5)
				IsoShipPainter._dot(cv, lp2, fhz - 4.0, tw, o, LAMP_RED)
				IsoShipPainter._dot(cv, lp2 + Vector2(0.05, 0.0), fhz - 4.0, tw, o, LAMP_RED.lightened(0.3))
				return "warning_lamp"
	return ""


## A recessed panel on the room-facing face of a high wall (screen or locker door).
static func _face_panel(cv: IsoShipPainter._Canvas, tw: int, o: Vector2i, hz: int, y_face: bool, body: Color, hi: Color) -> void:
	var z0: float = float(hz) * 0.55
	var z1: float = float(hz) - 3.0
	for i: int in 5:
		var z: float = z0 + (z1 - z0) * float(i) / 4.0
		var a: Vector2 = Vector2(0.3, 1.0) if y_face else Vector2(1.0, 0.3)
		var b: Vector2 = Vector2(0.7, 1.0) if y_face else Vector2(1.0, 0.7)
		IsoShipPainter._line3(cv, a, z, b, z, tw, o, hi if i == 4 or i == 0 else body)


## Door cell: two posts and (closed) a panel between them with hazard stripes; a lamp on a post
## reads red when shut, green when open. ISO-6: in a low partition the door is a low gate whose
## posts have the rail's thickness, colours and zone stripe, so the bulkhead line runs through.
static func door_image(g: CqbGrid, c: Vector2i, tw: int, open: bool, hull: String = HULL_FOE) -> Dictionary:
	var along_y: bool = door_along_y(g, c)
	var high: bool = door_is_high(g, c)
	var rid: String = room_near(g, c)
	var key: String = "door|%d|%s|%s|%s|%s|%s" % [tw, along_y, open, high, hull, rid]
	if _cache.has(key):
		return _cache[key]
	var pal: Dictionary = palette(hull)
	var h: Dictionary = heights(tw)
	var hz: int = int(h["door"]) if high else int(h["door_lo"])
	var pc: Dictionary = _piece_canvas(tw, hz + 2)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var t0: float = 0.36 if high else RAIL_T0
	var t1: float = 0.64 if high else RAIL_T1
	var pl: float = 0.16 if high else 0.2
	var post_a: Rect2 = Rect2(t0, 0.0, t1 - t0, pl) if along_y else Rect2(0.0, t0, pl, t1 - t0)
	var post_b: Rect2 = Rect2(t0, 1.0 - pl, t1 - t0, pl) if along_y else Rect2(1.0 - pl, t0, pl, t1 - t0)
	var panel: Rect2 = Rect2(0.44, pl, 0.12, 1.0 - 2.0 * pl) if along_y else Rect2(pl, 0.44, 1.0 - 2.0 * pl, 0.12)
	var cap: Color = pal["cap"]
	var zone: Color = zone_color(rid)
	_post(cv, post_a, hz, tw, o, pal, zone, high)
	if not open:
		var body: Color = Color8(150, 156, 160)
		var ph: float = float(hz) - (0.0 if high else 3.0)
		IsoShipPainter._box(cv, panel, 0.0, ph, tw, o, body.lightened(0.1), body, body.darkened(0.25))
		# Hazard chevrons along the panel's visible face.
		for i: int in 6:
			var s: float = pl + (1.0 - 2.0 * pl) * (float(i) + 0.5) / 6.0
			var col: Color = IsoShipPainter.SILL if i % 2 == 0 else HAZARD_DARK
			for z: int in range(2, 5):
				if along_y:
					IsoShipPainter._dot(cv, Vector2(0.56, s), float(z), tw, o, col)
				else:
					IsoShipPainter._dot(cv, Vector2(s, 0.56), float(z), tw, o, col)
		var mid: float = ph * 0.5
		if along_y:
			IsoShipPainter._line3(cv, Vector2(0.56, 0.5), 1.0, Vector2(0.56, 0.5), ph - 1.0, tw, o, body.darkened(0.45))
			IsoShipPainter._line3(cv, Vector2(0.56, pl + 0.04), mid, Vector2(0.56, 1.0 - pl - 0.04), mid, tw, o, body.darkened(0.2))
		else:
			IsoShipPainter._line3(cv, Vector2(0.5, 0.56), 1.0, Vector2(0.5, 0.56), ph - 1.0, tw, o, body.darkened(0.45))
			IsoShipPainter._line3(cv, Vector2(pl + 0.04, 0.56), mid, Vector2(1.0 - pl - 0.04, 0.56), mid, tw, o, body.darkened(0.2))
	_post(cv, post_b, hz, tw, o, pal, zone, high)
	var lamp: Color = LAMP_GREEN if open else LAMP_RED
	var lp: Vector2 = post_b.get_center()
	IsoShipPainter._dot(cv, lp, float(hz + 2), tw, o, lamp)
	IsoShipPainter._dot(cv, lp + Vector2(0.03, 0.03), float(hz + 2), tw, o, lamp.lightened(0.3))
	IsoShipPainter._dot(cv, post_a.get_center(), float(hz + 2), tw, o, cap.lightened(0.2))
	IsoShipPainter._outline(cv)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"], "high": high}
	_cache[key] = out
	return out


static func _post(cv: IsoShipPainter._Canvas, r: Rect2, hz: int, tw: int, o: Vector2i, pal: Dictionary, zone: Color, high: bool) -> void:
	IsoShipPainter._box(cv, r, 0.0, float(hz + 2), tw, o, pal["cap"], pal["wall_y"], pal["wall_x"])
	if high:
		return
	# Same zone stripe as the partition rail it continues.
	var zz: float = float(heights(tw)["wall_lo"]) - 3.0
	IsoShipPainter._line3(cv, Vector2(r.position.x, r.end.y), zz, Vector2(r.end.x, r.end.y), zz, tw, o, zone.darkened(0.1))
	IsoShipPainter._line3(cv, Vector2(r.end.x, r.position.y), zz, Vector2(r.end.x, r.end.y), zz, tw, o, zone.darkened(0.35))


## Cover variant for a cell: by room when the room has a set (ROOM_COVER), else 0-2.
static func cover_variant(c: Vector2i, room: String = "") -> int:
	var hs: int = IsoShipPainter._hash(c.x, c.y, 13)
	if ROOM_COVER.has(room):
		var opts: Array = ROOM_COVER[room]
		return int(opts[hs % opts.size()])
	return hs % 3


## Cover block. Low cover reads below a crew member's chest; `high` (not in the M1 data yet)
## is a tall locker that stands over the helmet.
static func cover_image(c: Vector2i, tw: int, room: String = "", hull: String = HULL_FOE, high: bool = false) -> Dictionary:
	var vi: int = COVER_LOCKER if high else cover_variant(c, room)
	var key: String = "cover|%d|%d|%s" % [tw, vi, hull]
	if _cache.has(key):
		return _cache[key]
	var pal: Dictionary = palette(hull)
	var h: Dictionary = heights(tw)
	var hz: int = int(h["cover_hi"]) if high else int(h["cover"])
	var pc: Dictionary = _piece_canvas(tw, hz + 4)
	var cv: IsoShipPainter._Canvas = pc["cv"]
	var o: Vector2i = pc["o"]
	var r: Rect2 = Rect2(0.14, 0.14, 0.72, 0.72)
	var fz: float = float(hz)
	match vi:
		0:
			IsoShipPainter._box(cv, r, 0.0, fz, tw, o, CRATE.lightened(0.12), CRATE.darkened(0.15), CRATE.darkened(0.35))
			IsoShipPainter._bands(cv, r, 0.0, fz, tw, o, CRATE.darkened(0.45), 0.3)
			IsoShipPainter._line3(cv, Vector2(0.14, 0.86), fz, Vector2(0.86, 0.86), fz, tw, o, CRATE.lightened(0.3))
			IsoShipPainter._dot(cv, Vector2(0.75, 0.86), fz * 0.5, tw, o, IsoShipPainter.SILL)
			IsoShipPainter._dot(cv, Vector2(0.86, 0.75), fz * 0.5, tw, o, IsoShipPainter.SILL)
		1:
			IsoShipPainter._box(cv, r, 0.0, fz, tw, o, CONSOLE.lightened(0.15), CONSOLE.darkened(0.1), CONSOLE.darkened(0.3))
			IsoShipPainter._box(cv, Rect2(0.24, 0.3, 0.52, 0.4), fz, fz + 3.0, tw, o, SCREEN.darkened(0.2), CONSOLE.darkened(0.2), CONSOLE.darkened(0.4))
			IsoShipPainter._line3(cv, Vector2(0.3, 0.4), fz + 3.0, Vector2(0.7, 0.4), fz + 3.0, tw, o, SCREEN.lightened(0.35))
		2:
			IsoShipPainter._box(cv, r, 0.0, fz, tw, o, BARRIER.lightened(0.14), BARRIER.darkened(0.12), BARRIER.darkened(0.32))
			for i: int in 4:
				var s: float = 0.14 + 0.72 * (float(i) + 0.5) / 4.0
				var col: Color = IsoShipPainter.SILL if i % 2 == 0 else HAZARD_DARK
				IsoShipPainter._line3(cv, Vector2(s, 0.86), 2.0, Vector2(s + 0.08, 0.86), fz - 2.0, tw, o, col)
		3:
			# Chart table: a pedestal under a wide slab with a glowing star chart on top.
			IsoShipPainter._box(cv, Rect2(0.34, 0.34, 0.32, 0.32), 0.0, fz - 3.0, tw, o, CONSOLE, CONSOLE.darkened(0.15), CONSOLE.darkened(0.35))
			IsoShipPainter._box(cv, Rect2(0.1, 0.1, 0.8, 0.8), fz - 3.0, fz, tw, o, SCREEN.darkened(0.55), CONSOLE.darkened(0.05), CONSOLE.darkened(0.3))
			for t: float in [0.3, 0.5, 0.7]:
				IsoShipPainter._line3(cv, Vector2(0.16, t), fz, Vector2(0.84, t), fz, tw, o, SCREEN.darkened(0.25))
				IsoShipPainter._line3(cv, Vector2(t, 0.16), fz, Vector2(t, 0.84), fz, tw, o, SCREEN.darkened(0.25))
			IsoShipPainter._dot(cv, Vector2(0.42, 0.58), fz, tw, o, SCREEN.lightened(0.4))
			IsoShipPainter._dot(cv, Vector2(0.62, 0.36), fz, tw, o, IsoShipPainter.SILL)
		4:
			# Mess bench: a steel table on a solid base with a tray and a cup on top.
			var tb: Color = (pal["wall_y"] as Color).lightened(0.1)
			IsoShipPainter._box(cv, Rect2(0.22, 0.26, 0.56, 0.48), 0.0, fz - 2.0, tw, o, tb.darkened(0.2), tb.darkened(0.3), tb.darkened(0.5))
			IsoShipPainter._box(cv, Rect2(0.12, 0.16, 0.76, 0.68), fz - 2.0, fz, tw, o, tb.lightened(0.15), tb, tb.darkened(0.25))
			IsoShipPainter._box(cv, Rect2(0.3, 0.32, 0.24, 0.18), fz, fz + 1.0, tw, o, Color8(170, 120, 70), Color8(130, 90, 54), Color8(110, 76, 46))
			IsoShipPainter._box(cv, Rect2(0.62, 0.56, 0.08, 0.08), fz, fz + 3.0, tw, o, Color8(230, 232, 236), Color8(200, 204, 210), Color8(170, 174, 182))
		_:
			# Tall locker (high cover): steel cabinet, door seam, vents and a status lamp.
			var lk: Color = pal["wall_y"]
			var lr: Rect2 = Rect2(0.16, 0.2, 0.68, 0.6)
			IsoShipPainter._box(cv, lr, 0.0, fz, tw, o, (pal["cap"] as Color), lk, lk.darkened(0.25))
			IsoShipPainter._line3(cv, Vector2(0.5, 0.8), 1.0, Vector2(0.5, 0.8), fz - 1.0, tw, o, lk.darkened(0.45))
			for zv: float in [fz - 4.0, fz - 6.0, fz - 8.0]:
				IsoShipPainter._line3(cv, Vector2(0.22, 0.8), zv, Vector2(0.42, 0.8), zv, tw, o, lk.darkened(0.35))
				IsoShipPainter._line3(cv, Vector2(0.58, 0.8), zv, Vector2(0.78, 0.8), zv, tw, o, lk.darkened(0.35))
			IsoShipPainter._dot(cv, Vector2(0.84, 0.5), fz * 0.6, tw, o, LAMP_GREEN)
	IsoShipPainter._outline(cv)
	var out: Dictionary = {"image": cv.image(), "anchor": pc["anchor"], "variant": vi, "high": high}
	_cache[key] = out
	return out
