class_name CqbCellCursor
extends Node2D
## A-04 cell cursor, drawn flat on the deck in world space (zooms with the map).
## Modes carry a shape as well as a colour: MOVE = cyan corner brackets, ATTACK = amber
## brackets + crosshair ticks, INTERACT = cyan brackets + centre diamond, INVALID = red X.
## Brackets breathe 1px at 2 Hz so the cursor stays findable on a busy deck.

enum Mode { MOVE, ATTACK, INTERACT, INVALID }

var mode: int = Mode.MOVE
var cell_px: float = 32.0
var _t: float = 0.0


func set_mode(m: int) -> void:
	if m != mode:
		mode = m
		queue_redraw()


func mode_color() -> Color:
	match mode:
		Mode.ATTACK:
			return CqbHudStyle.AMBER
		Mode.INVALID:
			return CqbHudStyle.RED
	return CqbHudStyle.CYAN


func _process(delta: float) -> void:
	var before: int = _inset()
	_t += delta
	if _inset() != before:
		queue_redraw()


func _inset() -> int:
	return 1 if fmod(_t * 2.0, 1.0) < 0.5 else 0


func _draw() -> void:
	var h: float = cell_px * 0.5
	var c: Color = mode_color()
	var k: float = float(_inset())
	var arm: float = 7.0
	# Dark backing under the brackets so they read on lit floor and in red pools.
	for sgn: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var corner: Vector2 = Vector2(sgn.x * (h - k), sgn.y * (h - k))
		_bracket(corner, sgn, arm, CqbHudStyle.INK, 3.0)
		_bracket(corner, sgn, arm, c, 1.0)
	match mode:
		Mode.ATTACK:
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_line(d * 4.0, d * 9.0, CqbHudStyle.INK, 3.0)
				draw_line(d * 4.0, d * 9.0, c, 1.0)
		Mode.INTERACT:
			var pts: PackedVector2Array = PackedVector2Array([Vector2(0, -4), Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0), Vector2(0, -4)])
			draw_polyline(pts, CqbHudStyle.INK, 3.0)
			draw_polyline(pts, c, 1.0)
		Mode.INVALID:
			draw_line(Vector2(-6, -6), Vector2(6, 6), CqbHudStyle.INK, 3.0)
			draw_line(Vector2(6, -6), Vector2(-6, 6), CqbHudStyle.INK, 3.0)
			draw_line(Vector2(-6, -6), Vector2(6, 6), c, 1.0)
			draw_line(Vector2(6, -6), Vector2(-6, 6), c, 1.0)


func _bracket(corner: Vector2, sgn: Vector2, arm: float, col: Color, w: float) -> void:
	draw_line(corner, corner - Vector2(sgn.x * arm, 0.0), col, w)
	draw_line(corner, corner - Vector2(0.0, sgn.y * arm), col, w)
