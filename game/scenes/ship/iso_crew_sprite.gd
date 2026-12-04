class_name IsoCrewSprite
extends Sprite2D
## ISO-3: one crew member on an iso ship board. Frames come from IsoCrewPainter at the board's
## own tile width (scale stays 1). Position is the feet; the parent world y-sorts by it.
## Moves between rooms are eased on screen (visual only; the sim moves crew room to room).

const WALK_SEC: float = 0.45
const FPS: Dictionary = {"idle": 2.0, "walk": 8.0, "work": 4.0, "dead": 1.0, "reload": 4.0, "kneel": 1.0, "bound": 1.0}

var is_enemy: bool = false
## ISO-5: palette variant ("" or "turgan"); see IsoCrewPainter.VARIANTS.
var variant: String = ""
## ISO-5: seconds per walk segment (CQB walks cell by cell, a little faster than room moves).
var walk_sec: float = WALK_SEC
var tw: int = 28
var dir8: int = 1
var anim: String = "idle"
var target_pos: Vector2 = Vector2.ZERO
## ISO-4b: roster number shown on a small plate over the helmet (0 = none, e.g. enemies).
var tag: int = 0:
	set(v):
		if v != tag:
			tag = v
			_redraw_tag()
var tag_selected: bool = false:
	set(v):
		if v != tag_selected:
			tag_selected = v
			_redraw_tag()
## ISO-8: z layer for the plate. 0 = drawn with the body (CQB). Above 0 = drawn by a child
## layer at that z (the ship board uses 6: over other rooms' machines and the badge layer).
var tag_z: int = 0:
	set(v):
		if v == tag_z:
			return
		tag_z = v
		if v > 0 and _tag_layer == null:
			_tag_layer = _TagLayer.new()
			_tag_layer.name = "Tag"
			_tag_layer.spr = self
			add_child(_tag_layer)
			# SH-CREW: the ship board also gets a selection ring under the feet.
			_ring_layer = _RingLayer.new()
			_ring_layer.name = "Ring"
			_ring_layer.spr = self
			_ring_layer.show_behind_parent = true
			add_child(_ring_layer)
		if _tag_layer != null:
			_tag_layer.visible = v > 0
			_tag_layer.z_index = v
		_redraw_tag()
var _tag_layer: _TagLayer = null
var _ring_layer: _RingLayer = null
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


## ISO-5: end any walk and stand at `pos` now (screenshots, tests).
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


## Advance the walk and the animation clock (tests call this directly).
func step(delta: float) -> void:
	_clock += delta
	if _t < 1.0:
		_t = minf(1.0, _t + delta / maxf(0.01, walk_sec))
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
	var key: String = "%d|%d|%d|%s|%d|%s" % [int(is_enemy), tw, int(c["dir"]), a, f, variant]
	if key == _shown:
		return
	_shown = key
	if _tag_layer != null:
		_tag_layer.queue_redraw()
	if not _tex.has(key):
		var fr: Dictionary = IsoCrewPainter.frame(is_enemy, tw, int(c["dir"]), a, f, variant)
		_tex[key] = {"tex": ImageTexture.create_from_image(fr["image"]), "anchor": fr["anchor"], "image": fr["image"]}
	var t: Dictionary = _tex[key]
	texture = t["tex"]
	offset = -Vector2(t["anchor"])
	shown_image = t["image"]


## ISO-8: the frame image on screen now (cached, shared), for pixel tests such as the CQB
## board's hidden-overlay check.
var shown_image: Image


## Is `p` (parent space) on an opaque pixel of the frame shown now?
func covers(p: Vector2) -> bool:
	if shown_image == null or not visible:
		return false
	var li: Vector2i = Vector2i((p - position - offset).floor())
	if li.x < 0 or li.y < 0 or li.x >= shown_image.get_width() or li.y >= shown_image.get_height():
		return false
	return shown_image.get_pixelv(li).a > 0.5


## Body rect in the parent's space (for picking).
func body_rect() -> Rect2:
	var r: Rect2 = IsoCrewPainter.body_rect_v(tw, variant)
	if anim == "dead":
		# ISO-3b: a fallen body lies flat, so it only covers a low, wide strip.
		r = Rect2(-float(tw) * 0.5, -float(tw) * 0.4, float(tw), float(tw) * 0.4 + 2.0)
	elif anim == "kneel" or anim == "bound":
		# ISO-6: kneeling is about a sixth lower.
		var cut: float = floorf(r.size.y * 0.16)
		r = Rect2(r.position + Vector2(0, cut), r.size - Vector2(0, cut))
	return Rect2(position + r.position, r.size)


## Top-left of the number plate in local space (feet at the origin).
func tag_pos() -> Vector2:
	var lift: float = float(IsoCrewPainter.body_h_v(tw, variant)) if anim != "dead" else float(tw) * 0.4
	if anim == "kneel" or anim == "bound":
		lift = floorf(lift * 0.84)
	return Vector2(-3.0, -lift - 11.0)


func _draw() -> void:
	if tag_z <= 0:
		draw_tag_on(self)


func _redraw_tag() -> void:
	queue_redraw()
	if _tag_layer != null:
		_tag_layer.queue_redraw()
	if _ring_layer != null:
		_ring_layer.queue_redraw()


## Pixel points of the selection ring (2:1 ellipse round the feet), in local space.
func ring_points() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not tag_selected or anim == "dead":
		return out
	var rx: float = maxf(5.0, floorf(float(tw) * (0.26 if IsoCrewPainter.is_work_suit(variant) else 0.34)))
	var ry: float = maxf(3.0, floorf(rx * 0.5))
	var seen: Dictionary = {}
	for i: int in 96:
		var a: float = TAU * float(i) / 96.0
		var p: Vector2i = Vector2i(roundi(cos(a) * rx), roundi(sin(a) * ry))
		if not seen.has(p):
			seen[p] = true
			out.append(p)
	return out


## The roster plate (and the selected chevron) drawn on `ci`, in this sprite's local space.
func draw_tag_on(ci: CanvasItem) -> void:
	if tag <= 0:
		return
	var at: Vector2 = tag_pos()
	IsoHudStyle.draw_tag(ci, at, tag, IsoHudStyle.tag_color(tag - 1), anim == "dead")
	if tag_selected:
		# Selected in the roster: a cyan chevron over the plate.
		var c: Color = CqbHudStyle.CYAN
		ci.draw_rect(Rect2(at + Vector2(0, -4), Vector2(7, 1)), CqbHudStyle.INK)
		ci.draw_rect(Rect2(at + Vector2(1, -3), Vector2(5, 1)), c)
		ci.draw_rect(Rect2(at + Vector2(2, -2), Vector2(3, 1)), c)
		ci.draw_rect(Rect2(at + Vector2(3, -1), Vector2(1, 1)), c)


class _RingLayer:
	extends Node2D
	var spr: IsoCrewSprite

	func _draw() -> void:
		if spr == null:
			return
		for p: Vector2i in spr.ring_points():
			draw_rect(Rect2(Vector2(p) + Vector2(0, 1), Vector2(1, 1)), CqbHudStyle.INK)
		for p2: Vector2i in spr.ring_points():
			draw_rect(Rect2(Vector2(p2), Vector2(1, 1)), CqbHudStyle.CYAN)


class _TagLayer:
	extends Node2D
	var spr: IsoCrewSprite

	func _draw() -> void:
		if spr != null:
			spr.draw_tag_on(self)
