class_name CqbHudStyle
extends RefCounted
## A-04 CQB HUD style: flat pixel UI in the A-03b warship look (Fusion Pixel 12px).
## Panels are dark gunmetal plates with a 1px lit edge, corner rivets and a hazard tick.
## Signal colours follow the art direction: cyan = own / selection, amber = warning / target,
## emergency red = critical. Meaning is never carried by colour alone: every state also has a
## shape (brackets, crosshair, X, diamond, chevron, hatching).

const PANEL: Color = Color8(16, 18, 22, 235)
const PANEL_EDGE: Color = Color8(74, 78, 80)
const PANEL_EDGE_LO: Color = Color8(38, 41, 44)
const RIVET: Color = Color8(132, 134, 128)
const HAZARD: Color = Color8(212, 168, 42)
const INK: Color = Color8(14, 15, 18)
const TEXT: Color = Color8(214, 222, 230)
const TEXT_DIM: Color = Color8(120, 130, 140)
const CRT: Color = Color8(96, 210, 92)
const CRT_DIM: Color = Color8(40, 92, 44)
const CYAN: Color = Color8(64, 206, 224)
const AMBER: Color = Color8(240, 168, 48)
const RED: Color = Color8(232, 60, 48)
const EMPTY: Color = Color8(44, 48, 54)

const FONT_SIZE: int = 12
const LINE_H: int = 13


static func font(ci: CanvasItem) -> Font:
	var f: Font = null
	if ci is Control:
		f = (ci as Control).get_theme_default_font()
	else:
		var th: Theme = ThemeDB.get_project_theme()
		if th != null and th.default_font != null:
			f = th.default_font
	return f if f != null else ThemeDB.fallback_font


## Gunmetal plate: fill, 1px lit top/left edge, dark bottom/right, rivets, hazard tick top-left.
static func draw_panel(ci: CanvasItem, r: Rect2, hazard_tick: bool = true) -> void:
	ci.draw_rect(r, PANEL)
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x - 1.0
	var y1: float = r.end.y - 1.0
	ci.draw_line(Vector2(x0, y0 + 0.5), Vector2(x1, y0 + 0.5), PANEL_EDGE)
	ci.draw_line(Vector2(x0 + 0.5, y0), Vector2(x0 + 0.5, y1), PANEL_EDGE)
	ci.draw_line(Vector2(x0, y1 + 0.5), Vector2(x1 + 1.0, y1 + 0.5), PANEL_EDGE_LO)
	ci.draw_line(Vector2(x1 + 0.5, y0), Vector2(x1 + 0.5, y1 + 1.0), PANEL_EDGE_LO)
	for p: Vector2 in [Vector2(x0 + 2, y0 + 2), Vector2(x1 - 2, y0 + 2), Vector2(x0 + 2, y1 - 2), Vector2(x1 - 2, y1 - 2)]:
		ci.draw_rect(Rect2(p, Vector2.ONE), RIVET)
	if hazard_tick:
		for i: int in 3:
			var hx: float = x0 + 6.0 + float(i) * 4.0
			ci.draw_rect(Rect2(hx, y0 + 1.0, 2.0, 2.0), HAZARD)


static func text(ci: CanvasItem, pos: Vector2, s: String, col: Color = TEXT, width: float = -1.0,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	## pos is the top-left of a 13px line.
	ci.draw_string(font(ci), pos + Vector2(0, 10), s, align, width, FONT_SIZE, col)


static func text_width(ci: CanvasItem, s: String) -> float:
	return font(ci).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


## ISO-8: `s` cut to fit `width` px, ending in an ellipsis when cut (long names / KO-JA-ZH
## labels no longer stop mid-glyph at the box edge). Unchanged when it fits or width <= 0.
static func elide(ci: CanvasItem, s: String, width: float) -> String:
	if width <= 0.0 or text_width(ci, s) <= width:
		return s
	var dots: String = "\u2026"
	var n: int = s.length()
	while n > 0 and text_width(ci, s.substr(0, n).strip_edges(false, true) + dots) > width:
		n -= 1
	return s.substr(0, n).strip_edges(false, true) + dots if n > 0 else dots


## Row of AP pips: filled = available, hollow = spent this turn, hatched = would be spent by the preview.
static func draw_pips(ci: CanvasItem, pos: Vector2, total: int, filled: int, preview: int = 0,
		col: Color = CRT) -> float:
	var x: float = pos.x
	for i: int in total:
		var r: Rect2 = Rect2(x, pos.y, 6, 6)
		if i < filled - preview:
			ci.draw_rect(r, col)
		elif i < filled:
			ci.draw_rect(r, EMPTY)
			ci.draw_rect(Rect2(x + 1, pos.y + 1, 1, 1), col)
			ci.draw_rect(Rect2(x + 3, pos.y + 3, 1, 1), col)
			ci.draw_rect(Rect2(x + 1, pos.y + 4, 1, 1), col)
			ci.draw_rect(Rect2(x + 4, pos.y + 1, 1, 1), col)
			ci.draw_rect(r, col, false)
		else:
			ci.draw_rect(r, EMPTY, false)
		x += 8.0
	return x
