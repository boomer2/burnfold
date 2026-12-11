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
## Retro pack role (captain, raider, ...). Empty keeps the procedural figure.
var retro_role: String = ""
## Seconds left on the fire pose (visual only).
var retro_fire: float = 0.0
var shown_image: Image
var _from: Vector2 = Vector2.ZERO
var _t: float = 1.0
var _placed: bool = false
var _shown: String = ""
var _walk_clk: float = 0.0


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
	if retro_fire > 0.0:
		retro_fire = maxf(0.0, retro_fire - delta)
	if _t < 1.0:
		_t = minf(1.0, _t + delta / maxf(0.01, walk_sec))
		var mv: Vector2 = target_pos - _from
		if mv.length() > 0.5 and pose != "dead":
			dir8 = QmCrewPainter.dir_of(mv)
		position = _from.lerp(target_pos, _t).round()
		_walk_clk += delta
	refresh()


func refresh() -> void:
	if retro_role != "":
		var act: String = _retro_act()
		var flip: bool = RetroArt.facing_left(dir8)
		var key_r: String = "r:%s|%s|%s|%s" % [retro_role, act, flip, pose]
		if key_r == _shown:
			return
		var img: Image = RetroArt.actor_image(retro_role, act, flip)
		if img != null:
			_shown = key_r
			shown_image = img
			texture = ImageTexture.create_from_image(img)
			var anchor: Vector2 = RetroArt.actor_anchor(retro_role, act, flip)
			if pose == "kneel":
				anchor.y -= 6.0
			elif pose == "dead":
				anchor.y -= 12.0
			offset = -anchor
			self_modulate = Color(0.45, 0.42, 0.4) if pose == "dead" else Color.WHITE
			queue_redraw()
			return
	var key: String = "%s|%d|%s" % [str(look), dir8, pose]
	if key == _shown:
		return
	_shown = key
	var fr: Dictionary = QmCrewPainter.frame(look, dir8, pose)
	shown_image = fr["image"]
	texture = ImageTexture.create_from_image(shown_image)
	offset = -Vector2(fr["anchor"])
	queue_redraw()


func _retro_act() -> String:
	if retro_fire > 0.0 and pose != "dead":
		return "fire"
	if is_walking() and pose == "idle":
		return "walk1" if int(_walk_clk / 0.14) % 2 == 0 else "walk2"
	return "idle"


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
	if shown_image.get_pixelv(li).a <= 0.5:
		return false
	# The head may stand in the cell above. A wide gun must not steal the cell beside it.
	return QmTilePainter.cell_at(p).x == QmTilePainter.cell_at(position).x


func _draw() -> void:
	if tag <= 0:
		return
	var head: float = offset.y + float(shown_image.get_used_rect().position.y) if shown_image != null else -14.0
	IsoHudStyle.draw_tag(self, Vector2(-3.0, head - 10.0), tag, IsoHudStyle.tag_color(tag - 1), pose == "dead")
