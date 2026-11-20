extends Control
## Art-01 quality target. Not wired into the main game.
##   godot --path . res://game/scenes/art/quality_target.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --unit-yaw=N  --spin-frames=N --screenshot-dir=/abs/dir

const TILE: int = 16
const TURN_SPEED: float = 36.0

var _unit_yaw: float = 0.0
var _animate: bool = true
var _hero_root: Node2D
var _scale16_root: Node2D
var _hero_soldier: StackSprite
var _hero_soldier_side: StackSprite
var _hero_crate: StackSprite
var _soldiers_16: Array[StackSprite] = []
var _diorama_soldier: StackSprite
var _diorama_crate: StackSprite
var _yaw_label: Label


func _ready() -> void:
	StackSprite.load_sheets()
	_parse_args()
	_build_ui()
	_build_scale16()
	_build_hero()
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


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.72, 0.78, 0.86)
	add_child(dim)
	add_child(_label(Vector2(8, 2), "UI_QUALITY_TITLE"))
	var hint: Label = _label(Vector2(8, 344), "UI_QUALITY_HINT")
	hint.modulate = Color(0.7, 0.8, 0.85)
	add_child(hint)
	var s16: Label = _label(Vector2(8, 18), "UI_QUALITY_SCALE16")
	s16.modulate = Color(0.3, 0.85, 0.9)
	add_child(s16)
	var hero: Label = _label(Vector2(300, 18), "UI_QUALITY_HERO32")
	hero.modulate = Color(0.9, 0.7, 0.3)
	add_child(hero)
	_yaw_label = _label(Vector2(430, 2), "UI_STACK_PROTO_YAW")
	add_child(_yaw_label)
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(0.2, 0.22, 0.26)
	rule.position = Vector2(292, 32)
	rule.size = Vector2(1, 308)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)


func _label(pos: Vector2, key: String) -> Label:
	var lab: Label = Label.new()
	lab.position = pos
	lab.text = key
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


func _stack(id: String, pos: Vector2, parent: Node2D, with_shadow: bool = true) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	spr.setup(id, false, with_shadow)
	spr.position = pos
	parent.add_child(spr)
	return spr


func _light(parent: Node2D, pos: Vector2, col: Color, energy: float, scale: float) -> void:
	var light: PointLight2D = PointLight2D.new()
	light.texture = load("res://art/stack/light_falloff.png") as Texture2D
	light.position = pos
	light.color = col
	light.energy = energy
	light.texture_scale = scale
	parent.add_child(light)


func _build_scale16() -> void:
	_scale16_root = Node2D.new()
	_scale16_root.position = Vector2.ZERO
	_scale16_root.y_sort_enabled = true
	add_child(_scale16_root)
	# Turnaround row
	var row_y: float = 86.0
	var items: Array = [
		["wall", 24.0, 0.0],
		["door", 48.0, 0.0],
		["crate", 80.0, 0.0],
		["crate", 108.0, 90.0],
		["soldier", 140.0, 0.0],
		["soldier", 168.0, 90.0],
		["soldier", 196.0, 180.0],
		["soldier", 224.0, 270.0],
	]
	for item: Variant in items:
		var row: Array = item as Array
		var spr: StackSprite = _stack(str(row[0]), Vector2(float(row[1]), row_y), _scale16_root)
		spr.set_yaw(float(row[2]))
		if str(row[0]) == "soldier" and is_zero_approx(float(row[2])):
			_soldiers_16.append(spr)
	# Diorama corridor: 6x3 floor, walls along the north, door in the middle
	var origin: Vector2 = Vector2(24, 200)
	var dio: Label = _label(Vector2(8, 150), "UI_QUALITY_DIORAMA")
	dio.modulate = Color(0.55, 0.62, 0.7)
	add_child(dio)
	for y: int in 3:
		for x: int in 6:
			var fl: StackSprite = _stack("floor", origin + Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE), _scale16_root, false)
			fl.z_index = -8
	# Walls / door sit on the back row
	_stack("wall", origin + Vector2(0.5 * TILE, 0.15 * TILE), _scale16_root, false)
	_stack("wall", origin + Vector2(1.5 * TILE, 0.15 * TILE), _scale16_root, false)
	_stack("door", origin + Vector2(3.0 * TILE, 0.15 * TILE), _scale16_root, false)
	_stack("wall", origin + Vector2(4.5 * TILE, 0.15 * TILE), _scale16_root, false)
	_stack("wall", origin + Vector2(5.5 * TILE, 0.15 * TILE), _scale16_root, false)
	_diorama_crate = _stack("crate", origin + Vector2(1.6 * TILE, 1.7 * TILE), _scale16_root)
	_diorama_soldier = _stack("soldier", origin + Vector2(3.4 * TILE, 1.85 * TILE), _scale16_root)
	_soldiers_16.append(_diorama_soldier)
	_light(_scale16_root, origin + Vector2(48, 8), Color(0.35, 0.85, 0.9), 0.7, 1.4)
	_light(_scale16_root, origin + Vector2(80, 36), Color(0.95, 0.85, 0.65), 0.35, 1.1)


func _build_hero() -> void:
	_hero_root = Node2D.new()
	_hero_root.position = Vector2.ZERO
	_hero_root.y_sort_enabled = true
	add_child(_hero_root)
	# Dim floor pads so baked shadows and feet can be read on the void.
	for pos: Vector2 in [Vector2(360, 100), Vector2(500, 100), Vector2(348, 258), Vector2(440, 268), Vector2(540, 268)]:
		for offset: Vector2 in [Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 8), Vector2(8, 8)]:
			var fl: StackSprite = _stack("floor", pos + offset, _hero_root, false)
			fl.z_index = -8
	_stack("wall_hero", Vector2(360, 92), _hero_root, false)
	_stack("door_hero", Vector2(500, 92), _hero_root, false)
	_hero_crate = _stack("crate_hero", Vector2(348, 250), _hero_root)
	_hero_soldier = _stack("soldier_hero", Vector2(440, 260), _hero_root)
	_hero_soldier_side = _stack("soldier_hero", Vector2(540, 260), _hero_root)
	_hero_soldier_side.set_yaw(90.0)
	_light(_hero_root, Vector2(440, 200), Color(0.4, 0.9, 1.0), 0.85, 1.8)
	_light(_hero_root, Vector2(560, 220), Color(1.0, 0.85, 0.55), 0.4, 1.3)
	_light(_hero_root, Vector2(500, 60), Color(0.5, 0.85, 0.95), 0.6, 1.6)


func _apply_yaws() -> void:
	if _hero_soldier != null:
		_hero_soldier.set_yaw(_unit_yaw)
	if _hero_soldier_side != null:
		_hero_soldier_side.set_yaw(_unit_yaw + 90.0)
	if _hero_crate != null:
		_hero_crate.set_yaw(_unit_yaw)
	if _diorama_soldier != null:
		_diorama_soldier.set_yaw(_unit_yaw)
	if _diorama_crate != null:
		_diorama_crate.set_yaw(_unit_yaw * 0.5)
	# The 16px turnaround row stays at fixed facings except the 0° soldier, which tracks.
	if _soldiers_16.size() > 0:
		_soldiers_16[0].set_yaw(_unit_yaw)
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
		push_error("[quality] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[quality] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_spin(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[quality] --screenshot-dir= is required with --spin-frames")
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
			push_error("[quality] spin needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[quality] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
