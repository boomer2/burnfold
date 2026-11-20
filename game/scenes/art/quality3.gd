extends Control
## Art-01 hybrid quality target: stacked environment + 8-dir 2D soldier.
## Not wired into the main game.
##   godot --path . res://game/scenes/art/quality3.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --unit-yaw=N  --zoom=1|0.5  --anim=idle|walk|aim
##   --walk-frames=N --screenshot-dir=/abs/dir

const TILE: int = 32
const SQUASH: float = 0.5
const WALK_SPEED: float = 28.0

var _unit_yaw: float = 0.0
var _zoom: float = 1.0
var _animate: bool = true
var _world: Node2D
var _occluders: Array[StackSprite] = []
var _units: Array[CharacterSprite] = []
var _walker: CharacterSprite
var _yaw_label: Label
var _waypoints: Array[Vector2] = []
var _wp_from: int = 0
var _seg_t: float = 0.0
var _fixed_anim: String = ""


func _ready() -> void:
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	_parse_args()
	_build_ui()
	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.z_index = 1
	add_child(_world)
	_build_turnaround()
	_build_diorama()
	_apply_zoom()
	_apply_facing()
	_update_occlusion()
	var shot: String = _arg("--screenshot=")
	var walk_frames: int = _arg("--walk-frames=").to_int()
	if walk_frames > 0:
		_animate = true
		await _write_walk(_arg("--screenshot-dir="), walk_frames, maxi(1, _arg("--screenshot-scale=").to_int()))
		return
	if shot != "":
		_animate = false
		if _walker != null:
			_walker.playing = false
			if _fixed_anim == "walk":
				_walker.play("walk")
				_walker.set_frame(2)
			elif _fixed_anim == "aim":
				_walker.play("aim")
			else:
				_walker.play("idle")
		await _take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func _process(delta: float) -> void:
	if not _animate:
		return
	_advance_walker(delta)
	_update_occlusion()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cqb_next_unit"):
		_unit_yaw = fmod(_unit_yaw + 45.0, 360.0)
		_animate = false
		_apply_facing()
		_update_occlusion()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cqb_prev_unit"):
		_unit_yaw = fmod(_unit_yaw - 45.0 + 360.0, 360.0)
		_animate = false
		_apply_facing()
		_update_occlusion()
		get_viewport().set_input_as_handled()


func _parse_args() -> void:
	var yaw: String = _arg("--unit-yaw=")
	if yaw != "":
		_unit_yaw = yaw.to_float()
		_animate = false
	var zoom: String = _arg("--zoom=")
	if zoom != "":
		_zoom = maxf(0.25, zoom.to_float())
	var anim: String = _arg("--anim=")
	if anim != "":
		_fixed_anim = anim


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.90, 0.92, 0.95)
	add_child(dim)
	add_child(_label(Vector2(8, 2), "UI_QUALITY_TITLE"))
	var hint: Label = _label(Vector2(8, 344), "UI_QUALITY_HINT")
	hint.modulate = Color(0.7, 0.8, 0.85)
	add_child(hint)
	var scale: Label = _label(Vector2(8, 18), "UI_QUALITY_HYBRID")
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


func _stack(id: String, pos: Vector2, with_shadow: bool = true, occluder: bool = false) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	spr.setup(id, occluder, with_shadow, SQUASH)
	spr.position = pos
	_world.add_child(spr)
	if occluder:
		_occluders.append(spr)
	return spr


func _unit(id: String, pos: Vector2) -> CharacterSprite:
	var spr: CharacterSprite = CharacterSprite.new()
	spr.setup(id, true)
	spr.position = pos
	_world.add_child(spr)
	_units.append(spr)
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
	# Top row: 8 baked facings of the 2D soldier, plus a crate and a door for scale.
	var y: float = 82.0
	var x0: float = 28.0
	for i: int in 8:
		var u: CharacterSprite = _unit("soldier", Vector2(x0 + float(i) * 44.0, y))
		u.set_facing_yaw(float(i * 45))
		u.play("idle")
		u.playing = false
	_stack("crate_c", Vector2(400, y))
	_stack("door_c", Vector2(470, y), false)
	_stack("wall_c", Vector2(540, y), false)
	_light(Vector2(200, 40), Color(0.45, 0.9, 1.0), 0.55, 1.8)
	_light(Vector2(460, 50), Color(1.0, 0.85, 0.55), 0.28, 1.3)


func _build_diorama() -> void:
	var origin: Vector2 = Vector2(32, 168)
	var cols: int = 8
	var rows: int = 5
	var plate: Polygon2D = Polygon2D.new()
	plate.color = Color(18.0 / 255.0, 22.0 / 255.0, 28.0 / 255.0)
	plate.polygon = PackedVector2Array([
		origin,
		origin + Vector2(float(cols) * TILE, 0.0),
		origin + Vector2(float(cols) * TILE, float(rows) * TILE),
		origin + Vector2(0.0, float(rows) * TILE),
	])
	_world.add_child(plate)
	for y: int in rows:
		for x: int in cols:
			_stack("floor_c", origin + Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE), false)
	for rel: float in [16.0, 48.0, 80.0, 160.0, 192.0, 224.0, 240.0]:
		_stack("wall_c", origin + Vector2(rel, 8.0), false, true)
	_stack("door_c", origin + Vector2(120.0, 10.0), false, true)
	var west: StackSprite = _stack("wall_c", origin + Vector2(8.0, 2.5 * TILE), false, true)
	west.set_yaw(90.0)
	var east: StackSprite = _stack("wall_c", origin + Vector2(float(cols) * TILE - 8.0, 2.5 * TILE), false, true)
	east.set_yaw(90.0)
	# Mid-room bulkhead south of a patrol lane, so a unit behind it fades the wall.
	var cover: StackSprite = _stack("wall_c", origin + Vector2(3.7 * TILE, 2.62 * TILE), false, true)
	cover.set_yaw(0.0)
	_stack("crate_c", origin + Vector2(1.6 * TILE, 2.4 * TILE))
	var crate2: StackSprite = _stack("crate_c", origin + Vector2(6.3 * TILE, 3.6 * TILE))
	crate2.set_yaw(90.0)
	# Patrol: behind the cover wall (north, smaller Y) then in front of it (south).
	_waypoints = [
		origin + Vector2(2.2 * TILE, 2.38 * TILE),
		origin + Vector2(5.2 * TILE, 2.38 * TILE),
		origin + Vector2(5.2 * TILE, 4.15 * TILE),
		origin + Vector2(2.2 * TILE, 4.15 * TILE),
	]
	_walker = _unit("soldier", _waypoints[0])
	_walker.play("walk")
	_walker.fps = 8.0
	if _fixed_anim != "":
		_walker.play(_fixed_anim)
	if not _animate:
		_walker.playing = _fixed_anim == "walk"
		_place_walker_at_yaw()
	_light(origin + Vector2(120, 16), Color(0.35, 0.85, 0.95), 0.7, 2.0)
	_light(origin + Vector2(90, 90), Color(0.95, 0.8, 0.5), 0.25, 1.3)


func _place_walker_at_yaw() -> void:
	if _walker == null or _waypoints.size() < 2:
		return
	# Pick a point on the path that matches the requested facing if possible.
	_walker.set_facing_yaw(_unit_yaw)
	var dir: int = CharacterSprite.yaw_to_facing(_unit_yaw)
	if dir == 0 or dir == 4:
		# South or north: stand on the vertical legs of the path.
		_walker.position = _waypoints[1] if dir == 0 else _waypoints[0]
		_walker.position.x = (_waypoints[0].x + _waypoints[1].x) * 0.5
	else:
		_walker.position = _waypoints[0] if dir >= 5 else _waypoints[1]


func _advance_walker(delta: float) -> void:
	if _walker == null or _waypoints.size() < 2:
		return
	_walker.play("walk")
	_walker.playing = true
	var a: Vector2 = _waypoints[_wp_from]
	var b: Vector2 = _waypoints[(_wp_from + 1) % _waypoints.size()]
	var dist: float = a.distance_to(b)
	var step: float = WALK_SPEED * delta
	_seg_t += step / maxf(1.0, dist)
	if _seg_t >= 1.0:
		_seg_t = 0.0
		_wp_from = (_wp_from + 1) % _waypoints.size()
		a = _waypoints[_wp_from]
		b = _waypoints[(_wp_from + 1) % _waypoints.size()]
	var pos: Vector2 = a.lerp(b, _seg_t)
	var delta_p: Vector2 = b - a
	_walker.position = pos
	if absf(delta_p.x) + absf(delta_p.y) > 0.1:
		# atan2(x, -y): 0 when moving south (+Y), 90 when moving east (+X), matching stack yaw.
		_unit_yaw = fposmod(rad_to_deg(atan2(delta_p.x, -delta_p.y)), 360.0)
		_walker.set_facing_yaw(_unit_yaw)
	_apply_yaw_label()


func _apply_zoom() -> void:
	_world.scale = Vector2(_zoom, _zoom)
	if _zoom < 1.0:
		_world.position = Vector2(80, 20)


func _apply_facing() -> void:
	if _walker != null:
		_walker.set_facing_yaw(_unit_yaw)
		if not _animate:
			_place_walker_at_yaw()
			if _fixed_anim != "":
				_walker.play(_fixed_anim)
			else:
				_walker.play("idle")
			_walker.playing = _fixed_anim == "walk"
	_apply_yaw_label()


func _apply_yaw_label() -> void:
	if _yaw_label != null:
		_yaw_label.text = Localization.format(tr("UI_STACK_PROTO_YAW"), {"deg": str(int(_unit_yaw))})


func _update_occlusion() -> void:
	for wall: StackSprite in _occluders:
		var hide: bool = false
		for unit: CharacterSprite in _units:
			if StackSprite.occludes_target(wall, unit.position, unit.visual_rect()):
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
	_update_occlusion()
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("[quality3] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[quality3] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_walk(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[quality3] --screenshot-dir= is required with --walk-frames")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	_animate = true
	# Simulate a fixed timestep so the gif loops cleanly.
	var dt: float = 1.0 / 12.0
	for f: int in frames:
		_advance_walker(dt)
		_update_occlusion()
		for i: int in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("[quality3] walk needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[quality3] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
