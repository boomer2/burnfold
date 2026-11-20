extends Control
## Art-02 CQB tileset diorama: tall walls, 8-dir soldier, occlusion fade.
## Not wired into the main game.
##   godot --path . res://game/scenes/art/a02.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --unit-yaw=N  --zoom=1|0.5  --anim=idle|walk|aim
##   --walk-frames=N --screenshot-dir=/abs/dir

const TILE: int = 32
const DEFAULT_SQUASH: float = 0.5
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
	add_child(_label(Vector2(8, 2), "UI_A02_TITLE"))
	var hint: Label = _label(Vector2(8, 344), "UI_A02_HINT")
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


func _squash_for(id: String) -> float:
	var meta: Dictionary = StackSprite.sheet_meta(id)
	if meta.has("squash"):
		return float(meta["squash"])
	return DEFAULT_SQUASH


func _stack(id: String, pos: Vector2, with_shadow: bool = true, occluder: bool = false) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	spr.setup(id, occluder, with_shadow, _squash_for(id))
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
	var y: float = 82.0
	var x0: float = 24.0
	for i: int in 8:
		var u: CharacterSprite = _unit("soldier", Vector2(x0 + float(i) * 40.0, y))
		u.set_facing_yaw(float(i * 45))
		u.play("idle")
		u.playing = false
	_stack("cover_crate", Vector2(360, y))
	_stack("cover_barrier", Vector2(400, y))
	_stack("cover_high", Vector2(440, y), true, true)
	_stack("wall_end", Vector2(480, y), false, true)
	_stack("door_closed", Vector2(545, y), false, true)
	_light(Vector2(200, 40), Color(0.45, 0.9, 1.0), 0.55, 1.8)
	_light(Vector2(530, 50), Color(0.4, 0.95, 1.0), 0.35, 1.2)


func _build_diorama() -> void:
	var origin: Vector2 = Vector2(24, 160)
	var cols: int = 10
	var rows: int = 6
	var plate: Polygon2D = Polygon2D.new()
	plate.color = Color(18.0 / 255.0, 22.0 / 255.0, 28.0 / 255.0)
	plate.polygon = PackedVector2Array([
		origin,
		origin + Vector2(float(cols) * TILE, 0.0),
		origin + Vector2(float(cols) * TILE, float(rows) * TILE),
		origin + Vector2(0.0, float(rows) * TILE),
	])
	_world.add_child(plate)
	var floors: PackedStringArray = ["floor_base", "floor_wear", "floor_hazard"]
	for y: int in rows:
		for x: int in cols:
			var id: String = floors[(x + y * 3) % 3]
			_stack(id, origin + Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE), false)
	# North wall: end + straights + closed door (2 cells) + straights + open door + end.
	# Door footprints are 64x16, centred on a 2-cell span.
	_stack("wall_end", origin + Vector2(8.0, 8.0), false, true)
	_stack("wall_straight", origin + Vector2(32.0, 8.0), false, true)
	_stack("door_closed", origin + Vector2(96.0, 8.0), false, true)
	_stack("wall_straight", origin + Vector2(160.0, 8.0), false, true)
	_stack("door_open", origin + Vector2(224.0, 8.0), false, true)
	_stack("wall_straight", origin + Vector2(288.0, 8.0), false, true)
	var ne_end: StackSprite = _stack("wall_end", origin + Vector2(float(cols) * TILE - 8.0, 8.0), false, true)
	ne_end.set_yaw(180.0)
	# West and east walls, yaw 90 so the 32x16 slab runs north-south.
	for i: int in range(1, rows):
		var west: StackSprite = _stack("wall_straight", origin + Vector2(8.0, (float(i) + 0.5) * TILE), false, true)
		west.set_yaw(90.0)
		var east: StackSprite = _stack("wall_straight", origin + Vector2(float(cols) * TILE - 8.0, (float(i) + 0.5) * TILE), false, true)
		east.set_yaw(90.0)
	# South-east T and a corner, to show autotile pieces in situ.
	_stack("wall_t", origin + Vector2(7.0 * TILE, 5.2 * TILE), false, true)
	_stack("wall_corner", origin + Vector2(9.0 * TILE, 5.2 * TILE), false, true)
	# Mid-room bulkhead: tall enough that a soldier just north of it is fully covered.
	var cover: StackSprite = _stack("wall_straight", origin + Vector2(4.0 * TILE, 3.15 * TILE), false, true)
	cover.set_yaw(0.0)
	_stack("cover_crate", origin + Vector2(1.6 * TILE, 2.5 * TILE))
	_stack("cover_barrier", origin + Vector2(6.5 * TILE, 2.6 * TILE))
	var locker: StackSprite = _stack("cover_high", origin + Vector2(7.6 * TILE, 3.7 * TILE), true, true)
	locker.set_yaw(0.0)
	_stack("cover_crate", origin + Vector2(2.4 * TILE, 4.6 * TILE))
	# Patrol: behind the mid wall (smaller Y) then in front (greater Y), so fade is obvious.
	_waypoints = [
		origin + Vector2(2.4 * TILE, 2.55 * TILE),
		origin + Vector2(5.6 * TILE, 2.55 * TILE),
		origin + Vector2(5.6 * TILE, 4.35 * TILE),
		origin + Vector2(2.4 * TILE, 4.35 * TILE),
	]
	_walker = _unit("soldier", _waypoints[0])
	_walker.play("walk")
	_walker.fps = 8.0
	if _fixed_anim != "":
		_walker.play(_fixed_anim)
	if not _animate:
		_walker.playing = _fixed_anim == "walk"
		_place_walker_at_yaw()
	_light(origin + Vector2(96, 16), Color(0.35, 0.85, 0.95), 0.75, 2.0)
	_light(origin + Vector2(224, 16), Color(0.35, 0.85, 0.95), 0.55, 1.6)
	_light(origin + Vector2(4.0 * TILE, 3.0 * TILE), Color(0.95, 0.8, 0.5), 0.28, 1.4)


func _place_walker_at_yaw() -> void:
	if _walker == null or _waypoints.size() < 2:
		return
	_walker.set_facing_yaw(_unit_yaw)
	var dir: int = CharacterSprite.yaw_to_facing(_unit_yaw)
	# For screenshots of occlusion, park the south-facing walker BEHIND the mid wall.
	if dir == 0:
		_walker.position = Vector2((_waypoints[0].x + _waypoints[1].x) * 0.5, _waypoints[0].y)
	elif dir == 4:
		_walker.position = Vector2((_waypoints[2].x + _waypoints[3].x) * 0.5, _waypoints[2].y)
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
		_unit_yaw = fposmod(rad_to_deg(atan2(delta_p.x, -delta_p.y)), 360.0)
		_walker.set_facing_yaw(_unit_yaw)
	_apply_yaw_label()


func _apply_zoom() -> void:
	_world.scale = Vector2(_zoom, _zoom)
	if _zoom < 1.0:
		_world.position = Vector2(40, 10)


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
		push_error("[a02] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[a02] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_walk(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[a02] --screenshot-dir= is required with --walk-frames")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	_animate = true
	var dt: float = 1.0 / 12.0
	for f: int in frames:
		_advance_walker(dt)
		_update_occlusion()
		for i: int in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("[a02] walk needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[a02] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
