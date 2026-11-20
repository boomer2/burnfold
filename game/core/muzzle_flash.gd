class_name MuzzleFlash
extends Node2D
## Separate muzzle-flash FX (Art-03). Three 16px frames plus an amber PointLight2D pulse.
## Not baked into the soldier sheet.

const SHEET_PATH: String = "res://art/fx/muzzle_flash.png"
const FALLOFF_PATH: String = "res://art/stack/light_falloff.png"
const CELL: int = 16
const FRAME_COUNT: int = 3
const FRAME_TIME: float = 0.03
const LIGHT_TIME: float = 0.12
const LIGHT_ENERGY: float = 1.35

var _sprite: Sprite2D
var _light: PointLight2D
var _age: float = 99.0
var _playing: bool = false


func _ready() -> void:
	var tex: Texture2D = load(SHEET_PATH) as Texture2D
	_sprite = Sprite2D.new()
	_sprite.texture = tex
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(0.0, 0.0, float(CELL), float(CELL))
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.visible = false
	_sprite.centered = true
	_sprite.scale = Vector2(2.0, 2.0)
	add_child(_sprite)
	_light = PointLight2D.new()
	_light.texture = load(FALLOFF_PATH) as Texture2D
	_light.color = Color(1.0, 0.72, 0.28)
	_light.energy = 0.0
	_light.texture_scale = 0.7
	# A-03c: also light units on layer 2 (scenes may put troopers on their own light layer).
	_light.range_item_cull_mask = 1 | 2
	add_child(_light)
	set_process(true)


func play_flash() -> void:
	_age = 0.0
	_playing = true
	_sprite.visible = true
	_sprite.region_rect = Rect2(0.0, 0.0, float(CELL), float(CELL))
	_light.energy = LIGHT_ENERGY


func is_playing() -> bool:
	return _playing


func _process(delta: float) -> void:
	if not _playing:
		return
	_age += delta
	var fi: int = clampi(int(_age / FRAME_TIME), 0, FRAME_COUNT - 1)
	_sprite.region_rect = Rect2(float(fi * CELL), 0.0, float(CELL), float(CELL))
	if _age < LIGHT_TIME:
		_light.energy = LIGHT_ENERGY * (1.0 - _age / LIGHT_TIME)
	else:
		_light.energy = 0.0
	if _age >= maxf(FRAME_TIME * float(FRAME_COUNT), LIGHT_TIME):
		_playing = false
		_sprite.visible = false
		_light.energy = 0.0
