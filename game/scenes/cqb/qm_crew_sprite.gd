class_name QmCrewSprite
extends Sprite2D
## Art-QM-1/6: one CQB unit on the top-down board. Frames come from QmCrewPainter; position is
## the feet (cell centre) and the board y-sorts by it. Walks are eased cell by cell (visual only).

const WALK_SEC: float = 0.16

var look: Dictionary = {}
var dir8: int = 0
## "idle", "dead" or "kneel" (QmCrewPainter.POSES).
var pose: String = "idle"
var walk_sec: float = WALK_SEC
var target_pos: Vector2 = Vector2.ZERO
## Roster number on a plate over the head (0 = none).
var tag: int = 0
var tag_selected: bool = false
var shown_image: Image
var _from: Vector2 = Vector2.ZERO
var _t: float = 1.0
var _placed: bool = false
var _shown: String = ""


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func go_to(pos: Vector2) -> void:
	if not _placed:
		snap_to(pos)
		return
	if pos.is_equal_approx(target_pos):
		return
	_from = position
	target_pos = pos
	_t = 0.0


func snap_to(pos: Vector2) -> void:
	position = pos
	target_pos = pos
	_from = pos
	_t = 1.0
	_placed = true


func is_walking() -> bool:
	return _t < 1.0


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if _t < 1.0:
		_t = minf(1.0, _t + delta / maxf(0.01, walk_sec))
		var mv: Vector2 = target_pos - _from
		if mv.length() > 0.5 and pose != "dead":
			dir8 = QmCrewPainter.dir_of(mv)
		position = _from.lerp(target_pos, _t).round()
	refresh()


func refresh() -> void:
	var key: String = "%s|%d|%s" % [str(look), dir8, pose]
	if key == _shown:
		return
	_shown = key
	var fr: Dictionary = QmCrewPainter.frame(look, dir8, pose)
	shown_image = fr["image"]
	texture = ImageTexture.create_from_image(shown_image)
	offset = -Vector2(fr["anchor"])
	queue_redraw()


## Opaque pixels of the frame in the parent's space (picking).
func body_rect() -> Rect2:
	if shown_image == null:
		return Rect2(position - Vector2(4, 12), Vector2(8, 13))
	var used: Rect2i = shown_image.get_used_rect()
	return Rect2(position + offset + Vector2(used.position), Vector2(used.size))


func covers(p: Vector2) -> bool:
	if shown_image == null or not visible:
		return false
	var li: Vector2i = Vector2i((p - position - offset).floor())
	if li.x < 0 or li.y < 0 or li.x >= shown_image.get_width() or li.y >= shown_image.get_height():
		return false
	return shown_image.get_pixelv(li).a > 0.5


func _draw() -> void:
	if tag <= 0:
		return
	var head: float = offset.y + float(shown_image.get_used_rect().position.y) if shown_image != null else -14.0
	IsoHudStyle.draw_tag(self, Vector2(-3.0, head - 10.0), tag, IsoHudStyle.tag_color(tag - 1), pose == "dead")
