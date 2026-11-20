extends Control
## Art-03 diorama: soldiers firing across cover, one reloading, one downed.
##   godot --path . res://game/scenes/art/a03.tscn -- --screenshot=/abs/path.png
##   --screenshot-scale=N  --zoom=1|0.5  --cycle-frames=N --screenshot-dir=/abs/dir
##   --light=battle|work  (A-03c: battle = red battle-stations pools over the troopers, default)

const TILE: int = 32
const DEFAULT_SQUASH: float = 0.5

var _world: Node2D
var _occluders: Array[StackSprite] = []
var _units: Array[CharacterSprite] = []
var _flashes: Array[MuzzleFlash] = []
var _firers: Array[CharacterSprite] = []
var _reloader: CharacterSprite
var _downed: CharacterSprite
var _hidden: CharacterSprite
var _walker: CharacterSprite
var _distress: PointLight2D
var _ring: Line2D
var _time: float = 0.0
var _aim_hold: Dictionary = {}  # unit instance_id -> remaining aim-hold seconds


func _ready() -> void:
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.z_index = 1
	add_child(_world)
	_build_ui()
	_build_diorama()
	_apply_zoom(_arg("--zoom=").to_float())
	_update_occlusion()
	var shot: String = _arg("--screenshot=")
	var cycle: int = _arg("--cycle-frames=").to_int()
	if cycle > 0 or shot != "":
		_freeze_auto()
	if cycle > 0:
		await _write_cycle(_arg("--screenshot-dir="), cycle, maxi(1, _arg("--screenshot-scale=").to_int()))
		return
	if shot != "":
		# Nudge far enough that the first muzzle flash and a fire frame are visible.
		await _advance(0.02)
		await _take_screenshot(shot, maxi(1, _arg("--screenshot-scale=").to_int()))


func _process(delta: float) -> void:
	_tick_cycles(delta)
	_pulse(delta)
	_update_occlusion()


func _pulse(delta: float) -> void:
	## Distress lamp: 2 Hz pulse between dim and bright (A-03b rule).
	_time += delta
	if _distress == null:
		return
	var s: float = 0.5 + 0.5 * sin(_time * TAU * 2.0)
	_distress.energy = 0.35 + 0.9 * s
	_ring.default_color = Color(1.0, 0.25, 0.2, 0.35 + 0.6 * s)


func _tick_cycles(delta: float) -> void:
	var keys: Array = _aim_hold.keys()
	for id: Variant in keys:
		_aim_hold[id] = float(_aim_hold[id]) - delta
		if float(_aim_hold[id]) <= 0.0:
			_aim_hold.erase(id)
			for u: CharacterSprite in _firers:
				if u.get_instance_id() == int(id):
					_start_fire(u)
					break


func _start_fire(unit: CharacterSprite) -> void:
	unit.play("fire", true)
	_flash_for(unit).play_flash()


func _on_unit_finished(anim_name: String, unit: CharacterSprite) -> void:
	if anim_name == "fire":
		unit.play("aim")
		_aim_hold[unit.get_instance_id()] = 0.22
	elif anim_name == "reload":
		unit.play("reload", true)
	elif anim_name == "kneel":
		unit.play("downed")
	elif anim_name == "flinch":
		unit.play("kneel")


func _freeze_auto() -> void:
	set_process(false)
	for unit: CharacterSprite in _units:
		unit.playing = false
		unit.set_process(false)
	for fx: MuzzleFlash in _flashes:
		fx.set_process(false)


func _step(dt: float) -> void:
	_tick_cycles(dt)
	_pulse(dt)
	for unit: CharacterSprite in _units:
		unit.playing = true
		unit._process(dt)
		unit.playing = false
	for fx: MuzzleFlash in _flashes:
		fx._process(dt)
	for i: int in mini(_firers.size(), _flashes.size()):
		_flashes[i].position = _firers[i].position + _firers[i].muzzle_offset()
	_update_occlusion()


func _flash_for(unit: CharacterSprite) -> MuzzleFlash:
	var i: int = _firers.find(unit)
	if i < 0 or i >= _flashes.size():
		# Fallback: first flash.
		return _flashes[0]
	return _flashes[i]


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(7.0 / 255.0, 8.0 / 255.0, 12.0 / 255.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var dim: CanvasModulate = CanvasModulate.new()
	dim.color = Color(0.90, 0.92, 0.95)
	add_child(dim)
	add_child(_label(Vector2(8, 2), "UI_A03_TITLE"))
	var hint: Label = _label(Vector2(8, 344), "UI_A03_HINT")
	hint.modulate = Color(0.7, 0.8, 0.85)
	add_child(hint)
	var scale: Label = _label(Vector2(8, 18), "UI_QUALITY_HYBRID")
	scale.modulate = Color(0.3, 0.85, 0.9)
	add_child(scale)


func _label(pos: Vector2, key: String) -> Label:
	var lab: Label = Label.new()
	lab.position = pos
	lab.text = tr(key)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


static func _cell_hash(x: int, y: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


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
	spr.light_mask = UNIT_LIGHT_LAYER
	spr.position = pos
	spr.anim_finished.connect(_on_unit_finished.bind(spr))
	_world.add_child(spr)
	_units.append(spr)
	return spr


func _make_flash() -> MuzzleFlash:
	var fx: MuzzleFlash = MuzzleFlash.new()
	_world.add_child(fx)
	_flashes.append(fx)
	return fx


## Light layers (A-03c): stacks/floor use light_mask 1, troopers use UNIT_LIGHT_LAYER.
## Red battle-stations pools hit the troopers at RED_ON_UNITS of their energy, so a
## white hardsuit picks up a red rim instead of turning flesh-pink.
const UNIT_LIGHT_LAYER: int = 2
const RED_ON_UNITS: float = 0.3


func _light(pos: Vector2, col: Color, energy: float, scale: float, unit_factor: float = 1.0) -> void:
	var tex: Texture2D = load("res://art/stack/light_falloff.png") as Texture2D
	var light: PointLight2D = PointLight2D.new()
	light.texture = tex
	light.position = pos
	light.color = col
	light.energy = energy
	light.texture_scale = scale
	light.range_item_cull_mask = 1 if unit_factor < 1.0 else (1 | UNIT_LIGHT_LAYER)
	_world.add_child(light)
	if unit_factor < 1.0 and unit_factor > 0.0:
		var rim: PointLight2D = PointLight2D.new()
		rim.texture = tex
		rim.position = pos
		rim.color = col
		rim.energy = energy * unit_factor
		rim.texture_scale = scale
		rim.range_item_cull_mask = UNIT_LIGHT_LAYER
		_world.add_child(rim)


## A-03d: a small red light parented to each standing trooper, at the feet, units-only
## (cull mask UNIT_LIGHT_LAYER). It reddens boots and shins, not the torso, so the suit
## stays cool white while the soldier reads as standing in the red pool.
const FLOOR_BOUNCE_ENERGY: float = 0.4
const FLOOR_BOUNCE_SCALE: float = 0.4


func _floor_bounce(unit: CharacterSprite) -> PointLight2D:
	var light: PointLight2D = PointLight2D.new()
	light.texture = load("res://art/stack/light_falloff.png") as Texture2D
	light.color = Color(1.0, 0.18, 0.13)
	light.energy = FLOOR_BOUNCE_ENERGY
	light.texture_scale = FLOOR_BOUNCE_SCALE
	light.position = Vector2(0.0, 2.0)
	light.range_item_cull_mask = UNIT_LIGHT_LAYER
	light.name = "FloorBounce"
	unit.add_child(light)
	return light


func _build_diorama() -> void:
	var origin: Vector2 = Vector2(48, 120)
	var cols: int = 14
	var rows: int = 7
	var plate: Polygon2D = Polygon2D.new()
	plate.color = Color(0.05, 0.055, 0.07)
	plate.polygon = PackedVector2Array([
		origin,
		origin + Vector2(float(cols) * TILE, 0.0),
		origin + Vector2(float(cols) * TILE, float(rows) * TILE),
		origin + Vector2(0.0, float(rows) * TILE),
	])
	plate.z_index = -2
	_world.add_child(plate)
	for y: int in rows:
		for x: int in cols:
			# A-03c: hashed variant + quarter-turn so the deck stops reading as a checker.
			var h: int = _cell_hash(x, y)
			var id: String = "floor_base"
			if h % 5 == 0:
				id = "floor_wear"
			elif h % 5 == 1 or h % 5 == 2:
				id = "floor_plate"
			if y == 3 and (x == 4 or x == 9):
				id = "floor_hazard"
			var tile: StackSprite = _stack(id, origin + Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE), false)
			if id != "floor_hazard":
				tile.set_yaw(float((h / 5) % 4) * 90.0)
	# North wall: an east-west run (yaw 0) with a wheel-lock hatch, then side walls (yaw 90).
	# A-03b seam fix: A-03 had these yaws swapped, so the north run showed 14 edge-on
	# segments that read as a row of pillars.
	for i: int in cols:
		if i == 6 or i == 7:
			continue
		var n: StackSprite = _stack("wall_straight", origin + Vector2((float(i) + 0.5) * TILE, 8.0), false, true)
		n.set_yaw(0.0)
	var hatch: StackSprite = _stack("door_closed", origin + Vector2(7.0 * TILE, 8.0), false, true)
	hatch.set_yaw(0.0)
	for i: int in range(1, rows):
		var west: StackSprite = _stack("wall_straight", origin + Vector2(8.0, (float(i) + 0.5) * TILE), false, true)
		west.set_yaw(90.0)
		var east: StackSprite = _stack("wall_straight", origin + Vector2(float(cols) * TILE - 8.0, (float(i) + 0.5) * TILE), false, true)
		east.set_yaw(90.0)
	# CRT consoles against the north wall.
	_stack("console_crt", origin + Vector2(2.0 * TILE, 1.0 * TILE))
	_stack("console_crt", origin + Vector2(3.1 * TILE, 1.0 * TILE))
	_stack("console_crt", origin + Vector2(11.0 * TILE, 1.0 * TILE))
	# Mid-room cover the two firers shoot across.
	_stack("cover_crate", origin + Vector2(5.2 * TILE, 3.2 * TILE))
	_stack("cover_barrier", origin + Vector2(8.6 * TILE, 3.15 * TILE))
	_stack("cover_crate", origin + Vector2(7.0 * TILE, 3.35 * TILE))
	var locker: StackSprite = _stack("cover_high", origin + Vector2(11.2 * TILE, 4.1 * TILE), true, true)
	locker.set_yaw(0.0)
	# A short mid wall used to demo occlusion on the hidden soldier.
	var mid: StackSprite = _stack("wall_straight", origin + Vector2(3.6 * TILE, 5.55 * TILE), false, true)
	mid.set_yaw(0.0)

	var firer_a: CharacterSprite = _unit("soldier", origin + Vector2(4.2 * TILE, 3.85 * TILE))
	firer_a.set_facing_yaw(90.0)  # E
	var firer_b: CharacterSprite = _unit("soldier", origin + Vector2(10.0 * TILE, 3.85 * TILE))
	firer_b.set_facing_yaw(270.0)  # W
	_firers = [firer_a, firer_b]
	var flash_a: MuzzleFlash = _make_flash()
	var flash_b: MuzzleFlash = _make_flash()
	flash_a.position = firer_a.position + firer_a.muzzle_offset()
	flash_b.position = firer_b.position + firer_b.muzzle_offset()

	_reloader = _unit("soldier", origin + Vector2(6.4 * TILE, 5.15 * TILE))
	_reloader.set_facing_yaw(90.0)
	_reloader.play("reload", true)

	_downed = _unit("soldier", origin + Vector2(8.8 * TILE, 5.35 * TILE))
	_downed.set_facing_yaw(90.0)
	_downed.play("downed", true)

	# Parks just north of the mid wall so the wall covers the body.
	_hidden = _unit("soldier", origin + Vector2(3.6 * TILE, 4.85 * TILE))
	_hidden.set_facing_yaw(0.0)
	_hidden.play("aim")

	# Extra actors so every action is on screen: a walker and an idle sentry.
	_walker = _unit("soldier", origin + Vector2(12.2 * TILE, 5.6 * TILE))
	_walker.set_facing_yaw(0.0)
	_walker.play("walk", true)
	var sentry: CharacterSprite = _unit("soldier", origin + Vector2(1.6 * TILE, 3.4 * TILE))
	sentry.set_facing_yaw(135.0)
	sentry.play("idle")

	# Battle-stations lighting: red pools, green CRT glow, one cold work light.
	# A-03c: --light=battle (default) adds a red pool right over the firers and reloader
	# so the suit is always checked under red; --light=work swaps it for a cold light.
	if _arg("--light=") == "work":
		_light(origin + Vector2(7.0 * TILE, 4.0 * TILE), Color(0.8, 0.88, 1.0), 0.55, 2.4)
	else:
		_light(origin + Vector2(6.0 * TILE, 4.2 * TILE), Color(1.0, 0.16, 0.12), 1.0, 2.4, RED_ON_UNITS)
		_light(origin + Vector2(10.0 * TILE, 4.0 * TILE), Color(1.0, 0.16, 0.12), 0.9, 1.6, RED_ON_UNITS)
	_light(origin + Vector2(2.0 * TILE, 2.0 * TILE), Color(1.0, 0.16, 0.12), 1.1, 1.8, RED_ON_UNITS)
	_light(origin + Vector2(12.0 * TILE, 2.4 * TILE), Color(1.0, 0.16, 0.12), 1.0, 1.7, RED_ON_UNITS)
	_light(origin + Vector2(7.0 * TILE, 5.6 * TILE), Color(1.0, 0.2, 0.14), 0.7, 2.0, RED_ON_UNITS)
	_light(origin + Vector2(2.6 * TILE, 1.3 * TILE), Color(0.35, 1.0, 0.35), 0.45, 0.6)
	# A-03d: red floor bounce on the boots so standing troopers sit in the red-lit floor.
	if _arg("--light=") != "work":
		for u: CharacterSprite in _units:
			if u != _downed:
				_floor_bounce(u)
	_light(origin + Vector2(11.0 * TILE, 1.3 * TILE), Color(0.35, 1.0, 0.35), 0.40, 0.5)
	_light(origin + Vector2(7.0 * TILE, 3.0 * TILE), Color(0.75, 0.85, 0.95), 0.30, 1.3)

	# Downed readability: pulsing red distress light + ground ring under the downed trooper.
	_distress = PointLight2D.new()
	_distress.texture = load("res://art/stack/light_falloff.png") as Texture2D
	_distress.color = Color(1.0, 0.2, 0.15)
	_distress.texture_scale = 0.45
	_distress.position = _downed.position + Vector2(0.0, -6.0)
	_world.add_child(_distress)
	_ring = Line2D.new()
	_ring.width = 1.0
	_ring.default_color = Color(1.0, 0.25, 0.2, 0.9)
	_ring.closed = true
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in 20:
		var a: float = float(k) * TAU / 20.0
		pts.append(Vector2(cos(a) * 20.0, sin(a) * 9.0))
	_ring.points = pts
	_ring.position = _downed.position + Vector2(0.0, -6.0)
	_ring.z_index = 0
	_world.add_child(_ring)
	_pulse(0.0)

	_start_fire(firer_a)
	_start_fire(firer_b)
	# Keep flash nodes parented under world, positions already set; refresh after kick.
	flash_a.position = firer_a.position + firer_a.muzzle_offset()
	flash_b.position = firer_b.position + firer_b.muzzle_offset()


func _apply_zoom(z: float) -> void:
	## 0.5 = tactical overview. Keeps the room centred on the 640x360 screen.
	if z <= 0.0 or is_equal_approx(z, 1.0):
		return
	var center: Vector2 = Vector2(48.0 + 7.0 * TILE, 120.0 + 3.5 * TILE)
	_world.scale = Vector2(z, z)
	_world.position = Vector2(320.0, 196.0) - center * z


func _update_occlusion() -> void:
	for wall: StackSprite in _occluders:
		var fade: bool = false
		for unit: CharacterSprite in _units:
			if StackSprite.occludes_target(wall, unit.position, unit.visual_rect()):
				fade = true
				break
		wall.set_faded(fade)


func _arg(prefix: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _advance(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		var step: float = minf(left, 1.0 / 60.0)
		_step(step)
		await get_tree().process_frame
		left -= step
	await RenderingServer.frame_post_draw


func _take_screenshot(path: String, scale: int) -> void:
	_update_occlusion()
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if _arg("--window-shot") != "":
		# Whole OS window as the player sees it (letterbox + integer stretch), e.g. Steam Deck
		# 1280x800 with --resolution 1280x800. Needs a real X display (xvfb is fine).
		var scr: Image = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
		if scr != null and not scr.is_empty():
			var wp: Vector2i = DisplayServer.window_get_position()
			var ws: Vector2i = DisplayServer.window_get_size()
			img = scr.get_region(Rect2i(wp, ws))
			scale = 1
			print("[a03] window-shot %dx%d at %s, root final scale %s" % [ws.x, ws.y, wp, get_tree().root.get_final_transform().get_scale()])
	if img == null or img.is_empty():
		push_error("[a03] screenshot needs a display (try xvfb-run)")
		get_tree().quit(1)
		return
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var err: Error = img.save_png(path)
	print("[a03] screenshot %s -> %s (%dx%d)" % [error_string(err), path, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


func _write_cycle(dest: String, frames: int, scale: int) -> void:
	if dest == "":
		push_error("[a03] --screenshot-dir= is required with --cycle-frames")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	var dt: float = 1.0 / 12.0
	for f: int in frames:
		if f > 0:
			_step(dt)
		for i: int in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			push_error("[a03] cycle needs a display (try xvfb-run)")
			get_tree().quit(1)
			return
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		var path: String = dest.path_join("frame_%02d.png" % f)
		var err: Error = img.save_png(path)
		print("[a03] frame %s -> %s" % [error_string(err), path])
		if err != OK:
			get_tree().quit(1)
			return
	get_tree().quit(0)
