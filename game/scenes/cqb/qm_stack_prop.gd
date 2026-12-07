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
## Seconds of recoil left for a two-part turret (the gun shows its kicked-back sheet while > 0).
var recoil_left: float = 0.0
## Dev previews freeze the recoil pose.
var recoil_hold: bool = false

const RECOIL_SEC: float = 0.16


func _ready() -> void:
	set_process(false)


## A shot: the gun kicks back for a moment. Plain props and wrecks have no gun part, so this is a no-op there.
func kick(sec: float = RECOIL_SEC, hold: bool = false) -> void:
	if not StackArt.has_parts(art_id):
		return
	recoil_left = sec
	recoil_hold = hold
	set_process(not hold)
	queue_redraw()


func recoiling() -> bool:
	return recoil_hold or recoil_left > 0.0


func _process(delta: float) -> void:
	recoil_left -= delta
	if recoil_left <= 0.0:
		recoil_left = 0.0
		set_process(false)
	queue_redraw()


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
	if not StackArt.draw_parts(self, art_id, Vector2.ZERO, frame, recoiling()):
		StackArt.draw(self, art_id, Vector2.ZERO, frame)
