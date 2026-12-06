class_name QmStackProp
extends Node2D
## Sprite-stacking pilot (tools/sprite_stack): a baked 16-direction prop or turret on the top-down
## board. Position is the ground centre of its cell and the board y-sorts by it, like the crew.
## `level` is the QmLight brightness it is drawn with. Visual only; the sim never sees it.

var art_id: String = ""
var cell: Vector2i = Vector2i.ZERO
var frame: int = 0
var level: float = 1.0
## Turrets turn toward the nearest visible hostile; plain props keep their frame.
var aims: bool = false


func set_frame(f: int) -> void:
	f = posmod(f, StackArt.DIRS)
	if f != frame:
		frame = f
		queue_redraw()


func set_level(l: float) -> void:
	l = clampf(l, 0.0, 1.0)
	if not is_equal_approx(l, level):
		level = l
		modulate = Color(l, l, l, 1.0)


func _draw() -> void:
	StackArt.draw(self, art_id, Vector2.ZERO, frame)
