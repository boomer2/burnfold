extends Control
## A-09 playable CQB map: 32px stacked warship tiles and 8-dir character sheets.
## The screen owns battle state; this node paints and reports pointer cells.
## `--placeholder` (or `use_placeholder`) falls back to the 16px ArtCatalog path.
## ISO-5: by default the map is a 2:1 iso board (CqbIsoBoard); `--topdown` (or `iso = false`)
## keeps the A-09 top-down stacks. The placeholder path wins over both.

const TILE_16: int = 16
const COL_PATH := Color(0.45, 0.7, 1.0, 0.4)
const COL_CURSOR := Color("ffe060")

var battle: CqbBattle
var cursor: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var seen: Dictionary = {}
var visible_now: Dictionary = {}
var font: Font
var icon_for: Callable  # func(u: CqbUnit) -> String
var use_placeholder: bool = false
## ISO-5: iso board on/off. Changing it after the battle is bound rebuilds the view.
var iso: bool = true:
	set(v):
		if v == iso:
			return
		iso = v
		_teardown()
		if battle != null and is_inside_tree():
			sync_size()
## ISO-6: hull palette of the iso deck ("foe" = the boarded ship, "own"); `--cqb-hull=own`.
var hull: String = IsoCqbPainter.HULL_FOE:
	set(v):
		if v == hull:
			return
		hull = v
		if _iso_board != null:
			_iso_board.hull = v
			if battle != null:
				_iso_board.build(battle)
				_sync_iso()
## World-space cursor / path from A-04, parented under `_world`.
var cell_cursor: CqbCellCursor
var path_preview: CqbPathPreview

var _world: Node2D
var _viewport: SubViewport
var _fog: Node2D
var _lights: Node2D
var _floors: Dictionary = {}   # Vector2i -> StackSprite
var _walls: Dictionary = {}
var _props: Dictionary = {}
var _occluders: Array[StackSprite] = []
var _units: Dictionary = {}    # unit id -> CharacterSprite
var _markers: Dictionary = {}  # unit id -> CqbUnitMarker
var _bounces: Dictionary = {}
var _flashes: Dictionary = {}
var _built: bool = false
var _last_cells: Dictionary = {}  # id -> Vector2i
var _walk_left: Dictionary = {}   # id -> seconds of walk anim
var _selected_id: String = ""
var _iso_board: CqbIsoBoard


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	if _has_arg("--placeholder"):
		use_placeholder = true
	if _has_arg("--topdown"):
		iso = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cqb-hull="):
			hull = a.substr("--cqb-hull=".length())
	set_process(true)


func sync_size() -> void:
	if battle == null:
		return
	if is_iso():
		custom_minimum_size = Vector2.ZERO
		_ensure_iso()
		_iso_board.build(battle)
		_sync_iso()
		queue_redraw()
		return
	if use_placeholder:
		custom_minimum_size = Vector2(battle.grid.width * TILE_16, battle.grid.height * TILE_16)
		size = custom_minimum_size
	else:
		# Fills the 640×360 screen; the camera pans inside this control.
		custom_minimum_size = Vector2.ZERO
	if not use_placeholder:
		_ensure_world()
		_rebuild()
		_sync_units()
		_apply_camera()
	queue_redraw()


func sync_view() -> void:
	if use_placeholder:
		queue_redraw()
		return
	if is_iso():
		_ensure_iso()
		if not _iso_board.is_built():
			_iso_board.build(battle)
		_sync_iso()
		queue_redraw()
		return
	_ensure_world()
	if not _built:
		_rebuild()
	_sync_units()
	_apply_camera()
	_refresh_path()
	queue_redraw()


func set_selected(unit_id: String) -> void:
	_selected_id = unit_id
	if is_iso():
		return
	_refresh_markers()


## True when the ISO-5 board draws the map (not placeholder, not --topdown).
func is_iso() -> bool:
	return iso and not use_placeholder


func iso_board() -> CqbIsoBoard:
	return _iso_board


func _ensure_iso() -> void:
	if _iso_board != null:
		return
	_iso_board = CqbIsoBoard.new()
	_iso_board.font = font
	_iso_board.hull = hull
	add_child(_iso_board)


func _sync_iso() -> void:
	if _iso_board == null or battle == null:
		return
	_iso_board.font = font
	_iso_board.sync(seen, visible_now, cursor, path, _selected_id)
	_apply_iso_camera()


## ISO-6: the camera eases toward its target (`delta` > 0 from _process); other callers keep
## the current position, and settle() snaps.
func _apply_iso_camera(delta: float = -1.0) -> void:
	if _iso_board == null:
		return
	_iso_board.position = _iso_board.update_camera(iso_view(), delta)


func iso_view() -> Vector2:
	return size if size.x > 1.0 else Vector2(InGameArt.VIEW)


## Free whichever world is built so the other renderer can start clean.
func _teardown() -> void:
	if _iso_board != null:
		_iso_board.free()
		_iso_board = null
	var host: Node = get_node_or_null("ViewportHost")
	if host != null:
		host.free()
	_world = null
	_viewport = null
	_fog = null
	_lights = null
	cell_cursor = null
	path_preview = null
	_floors.clear()
	_walls.clear()
	_props.clear()
	_occluders.clear()
	_units.clear()
	_markers.clear()
	_bounces.clear()
	_flashes.clear()
	_last_cells.clear()
	_walk_left.clear()
	_built = false


## ISO-5: finish walks now (screenshots); the top-down path is left as it was.
func settle() -> void:
	if is_iso() and _iso_board != null:
		_iso_board.settle()
		_iso_board.position = _iso_board.snap_camera(iso_view()).round()


## Screen-relative cursor step: iso remaps arrow / stick directions, top-down keeps them.
func plan_step(from: Vector2i, d: Vector2i) -> Vector2i:
	if is_iso():
		return CqbIsoBoard.key_step(from, d)
	return d


## A cell's centre in this control's space (tooltips).
func cell_to_view(c: Vector2i) -> Vector2:
	if is_iso() and _iso_board != null:
		return _iso_board.position + Iso.cell_center(c, _iso_board.tw)
	var cc: Vector2 = InGameArt.cell_center(c)
	if _world != null:
		return _world.to_global(cc)
	return cc


func play_action(unit_id: String, action: Dictionary, res: Dictionary) -> void:
	if use_placeholder or not bool(res.get("ok", false)):
		return
	if is_iso():
		_ensure_iso()
		_iso_board.play_action(unit_id, action, res, path)
		return
	_ensure_world()
	var spr: CharacterSprite = _units.get(unit_id, null) as CharacterSprite
	if spr == null:
		_sync_units()
		spr = _units.get(unit_id, null) as CharacterSprite
	if spr == null:
		return
	var kind: String = str(action.get("kind", ""))
	var u: CqbUnit = battle.unit(unit_id)
	match kind:
		CqbAction.MOVE:
			var dest: Vector2i = u.cell if u != null else cursor
			var prev: Vector2i = _last_cells.get(unit_id, dest)
			var d: Vector2i = dest - prev
			var face: int = InGameArt.facing_from_delta(d)
			if face >= 0:
				spr.facing = face
			spr.play("walk", true)
			_walk_left[unit_id] = 0.12 * float(maxi(1, absi(d.x) + absi(d.y)))
			_last_cells[unit_id] = dest
			spr.position = InGameArt.cell_center(dest)
		CqbAction.SHOOT:
			var tid: String = str(action.get("target", ""))
			var t: CqbUnit = battle.unit(tid)
			if t != null and u != null:
				var face2: int = InGameArt.facing_from_delta(t.cell - u.cell)
				if face2 >= 0:
					spr.facing = face2
			spr.play("fire", true)
			var flash: MuzzleFlash = _flashes.get(unit_id, null) as MuzzleFlash
			if flash == null:
				flash = MuzzleFlash.new()
				_world.add_child(flash)
				_flashes[unit_id] = flash
			flash.position = spr.position + spr.muzzle_offset()
			flash.play_flash()
		CqbAction.RELOAD:
			spr.play("reload", true)
		_:
			pass
	_sync_units()


@warning_ignore("integer_division")
func cell_at(local: Vector2) -> Vector2i:
	if is_iso() and _iso_board != null:
		return _iso_board.cell_at(local - _iso_board.position)
	if use_placeholder or _world == null:
		return Vector2i(int(local.x) / TILE_16, int(local.y) / TILE_16)
	return InGameArt.cell_at(local, _world.position, InGameArt.TILE)


func _gui_input(event: InputEvent) -> void:
	if battle == null:
		return
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed):
		var c: Vector2i = cell_at((event as InputEventMouse).position)
		if battle.grid.in_bounds(c):
			if event is InputEventMouseMotion:
				cell_hovered.emit(c)
			elif (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				cell_clicked.emit(c)


signal cell_hovered(cell: Vector2i)
signal cell_clicked(cell: Vector2i)


func _process(delta: float) -> void:
	if is_iso():
		if battle != null:
			_apply_iso_camera(delta)
		return
	if use_placeholder or battle == null or _world == null:
		return
	var done: Array[String] = []
	for id: Variant in _walk_left.keys():
		var left: float = float(_walk_left[id]) - delta
		if left <= 0.0:
			done.append(str(id))
			var spr: CharacterSprite = _units.get(str(id), null) as CharacterSprite
			if spr != null and spr.anim == "walk":
				var u: CqbUnit = battle.unit(str(id))
				if u != null and (u.downed or u.knocked_out or u.surrendered):
					spr.play("downed")
				else:
					spr.play("idle")
		else:
			_walk_left[id] = left
	for id2: String in done:
		_walk_left.erase(id2)
	_update_occlusion()
	_apply_camera()
	_sync_fog()


func _draw() -> void:
	if battle == null:
		return
	if use_placeholder:
		_draw_placeholder()
		return
	# Stacks live in `_world`; this control only fills the void behind the map band.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.035, 0.045))


func _draw_placeholder() -> void:
	var g: CqbGrid = battle.grid
	for y: int in g.height:
		for x: int in g.width:
			_draw_placeholder_cell(Vector2i(x, y))
	for c: Vector2i in path:
		draw_rect(Rect2(c.x * TILE_16, c.y * TILE_16, TILE_16, TILE_16), COL_PATH)
	for u: CqbUnit in battle.units:
		if u.dead:
			continue
		if not seen.get(u.cell, false):
			continue
		_draw_placeholder_unit(u)
	var cr: Rect2 = Rect2(cursor.x * TILE_16, cursor.y * TILE_16, TILE_16, TILE_16)
	draw_rect(cr, COL_CURSOR, false, 1.0)


func _draw_placeholder_cell(c: Vector2i) -> void:
	var pos: Vector2 = Vector2(c.x * TILE_16, c.y * TILE_16)
	var seen_here: bool = bool(seen.get(c, false))
	var k: int = battle.grid.kind_at(c) if seen_here else CqbGrid.Kind.FLOOR
	var door_open: bool = seen_here and k == CqbGrid.Kind.DOOR and battle.grid.door_state(c) == CqbGrid.DoorState.OPEN
	var tex: Texture2D = ArtCatalog.texture(ArtCatalog.cell_id(k, door_open, seen_here))
	if tex != null:
		draw_texture(tex, pos)
	if seen_here and not visible_now.get(c, false) and k != CqbGrid.Kind.WALL:
		draw_rect(Rect2(pos, Vector2(TILE_16, TILE_16)), Color(0, 0, 0, 0.45))


func _draw_placeholder_unit(u: CqbUnit) -> void:
	var pos: Vector2 = Vector2(u.cell.x * TILE_16, u.cell.y * TILE_16)
	var down: bool = u.downed or u.knocked_out or u.surrendered
	var tex: Texture2D = ArtCatalog.texture(ArtCatalog.unit_id(u.side == CqbUnit.Side.ENEMY, u.target, down))
	if tex != null:
		draw_texture(tex, pos)
	if font == null or not icon_for.is_valid():
		return
	var glyph: String = str(icon_for.call(u))
	var sz: Vector2 = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE)
	var gpos: Vector2 = Vector2(u.cell.x * TILE_16 + (TILE_16 - sz.x) * 0.5, u.cell.y * TILE_16 + TILE_16 - 3)
	draw_string(font, gpos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE, Color.WHITE)


func _ensure_world() -> void:
	if _world != null:
		return
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	# PointLight2D only lights a Node2D canvas reliably. A SubViewport gives the
	# stacked deck its own 2D world so the A-03c lights actually reach the floor.
	var host: SubViewportContainer = SubViewportContainer.new()
	host.name = "ViewportHost"
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.offset_left = 0.0
	host.offset_top = 0.0
	host.offset_right = 0.0
	host.offset_bottom = 0.0
	host.stretch = true
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(host)
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.size = Vector2i(InGameArt.VIEW)
	host.add_child(_viewport)
	_world = Node2D.new()
	_world.y_sort_enabled = true
	_world.name = "World"
	_viewport.add_child(_world)
	_fog = Node2D.new()
	_fog.name = "Fog"
	_fog.z_index = 50
	_fog.y_sort_enabled = false
	_world.add_child(_fog)
	_fog.set_script(preload("res://game/scenes/cqb/cqb_map_fog.gd"))
	path_preview = CqbPathPreview.new()
	path_preview.cell_px = float(InGameArt.TILE)
	path_preview.origin = Vector2.ZERO
	path_preview.z_index = 60
	_world.add_child(path_preview)
	cell_cursor = CqbCellCursor.new()
	cell_cursor.cell_px = float(InGameArt.TILE)
	cell_cursor.z_index = 61
	_world.add_child(cell_cursor)
	_lights = Node2D.new()
	_lights.name = "Lights"
	_world.add_child(_lights)


func _rebuild() -> void:
	if battle == null:
		return
	_ensure_world()
	_clear_tiles()
	var g: CqbGrid = battle.grid
	var plate: Polygon2D = Polygon2D.new()
	plate.color = Color(0.10, 0.11, 0.13)
	plate.polygon = PackedVector2Array([
		Vector2.ZERO,
		Vector2(float(g.width * InGameArt.TILE), 0.0),
		Vector2(float(g.width * InGameArt.TILE), float(g.height * InGameArt.TILE)),
		Vector2(0.0, float(g.height * InGameArt.TILE)),
	])
	plate.z_index = -2
	_world.add_child(plate)
	_floors["__plate__"] = plate
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			var k: int = g.kind_at(c)
			var pos: Vector2 = InGameArt.cell_center(c)
			if k != CqbGrid.Kind.WALL:
				var fid: String = InGameArt.floor_id(c, k == CqbGrid.Kind.EXIT)
				var floor: StackSprite = _stack(fid, pos, false, false)
				if fid != "floor_hazard":
					floor.set_yaw(InGameArt.floor_yaw(c))
				floor.z_index = -1
				_floors[c] = floor
			if k == CqbGrid.Kind.WALL:
				var piece: Dictionary = InGameArt.wall_piece(InGameArt.wall_bits(g, c))
				var wall: StackSprite = _stack(str(piece["id"]), pos, false, true)
				wall.set_yaw(float(piece["yaw"]))
				_walls[c] = wall
			elif k == CqbGrid.Kind.DOOR:
				var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN
				var door: StackSprite = _stack(InGameArt.door_sheet(open, true), pos, false, true)
				door.set_yaw(InGameArt.door_yaw(g, c))
				_walls[c] = door
			elif k == CqbGrid.Kind.COVER:
				var cov: StackSprite = _stack(InGameArt.cover_id(c), pos, true, false)
				_props[c] = cov
	_place_cqb_room_props()
	_build_lights()
	_built = true
	_sync_fog()
	_refresh_path()


func _place_cqb_room_props() -> void:
	if battle == null or _world == null:
		return
	var g: CqbGrid = battle.grid
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			if g.kind_at(c) != CqbGrid.Kind.FLOOR:
				continue
			var rid: String = g.room_of(c)
			var pid: String = InGameArt.prop_for_cqb_room(rid)
			if pid.is_empty():
				continue
			sums[rid] = sums.get(rid, Vector2.ZERO) + Vector2(c)
			counts[rid] = int(counts.get(rid, 0)) + 1
	for rid2: Variant in sums.keys():
		var n: int = int(counts[rid2])
		if n <= 0:
			continue
		var pid2: String = InGameArt.prop_for_cqb_room(str(rid2))
		var avg: Vector2 = (sums[rid2] as Vector2) / float(n)
		# Sit the machine on the south side of the room so the crew can still walk the rest.
		var cell: Vector2i = Vector2i(int(avg.x + 0.5), int(avg.y + 1.0))
		if g.kind_at(cell) != CqbGrid.Kind.FLOOR:
			cell = Vector2i(int(avg.x + 0.5), int(avg.y + 0.5))
		var prop: StackSprite = _stack(pid2, InGameArt.cell_center(cell), true, false)
		prop.z_index = 1


func _clear_tiles() -> void:

	_occluders.clear()
	for d: Dictionary in [_floors, _walls, _props]:
		for k: Variant in d.keys():
			var n: Node = d[k] as Node
			if n != null and is_instance_valid(n):
				n.queue_free()
		d.clear()
	if _lights != null:
		for child: Node in _lights.get_children():
			child.queue_free()
	_built = false


func _stack(id: String, pos: Vector2, with_shadow: bool, occluder: bool) -> StackSprite:
	var spr: StackSprite = StackSprite.new()
	var squash: float = StackSprite.DEFAULT_SQUASH
	var meta: Dictionary = StackSprite.sheet_meta(id)
	if meta.has("squash"):
		squash = float(meta["squash"])
	spr.setup(id, occluder, with_shadow, squash)
	spr.position = pos
	_world.add_child(spr)
	if occluder:
		_occluders.append(spr)
	return spr


func _build_lights() -> void:
	# One red pool per room plus a cold fill, same recipe as A-03c (visual only).
	if battle == null:
		return
	var anchors: Array[Vector2] = []
	# M1 three rooms: airlock / crew deck / bridge — centres of the walkable bands.
	var w: int = battle.grid.width
	var h: int = battle.grid.height
	anchors.append(InGameArt.cell_center(Vector2i(maxi(1, w / 6), h / 2)))
	anchors.append(InGameArt.cell_center(Vector2i(w / 2, h / 2)))
	anchors.append(InGameArt.cell_center(Vector2i(w - maxi(2, w / 6), h / 2)))
	# Cool wash first so deck plates read at 640×360, then the A-03c red pools.
	for i: int in anchors.size():
		_point_light(anchors[i], Color(0.78, 0.86, 1.0), 0.7, 2.8, 1.0)
		_point_light(anchors[i], Color(1.0, 0.16, 0.12), 0.75 if i == 1 else 0.6, 1.9, InGameArt.RED_ON_UNITS)
	_point_light(InGameArt.cell_center(Vector2i(w / 2, 2)), Color(0.75, 0.85, 0.95), 0.45, 2.0, 1.0)


func _point_light(pos: Vector2, col: Color, energy: float, tex_scale: float, unit_factor: float) -> void:
	var tex: Texture2D = load("res://art/stack/light_falloff.png") as Texture2D
	var light: PointLight2D = PointLight2D.new()
	light.texture = tex
	light.position = pos
	light.color = col
	light.energy = energy
	light.texture_scale = tex_scale
	light.range_item_cull_mask = 1 if unit_factor < 1.0 else (1 | InGameArt.UNIT_LIGHT_LAYER)
	_lights.add_child(light)
	if unit_factor < 1.0 and unit_factor > 0.0:
		var rim: PointLight2D = PointLight2D.new()
		rim.texture = tex
		rim.position = pos
		rim.color = col
		rim.energy = energy * unit_factor
		rim.texture_scale = tex_scale
		rim.range_item_cull_mask = InGameArt.UNIT_LIGHT_LAYER
		_lights.add_child(rim)


func _sync_units() -> void:
	if battle == null or use_placeholder:
		return
	_ensure_world()
	if not _built:
		_rebuild()
	var live: Dictionary = {}
	for u: CqbUnit in battle.units:
		if u.dead:
			if _units.has(u.id):
				_free_unit(u.id)
			continue
		live[u.id] = true
		var spr: CharacterSprite = _units.get(u.id, null) as CharacterSprite
		if spr == null:
			spr = _spawn_unit(u)
		var dest: Vector2 = InGameArt.cell_center(u.cell)
		if not _walk_left.has(u.id):
			spr.position = dest
		_last_cells[u.id] = u.cell
		var seen_here: bool = bool(seen.get(u.cell, false))
		spr.visible = seen_here
		var down: bool = u.downed or u.knocked_out or u.surrendered
		if down and spr.anim != "downed":
			spr.play("downed", true)
			var bounce: PointLight2D = _bounces.get(u.id, null) as PointLight2D
			if bounce != null:
				bounce.visible = false
		elif not down and spr.anim == "downed":
			spr.play("idle")
			var bounce2: PointLight2D = _bounces.get(u.id, null) as PointLight2D
			if bounce2 != null:
				bounce2.visible = true
		var mk: CqbUnitMarker = _markers.get(u.id, null) as CqbUnitMarker
		if mk != null:
			mk.visible = seen_here
			var kind: int = CqbUnitMarker.Kind.CREW
			if u.side == CqbUnit.Side.ENEMY:
				kind = CqbUnitMarker.Kind.HOSTILE
			if u.target:
				kind = CqbUnitMarker.Kind.TARGET
			mk.setup(kind, u.id == _selected_id)
			mk.position = Vector2.ZERO
	var gone: Array[String] = []
	for id: Variant in _units.keys():
		if not live.has(str(id)):
			gone.append(str(id))
	for id2: String in gone:
		_free_unit(id2)
	_refresh_doors()
	_refresh_path()
	_refresh_markers()


func _spawn_unit(u: CqbUnit) -> CharacterSprite:
	var spr: CharacterSprite = CharacterSprite.new()
	spr.setup(InGameArt.sheet_for_unit(u), true)
	spr.light_mask = InGameArt.UNIT_LIGHT_LAYER
	spr.position = InGameArt.cell_center(u.cell)
	# Initial facing: crew look east into the map, enemies look west toward the airlock.
	if u.side == CqbUnit.Side.ENEMY:
		spr.set_facing_yaw(270.0)
	else:
		spr.set_facing_yaw(90.0)
	if u.downed or u.knocked_out or u.surrendered:
		spr.play("downed")
	else:
		spr.play("idle")
	_world.add_child(spr)
	_units[u.id] = spr
	var mk: CqbUnitMarker = CqbUnitMarker.new()
	var kind: int = CqbUnitMarker.Kind.HOSTILE if u.side == CqbUnit.Side.ENEMY else CqbUnitMarker.Kind.CREW
	mk.setup(kind, u.id == _selected_id)
	spr.add_child(mk)
	_markers[u.id] = mk
	if not (u.downed or u.knocked_out or u.surrendered):
		var bounce: PointLight2D = PointLight2D.new()
		bounce.texture = load("res://art/stack/light_falloff.png") as Texture2D
		bounce.color = Color(1.0, 0.18, 0.13)
		bounce.energy = 0.4
		bounce.texture_scale = 0.4
		bounce.position = Vector2(0.0, 2.0)
		bounce.range_item_cull_mask = InGameArt.UNIT_LIGHT_LAYER
		bounce.name = "FloorBounce"
		spr.add_child(bounce)
		_bounces[u.id] = bounce
	_last_cells[u.id] = u.cell
	return spr


func _free_unit(id: String) -> void:
	var spr: CharacterSprite = _units.get(id, null) as CharacterSprite
	if spr != null and is_instance_valid(spr):
		spr.queue_free()
	_units.erase(id)
	_markers.erase(id)
	_bounces.erase(id)
	var flash: Node = _flashes.get(id, null) as Node
	if flash != null and is_instance_valid(flash):
		flash.queue_free()
	_flashes.erase(id)
	_walk_left.erase(id)
	_last_cells.erase(id)


func _refresh_doors() -> void:
	if battle == null:
		return
	var g: CqbGrid = battle.grid
	for c: Variant in _walls.keys():
		if typeof(c) != TYPE_VECTOR2I:
			continue
		var cell: Vector2i = c
		if g.kind_at(cell) != CqbGrid.Kind.DOOR:
			continue
		var open: bool = g.door_state(cell) == CqbGrid.DoorState.OPEN
		var want: String = InGameArt.door_sheet(open, true)
		var spr: StackSprite = _walls[cell] as StackSprite
		if spr != null and spr.sheet_id != want:
			var pos: Vector2 = spr.position
			var yaw: float = spr.yaw_deg
			var was_occ: bool = spr in _occluders
			if was_occ:
				_occluders.erase(spr)
			spr.queue_free()
			var nxt: StackSprite = _stack(want, pos, false, true)
			nxt.set_yaw(yaw)
			_walls[cell] = nxt


func _refresh_path() -> void:
	if path_preview == null:
		return
	var from: Vector2i = Vector2i.ZERO
	if _selected_id != "" and battle != null:
		var u: CqbUnit = battle.unit(_selected_id)
		if u != null:
			from = u.cell
	var per: int = 2
	var ap: int = 0
	if battle != null and _selected_id != "":
		var u2: CqbUnit = battle.unit(_selected_id)
		if u2 != null:
			per = battle.cells_per_ap(u2)
			ap = u2.ap
	path_preview.set_path(from, path, per, ap)
	if cell_cursor != null:
		cell_cursor.position = InGameArt.cell_center(cursor)
		var mode: int = CqbCellCursor.Mode.MOVE
		if battle != null:
			var foe: CqbUnit = null
			for u3: CqbUnit in battle.units:
				if u3.side == CqbUnit.Side.ENEMY and not u3.dead and u3.cell == cursor:
					foe = u3
					break
			if foe != null:
				mode = CqbCellCursor.Mode.ATTACK
			elif battle.grid.kind_at(cursor) == CqbGrid.Kind.DOOR:
				mode = CqbCellCursor.Mode.INTERACT
		cell_cursor.set_mode(mode)


func _refresh_markers() -> void:
	for id: Variant in _markers.keys():
		var mk: CqbUnitMarker = _markers[id] as CqbUnitMarker
		var u: CqbUnit = battle.unit(str(id)) if battle != null else null
		if mk == null or u == null:
			continue
		var kind: int = CqbUnitMarker.Kind.CREW
		if u.side == CqbUnit.Side.ENEMY:
			kind = CqbUnitMarker.Kind.TARGET if u.target else CqbUnitMarker.Kind.HOSTILE
		mk.setup(kind, str(id) == _selected_id)


func _sync_fog() -> void:
	if _fog == null or battle == null:
		return
	if _fog.has_method("set_state"):
		_fog.call("set_state", battle.grid, seen, visible_now, InGameArt.TILE)
	for c: Variant in _floors.keys():
		if typeof(c) != TYPE_VECTOR2I:
			continue
		var spr: CanvasItem = _floors[c] as CanvasItem
		if spr != null:
			spr.visible = bool(seen.get(c, false)) or battle.grid.kind_at(c) != CqbGrid.Kind.WALL
			# Unseen floors stay hidden so the layout isn't leaked.
			spr.visible = bool(seen.get(c, false))
	for c2: Variant in _walls.keys():
		if typeof(c2) != TYPE_VECTOR2I:
			continue
		var w: CanvasItem = _walls[c2] as CanvasItem
		if w != null:
			w.visible = bool(seen.get(c2, false))
	for c3: Variant in _props.keys():
		if typeof(c3) != TYPE_VECTOR2I:
			continue
		var p: CanvasItem = _props[c3] as CanvasItem
		if p != null:
			p.visible = bool(seen.get(c3, false))


func _update_occlusion() -> void:
	for wall: StackSprite in _occluders:
		if wall == null or not is_instance_valid(wall) or not wall.visible:
			continue
		var fade: bool = false
		for id: Variant in _units.keys():
			var unit: CharacterSprite = _units[id] as CharacterSprite
			if unit == null or not unit.visible:
				continue
			if StackSprite.occludes_target(wall, unit.position, unit.visual_rect()):
				fade = true
				break
		wall.set_faded(fade)


func _apply_camera() -> void:
	if _world == null or battle == null:
		return
	if _viewport != null:
		var vs: Vector2i = Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
		if vs.x <= 1 or vs.y <= 1:
			vs = Vector2i(InGameArt.VIEW)
		if _viewport.size != vs:
			_viewport.size = vs
	var map_px: Vector2 = Vector2(battle.grid.width * InGameArt.TILE, battle.grid.height * InGameArt.TILE)
	var focus: Vector2 = InGameArt.cell_center(cursor)
	if _selected_id != "" and _units.has(_selected_id):
		var spr: CharacterSprite = _units[_selected_id] as CharacterSprite
		if spr != null:
			# Bias toward the cursor but keep the selected unit on screen.
			focus = (spr.position + InGameArt.cell_center(cursor)) * 0.5
	var cam: Vector2 = InGameArt.camera_origin(focus, map_px, size if size.x > 1.0 else Vector2(InGameArt.VIEW))
	_world.position = InGameArt.world_offset(cam)


func _has_arg(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false
