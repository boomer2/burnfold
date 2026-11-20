class_name CqbPortrait
extends Control
## A-04b selected-unit portrait (left of the unit panel). A 2x crop of the trooper's own
## S idle frame (helmet + shoulders) behind CRT scanlines, so it always matches the sheet.
## Status is a frame colour AND a shape: ok = cyan corner brackets, injured = amber + notch,
## critical = red + diagonal hatch, acted this turn = dimmed with a hazard bar.

const W: float = 42.0
const H: float = 52.0
const CROP: Rect2 = Rect2(15, 1, 18, 22)   # region of the 48x40 S idle frame

var tex: Texture2D
var number: int = 1
var status: String = "ok"     # ok | injured | critical
var acted: bool = false


func _init() -> void:
	size = Vector2(W, H)
	custom_minimum_size = size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func bind(u: CqbUnit, n: int) -> void:
	number = n
	acted = u.acted_this_turn
	status = status_of(u)
	if tex == null:
		tex = load("res://art/units/soldier.png") as Texture2D
	queue_redraw()


static func status_of(u: CqbUnit) -> String:
	if u.hp * 4 <= u.max_hp or (CqbInjuries.has_untreated(u.injuries) and u.hp * 2 <= u.max_hp):
		return "critical"
	if u.injuries.size() > 0 or u.hp < u.max_hp:
		return "injured"
	return "ok"


func status_color() -> Color:
	match status:
		"critical":
			return CqbHudStyle.RED
		"injured":
			return CqbHudStyle.AMBER
	return CqbHudStyle.CYAN


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size), false)
	var win: Rect2 = Rect2(3, 3, W - 6, 44)
	draw_rect(win, CqbHudStyle.INK)
	if tex != null:
		var dst: Rect2 = Rect2(win.position + Vector2(floorf((win.size.x - CROP.size.x * 2.0) * 0.5), 0), CROP.size * 2.0)
		var mod: Color = Color(0.55, 0.6, 0.65) if acted else Color(1, 1, 1)
		draw_texture_rect_region(tex, dst, CROP, mod)
	# scanlines
	var y: float = win.position.y + 1.0
	while y < win.end.y:
		draw_rect(Rect2(win.position.x, y, win.size.x, 1), Color(0, 0, 0, 0.28))
		y += 2.0
	var c: Color = status_color()
	# corner brackets (all states)
	for p: Vector2 in [win.position, Vector2(win.end.x - 4, win.position.y), Vector2(win.position.x, win.end.y - 4), win.end - Vector2(4, 4)]:
		draw_rect(Rect2(p.x, p.y, 4, 1) if p.y == win.position.y else Rect2(p.x, p.y + 3, 4, 1), c)
		draw_rect(Rect2(p.x, p.y, 1, 4) if p.x == win.position.x else Rect2(p.x + 3, p.y, 1, 4), c)
	if status == "injured":
		draw_colored_polygon(PackedVector2Array([Vector2(win.end.x - 7, win.position.y), win.end * Vector2(1, 0) + Vector2(0, win.position.y), Vector2(win.end.x, win.position.y + 7)]), c)
	elif status == "critical":
		var k: float = 0.0
		while k < 12.0:
			draw_line(Vector2(win.end.x - 12 + k, win.end.y), Vector2(win.end.x, win.end.y - 12 + k), c, 1.0)
			k += 3.0
		draw_rect(win, c, false)
	if acted:
		draw_rect(Rect2(win.position.x, win.end.y - 3, win.size.x, 2), CqbHudStyle.HAZARD)
	# number badge
	draw_rect(Rect2(3, H - 6, 9, 5), CqbHudStyle.PANEL)
	var s: String = str(number)
	CqbHudStyle.text(self, Vector2(W - 4 - CqbHudStyle.text_width(self, s), H - 13), s, c)
