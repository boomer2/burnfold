class_name CharacterSprite
extends Node2D
## 8-direction 2D unit sprite (Art-01 hybrid). Facing is the nearest of 8;
## yaw 0 is south (camera). Feet sit on `position` so Y-sort matches stacks.

const DIR: String = "res://art/units"
const MANIFEST_PATH: String = "res://art/units/manifest.json"
const DIR_COUNT: int = 8
const FADE_ALPHA: float = 0.4

static var _sheets: Dictionary = {}
static var _loaded: bool = false

var sheet_id: String = ""
var facing: int = 0
var anim: String = "idle"
var frame_i: int = 0
var fps: float = 8.0
var loop: bool = true
var loop_from: int = 0
var playing: bool = true
var cast_shadow: bool = true
var fade_alpha: float = 1.0
var frame_w: int = 48
var frame_h: int = 40

var _texture: Texture2D
var _anims: Dictionary = {}
var _accum: float = 0.0
var _finished: bool = false

signal anim_finished(anim_name: String)


static func load_sheets() -> void:
	if _loaded:
		return
	var file: FileAccess = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	assert(file != null, "missing unit manifest %s" % MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	assert(parsed is Dictionary, "unit manifest is not an object")
	var sheets: Dictionary = (parsed as Dictionary).get("sheets", {}) as Dictionary
	for id: Variant in sheets.keys():
		var meta: Dictionary = sheets[id] as Dictionary
		var tex: Texture2D = load(DIR + "/" + str(meta["path"])) as Texture2D
		_sheets[str(id)] = meta.duplicate()
		(_sheets[str(id)] as Dictionary)["texture"] = tex
	_loaded = true


static func sheet_meta(id: String) -> Dictionary:
	load_sheets()
	assert(_sheets.has(id), "unknown unit sheet %s" % id)
	return _sheets[id] as Dictionary


## A-07: enemy type id (cqb_enemies.id) -> unit sheet id. The sheet id matches the
## enemy id when a sheet exists; otherwise the EVA trooper is the fallback.
static func sheet_id_for_enemy(enemy_type: String) -> String:
	load_sheets()
	if _sheets.has(enemy_type):
		return enemy_type
	return "soldier"


static func has_sheet(id: String) -> bool:
	load_sheets()
	return _sheets.has(id)


static func yaw_to_facing(deg: float) -> int:
	var wrapped: float = fposmod(deg, 360.0)
	return int(round(wrapped / 45.0)) % DIR_COUNT


static func facing_to_yaw(dir: int) -> float:
	return float(posmod(dir, DIR_COUNT) * 45)


func setup(id: String, with_shadow: bool = true) -> void:
	load_sheets()
	var meta: Dictionary = sheet_meta(id)
	sheet_id = id
	cast_shadow = with_shadow
	_texture = meta["texture"] as Texture2D
	frame_w = int(meta["frame_w"])
	frame_h = int(meta["frame_h"])
	_anims = (meta["animations"] as Dictionary).duplicate()
	playing = true
	queue_redraw()


func set_facing_yaw(deg: float) -> void:
	var next: int = yaw_to_facing(deg)
	if next != facing:
		facing = next
		queue_redraw()


func play(name: String, restart: bool = false) -> void:
	if anim == name and not restart:
		return
	assert(_anims.has(name), "unknown unit anim %s" % name)
	anim = name
	frame_i = 0
	_accum = 0.0
	_finished = false
	var spec: Dictionary = _anims[name] as Dictionary
	fps = float(spec.get("fps", 8.0))
	loop = bool(spec.get("loop", true))
	loop_from = int(spec.get("loop_from", 0))
	queue_redraw()


func muzzle_offset() -> Vector2:
	## Pixels from the feet origin (x right, y down; up is negative).
	var meta: Dictionary = sheet_meta(sheet_id)
	var table: Dictionary = meta.get("muzzle", {}) as Dictionary
	var names: PackedStringArray = PackedStringArray(["S", "SE", "E", "NE", "N", "NW", "W", "SW"])
	var key: String = names[posmod(facing, DIR_COUNT)]
	var arr: Variant = table.get(key, [0, -22])
	if arr is Array and (arr as Array).size() >= 2:
		return Vector2(float((arr as Array)[0]), float((arr as Array)[1]))
	return Vector2(0.0, -22.0)


func set_frame(index: int) -> void:
	var spec: Dictionary = _anims[anim] as Dictionary
	var n: int = maxi(1, int(spec["frames"]))
	frame_i = posmod(index, n)
	queue_redraw()


func visual_rect() -> Rect2:
	# Origin is the feet (1px above the frame bottom).
	return Rect2(position.x - float(frame_w) * 0.5, position.y - float(frame_h - 1), float(frame_w), float(frame_h))


func _process(delta: float) -> void:
	if not playing:
		return
	var spec: Dictionary = _anims.get(anim, {}) as Dictionary
	var n: int = maxi(1, int(spec.get("frames", 1)))
	if n <= 1:
		return
	_accum += delta * fps
	if _accum >= 1.0:
		var step: int = int(_accum)
		_accum -= float(step)
		frame_i += step
		if frame_i >= n:
			if loop:
				var span: int = maxi(1, n - loop_from)
				frame_i = loop_from + posmod(frame_i - loop_from, span)
			else:
				frame_i = n - 1
				if not _finished:
					_finished = true
					anim_finished.emit(anim)
		queue_redraw()


func _draw() -> void:
	if _texture == null or not _anims.has(anim):
		return
	if cast_shadow:
		_draw_shadow()
	var spec: Dictionary = _anims[anim] as Dictionary
	var row: int = int(spec["row"]) + frame_i
	var col: int = facing
	var src: Rect2 = Rect2(float(col * frame_w), float(row * frame_h), float(frame_w), float(frame_h))
	# Feet at local (0, 0): the sprite hangs up and is centered on X.
	var dest: Rect2 = Rect2(Vector2(-float(frame_w) * 0.5, -float(frame_h - 1)), Vector2(frame_w, frame_h))
	var colr: Color = Color(1.0, 1.0, 1.0, fade_alpha)
	draw_texture_rect_region(_texture, dest, src, colr)


func _draw_shadow() -> void:
	# A-03d: two-layer contact shadow. A wide soft ellipse plus a dark core right under
	# the boots, so the trooper is planted on the floor instead of floating over it.
	var alpha: float = 0.34 * fade_alpha
	if alpha <= 0.01:
		return
	_ellipse(float(frame_w) * 0.24, 3.5, Color(0.0, 0.0, 0.0, alpha))
	_ellipse(float(frame_w) * 0.13, 1.8, Color(0.0, 0.0, 0.0, 0.62 * fade_alpha))


func _ellipse(rx: float, ry: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in 16:
		var a: float = float(k) * TAU / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
