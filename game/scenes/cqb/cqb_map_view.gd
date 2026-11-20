extends Control
## 16px placeholder tile map for the CQB screen (M1-09, art from M2-01). Draws cells, fog, units, the cursor and a move path.
## The screen owns all battle state; this node only paints and reports pointer cells.

const TILE: int = 16

const COL_PATH := Color(0.45, 0.7, 1.0, 0.4)
const COL_CURSOR := Color("ffe060")

var battle: CqbBattle
var cursor: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var seen: Dictionary = {}
var visible_now: Dictionary = {}
var font: Font
var icon_for: Callable  # func(u: CqbUnit) -> String


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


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
	var pos: Vector2 = Vector2(c.x * TILE, c.y * TILE)
	var seen_here: bool = bool(seen.get(c, false))
	var k: int = battle.grid.kind_at(c) if seen_here else CqbGrid.Kind.FLOOR
	var door_open: bool = seen_here and k == CqbGrid.Kind.DOOR and battle.grid.door_state(c) == CqbGrid.DoorState.OPEN
	var tex: Texture2D = ArtCatalog.texture(ArtCatalog.cell_id(k, door_open, seen_here))
	if tex != null:
		draw_texture(tex, pos)
	if seen_here and not visible_now.get(c, false) and k != CqbGrid.Kind.WALL:
		draw_rect(Rect2(pos, Vector2(TILE, TILE)), Color(0, 0, 0, 0.45))


func _draw_unit(u: CqbUnit) -> void:
	var pos: Vector2 = Vector2(u.cell.x * TILE, u.cell.y * TILE)
	var down: bool = u.downed or u.knocked_out or u.surrendered
	var tex: Texture2D = ArtCatalog.texture(ArtCatalog.unit_id(u.side == CqbUnit.Side.ENEMY, u.target, down))
	if tex != null:
		draw_texture(tex, pos)
	if font == null or not icon_for.is_valid():
		return
	var glyph: String = str(icon_for.call(u))
	var sz: Vector2 = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE)
	var gpos: Vector2 = Vector2(u.cell.x * TILE + (TILE - sz.x) * 0.5, u.cell.y * TILE + TILE - 3)
	draw_string(font, gpos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFonts.SIZE, Color.WHITE)
