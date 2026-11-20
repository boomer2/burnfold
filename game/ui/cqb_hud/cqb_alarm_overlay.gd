class_name CqbAlarmOverlay
extends Control
## A-04b ship-alarm screen effect, drawn over the map and under the HUD panels.
##   level 0: nothing
##   level 1: amber corner brackets (static)
##   level 2: amber hazard stripes along the top and bottom edges, slow 1 Hz pulse
##   level 3: red edge frame + red/black hazard bars on the sides, 2 Hz pulse, and a banner
## The pulse never drops below half strength so a still frame still reads; with
## reduce_motion the effect is static at full strength.

var level: int = 0
var reduce_motion: bool = false
var top_y: float = 22.0       # under the top bar
var bottom_y: float = 360.0
var _t: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_level(l: int) -> void:
	level = clampi(l, 0, 3)
	queue_redraw()


func pulse() -> float:
	if reduce_motion or level < 2:
		return 1.0
	var hz: float = 2.0 if level >= 3 else 1.0
	return 0.5 + 0.5 * (0.5 + 0.5 * cos(_t * TAU * hz))


func set_time(t: float) -> void:
	_t = t
	queue_redraw()


func _process(delta: float) -> void:
	if level >= 2 and not reduce_motion:
		_t += delta
		queue_redraw()


func _stripes(r: Rect2, a: Color, b: Color) -> void:
	draw_rect(r, b)
	var k: float = -r.size.y
	while k < r.size.x:
		var p0: Vector2 = r.position + Vector2(k, r.size.y)
		var pts: PackedVector2Array = PackedVector2Array([
			p0, p0 + Vector2(4, 0), p0 + Vector2(4 + r.size.y, -r.size.y), p0 + Vector2(r.size.y, -r.size.y)])
		for i: int in pts.size():
			pts[i] = Vector2(clampf(pts[i].x, r.position.x, r.end.x), pts[i].y)
		draw_colored_polygon(pts, a)
		k += 8.0


func _draw() -> void:
	if level <= 0:
		return
	var w: float = size.x
	var p: float = pulse()
	if level == 1:
		var c: Color = CqbHudStyle.HAZARD
		for corner: Vector2 in [Vector2(2, top_y), Vector2(w - 12, top_y), Vector2(2, bottom_y - 12), Vector2(w - 12, bottom_y - 12)]:
			var right: bool = corner.x > w * 0.5
			var low: bool = corner.y > bottom_y * 0.5
			draw_rect(Rect2(corner.x, corner.y + (9.0 if low else 0.0), 10, 2), c)
			draw_rect(Rect2(corner.x + (8.0 if right else 0.0), corner.y, 2, 10), c)
		return
	if level == 2:
		var a: Color = Color(CqbHudStyle.HAZARD, 0.85 * p)
		var b: Color = Color(0, 0, 0, 0.55 * p)
		_stripes(Rect2(0, top_y, w, 4), a, b)
		_stripes(Rect2(0, bottom_y - 4, w, 4), a, b)
		return
	# level 3
	var red: Color = Color(CqbHudStyle.RED, 0.9 * p)
	var ink: Color = Color(0, 0, 0, 0.6 * p)
	_stripes(Rect2(0, top_y, w, 4), red, ink)
	_stripes(Rect2(0, bottom_y - 4, w, 4), red, ink)
	draw_rect(Rect2(0, top_y, 3, bottom_y - top_y), red)
	draw_rect(Rect2(w - 3, top_y, 3, bottom_y - top_y), red)
	# banner under the top bar
	var s: String = tr("CQB_HUD_ALARM_BANNER")
	var bw: float = CqbHudStyle.text_width(self, s) + 24.0
	var br: Rect2 = Rect2(floorf((w - bw) * 0.5), top_y + 6.0, bw, 15)
	draw_rect(br, Color(0.08, 0.0, 0.0, 0.85))
	draw_rect(br, red, false)
	draw_colored_polygon(PackedVector2Array([br.position + Vector2(6, 12), br.position + Vector2(10, 3), br.position + Vector2(14, 12)]), red)
	CqbHudStyle.text(self, br.position + Vector2(18, 1), s, Color(1.0, 0.82, 0.78, maxf(0.75, p)))
