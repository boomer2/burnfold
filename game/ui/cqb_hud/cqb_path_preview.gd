class_name CqbPathPreview
extends Node2D
## A-04 move preview in world space: one dot per cell, a notch where each AP is used up, and an
## AP tag at the end. Cells the unit cannot pay for this turn turn into hollow amber rings, so
## "too far" reads by shape as well as colour.

var cell_px: float = 32.0
var origin: Vector2 = Vector2.ZERO   # world position of cell (0, 0)'s top-left
var cells: Array[Vector2i] = []      # path without the start cell
var start: Vector2i = Vector2i.ZERO
var cells_per_ap: int = 2
var ap_available: int = 3


func set_path(from_cell: Vector2i, path: Array[Vector2i], per_ap: int, ap: int) -> void:
	start = from_cell
	cells = path
	cells_per_ap = maxi(1, per_ap)
	ap_available = ap
	queue_redraw()


## AP the whole path costs (ceil(cells / cells_per_ap)).
func ap_cost() -> int:
	return int(ceil(float(cells.size()) / float(cells_per_ap)))


## Number of path cells the unit can actually reach this turn.
func reachable() -> int:
	return mini(cells.size(), ap_available * cells_per_ap)


func center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell_px


static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	## 8-way steps, diagonal first (CQB grid moves are 8-way; M1-01).
	var out: Array[Vector2i] = []
	var p: Vector2i = a
	while p != b:
		p += Vector2i(signi(b.x - p.x), signi(b.y - p.y))
		out.append(p)
	return out


func _draw() -> void:
	if cells.is_empty():
		return
	var ok: int = reachable()
	var prev: Vector2 = center(start)
	for i: int in cells.size():
		var p: Vector2 = center(cells[i])
		var col: Color = CqbHudStyle.CYAN if i < ok else CqbHudStyle.AMBER
		# dashed segment between dots
		var seg: Vector2 = p - prev
		var n: int = int(seg.length() / 4.0)
		for k: int in range(1, n):
			if k % 2 == 0:
				var q: Vector2 = (prev + seg * float(k) / float(n)).floor()
				draw_rect(Rect2(q - Vector2.ONE, Vector2(3, 3)), CqbHudStyle.INK)
				draw_rect(Rect2(q, Vector2.ONE), col)
		if i < ok:
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), CqbHudStyle.INK)
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), col)
			# AP notch: a short bar after the last cell each AP pays for.
			if (i + 1) % cells_per_ap == 0 and i + 1 < ok:
				draw_rect(Rect2(p + Vector2(-4, 4), Vector2(8, 2)), CqbHudStyle.INK)
				draw_rect(Rect2(p + Vector2(-3, 4), Vector2(6, 1)), col)
		else:
			draw_arc(p, 3.0, 0.0, TAU, 10, CqbHudStyle.INK, 2.0)
			draw_arc(p, 3.0, 0.0, TAU, 10, col, 1.0)
		prev = p
	# AP tag at the end of the path.
	var end: Vector2 = center(cells[cells.size() - 1]) + Vector2(19, -22)
	var cost: int = ap_cost()
	var label: String = Localization.format(tr("CQB_HUD_AP_COST"), {"ap": cost})
	var over: bool = cells.size() > ok
	var w: float = CqbHudStyle.text_width(self, label) + 6.0
	var r: Rect2 = Rect2(end.floor(), Vector2(w, 14))
	draw_rect(r, CqbHudStyle.PANEL)
	draw_rect(r, CqbHudStyle.AMBER if over else CqbHudStyle.CYAN, false)
	CqbHudStyle.text(self, r.position + Vector2(3, 1), label, CqbHudStyle.AMBER if over else CqbHudStyle.TEXT)
