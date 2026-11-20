extends Control
## Art-01 32px-cell concept-stack quality target. Not wired into the main game.
##   godot --path . res://game/scenes/art/quality2.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --unit-yaw=N  --zoom=1|0.5  --spin-frames=N --screenshot-dir=/abs/dir

const TILE: int = 32
const SQUASH: float = 0.5
const TURN_SPEED: float = 36.0

var _unit_yaw: float = 0.0
var _zoom: float = 1.0
var _animate: bool = true
var _world: Node2D
var _hero_soldier: StackSprite
var _hero_side: StackSprite
var _hero_crate: StackSprite
var _diorama_soldier: StackSprite
var _diorama_crate: StackSprite
var _yaw_label: Label


func _ready() -> void:
	StackSprite.load_sheets()
	_parse_args()
	_build_ui()
	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.z_index = 1
	add_child(_world)
	_build_turnaround()
	_build_diorama()
	_apply_zoom()
	_apply_yaws()
	var shot: String = _arg("--screenshot=")
	var spin: int = _arg("--spin-frames=").to_int()
	if spin > 0:
		_animate = false
		await _write_spin(_arg("--screenshot-dir="), spin, maxi(1, _arg("--screenshot-scale=").to_int()))
		return
	if shot != "":
		_animate = false
		await _take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func _process(delta: float) -> void:
	if not _animate:
		return
	_unit_yaw = fmod(_unit_yaw + TURN_SPEED * delta + 360.0, 360.0)
	_apply_yaws()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cqb_next_unit"):
		_unit_yaw = fmod(_unit_yaw + 90.0, 360.0)
		_apply_yaws()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cqb_prev_unit"):
		_unit_yaw = fmod(_unit_yaw - 90.0 + 360.0, 360.0)
		_apply_yaws()
		get_viewport().set_input_as_handled()


func _parse_args() -> void:
	var yaw: String = _arg("--unit-yaw=")
	if yaw != "":
		_unit_yaw = yaw.to_float()
		_animate = false
	var zoom: String = _arg("--zoom=")
	if zoom != "":
		_zoom = maxf(0.25, zoom.to_float())


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.88, 0.90, 0.94)
	add_child(dim)
	add_child(_label(Vector2(8, 2), "UI_QUALITY_TITLE"))
	var hint: Label = _label(Vector2(8, 344), "UI_QUALITY_HINT")
	hint.modulate = Color(0.7, 0.8, 0.85)
	add_child(hint)
	var scale: Label = _label(Vector2(8, 18), "UI_QUALITY_SCALE32")
	scale.modulate = Color(0.3, 0.85, 0.9)
	add_child(scale)
	_yaw_label = _label(Vector2(400, 2), "UI_STACK_PROTO_YAW")
	add_child(_yaw_label)


func _label(pos: Vector2, key: String) -> Label:
	var lab: Label = Label.new()
	lab.position = pos
	lab.text = key
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


func _stack(id: String, pos: Vector2, with_shadow: bool = true) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	spr.setup(id, false, with_shadow, SQUASH)
	spr.position = pos
	_world.add_child(spr)
	return spr


func _light(pos: Vector2, col: Color, energy: float, scale: float) -> void:
	var light: PointLight2D = PointLight2D.new()
	light.texture = load("res://art/stack/light_falloff.png") as Texture2D
	light.position = pos
	light.color = col
	light.energy = energy
	light.texture_scale = scale
	_world.add_child(light)


func _build_turnaround() -> void:
	var y: float = 86.0
	_hero_soldier = _stack("soldier_c", Vector2(48, y))
	_hero_side = _stack("soldier_c", Vector2(96, y))
	_hero_side.set_yaw(90.0)
	var back: StackSprite = _stack("soldier_c", Vector2(144, y))
	back.set_yaw(180.0)
	_hero_crate = _stack("crate_c", Vector2(208, y))
	_stack("door_c", Vector2(300, y), false)
	_stack("wall_c", Vector2(380, y), false)
	_light(Vector2(200, 50), Color(0.45, 0.9, 1.0), 0.7, 2.0)
	_light(Vector2(300, 70), Color(1.0, 0.85, 0.55), 0.35, 1.5)


func _build_diorama() -> void:
	# 8x5 CQB room at 32px/cell — a pulled-in slice of the 20x11 1x view.
	var origin: Vector2 = Vector2(32, 172)
	var cols: int = 8
	var rows: int = 5
	var plate: Polygon2D = Polygon2D.new()
	plate.color = Color(26.0 / 255.0, 31.0 / 255.0, 40.0 / 255.0)
	plate.polygon = PackedVector2Array([
		origin,
		origin + Vector2(float(cols) * TILE, 0.0),
		origin + Vector2(float(cols) * TILE, float(rows) * TILE),
		origin + Vector2(0.0, float(rows) * TILE),
	])
	_world.add_child(plate)
	for y: int in rows:
		for x: int in cols:
			var fl: StackSprite = _stack("floor_c", origin + Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE), false)
	# Pack a continuous north bulkhead: 3 walls, a 48px door, 3 walls, plus a closing cap.
	for rel: float in [16.0, 48.0, 80.0, 160.0, 192.0, 224.0, 240.0]:
		var wall: StackSprite = _stack("wall_c", origin + Vector2(rel, 8.0), false)
		wall.occluder = true
	var door: StackSprite = _stack("door_c", origin + Vector2(120.0, 10.0), false)
	door.occluder = true
	var west: StackSprite = _stack("wall_c", origin + Vector2(8.0, 2.5 * TILE), false)
	west.set_yaw(90.0)
	west.occluder = true
	var east: StackSprite = _stack("wall_c", origin + Vector2(float(cols) * TILE - 8.0, 2.5 * TILE), false)
	east.set_yaw(90.0)
	east.occluder = true
	_diorama_crate = _stack("crate_c", origin + Vector2(2.0 * TILE, 2.6 * TILE))
	var crate2: StackSprite = _stack("crate_c", origin + Vector2(6.2 * TILE, 3.2 * TILE))
	crate2.set_yaw(90.0)
	_diorama_soldier = _stack("soldier_c", origin + Vector2(4.0 * TILE, 3.3 * TILE))
	_light(origin + Vector2(128, 20), Color(0.35, 0.85, 0.95), 0.8, 2.2)
	_light(origin + Vector2(80, 80), Color(0.95, 0.8, 0.5), 0.3, 1.4)


func _apply_zoom() -> void:
	# 1x = 32 screen px per cell (20x11 cells in 640x360).
	# 0.5x = tactical overview (~40x22 cells).
	_world.scale = Vector2(_zoom, _zoom)
	if _zoom < 1.0:
		_world.position = Vector2(80, 20)


func _apply_yaws() -> void:
	if _hero_soldier != null:
		_hero_soldier.set_yaw(_unit_yaw)
	if _hero_side != null:
		_hero_side.set_yaw(_unit_yaw + 90.0)
	if _hero_crate != null:
		_hero_crate.set_yaw(_unit_yaw)
	if _diorama_soldier != null:
		_diorama_soldier.set_yaw(_unit_yaw)
	if _diorama_crate != null:
		_diorama_crate.set_yaw(_unit_yaw * 0.5)
	if _yaw_label != null:
		_yaw_label.text = Localization.format(tr("UI_STACK_PROTO_YAW"), {"deg": str(int(_unit_yaw))})


func _arg(prefix: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _take_screenshot(path: String, scale: int) -> void:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[quality2] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[quality2] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_spin(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[quality2] --screenshot-dir= is required with --spin-frames")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	for f: int in frames:
		_unit_yaw = float(f) * 360.0 / float(frames)
		_apply_yaws()
		for i: int in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("[quality2] spin needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[quality2] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
