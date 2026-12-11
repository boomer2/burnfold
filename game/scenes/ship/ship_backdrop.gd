class_name ShipBackdrop
extends Control
## A-10: space behind the ship panels. Two 640x360 plates (far dust + stars,
## near stars) drift sideways at different speeds for a subtle parallax.
## Offsets are whole pixels so the art stays crisp. Hidden with --placeholder.

const FAR_PATH: String = "res://art/retro/backdrops/bg_asteroid_belt.png"
const NEAR_PATH: String = "res://art/retro/backdrops/bg_orbital_rim.png"
## The four hard-SF sectors. The plate rotates through them; far drifts slower than near.
const SECTORS: PackedStringArray = [
	"res://art/retro/backdrops/bg_asteroid_belt.png",
	"res://art/retro/backdrops/bg_orbital_rim.png",
	"res://art/retro/backdrops/bg_derelict_graveyard.png",
	"res://art/retro/backdrops/bg_frontier_relay.png",
]
## Pixels per second. Far is slower than near.
const FAR_SPEED: float = 0.6
const NEAR_SPEED: float = 1.8
## Seconds each sector stays up before the next one scrolls in.
const SECTOR_SEC: float = 7.0

var far_tex: Texture2D
var near_tex: Texture2D
var sectors: Array[Texture2D] = []
var time_s: float = 0.0
var animate: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for path: String in SECTORS:
		var tex: Texture2D = load(path) as Texture2D
		if tex != null:
			sectors.append(tex)
	far_tex = sectors[0] if not sectors.is_empty() else load(FAR_PATH) as Texture2D
	near_tex = _star_plate(sectors[1] if sectors.size() > 1 else far_tex)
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
	var off: Vector2i = offsets()
	var plate: Texture2D = far_tex
	if not sectors.is_empty():
		plate = sectors[posmod(int(time_s / SECTOR_SEC), sectors.size())]
	_draw_layer(plate, off.x)
	_draw_layer(near_tex, off.y)


## Bright pixels of a sector, so the near layer can parallax without covering the plate.
func _star_plate(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			# Stars only. A planet limb (the orbital plate) would read as an energy arc.
			if c.get_luminance() < 0.72:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func _draw_layer(tex: Texture2D, off: int) -> void:
	if tex == null:
		return
	var w: int = tex.get_width()
	var x: int = -posmod(off, w)
	while x < int(size.x):
		draw_texture(tex, Vector2(x, 0))
		x += w
