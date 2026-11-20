extends Control
## 16px placeholder tile map for the CQB screen (M1-09). Draws cells, fog, units, the cursor and a move path.
## The screen owns all battle state; this node only paints and reports pointer cells.

const TILE: int = 16

const COL_WALL := Color("12121a")
const COL_FLOOR := Color("3d3d4c")
const COL_FLOOR_SEEN := Color("2a2a36")
const COL_DOOR_SHUT := Color("6a3e22")
const COL_DOOR_OPEN := Color("8a7450")
const COL_COVER := Color("2e4a32")
const COL_EXIT := Color("1e4a42")
const COL_UNSEEN := Color("050508")
const COL_PATH := Color(0.45, 0.7, 1.0, 0.4)
const COL_CURSOR := Color("ffe060")
const COL_PLAYER := Color("4a8aff")
const COL_ENEMY := Color("c04040")
const COL_TARGET := Color("d0a020")
const COL_DOWN := Color("606060")

var battle: CqbBattle
var cursor: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var seen: Dictionary = {}
var visible_now: Dictionary = {}
var font: Font
var icon_for: Callable  # func(u: CqbUnit) -> String


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func sync_size() -> void:
	if battle == null:
		return
	custom_minimum_size = Vector2(battle.grid.width * TILE, battle.grid.height * TILE)
	size = custom_minimum_size
	queue_redraw()


@warning_ignore("integer_division")
func cell_at(local: Vector2) -> Vector2i:
	return Vector2i(int(local.x) / TILE, int(local.y) / TILE)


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


func _draw() -> void:
	if battle == null:
		return
	var g: CqbGrid = battle.grid
	for y: int in g.height:
		for x: int in g.width:
			_draw_cell(Vector2i(x, y))
	for c: Vector2i in path:
		draw_rect(Rect2(c.x * TILE, c.y * TILE, TILE, TILE), COL_PATH)
	for u: CqbUnit in battle.units:
		if u.dead:
			continue
		if not seen.get(u.cell, false):
			continue
		_draw_unit(u)
	var cr: Rect2 = Rect2(cursor.x * TILE, cursor.y * TILE, TILE, TILE)
	draw_rect(cr, COL_CURSOR, false, 1.0)


func _draw_cell(c: Vector2i) -> void:
	var r: Rect2 = Rect2(c.x * TILE, c.y * TILE, TILE, TILE)
	if not seen.get(c, false):
		draw_rect(r, COL_UNSEEN)
		return
	var k: int = battle.grid.kind_at(c)
	var col: Color = COL_FLOOR
	match k:
		CqbGrid.Kind.WALL:
			col = COL_WALL
		CqbGrid.Kind.DOOR:
			col = COL_DOOR_OPEN if battle.grid.door_state(c) == CqbGrid.DoorState.OPEN else COL_DOOR_SHUT
		CqbGrid.Kind.COVER:
			col = COL_COVER
		CqbGrid.Kind.EXIT:
			col = COL_EXIT
		_:
			col = COL_FLOOR
	if not visible_now.get(c, false):
		col = col.lerp(COL_UNSEEN, 0.55) if k != CqbGrid.Kind.WALL else COL_WALL
		if k == CqbGrid.Kind.FLOOR:
			col = COL_FLOOR_SEEN
	draw_rect(r, col)


func _draw_unit(u: CqbUnit) -> void:
	var r: Rect2 = Rect2(u.cell.x * TILE + 1, u.cell.y * TILE + 1, TILE - 2, TILE - 2)
	var col: Color = COL_PLAYER
	if u.side == CqbUnit.Side.ENEMY:
		col = COL_TARGET if u.target else COL_ENEMY
	if u.downed or u.knocked_out or u.surrendered:
		col = col.lerp(COL_DOWN, 0.5)
	draw_rect(r, col)
	if font == null or not icon_for.is_valid():
		return
	var glyph: String = str(icon_for.call(u))
	var sz: Vector2 = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE)
	var pos: Vector2 = Vector2(u.cell.x * TILE + (TILE - sz.x) * 0.5, u.cell.y * TILE + TILE - 3)
	draw_string(font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE, Color.WHITE)
