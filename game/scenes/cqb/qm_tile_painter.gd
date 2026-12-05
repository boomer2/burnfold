class_name QmTilePainter
extends RefCounted
## Art-QM-1: the top-down CQB deck at 16px tiles, painted in code. Walls are a top face plus a
## short south face where a floor lies below (3/4 depth); doors show their panel shut or slid
## into the frame; low cover is a crate with a front face; wall faces carry non-blocking fixtures
## (consoles, lockers, pipes). Art-QM-5: colours come from the sector palette (QmPalettes);
## PAL is the default (derelict / station) set and the fallback for missing keys.
## Visual only: reads the grid, never changes it.

const T: int = 16
## South face height of a wall (px, inside the wall tile).
const FACE: int = 6
const PAL: Dictionary = {
	"floor": Color8(64, 74, 80), "floor2": Color8(56, 66, 72), "seam": Color8(44, 52, 58),
	"wall": Color8(30, 36, 42), "hull": Color8(18, 22, 27), "face": Color8(54, 62, 70),
	"edge": Color8(92, 104, 112), "accent": Color8(214, 170, 52), "ink": Color8(10, 12, 18),
	"crate": Color8(120, 92, 54), "crate2": Color8(70, 96, 110), "door": Color8(78, 84, 90),
	"screen": Color8(60, 190, 230), "locker": Color8(60, 70, 78), "pipe": Color8(48, 56, 64),
}
## Palette used by the paint calls in progress (set by deck_image / paint_cell).
static var _pal: Dictionary = PAL
## Door state to paint instead of the grid's (-1 = the grid's; 0 shut; 1 open): remembered doors.
static var _door_shown: int = -1


## Pixel rect of cell `c` (board space; plan (0, 0) is the board origin).
static func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c * T), Vector2(T, T))


static func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c * T) + Vector2(T, T) * 0.5


@warning_ignore("integer_division")
static func cell_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / float(T)), floori(p.y / float(T)))


static func board_size(g: CqbGrid) -> Vector2i:
	return Vector2i(g.width * T, g.height * T)


static func _hash(c: Vector2i, s: int = 0) -> int:
	return absi((c.x * 73856093) ^ (c.y * 19349663) ^ (s * 83492791)) & 0xffff


static func _is_wall(g: CqbGrid, c: Vector2i) -> bool:
	return not g.in_bounds(c) or g.kind_at(c) == CqbGrid.Kind.WALL


static func _rect(img: Image, r: Rect2i, col: Color) -> void:
	img.fill_rect(r.intersection(Rect2i(Vector2i.ZERO, img.get_size())), col)


static func _shade(col: Color, k: float) -> Color:
	return Color(clampf(col.r + k, 0, 1), clampf(col.g + k, 0, 1), clampf(col.b + k, 0, 1), 1.0)


## The whole deck as one image (board_size), with doors in their current state.
static func deck_image(g: CqbGrid, pal: Dictionary = {}) -> Image:
	_pal = PAL if pal.is_empty() else pal
	var sz: Vector2i = board_size(g)
	var img: Image = Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(_pal["hull"])
	for y: int in g.height:
		for x: int in g.width:
			_paint(img, g, Vector2i(x, y))
	return img


## Repaint one cell. `door_open` (-1 = the grid's state, 0 shut, 1 open) lets the board show a
## remembered door as it was last seen.
static func paint_cell(img: Image, g: CqbGrid, c: Vector2i, pal: Dictionary = {}, door_open: int = -1) -> void:
	_pal = PAL if pal.is_empty() else pal
	_door_shown = door_open
	_paint(img, g, c)
	_door_shown = -1


static func _paint(img: Image, g: CqbGrid, c: Vector2i) -> void:
	var o: Vector2i = c * T
	match g.kind_at(c):
		CqbGrid.Kind.WALL:
			_wall(img, g, c, o)
		CqbGrid.Kind.DOOR:
			_floor(img, c, o)
			_door(img, g, c, o)
		CqbGrid.Kind.COVER:
			_floor(img, c, o)
			_cover(img, c, o)
		CqbGrid.Kind.EXIT:
			_floor(img, c, o)
			_exit(img, o)
		_:
			_floor(img, c, o)


static func _floor(img: Image, c: Vector2i, o: Vector2i) -> void:
	var base: Color = _pal["floor"] if _hash(c) % 7 != 0 else _pal["floor2"]
	_rect(img, Rect2i(o, Vector2i(T, T)), base)
	_rect(img, Rect2i(o + Vector2i(T - 1, 0), Vector2i(1, T)), _shade(base, -0.055))
	_rect(img, Rect2i(o + Vector2i(0, T - 1), Vector2i(T, 1)), _shade(base, -0.055))
	_rect(img, Rect2i(o, Vector2i(T - 1, 1)), _shade(base, 0.03))
	for r: Vector2i in [Vector2i(2, 2), Vector2i(13, 2), Vector2i(2, 13), Vector2i(13, 13)]:
		img.set_pixelv(o + r, _shade(base, -0.08))
	if _hash(c, 2) % 9 == 0:
		for k: int in range(0, 12, 3):
			for i: int in 9:
				img.set_pixelv(o + Vector2i(2 + k + i / 3, 12 - i), _shade(base, -0.03))


static func _wall(img: Image, g: CqbGrid, c: Vector2i, o: Vector2i) -> void:
	var near: bool = false
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if not _is_wall(g, c + Vector2i(dx, dy)):
				near = true
	var base: Color = _pal["wall"] if near else _pal["hull"]
	_rect(img, Rect2i(o, Vector2i(T, T)), base)
	if not near:
		if _hash(c) % 5 == 0:
			_rect(img, Rect2i(o + Vector2i(0, 7), Vector2i(T, 1)), _shade(base, 0.03))
		return
	# Top face: a panel outline and a lit rim toward open cells.
	var pc: Color = _shade(base, 0.028)
	_rect(img, Rect2i(o + Vector2i(2, 2), Vector2i(12, 1)), pc)
	_rect(img, Rect2i(o + Vector2i(2, 2), Vector2i(1, 7)), pc)
	_rect(img, Rect2i(o + Vector2i(13, 2), Vector2i(1, 7)), pc)
	if not _is_wall(g, c + Vector2i(-1, 0)):
		_rect(img, Rect2i(o, Vector2i(1, T)), _pal["edge"])
	if not _is_wall(g, c + Vector2i(1, 0)):
		_rect(img, Rect2i(o + Vector2i(T - 1, 0), Vector2i(1, T)), _pal["edge"])
	if not _is_wall(g, c + Vector2i(0, -1)):
		_rect(img, Rect2i(o, Vector2i(T, 1)), _pal["edge"])
	if not _is_wall(g, c + Vector2i(0, 1)):
		# South face (3/4 depth) with a panel line and, by hash, a wall fixture.
		var fy: int = T - FACE
		_rect(img, Rect2i(o + Vector2i(0, fy), Vector2i(T, FACE)), _pal["face"])
		_rect(img, Rect2i(o + Vector2i(0, fy), Vector2i(T, 1)), _pal["edge"])
		_rect(img, Rect2i(o + Vector2i(0, fy + 3), Vector2i(T, 1)), _shade(_pal["face"], -0.04))
		_rect(img, Rect2i(o + Vector2i(0, T - 1), Vector2i(T, 1)), _pal["ink"])
		_fixture(img, c, o + Vector2i(0, fy))


## Non-blocking wall-face fixtures: console with a lit screen, locker, or pipe run.
static func _fixture(img: Image, c: Vector2i, o: Vector2i) -> void:
	match _hash(c, 5) % 4:
		0:
			_rect(img, Rect2i(o + Vector2i(3, 1), Vector2i(10, 4)), _pal["ink"])
			_rect(img, Rect2i(o + Vector2i(4, 2), Vector2i(8, 2)), _pal["screen"])
			img.set_pixelv(o + Vector2i(10, 2), _shade(_pal["screen"], 0.25))
		1:
			_rect(img, Rect2i(o + Vector2i(2, 1), Vector2i(5, 5)), _pal["locker"])
			_rect(img, Rect2i(o + Vector2i(9, 1), Vector2i(5, 5)), _pal["locker"])
			img.set_pixelv(o + Vector2i(6, 3), _pal["accent"])
			img.set_pixelv(o + Vector2i(13, 3), _pal["accent"])
		2:
			_rect(img, Rect2i(o + Vector2i(0, 2), Vector2i(T, 1)), _pal["pipe"])
			_rect(img, Rect2i(o + Vector2i(0, 4), Vector2i(T, 1)), _shade(_pal["pipe"], 0.06))
		_:
			pass


static func door_spans_x(g: CqbGrid, c: Vector2i) -> bool:
	## True when the door sits in a wall running left-right (walls left and right of it).
	return _is_wall(g, c + Vector2i(-1, 0)) and _is_wall(g, c + Vector2i(1, 0))


static func _door(img: Image, g: CqbGrid, c: Vector2i, o: Vector2i) -> void:
	var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN if _door_shown < 0 else _door_shown == 1
	var acc: Color = _pal["accent"]
	if door_spans_x(g, c):
		# Frame posts at the left and right; the panel spans left-right with a south face.
		_rect(img, Rect2i(o, Vector2i(2, T)), _pal["edge"])
		_rect(img, Rect2i(o + Vector2i(T - 2, 0), Vector2i(2, T)), _pal["edge"])
		if open:
			_rect(img, Rect2i(o + Vector2i(2, 6), Vector2i(2, 4)), _pal["door"])
			_rect(img, Rect2i(o + Vector2i(T - 4, 6), Vector2i(2, 4)), _pal["door"])
		else:
			_rect(img, Rect2i(o + Vector2i(2, 4), Vector2i(T - 4, 5)), _pal["door"])
			_rect(img, Rect2i(o + Vector2i(2, 9), Vector2i(T - 4, 3)), _shade(_pal["door"], -0.1))
			for x: int in range(2, T - 2):
				if (x / 2) % 2 == 0:
					img.set_pixelv(o + Vector2i(x, 6), acc)
			_rect(img, Rect2i(o + Vector2i(2, 12), Vector2i(T - 4, 1)), _pal["ink"])
	else:
		# Door in a wall running up-down: posts at the top and bottom, panel up-down.
		_rect(img, Rect2i(o, Vector2i(T, 2)), _pal["edge"])
		_rect(img, Rect2i(o + Vector2i(0, T - 3), Vector2i(T, 3)), _pal["face"])
		if open:
			_rect(img, Rect2i(o + Vector2i(6, 2), Vector2i(4, 2)), _pal["door"])
			_rect(img, Rect2i(o + Vector2i(6, T - 5), Vector2i(4, 2)), _pal["door"])
		else:
			_rect(img, Rect2i(o + Vector2i(5, 2), Vector2i(6, T - 5)), _pal["door"])
			_rect(img, Rect2i(o + Vector2i(5, 2), Vector2i(1, T - 5)), _shade(_pal["door"], 0.1))
			_rect(img, Rect2i(o + Vector2i(10, 2), Vector2i(1, T - 5)), _pal["ink"])
			for y: int in range(2, T - 3):
				if (y / 2) % 2 == 0:
					img.set_pixelv(o + Vector2i(7, y), acc)
					img.set_pixelv(o + Vector2i(8, y), acc)
	# Door light: amber when shut, cyan when open.
	img.set_pixelv(o + Vector2i(1, 1), _pal["screen"] if open else acc)


static func _cover(img: Image, c: Vector2i, o: Vector2i) -> void:
	var col: Color = _pal["crate"] if _hash(c, 3) % 3 != 0 else _pal["crate2"]
	# Top face, then a 4px front face (low cover reads lower than a wall's 6px).
	_rect(img, Rect2i(o + Vector2i(1, 2), Vector2i(14, 12)), _pal["ink"])
	_rect(img, Rect2i(o + Vector2i(2, 3), Vector2i(12, 7)), col)
	_rect(img, Rect2i(o + Vector2i(2, 3), Vector2i(12, 1)), _shade(col, 0.12))
	_rect(img, Rect2i(o + Vector2i(2, 10), Vector2i(12, 3)), _shade(col, -0.14))
	for i: int in 6:
		img.set_pixelv(o + Vector2i(4 + i * 8 / 6, 4 + i), _shade(col, -0.06))
		img.set_pixelv(o + Vector2i(11 - i * 8 / 6, 4 + i), _shade(col, -0.06))


static func _exit(img: Image, o: Vector2i) -> void:
	var acc: Color = _pal["accent"]
	for i: int in range(1, T - 1):
		img.set_pixelv(o + Vector2i(i, 1), acc)
		img.set_pixelv(o + Vector2i(i, T - 2), acc)
		img.set_pixelv(o + Vector2i(1, i), acc)
		img.set_pixelv(o + Vector2i(T - 2, i), acc)
	for k: int in 3:
		img.set_pixelv(o + Vector2i(6 - k, 5 + k), acc)
		img.set_pixelv(o + Vector2i(6 - k, 10 - k), acc)
		img.set_pixelv(o + Vector2i(10 - k, 5 + k), acc)
		img.set_pixelv(o + Vector2i(10 - k, 10 - k), acc)
