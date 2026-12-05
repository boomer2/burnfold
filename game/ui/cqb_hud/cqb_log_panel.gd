class_name CqbLogPanel
extends Control
## A-04b combat log (screen space, right column). Newest line at the bottom, older lines fade.
## Each line starts with a kind glyph so meaning is not colour-only:
##   move = cyan chevron, hit = amber X, miss = dim ring, aid = CRT plus, turn = hazard bar,
##   alarm = red triangle, info = dim dot. Lines wrap via Localization.wrap_text
##   (Korean/English on 어절/words, Japanese/Chinese per character with kinsoku).

const HEADER_H: float = 16.0
const MAX_LINES: int = 24

var lines: Array[Dictionary] = []   # {text, kind}
var header_key: String = "CQB_HUD_LOG"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_line(text: String, kind: String = "info") -> void:
	lines.append({"text": text, "kind": kind})
	while lines.size() > MAX_LINES:
		lines.pop_front()
	queue_redraw()


func clear() -> void:
	lines.clear()
	queue_redraw()


func text_width_px() -> float:
	return size.x - 20.0


func wrap_lines(text: String) -> PackedStringArray:
	var f: Font = CqbHudStyle.font(self)
	var width_of := func(s: String) -> float:
		return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, CqbHudStyle.FONT_SIZE).x
	return Localization.wrap_text(text, text_width_px(), width_of, TranslationServer.get_locale())


func line_rows(text: String) -> int:
	return maxi(1, wrap_lines(text).size())


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	CqbHudStyle.text(self, Vector2(22, 1), tr(header_key), CqbHudStyle.TEXT_DIM)
	draw_rect(Rect2(4, HEADER_H - 1, size.x - 8, 1), CqbHudStyle.PANEL_EDGE_LO)
	# Lay out bottom-up so the newest line is always visible.
	var y: float = size.y - 4.0
	var f: Font = CqbHudStyle.font(self)
	var lh: float = f.get_height(CqbHudStyle.FONT_SIZE)
	var age: int = 0
	for i: int in range(lines.size() - 1, -1, -1):
		var ln: Dictionary = lines[i]
		var rows: int = line_rows(str(ln["text"]))
		var h: float = float(rows) * lh
		if y - h < HEADER_H + 1.0:
			break
		y -= h
		var fade: float = clampf(1.0 - float(age) * 0.12, 0.45, 1.0)
		_glyph(Vector2(5, y + 3), str(ln["kind"]), fade)
		var col: Color = CqbHudStyle.TEXT if age == 0 else CqbHudStyle.TEXT_DIM
		col.a = fade
		var wrapped: String = "\n".join(wrap_lines(str(ln["text"])))
		draw_multiline_string(f, Vector2(14, y + f.get_ascent(CqbHudStyle.FONT_SIZE)), wrapped,
				HORIZONTAL_ALIGNMENT_LEFT, text_width_px(), CqbHudStyle.FONT_SIZE, rows, col,
				TextServer.BREAK_MANDATORY)
		y -= 1.0
		age += 1


func _glyph(p: Vector2, kind: String, a: float) -> void:
	var c: Color
	match kind:
		"move":
			c = CqbHudStyle.CYAN
			c.a = a
			draw_polyline(PackedVector2Array([p + Vector2(1, 1), p + Vector2(4, 3.5), p + Vector2(1, 6)]), c, 1.0)
		"hit", "damage":
			c = CqbHudStyle.AMBER
			c.a = a
			draw_line(p + Vector2(0, 1), p + Vector2(5, 6), c, 1.0)
			draw_line(p + Vector2(5, 1), p + Vector2(0, 6), c, 1.0)
		"miss":
			c = CqbHudStyle.TEXT_DIM
			c.a = a
			draw_rect(Rect2(p + Vector2(0, 1), Vector2(5, 5)), c, false)
		"aid":
			c = CqbHudStyle.CRT
			c.a = a
			draw_rect(Rect2(p + Vector2(2, 1), Vector2(1, 5)), c)
			draw_rect(Rect2(p + Vector2(0, 3), Vector2(5, 1)), c)
		"turn":
			c = CqbHudStyle.HAZARD
			c.a = a
			draw_rect(Rect2(p + Vector2(0, 3), Vector2(6, 2)), c)
		"alarm":
			c = CqbHudStyle.RED
			c.a = a
			draw_colored_polygon(PackedVector2Array([p + Vector2(3, 0), p + Vector2(6, 6), p + Vector2(0, 6)]), c)
		_:
			c = CqbHudStyle.TEXT_DIM
			c.a = a
			draw_rect(Rect2(p + Vector2(2, 3), Vector2(2, 2)), c)
