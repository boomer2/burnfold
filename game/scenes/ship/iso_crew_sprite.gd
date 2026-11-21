class_name IsoCrewSprite
extends Sprite2D
## ISO-3: one crew member on an iso ship board. Frames come from IsoCrewPainter at the board's
## own tile width (scale stays 1). Position is the feet; the parent world y-sorts by it.
## Moves between rooms are eased on screen (visual only; the sim moves crew room to room).

const WALK_SEC: float = 0.45
const FPS: Dictionary = {"idle": 2.0, "walk": 8.0, "work": 4.0, "dead": 1.0}

var is_enemy: bool = false
var tw: int = 28
var dir8: int = 1
var anim: String = "idle"
var target_pos: Vector2 = Vector2.ZERO
var _from: Vector2 = Vector2.ZERO
var _t: float = 1.0
var _clock: float = 0.0
var _shown: String = ""
var _placed: bool = false

static var _tex: Dictionary = {}


func _init() -> void:
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Place (first call) or walk (later calls) to `pos`; `rest_dir` / `rest_anim` apply on arrival.
func go_to(pos: Vector2) -> void:
	if not _placed:
		position = pos
		target_pos = pos
		_placed = true
		return
	if pos.is_equal_approx(target_pos):
		return
	_from = position
	target_pos = pos
	_t = 0.0


func is_walking() -> bool:
	return _t < 1.0


func _process(delta: float) -> void:
	step(delta)


## Advance the walk and the animation clock (tests call this directly).
func step(delta: float) -> void:
	_clock += delta
	if _t < 1.0:
		_t = minf(1.0, _t + delta / WALK_SEC)
		position = _from.lerp(target_pos, _t).round()
	refresh()


## Current animation and facing: walking overrides the resting pose and faces the move.
func current() -> Dictionary:
	if is_walking() and anim != "dead":
		var mv: Vector2 = target_pos - _from
		var d: int = dir8
		if mv.length() > 0.5:
			d = IsoShipPainter.dir8(Iso.screen_dir_to_plan(mv.normalized()))
		return {"anim": "walk", "dir": d}
	return {"anim": anim, "dir": dir8}


func refresh() -> void:
	var c: Dictionary = current()
	var a: String = str(c["anim"])
	var n: int = int(IsoCrewPainter.ANIMS.get(a, 1))
	var f: int = int(_clock * float(FPS.get(a, 2.0))) % n
	var key: String = "%d|%d|%d|%s|%d" % [int(is_enemy), tw, int(c["dir"]), a, f]
	if key == _shown:
		return
	_shown = key
	if not _tex.has(key):
		var fr: Dictionary = IsoCrewPainter.frame(is_enemy, tw, int(c["dir"]), a, f)
		_tex[key] = {"tex": ImageTexture.create_from_image(fr["image"]), "anchor": fr["anchor"]}
	var t: Dictionary = _tex[key]
	texture = t["tex"]
	offset = -Vector2(t["anchor"])


## Body rect in the parent's space (for picking).
func body_rect() -> Rect2:
	var r: Rect2 = IsoCrewPainter.body_rect(tw)
	if anim == "dead":
		# ISO-3b: a fallen body lies flat, so it only covers a low, wide strip.
		r = Rect2(-float(tw) * 0.5, -float(tw) * 0.4, float(tw), float(tw) * 0.4 + 2.0)
	return Rect2(position + r.position, r.size)
