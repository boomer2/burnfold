class_name CqbInventoryGrid
extends Control
## A-04b selected-unit kit grid (right column). COLS x ROWS slots of SLOT px. Each item has a
## drawn pixel icon (no colour-only coding: magazine = stacked bars, med kit = cross, frag =
## round body + lever, breach charge = brick + hazard tick, flare = stick + spark, restraints
## = two loops, sealant = can), a count in the corner, and its name on the footer line when
## hovered / focused. Empty slots are recessed.

const COLS: int = 5
const ROWS: int = 2
const SLOT: float = 22.0
const GAP: float = 3.0
const HEADER_H: float = 16.0
const FOOTER_H: float = 14.0

var items: Array[Dictionary] = []   # {id, label_key, count}
var hover_i: int = -1
var header_key: String = "CQB_HUD_INVENTORY"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = preferred_size()


static func preferred_size() -> Vector2:
	return Vector2(6.0 * 2.0 + float(COLS) * SLOT + float(COLS - 1) * GAP + 2.0,
			HEADER_H + float(ROWS) * SLOT + float(ROWS - 1) * GAP + FOOTER_H + 6.0)


func set_items(list: Array[Dictionary]) -> void:
	items = list
	hover_i = clampi(hover_i, -1, COLS * ROWS - 1)
	queue_redraw()


func set_hover(i: int) -> void:
	if i != hover_i:
		hover_i = i
		queue_redraw()


func slot_rect(i: int) -> Rect2:
	var cx: int = i % COLS
	var cy: int = i / COLS
	var ox: float = floorf((size.x - (float(COLS) * SLOT + float(COLS - 1) * GAP)) * 0.5)
	return Rect2(ox + float(cx) * (SLOT + GAP), HEADER_H + 2.0 + float(cy) * (SLOT + GAP), SLOT, SLOT)


## Local position -> slot index, or -1.
func slot_at(local: Vector2) -> int:
	for i: int in COLS * ROWS:
		if slot_rect(i).has_point(local):
			return i
	return -1


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	CqbHudStyle.text(self, Vector2(22, 1), tr(header_key), CqbHudStyle.TEXT_DIM)
	draw_rect(Rect2(4, HEADER_H - 1, size.x - 8, 1), CqbHudStyle.PANEL_EDGE_LO)
	for i: int in COLS * ROWS:
		var r: Rect2 = slot_rect(i)
		draw_rect(r, CqbHudStyle.INK)
		draw_rect(r, CqbHudStyle.PANEL_EDGE_LO, false)
		if i < items.size():
			var it: Dictionary = items[i]
			_icon(str(it["id"]), r.position + Vector2(3, 3))
			var n: int = int(it.get("count", 1))
			if n > 1:
				var s: String = str(n)
				CqbHudStyle.text(self, r.position + Vector2(r.size.x - CqbHudStyle.text_width(self, s) - 1, 10), s, CqbHudStyle.TEXT)
		if i == hover_i:
			draw_rect(r.grow(1), CqbHudStyle.CYAN, false)
	var fy: float = size.y - FOOTER_H - 2.0
	draw_rect(Rect2(4, fy, size.x - 8, 1), CqbHudStyle.PANEL_EDGE_LO)
	var foot: String = ""
	if hover_i >= 0:
		foot = tr(str(items[hover_i]["label_key"])) if hover_i < items.size() else tr("CQB_HUD_EMPTY_SLOT")
	CqbHudStyle.text(self, Vector2(6, fy + 1), foot, CqbHudStyle.CYAN if hover_i >= 0 and hover_i < items.size() else CqbHudStyle.TEXT_DIM)


func _icon(id: String, o: Vector2) -> void:
	var t: Color = CqbHudStyle.TEXT
	var d: Color = CqbHudStyle.TEXT_DIM
	match id:
		"mag":
			for k: int in 3:
				draw_rect(Rect2(o + Vector2(3 + k * 4, 2 + k), Vector2(3, 12 - k)), t if k == 0 else d)
		"medkit":
			draw_rect(Rect2(o + Vector2(1, 3), Vector2(14, 11)), t)
			draw_rect(Rect2(o + Vector2(6, 5), Vector2(4, 7)), CqbHudStyle.RED)
			draw_rect(Rect2(o + Vector2(4, 7), Vector2(8, 3)), CqbHudStyle.RED)
		"frag":
			draw_circle(o + Vector2(8, 9), 5.0, d)
			draw_circle(o + Vector2(8, 9), 3.0, t)
			draw_rect(Rect2(o + Vector2(7, 1), Vector2(5, 3)), t)
		"breach":
			draw_rect(Rect2(o + Vector2(1, 5), Vector2(14, 8)), d)
			draw_rect(Rect2(o + Vector2(1, 5), Vector2(14, 8)), t, false)
			for k: int in 3:
				draw_rect(Rect2(o + Vector2(3 + k * 4, 8), Vector2(2, 2)), CqbHudStyle.HAZARD)
		"flare":
			draw_line(o + Vector2(3, 14), o + Vector2(11, 4), t, 2.0)
			draw_rect(Rect2(o + Vector2(11, 1), Vector2(3, 3)), CqbHudStyle.RED)
			draw_rect(Rect2(o + Vector2(14, 0), Vector2(1, 1)), CqbHudStyle.AMBER)
		"cuffs":
			draw_arc(o + Vector2(5, 8), 3.5, 0.0, TAU, 10, t, 1.0)
			draw_arc(o + Vector2(11, 8), 3.5, 0.0, TAU, 10, t, 1.0)
		"sealant":
			draw_rect(Rect2(o + Vector2(4, 3), Vector2(8, 12)), t)
			draw_rect(Rect2(o + Vector2(6, 1), Vector2(4, 2)), d)
			draw_rect(Rect2(o + Vector2(4, 7), Vector2(8, 2)), CqbHudStyle.CYAN)
		_:
			draw_rect(Rect2(o + Vector2(4, 4), Vector2(8, 8)), d, false)
