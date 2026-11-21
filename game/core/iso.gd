class_name Iso
extends RefCounted
## ISO-1: 2:1 isometric projection shared by the ship board (and, from ISO-5, the CQB board).
## Plan space: cell (x, y), x grows down-right on screen, y grows down-left. A tile is `tw` px
## wide and tw/2 px tall; heights (z) go straight up in screen px. `tw` is a multiple of 4 so
## half-steps stay on whole pixels and every edge is a clean 2:1 pixel line.

const TW_MIN: int = 12
const TW_MAX: int = 48


static func half_w(tw: int) -> int:
	return tw / 2


static func half_h(tw: int) -> int:
	return tw / 4


## Plan point (cells, z = 0) -> screen offset from the plan origin.
static func to_screen(p: Vector2, tw: int) -> Vector2:
	return Vector2((p.x - p.y) * float(half_w(tw)), (p.x + p.y) * float(half_h(tw)))


## Inverse of `to_screen` on the deck plane (z = 0): picking.
static func to_plan(s: Vector2, tw: int) -> Vector2:
	var a: float = s.x / float(half_w(tw))
	var b: float = s.y / float(half_h(tw))
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


static func cell_at(s: Vector2, tw: int) -> Vector2i:
	var p: Vector2 = to_plan(s, tw)
	return Vector2i(floori(p.x), floori(p.y))


static func cell_center(cell: Vector2i, tw: int) -> Vector2:
	return to_screen(Vector2(cell) + Vector2(0.5, 0.5), tw)


## Painter's order: back (top of screen) first. Ties break on x so rows draw left to right.
static func depth(cell: Vector2i) -> int:
	return (cell.x + cell.y) * 1024 + cell.x


## A screen direction (arrow key / stick) as a plan-space direction, for diagonal input.
static func screen_dir_to_plan(dir: Vector2) -> Vector2:
	return Vector2(dir.x * 0.5 + dir.y, dir.y - dir.x * 0.5)


## Pixel span of row `r` of a tile whose top (N) vertex is at x = 0: [lo, hi] inclusive.
## Rows 0..tw/2-1; adjacent tiles tile exactly with no overlap and no gap.
static func row_span(r: int, tw: int) -> Vector2i:
	var th: int = tw / 2
	var d: int = r if r < th / 2 else th - 1 - r
	return Vector2i(-(2 * d + 1), 2 * d)


## First tile row covered at column offset `u` from the N vertex (top edge of the diamond).
static func top_row(u: int) -> int:
	if u >= 0:
		return (u + 1) / 2
	return (-u) / 2


## Last tile row covered at column offset `u` (bottom edge of the diamond).
static func bottom_row(u: int, tw: int) -> int:
	return tw / 2 - 1 - top_row(u)
