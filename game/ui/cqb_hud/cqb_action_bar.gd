class_name CqbActionBar
extends Control
## A-04 action bar (screen space, bottom). One slot per action: hotkey, name, AP cost pips.
## Disabled = dim + diagonal hatching (not just grey). The highlighted slot gets a cyan frame
## and a hazard underline.

const SLOT_H: float = 30.0

var items: Array[Dictionary] = []   # {id, label_key, ap, enabled, hotkey}
var highlighted: int = 0
var hover_i: int = -1   # A-04b: mouse hover (brighter frame, no hazard underline)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_items(list: Array[Dictionary], hi: int = 0) -> void:
	items = list
	highlighted = hi
	_resize()
	queue_redraw()


func slot_width(it: Dictionary) -> float:
	return maxf(46.0, CqbHudStyle.text_width(self, tr(str(it["label_key"]))) + 15.0)


func set_hover(i: int) -> void:
	if i != hover_i:
		hover_i = i
		queue_redraw()


func slot_rect(i: int) -> Rect2:
	var x: float = 6.0
	for k: int in i:
		x += slot_width(items[k]) + 3.0
	return Rect2(x, 4, slot_width(items[i]), SLOT_H)


## Local position -> slot index, or -1.
func slot_at(local: Vector2) -> int:
	for i: int in items.size():
		if slot_rect(i).has_point(local):
			return i
	return -1


func _resize() -> void:
	var w: float = 6.0
	for it: Dictionary in items:
		w += slot_width(it) + 3.0
	size = Vector2(w + 3.0, SLOT_H + 8.0)
	custom_minimum_size = size


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	var x: float = 6.0
	for i: int in items.size():
		var it: Dictionary = items[i]
		var w: float = slot_width(it)
		var r: Rect2 = Rect2(x, 4, w, SLOT_H)
		var enabled: bool = bool(it.get("enabled", true))
		draw_rect(r, CqbHudStyle.EMPTY if enabled else CqbHudStyle.PANEL)
		if not enabled:
			var k: float = 0.0
			while k < w + SLOT_H:
				draw_line(Vector2(x + k, 4), Vector2(x + k - SLOT_H, 4 + SLOT_H), CqbHudStyle.PANEL_EDGE_LO, 1.0)
				k += 4.0
		var edge: Color = CqbHudStyle.CYAN if i == highlighted else CqbHudStyle.PANEL_EDGE
		if i == hover_i and i != highlighted:
			edge = CqbHudStyle.TEXT
		draw_rect(r, edge, false)
		if i == highlighted:
			draw_rect(Rect2(x + 2, 4 + SLOT_H - 2, w - 4, 1), CqbHudStyle.HAZARD)
		var col: Color = CqbHudStyle.TEXT if enabled else CqbHudStyle.TEXT_DIM
		CqbHudStyle.text(self, Vector2(x + 3, 5), str(it.get("hotkey", "")), CqbHudStyle.HAZARD if enabled else CqbHudStyle.TEXT_DIM)
		CqbHudStyle.text(self, Vector2(x + 12, 5), tr(str(it["label_key"])), col)
		var ap: int = int(it.get("ap", 0))
		for p: int in ap:
			var pr: Rect2 = Rect2(x + 12 + float(p) * 7.0, 4 + 20, 5, 5)
			if enabled:
				draw_rect(pr, CqbHudStyle.CRT)
			else:
				draw_rect(pr, CqbHudStyle.TEXT_DIM, false)
		x += w + 3.0
