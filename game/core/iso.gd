class_name Iso
extends RefCounted
## ISO-1: 2:1 isometric (ITB style: 3:4, see `itb`) projection shared by the ship board (and, from ISO-5, the CQB board).
## Plan space: cell (x, y), x grows down-right on screen, y grows down-left. A tile is `tw` px
## wide and tw/2 px tall; heights (z) go straight up in screen px. `tw` is a multiple of 4 so
## half-steps stay on whole pixels and every edge is a clean 2:1 pixel line.

const TW_MIN: int = 12
const TW_MAX: int = 48

## ART-ITB (Art-ITB-15): style-specific projection. `itb` switches the SHIP view to the Into-the-
## Breach slope 3:4 (tile 56 x 42 px: half_w = tw/2, half_h = 3*tw/8, camera about 49 deg).
## `tw` is then a multiple of 8 so every edge stays a clean 4-across / 3-down staircase.
## Default off: the 2:1 code paths below are byte-for-byte the old ones. CQB always runs 2:1
## (CqbMapView resets the flag), ship screen sets it from `ItbStyle.enabled`.
static var itb: bool = false

const TW_MIN_ITB: int = 16
const TW_MAX_ITB: int = 64


static func tw_min() -> int:
	return TW_MIN_ITB if itb else TW_MIN


static func tw_max() -> int:
	return TW_MAX_ITB if itb else TW_MAX


## Step between legal tile widths.
static func tw_step() -> int:
	return 8 if itb else 4


static func half_w(tw: int) -> int:
	return tw / 2


static func half_h(tw: int) -> int:
	if itb:
		return tw * 3 / 8
	return tw / 4


## Whole tile height in px (the diamond's N vertex to its S vertex).
static func tile_h(tw: int) -> int:
	return half_h(tw) * 2


## Slope half_h / half_w (0.5 for 2:1, 0.75 for ITB).
static func slope() -> float:
	return 0.75 if itb else 0.5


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
	var k: float = slope()
	return Vector2(dir.x * k + dir.y, dir.y - dir.x * k)


## Pixel span of row `r` of a tile whose top (N) vertex is at x = 0: [lo, hi] inclusive.
## Rows 0..tw/2-1; adjacent tiles tile exactly with no overlap and no gap.
static func row_span(r: int, tw: int) -> Vector2i:
	var th: int = tile_h(tw)
	var d: int = r if r < th / 2 else th - 1 - r
	if itb:
		var m: int = 4 * d / 3
		return Vector2i(-(m + 1), m)
	return Vector2i(-(2 * d + 1), 2 * d)


## First tile row covered at column offset `u` from the N vertex (top edge of the diamond).
static func top_row(u: int) -> int:
	if itb:
		var up: int = u if u >= 0 else -1 - u
		return (3 * up + 3) / 4
	if u >= 0:
		return (u + 1) / 2
	return (-u) / 2


## Last tile row covered at column offset `u` (bottom edge of the diamond).
static func bottom_row(u: int, tw: int) -> int:
	return tile_h(tw) - 1 - top_row(u)
