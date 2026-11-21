extends Node2D
## Fog overlay for the A-09 CQB map: unseen cells are ink, seen-but-not-visible cells dim.

var _grid_w: int = 0
var _grid_h: int = 0
var _seen: Dictionary = {}
var _visible: Dictionary = {}
var _tile: int = 32


func set_state(grid: CqbGrid, seen: Dictionary, visible_now: Dictionary, tile: int) -> void:
	_grid_w = grid.width
	_grid_h = grid.height
	_seen = seen
	_visible = visible_now
	_tile = tile
	queue_redraw()


func _draw() -> void:
	if _grid_w <= 0:
		return
	for y: int in _grid_h:
		for x: int in _grid_w:
			var c: Vector2i = Vector2i(x, y)
			var r: Rect2 = Rect2(Vector2(c) * float(_tile), Vector2(_tile, _tile))
			if not bool(_seen.get(c, false)):
				draw_rect(r, Color(0.02, 0.02, 0.03, 0.92))
			elif not bool(_visible.get(c, false)):
				draw_rect(r, Color(0.0, 0.0, 0.0, 0.45))
