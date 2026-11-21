class_name ShipHudLayout
extends RefCounted
## A-08 FTL-style ship-combat chrome at 640×360. Visual layout only.

const VIEW := Vector2i(640, 360)
const TOP := Rect2(0, 0, 640, 20)
const PLAYER := Rect2(4, 22, 312, 234)
const ENEMY := Rect2(324, 22, 312, 234)
const TITLE_H := 14
const SYS := Rect2(4, 258, 456, 76)
const LOG := Rect2(464, 258, 172, 76)
const HINT := Rect2(4, 336, 632, 20)


## ISO-4 layout (iso boards only; `--placeholder` and `--topdown` keep the A-08 layout above).
## The player board is the big one (28px tiles for the sparrow), the enemy board sits top-right
## at 20px with a target read-out under it. Ship titles become small tags on the board corner.
const ISO_PLAYER := Rect2(4, 22, 416, 236)
const ISO_ENEMY := Rect2(424, 22, 212, 150)
const ISO_TARGET := Rect2(424, 174, 212, 84)
const ISO_TAG := Vector2(64, 14)


static func ship_panel(is_enemy: bool, iso: bool = false) -> Rect2:
	if iso:
		return ISO_ENEMY if is_enemy else ISO_PLAYER
	return ENEMY if is_enemy else PLAYER


static func ship_tile_area(is_enemy: bool, iso: bool = false) -> Rect2:
	var panel: Rect2 = ship_panel(is_enemy, iso)
	if iso:
		return panel  # the title is a tag over the (empty) board corner
	return Rect2(panel.position.x, panel.position.y + float(TITLE_H), panel.size.x, panel.size.y - float(TITLE_H))


static func title_area(is_enemy: bool, iso: bool = false) -> Rect2:
	var panel: Rect2 = ship_panel(is_enemy, iso)
	if iso:
		return Rect2(panel.position, ISO_TAG)
	return Rect2(panel.position.x, panel.position.y, panel.size.x, float(TITLE_H))


## Dark gutters between the ship panels (and the target read-out in iso).
static func gutters(iso: bool = false) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if iso:
		out.append(Rect2(ISO_PLAYER.end.x, ISO_PLAYER.position.y, ISO_ENEMY.position.x - ISO_PLAYER.end.x, ISO_PLAYER.size.y))
		out.append(Rect2(ISO_ENEMY.position.x, ISO_ENEMY.end.y, ISO_ENEMY.size.x, ISO_TARGET.position.y - ISO_ENEMY.end.y))
	else:
		out.append(Rect2(316, 22, 8, 234))
	return out


static func iso_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [TOP, ISO_PLAYER, ISO_ENEMY, ISO_TARGET, SYS, LOG, HINT]
	return out


static func iso_any_overlap() -> bool:
	var rects: Array[Rect2] = iso_rects()
	for i: int in rects.size():
		for j: int in range(i + 1, rects.size()):
			if _interior_overlap(rects[i], rects[j]):
				return true
	return false


static func all_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [TOP, PLAYER, ENEMY, SYS, LOG, HINT]
	return out


## True when two chrome regions share interior pixels. Adjacent edges are allowed.
static func any_overlap() -> bool:
	var rects: Array[Rect2] = all_rects()
	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if _interior_overlap(rects[i], rects[j]):
				return true
	return false


static func _interior_overlap(a: Rect2, b: Rect2) -> bool:
	var x0: float = maxf(a.position.x, b.position.x)
	var y0: float = maxf(a.position.y, b.position.y)
	var x1: float = minf(a.position.x + a.size.x, b.position.x + b.size.x)
	var y1: float = minf(a.position.y + a.size.y, b.position.y + b.size.y)
	return x1 - x0 > 0.5 and y1 - y0 > 0.5


static func ships_fit() -> bool:
	return ship_tile_area(false).size.x >= 200.0 and ship_tile_area(false).size.y >= 160.0 \
		and ship_tile_area(true).size.x >= 200.0 and ship_tile_area(true).size.y >= 160.0 \
		and absf(ship_tile_area(false).size.x - ship_tile_area(true).size.x) < 1.0
