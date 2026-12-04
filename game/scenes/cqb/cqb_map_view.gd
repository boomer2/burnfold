class_name CqbMapView
extends Control
## Playable CQB map. Art-QM-1 (Dec 5): the default board is the top-down CqbTopBoard (16px
## tiles, 3/4 figures); the ISO-5/6 2:1 iso board (CqbIsoBoard) stays behind the dev flag
## `--cqb-iso` (or `force_iso`, used by the iso tests). Both ease their camera.
## The screen owns battle state; this node paints and reports pointer cells.
## `--placeholder` (or `use_placeholder`) falls back to the 16px ArtCatalog path.

## Dev / test switch back to the old 2:1 iso board (read when a board is first made).
static var force_iso: bool = false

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
var _top_board: CqbTopBoard
var _use_iso: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	if _has_arg("--placeholder"):
		use_placeholder = true
	_use_iso = force_iso or _has_arg("--cqb-iso")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cqb-hull="):
			hull = a.substr("--cqb-hull=".length())
	set_process(true)


func sync_size() -> void:
	if battle == null:
		return
	if has_board():
		custom_minimum_size = Vector2.ZERO
		_ensure_iso()
		board().build(battle)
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
	if has_board():
		_ensure_iso()
		if not board().is_built():
			board().build(battle)
		_sync_iso()
	queue_redraw()


func set_selected(unit_id: String) -> void:
	_selected_id = unit_id


## True when a board (top-down or iso) draws the map: everything but `--placeholder`. The
## ISO-6 HUD goes with any board.
func has_board() -> bool:
	return not use_placeholder


## True when the old 2:1 iso board draws the map (`--cqb-iso` / `force_iso`).
func is_iso() -> bool:
	return not use_placeholder and (_use_iso or force_iso)


## True when the Art-QM-1 top-down board draws the map (the default).
func is_top() -> bool:
	return has_board() and not is_iso()


func iso_board() -> CqbIsoBoard:
	return _iso_board if is_iso() else null


func top_board() -> CqbTopBoard:
	return _top_board if is_top() else null


## The board in use (CqbTopBoard or CqbIsoBoard; same public surface), null for placeholder.
func board() -> Node2D:
	if not has_board():
		return null
	return _iso_board if is_iso() else _top_board


## Make the board in use (name kept from ISO-5).
func _ensure_iso() -> void:
	if is_iso():
		if _iso_board != null:
			return
		_iso_board = CqbIsoBoard.new()
		_iso_board.font = font
		_iso_board.hull = hull
		add_child(_iso_board)
		return
	if _top_board != null:
		return
	_top_board = CqbTopBoard.new()
	_top_board.font = font
	_top_board.hull = hull
	add_child(_top_board)


func _sync_iso() -> void:
	var bd: Node2D = board()
	if bd == null or battle == null:
		return
	bd.font = font
	bd.sync(seen, visible_now, cursor, path, _selected_id)
	_apply_iso_camera()


## ISO-6: the camera eases toward its target (`delta` > 0 from _process); other callers keep
## the current position, and settle() snaps.
func _apply_iso_camera(delta: float = -1.0) -> void:
	var bd: Node2D = board()
	if bd == null:
		return
	bd.position = bd.update_camera(iso_view(), delta)


func iso_view() -> Vector2:
	return size if size.x > 1.0 else Vector2(640, 360)


## Free the iso board (placeholder toggles in tests rebuild it on the next sync).
func _teardown() -> void:
	if _iso_board != null:
		_iso_board.free()
		_iso_board = null
	if _top_board != null:
		_top_board.free()
		_top_board = null


## ISO-5: finish walks now and snap the camera (screenshots).
func settle() -> void:
	var bd: Node2D = board()
	if bd != null:
		bd.settle()
		bd.position = (bd.snap_camera(iso_view()) as Vector2).round()


## Screen-relative cursor step: iso remaps arrow / stick directions; top-down and the
## placeholder keep them.
func plan_step(from: Vector2i, d: Vector2i) -> Vector2i:
	if is_iso():
		return CqbIsoBoard.key_step(from, d)
	return d


## A cell's centre in this control's space (tooltips).
func cell_to_view(c: Vector2i) -> Vector2:
	if is_iso() and _iso_board != null:
		return _iso_board.position + Iso.cell_center(c, _iso_board.tw)
	if is_top() and _top_board != null:
		return _top_board.position + CqbTopBoard.cell_center(c)
	return (Vector2(c) + Vector2(0.5, 0.5)) * float(TILE_16)


func play_action(unit_id: String, action: Dictionary, res: Dictionary) -> void:
	if use_placeholder or not bool(res.get("ok", false)):
		return
	_ensure_iso()
	board().play_action(unit_id, action, res, path)


@warning_ignore("integer_division")
func cell_at(local: Vector2) -> Vector2i:
	var bd: Node2D = board()
	if bd != null:
		return bd.cell_at(local - bd.position)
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
	if has_board() and battle != null:
		_apply_iso_camera(delta)


func _draw() -> void:
	if battle == null:
		return
	if use_placeholder:
		_draw_placeholder()
		return
	# The board is a child node; this control only fills the void behind it.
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
