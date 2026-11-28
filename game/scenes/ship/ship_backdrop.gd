class_name ShipBackdrop
extends Control
## A-10: space behind the ship panels. Two 640x360 plates (far dust + stars,
## near stars) drift sideways at different speeds for a subtle parallax.
## Offsets are whole pixels so the art stays crisp. Hidden with --placeholder.

const FAR_PATH: String = "res://art/ship_bg/space_far.png"
const NEAR_PATH: String = "res://art/ship_bg/space_near.png"
## Pixels per second. Far is slower than near.
const FAR_SPEED: float = 0.6
const NEAR_SPEED: float = 1.8

var far_tex: Texture2D
var near_tex: Texture2D
var time_s: float = 0.0
var animate: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	far_tex = load(FAR_PATH) as Texture2D
	near_tex = load(NEAR_PATH) as Texture2D
	for a: String in OS.get_cmdline_user_args():
		if a == "--placeholder":
			visible = false
	set_process(true)


func _process(delta: float) -> void:
	if not animate or not visible:
		return
	var before: Vector2i = offsets()
	time_s += delta
	if offsets() != before:
		queue_redraw()


## Integer x offsets (far, near) for the current time.
func offsets() -> Vector2i:
	return Vector2i(int(time_s * FAR_SPEED), int(time_s * NEAR_SPEED))


func _draw() -> void:
	if ItbStyle.enabled:
		# Art-ITB: a flat near-black field with only faint dust; the board is the star.
		draw_rect(Rect2(Vector2.ZERO, size), ItbStyle.UI_BG)
		modulate = Color(1, 1, 1, 0.35)
	else:
		modulate = Color(1, 1, 1, 1)
	var off: Vector2i = offsets()
	_draw_layer(far_tex, off.x)
	_draw_layer(near_tex, off.y)


func _draw_layer(tex: Texture2D, off: int) -> void:
	if tex == null:
		return
	var w: int = tex.get_width()
	var x: int = -posmod(off, w)
	while x < int(size.x):
		draw_texture(tex, Vector2(x, 0))
		x += w
