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


static func ship_panel(is_enemy: bool) -> Rect2:
	return ENEMY if is_enemy else PLAYER


static func ship_tile_area(is_enemy: bool) -> Rect2:
	var panel: Rect2 = ship_panel(is_enemy)
	return Rect2(panel.position.x, panel.position.y + float(TITLE_H), panel.size.x, panel.size.y - float(TITLE_H))


static func title_area(is_enemy: bool) -> Rect2:
	var panel: Rect2 = ship_panel(is_enemy)
	return Rect2(panel.position.x, panel.position.y, panel.size.x, float(TITLE_H))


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
