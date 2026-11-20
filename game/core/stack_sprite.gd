class_name StackSprite
extends Node2D
## Pseudo-3D sprite stack (Art-00). Slices offset screen-up. Object yaw only; the camera is fixed.

const DIR: String = "res://art/stack"
const MANIFEST_PATH: String = "res://art/stack/manifest.json"
const SLICE_GAP: float = 1.0
const FADE_ALPHA: float = 0.4
const DEFAULT_SQUASH: float = 1.0

static var _sheets: Dictionary = {}
static var _loaded: bool = false

var sheet_id: String = ""
var yaw_deg: float = 0.0
var occluder: bool = false
var faded: bool = false
var fade_alpha: float = 1.0
var cast_shadow: bool = true
var squash: float = DEFAULT_SQUASH
var footprint: Vector2 = Vector2(16, 16)
var slice_count: int = 0

var _texture: Texture2D
var _slice_w: int = 16
var _slice_h: int = 16


static func load_sheets() -> void:
	if _loaded:
		return
	var file: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	assert(file != null, "missing stack manifest %s" % MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert(parsed is Dictionary, "stack manifest is not an object")
	var sheets: Dictionary = (parsed as Dictionary).get("sheets", {}) as Dictionary
	for id: Variant in sheets.keys():
		var meta: Dictionary = sheets[id] as Dictionary
		var tex: Texture2D = load(DIR + "/" + str(meta["path"])) as Texture2D
		_sheets[str(id)] = {
			"texture": tex,
			"slice_w": int(meta["slice_w"]),
			"slice_h": int(meta["slice_h"]),
			"slices": int(meta["slices"]),
		}
		# A-03b: keep the per-sheet squash (walls 0.85, props 0.5) so scenes that ask
		# sheet_meta() for it stop silently falling back to their default.
		if meta.has("squash"):
			(_sheets[str(id)] as Dictionary)["squash"] = float(meta["squash"])
	_loaded = true


static func sheet_ids() -> PackedStringArray:
	load_sheets()
	var ids: Array = _sheets.keys()
	ids.sort()
	var out: PackedStringArray = PackedStringArray()
	for id: Variant in ids:
		out.append(str(id))
	return out


static func sheet_meta(id: String) -> Dictionary:
	load_sheets()
	assert(_sheets.has(id), "unknown stack sheet %s" % id)
	return _sheets[id] as Dictionary


func setup(id: String, is_occluder: bool = false, with_shadow: bool = true, stack_squash: float = DEFAULT_SQUASH) -> void:
	load_sheets()
	var meta: Dictionary = sheet_meta(id)
	sheet_id = id
	occluder = is_occluder
	cast_shadow = with_shadow
	squash = stack_squash
	_texture = meta["texture"] as Texture2D
	_slice_w = int(meta["slice_w"])
	_slice_h = int(meta["slice_h"])
	slice_count = int(meta["slices"])
	footprint = Vector2(_slice_w, _slice_h)
	queue_redraw()


func set_yaw(deg: float) -> void:
	yaw_deg = deg
	queue_redraw()


func set_faded(on: bool) -> void:
	if faded == on:
		return
	faded = on
	fade_alpha = FADE_ALPHA if on else 1.0
	queue_redraw()


func stack_height() -> float:
	return float(maxi(0, slice_count - 1)) * SLICE_GAP * squash


func visual_rect() -> Rect2:
	var h: float = stack_height()
	return Rect2(
		position.x - footprint.x * 0.5,
		position.y - footprint.y * 0.5 - h,
		footprint.x,
		footprint.y + h
	)


## True when `occluder` stands in front (greater Y) and its stacked bounds cover `target`.
static func occludes(front: StackSprite, target: StackSprite) -> bool:
	if front == null or target == null or front == target:
		return false
	if front.position.y <= target.position.y:
		return false
	return front.visual_rect().intersects(target.visual_rect())


## Same test against a 2D character (or any feet-position + rect).
static func occludes_target(front: StackSprite, target_pos: Vector2, target_rect: Rect2) -> bool:
	if front == null or not front.occluder:
		return false
	if front.position.y <= target_pos.y:
		return false
	return front.visual_rect().intersects(target_rect)


func _draw() -> void:
	if _texture == null or slice_count <= 0:
		return
	var yaw: float = deg_to_rad(yaw_deg)
	if cast_shadow:
		_draw_shadow(yaw)
	var col: Color = Color(1.0, 1.0, 1.0, fade_alpha)
	var dest: Rect2 = Rect2(Vector2(-_slice_w * 0.5, -_slice_h * 0.5), Vector2(_slice_w, _slice_h))
	for i: int in slice_count:
		draw_set_transform(Vector2(0.0, -float(i) * SLICE_GAP * squash), yaw, Vector2.ONE)
		var src: Rect2 = Rect2(float(i * _slice_w), 0.0, float(_slice_w), float(_slice_h))
		draw_texture_rect_region(_texture, dest, src, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shadow(yaw: float) -> void:
	# Soft elliptical blob under the footprint. Rotates with the object, stays on the ground.
	var alpha: float = 0.40 * fade_alpha
	if alpha <= 0.01:
		return
	var rx: float = footprint.x * 0.44
	var ry: float = footprint.y * 0.24
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in 20:
		var a: float = float(k) * TAU / 20.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry + 1.0))
	draw_set_transform(Vector2.ZERO, yaw, Vector2.ONE)
	draw_colored_polygon(pts, Color(0.0, 0.0, 0.0, alpha))
	# Tighter umbra
	var core: PackedVector2Array = PackedVector2Array()
	for k: int in 16:
		var a2: float = float(k) * TAU / 16.0
		core.append(Vector2(cos(a2) * rx * 0.55, sin(a2) * ry * 0.55 + 1.0))
	draw_colored_polygon(core, Color(0.0, 0.0, 0.0, alpha * 0.7))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
