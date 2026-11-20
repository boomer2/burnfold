extends Control
## Standalone sprite-stacking prototype (Art-00). Not wired into the main game.
##   godot --path . res://game/scenes/art/stack_prototype.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --unit-yaw=N  --turret-yaw=N  --fade=0|1
##   --spin-frames=N --screenshot-dir=/abs/dir   (object yaw only; camera stays fixed)

const TILE: int = 16
const UNIT_TURN_SPEED: float = 40.0
const CQB_ORIGIN: Vector2 = Vector2(28, 88)
const SHIP_ORIGIN: Vector2 = Vector2(336, 96)

var _camera_fixed: bool = true
var _unit_yaw: float = 35.0
var _turret_yaw: float = -20.0
var _animate: bool = true
var _fade_on: bool = true
var _cqb_root: Node2D
var _ship_root: Node2D
var _hidden_soldier: StackSprite
var _turner: StackSprite
var _turret: StackSprite
var _crew_hidden: StackSprite
var _occluders: Array[StackSprite] = []
var _targets: Array[StackSprite] = []
var _yaw_label: Label
var _emergency: PointLight2D


func _ready() -> void:
	StackSprite.load_sheets()
	_parse_args()
	_build_ui()
	_build_cqb()
	_build_ship()
	_place_hidden_units()
	_update_occlusion()
	var shot: String = _arg("--screenshot=")
	var spin: int = _arg("--spin-frames=").to_int()
	if spin > 0:
		var dest: String = _arg("--screenshot-dir=")
		_animate = false
		await _write_spin(dest, spin, maxi(1, _arg("--screenshot-scale=").to_int()))
		return
	if shot != "":
		_animate = false
		_take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func _process(delta: float) -> void:
	if _emergency != null:
		var t: float = float(Time.get_ticks_msec()) / 1000.0
		_emergency.energy = 0.55 + 0.35 * sin(t * 7.0)
	if not _animate:
		return
	_unit_yaw = fmod(_unit_yaw + UNIT_TURN_SPEED * delta + 360.0, 360.0)
	_turret_yaw = fmod(_turret_yaw - UNIT_TURN_SPEED * 0.7 * delta + 360.0, 360.0)
	_apply_yaws()
	_update_occlusion()


func _unhandled_input(event: InputEvent) -> void:
	# Object yaw only. Camera never rotates.
	if event.is_action_pressed("cqb_next_unit"):
		_unit_yaw = fmod(_unit_yaw + 90.0, 360.0)
		_turret_yaw = fmod(_turret_yaw + 90.0, 360.0)
		_apply_yaws()
		_update_occlusion()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cqb_prev_unit"):
		_unit_yaw = fmod(_unit_yaw - 90.0 + 360.0, 360.0)
		_turret_yaw = fmod(_turret_yaw - 90.0 + 360.0, 360.0)
		_apply_yaws()
		_update_occlusion()
		get_viewport().set_input_as_handled()


func _parse_args() -> void:
	var yaw: String = _arg("--unit-yaw=")
	if yaw != "":
		_unit_yaw = yaw.to_float()
		_animate = false
	var turret: String = _arg("--turret-yaw=")
	if turret != "":
		_turret_yaw = turret.to_float()
		_animate = false
	var fade: String = _arg("--fade=")
	if fade != "":
		_fade_on = fade != "0"


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.55, 0.62, 0.72)
	add_child(dim)
	var title: Label = _label(Vector2(8, 2), "UI_STACK_PROTO_TITLE")
	add_child(title)
	var hint: Label = _label(Vector2(8, 344), "UI_STACK_PROTO_HINT")
	hint.modulate = Color(0.7, 0.8, 0.85)
	add_child(hint)
	var cqb_tag: Label = _label(Vector2(8, 18), "UI_STACK_PROTO_CQB")
	cqb_tag.modulate = Color(0.3, 0.85, 0.9)
	add_child(cqb_tag)
	var ship_tag: Label = _label(Vector2(320, 18), "UI_STACK_PROTO_SHIP")
	ship_tag.modulate = Color(0.9, 0.7, 0.3)
	add_child(ship_tag)
	_yaw_label = _label(Vector2(400, 2), "UI_STACK_PROTO_YAW")
	add_child(_yaw_label)
	_apply_yaws()
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(0.2, 0.22, 0.26)
	rule.position = Vector2(320, 32)
	rule.size = Vector2(1, 310)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)


func _label(pos: Vector2, key: String) -> Label:
	var lab: Label = Label.new()
	lab.position = pos
	lab.text = key
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


func _stack(id: String, grid: Vector2, parent: Node2D, is_occluder: bool = false) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	spr.setup(id, is_occluder)
	spr.position = Vector2((grid.x + 0.5) * TILE, (grid.y + 0.5) * TILE)
	parent.add_child(spr)
	if is_occluder:
		_occluders.append(spr)
	return spr


func _light(parent: Node2D, pos: Vector2, col: Color, energy: float, scale: float) -> PointLight2D:
	var light: PointLight2D = PointLight2D.new()
	light.texture = load("res://art/stack/light_falloff.png") as Texture2D
	light.position = pos
	light.color = col
	light.energy = energy
	light.texture_scale = scale
	parent.add_child(light)
	return light


func _build_cqb() -> void:
	_cqb_root = Node2D.new()
	_cqb_root.position = CQB_ORIGIN
	_cqb_root.y_sort_enabled = true
	add_child(_cqb_root)
	# 12 x 9 corridor, walls on the border, a mid bulkhead that can hide a unit
	var w: int = 12
	var h: int = 9
	for y: int in h:
		for x: int in w:
			var border: bool = x == 0 or y == 0 or x == w - 1 or y == h - 1
			if border:
				var wall_id: String = "wall_window" if y == 0 and x > 2 and x < 9 and x % 2 == 0 else "wall"
				_stack(wall_id, Vector2(x, y), _cqb_root, true)
			else:
				_stack("floor", Vector2(x, y), _cqb_root, false)
	# Foreground bulkhead (south of the hidden soldier). y=4 is in front of y=2.
	for x: int in range(4, 8):
		_stack("wall", Vector2(x, 4), _cqb_root, true)
	_stack("crate", Vector2(2, 6), _cqb_root, true)
	_stack("crate", Vector2(3, 6), _cqb_root, true)
	_stack("crate", Vector2(9, 5), _cqb_root, true)
	_turner = _stack("soldier", Vector2(9, 7), _cqb_root, false)
	_targets.append(_turner)
	_hidden_soldier = _stack("soldier", Vector2(6, 2), _cqb_root, false)
	_targets.append(_hidden_soldier)
	_light(_cqb_root, Vector2(3.5 * TILE, 3.5 * TILE), Color(0.45, 0.85, 0.95), 1.1, 1.6)
	_light(_cqb_root, Vector2(8.5 * TILE, 6.5 * TILE), Color(0.55, 0.8, 0.95), 0.9, 1.4)
	_emergency = _light(_cqb_root, Vector2(6.0 * TILE, 4.5 * TILE), Color(0.95, 0.25, 0.22), 0.7, 1.1)


func _build_ship() -> void:
	_ship_root = Node2D.new()
	_ship_root.position = SHIP_ORIGIN
	_ship_root.y_sort_enabled = true
	add_child(_ship_root)
	# Three roofless rooms in a row: bridge | mid | rail, with hull rim.
	# Grid about 16 x 9
	var rooms: Array[Rect2i] = [Rect2i(1, 1, 5, 7), Rect2i(6, 1, 4, 7), Rect2i(10, 1, 5, 7)]
	for y: int in range(0, 9):
		for x: int in range(0, 16):
			var inside: bool = false
			for r: Rect2i in rooms:
				if r.has_point(Vector2i(x, y)):
					inside = true
					break
			if not inside:
				_stack("hull_rim", Vector2(x, y), _ship_root, true)
			else:
				var stripe: bool = x == 6 or x == 9
				_stack("ship_floor" if not stripe else "floor_stripe", Vector2(x, y), _ship_root, false)
	# Interior bulkhead in the mid room, south of a crew member
	for x: int in range(6, 10):
		_stack("ship_wall", Vector2(x, 5), _ship_root, true)
	_stack("console", Vector2(3, 3), _ship_root, true)
	_turret = _stack("railgun", Vector2(12, 4), _ship_root, false)
	var crew_open: StackSprite = _stack("crew", Vector2(3, 6), _ship_root, false)
	_targets.append(crew_open)
	_crew_hidden = _stack("crew", Vector2(7, 3), _ship_root, false)
	_targets.append(_crew_hidden)
	_light(_ship_root, Vector2(3.0 * TILE, 3.0 * TILE), Color(0.95, 0.7, 0.25), 1.0, 1.3)
	_light(_ship_root, Vector2(12.0 * TILE, 4.0 * TILE), Color(0.4, 0.9, 0.95), 1.15, 1.5)


func _place_hidden_units() -> void:
	if _fade_on:
		_hidden_soldier.position = Vector2((6 + 0.5) * TILE, (2 + 0.5) * TILE)
		_crew_hidden.position = Vector2((7 + 0.5) * TILE, (3 + 0.5) * TILE)
	else:
		# Move both into the open so walls stay solid (fade comparison shot).
		_hidden_soldier.position = Vector2((2 + 0.5) * TILE, (7 + 0.5) * TILE)
		_crew_hidden.position = Vector2((13 + 0.5) * TILE, (7 + 0.5) * TILE)


func _apply_yaws() -> void:
	if _turner != null:
		_turner.set_yaw(_unit_yaw)
	if _hidden_soldier != null:
		_hidden_soldier.set_yaw(_unit_yaw + 180.0)
	if _turret != null:
		_turret.set_yaw(_turret_yaw)
	if _yaw_label != null:
		_yaw_label.text = Localization.format(tr("UI_STACK_PROTO_YAW"), {"deg": str(int(_unit_yaw))})


func _update_occlusion() -> void:
	for wall: StackSprite in _occluders:
		var hide: bool = false
		for unit: StackSprite in _targets:
			if StackSprite.occludes(wall, unit):
				hide = true
				break
		wall.set_faded(hide)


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
		push_error("[stack] screenshot needs a display (try xvfb-run); headless has no image")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[stack] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_spin(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[stack] --screenshot-dir= is required with --spin-frames")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	for f: int in frames:
		var yaw: float = float(f) * 360.0 / float(frames)
		_unit_yaw = yaw
		_turret_yaw = yaw * -0.7
		_apply_yaws()
		_update_occlusion()
		for i: int in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("[stack] spin needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[stack] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
