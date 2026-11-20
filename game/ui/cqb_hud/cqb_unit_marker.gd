class_name CqbUnitMarker
extends Node2D
## A-04 unit marker over a trooper's head (world space). Side is told by SHAPE first:
## crew = cyan chevron, hostile = amber diamond, bounty target = amber diamond with a centre
## dot. The selected unit also gets a flat ring at the feet. Downed units show nothing extra
## (their red distress lamp/ring already marks them).

enum Kind { CREW, HOSTILE, TARGET }

var kind: int = Kind.CREW
var selected: bool = false
var head_y: float = -42.0


func setup(k: int, is_selected: bool = false) -> void:
	kind = k
	selected = is_selected
	queue_redraw()


func _draw() -> void:
	if selected:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in 17:
			var a: float = float(i) * TAU / 16.0
			pts.append(Vector2(cos(a) * 12.0, sin(a) * 5.0))
		draw_polyline(pts, CqbHudStyle.INK, 3.0)
		draw_polyline(pts, CqbHudStyle.CYAN, 1.0)
	var top: Vector2 = Vector2(0, head_y)
	match kind:
		Kind.CREW:
			var chev: PackedVector2Array = PackedVector2Array([top + Vector2(-4, -3), top + Vector2(0, 1), top + Vector2(4, -3)])
			draw_polyline(chev, CqbHudStyle.INK, 4.0)
			draw_polyline(chev, CqbHudStyle.CYAN, 2.0)
		_:
			var d: PackedVector2Array = PackedVector2Array([top + Vector2(0, -5), top + Vector2(4, -1), top + Vector2(0, 3), top + Vector2(-4, -1), top + Vector2(0, -5)])
			draw_polyline(d, CqbHudStyle.INK, 4.0)
			draw_polyline(d, CqbHudStyle.AMBER, 2.0)
			if kind == Kind.TARGET:
				draw_rect(Rect2(top + Vector2(-1, -2), Vector2(2, 2)), CqbHudStyle.AMBER)
