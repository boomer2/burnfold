extends Control
## Loads every placeholder tile so M2-01 can be checked before the ship-combat screen exists.

const COLS: int = 8
const CELL: int = 32
const LABEL_H: int = 10


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ids: PackedStringArray = ArtCatalog.ids()
	var rows: int = int(ceili(float(ids.size()) / float(COLS)))
	custom_minimum_size = Vector2(COLS * CELL, rows * (CELL + LABEL_H) + 8)
	queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var ids: PackedStringArray = ArtCatalog.ids()
	for i: int in ids.size():
		var col: int = i % COLS
		var row: int = int(i / COLS)
		var pos: Vector2 = Vector2(col * CELL + 8, row * (CELL + LABEL_H) + 8)
		var tex: Texture2D = ArtCatalog.texture(ids[i])
		if tex != null:
			draw_texture_rect(tex, Rect2(pos, Vector2(ArtCatalog.TILE_SIZE, ArtCatalog.TILE_SIZE)), false)
		if font != null:
			draw_string(font, pos + Vector2(0, ArtCatalog.TILE_SIZE + 9), ids[i], HORIZONTAL_ALIGNMENT_LEFT, CELL - 4, 8, Color.WHITE)
