extends Control
## Playable CQB map (ISO-5/6): a 2:1 iso board (CqbIsoBoard) with an eased camera.
## The screen owns battle state; this node paints and reports pointer cells.
## `--placeholder` (or `use_placeholder`) falls back to the 16px ArtCatalog path.
## ISO-7 removed the A-09 top-down stack view (`--topdown`).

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
var _selected_id: String = ""
var _iso_board: CqbIsoBoard


func _ready() -> void:
	Iso.itb = false  # Art-ITB-15: CQB always runs the 2:1 projection
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	if _has_arg("--placeholder"):
		use_placeholder = true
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
	custom_minimum_size = Vector2(battle.grid.width * TILE_16, battle.grid.height * TILE_16)
	size = custom_minimum_size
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


func set_selected(unit_id: String) -> void:
	_selected_id = unit_id


## True when the iso board draws the map (everything but `--placeholder`).
func is_iso() -> bool:
	return not use_placeholder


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
	return size if size.x > 1.0 else Vector2(640, 360)


## Free the iso board (placeholder toggles in tests rebuild it on the next sync).
func _teardown() -> void:
	if _iso_board != null:
		_iso_board.free()
		_iso_board = null


## ISO-5: finish walks now and snap the camera (screenshots).
func settle() -> void:
	if is_iso() and _iso_board != null:
		_iso_board.settle()
		_iso_board.position = _iso_board.snap_camera(iso_view()).round()


## Screen-relative cursor step: iso remaps arrow / stick directions, placeholder keeps them.
func plan_step(from: Vector2i, d: Vector2i) -> Vector2i:
	if is_iso():
		return CqbIsoBoard.key_step(from, d)
	return d


## A cell's centre in this control's space (tooltips).
func cell_to_view(c: Vector2i) -> Vector2:
	if is_iso() and _iso_board != null:
		return _iso_board.position + Iso.cell_center(c, _iso_board.tw)
	return (Vector2(c) + Vector2(0.5, 0.5)) * float(TILE_16)


func play_action(unit_id: String, action: Dictionary, res: Dictionary) -> void:
	if use_placeholder or not bool(res.get("ok", false)):
		return
	_ensure_iso()
	_iso_board.play_action(unit_id, action, res, path)


@warning_ignore("integer_division")
func cell_at(local: Vector2) -> Vector2i:
	if is_iso() and _iso_board != null:
		return _iso_board.cell_at(local - _iso_board.position)
	return Vector2i(int(local.x) / TILE_16, int(local.y) / TILE_16)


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
	if is_iso() and battle != null:
		_apply_iso_camera(delta)


func _draw() -> void:
	if battle == null:
		return
	if use_placeholder:
		_draw_placeholder()
		return
	# The iso board is a child node; this control only fills the void behind it.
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


func _has_arg(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false
