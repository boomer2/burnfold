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


## SH-UI layout (iso boards; `--placeholder` keeps the A-08 layout above). A thin top bar,
## the player board fills most of the screen with no frame (a name tag only), a narrow right
## column holds the enemy inset, the target read-out and a short log, and one bottom strip holds
## the compact crew cards and the power/weapon strip.
const ISO_TOP := Rect2(0, 0, 640, 16)
const ISO_PLAYER := Rect2(0, 16, 474, 284)
const ISO_ENEMY := Rect2(476, 16, 164, 116)
const ISO_TARGET := Rect2(476, 134, 164, 88)
const ISO_TAG := Vector2(64, 14)
const ISO_LOG := Rect2(476, 224, 164, 76)
## SH-UI2: bottom strip, left to right: crew cards, weapon cards, compact system chips.
const ISO_ROSTER := Rect2(0, 302, 268, 58)
const ISO_WEAPONS := Rect2(270, 302, 226, 58)
const ISO_SYS := Rect2(498, 302, 142, 58)
const CHIP_ROWS := 4
const ROSTER_CARDS := 3


static func sys_rect(iso: bool = false) -> Rect2:
	return ISO_SYS if iso else SYS


static func log_rect(iso: bool = false) -> Rect2:
	return ISO_LOG if iso else LOG


## Clickable system slots inside the system bar (below its header line).
static func sys_inner(iso: bool = false) -> Rect2:
	var r: Rect2 = sys_rect(iso)
	if iso:
		return r.grow(-2.0)
	var top: float = 16.0 if iso else 18.0
	var side: float = 2.0 if iso else 4.0
	return Rect2(r.position.x + side, r.position.y + top, r.size.x - side * 2.0, r.size.y - top - 4.0)


## ISO-4b: one roster card per player crew member, left to right.
static func roster_card(i: int) -> Rect2:
	var w: float = floorf((ISO_ROSTER.size.x - 4.0) / float(ROSTER_CARDS))
	return Rect2(ISO_ROSTER.position.x + 2.0 + w * float(i), ISO_ROSTER.position.y + 2.0, w - 2.0, ISO_ROSTER.size.y - 4.0)


## Weapon card `i` of `n` (the cards share ISO_WEAPONS; 74px slots for three).
static func weapon_card(i: int, n: int) -> Rect2:
	var cw: float = minf(74.0, floorf((ISO_WEAPONS.size.x - 2.0) / float(maxi(1, n))))
	return Rect2(ISO_WEAPONS.position.x + 2.0 + cw * float(i), ISO_WEAPONS.position.y + 2.0, cw - 2.0, ISO_WEAPONS.size.y - 4.0)


## System chip `i` of `n`: CHIP_ROWS rows, columns fill left to right as needed.
static func chip_rect(i: int, n: int) -> Rect2:
	var inner: Rect2 = sys_inner(true)
	var cols: int = maxi(1, int(ceil(float(n) / float(CHIP_ROWS))))
	var cw: float = floorf(inner.size.x / float(cols))
	var rh: float = floorf(inner.size.y / float(CHIP_ROWS))
	return Rect2(inner.position.x + cw * float(i / CHIP_ROWS), inner.position.y + rh * float(i % CHIP_ROWS), cw - 2.0, rh - 1.0)


static func top_rect(iso: bool = false) -> Rect2:
	return ISO_TOP if iso else TOP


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
		out.append(Rect2(ISO_TARGET.position.x, ISO_TARGET.end.y, ISO_TARGET.size.x, ISO_LOG.position.y - ISO_TARGET.end.y))
		out.append(Rect2(0, ISO_PLAYER.end.y, 640, ISO_ROSTER.position.y - ISO_PLAYER.end.y))
		out.append(Rect2(ISO_ROSTER.end.x, ISO_ROSTER.position.y, ISO_WEAPONS.position.x - ISO_ROSTER.end.x, ISO_ROSTER.size.y))
		out.append(Rect2(ISO_WEAPONS.end.x, ISO_WEAPONS.position.y, ISO_SYS.position.x - ISO_WEAPONS.end.x, ISO_WEAPONS.size.y))
	else:
		out.append(Rect2(316, 22, 8, 234))
	return out


static func iso_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [ISO_TOP, ISO_PLAYER, ISO_ENEMY, ISO_TARGET, ISO_ROSTER, ISO_WEAPONS, ISO_SYS, ISO_LOG]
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
