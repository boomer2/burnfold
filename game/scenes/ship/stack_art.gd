class_name StackArt
extends RefCounted
## Sprite-stacking art (tools/sprite_stack): hulls, missile, drone and CQB props baked into
## 16-direction sheets under art/stack/. Frame i heads (i * 22.5) degrees clockwise from east
## (screen right, y down). Everything here is visual only; no sim state is read or written.

const DIRS: int = 16
const DIR := "res://art/stack/"

## Hull sheet per ship id (data/ships/*.json); ships without one get no heading chip.
const HULLS := {"sparrow": "sparrow", "smuggler_runner": "smuggler"}

## Two-part props (tools/sprite_stack ARTICULATED): a base that never turns plus a gun that turns on
## the pivot, each its own 16-direction sheet with the pivot as ground anchor. `recoil` is the gun
## sheet for the short kick after a shot. Drawn as two blits; there is no runtime slice stacking.
const PARTS := {"turret": {"base": "turret_base", "gun": "turret_gun", "recoil": "turret_gun_recoil"}}

static var _cache: Dictionary = {}


## The sheet texture and its frame data ({fw, fh, anchor:[x, y], squash, zk}) for `id`, or {}.
static func sheet(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var out: Dictionary = {}
	var path: String = DIR + id + ".json"
	if FileAccess.file_exists(path):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var tex: Texture2D = load(DIR + id + "_sheet.png") as Texture2D
		if meta is Dictionary and tex != null:
			out = (meta as Dictionary).duplicate()
			out["tex"] = tex
	_cache[id] = out
	return out


## Frame (0..15) nearest to a screen-space heading `angle` in radians (0 = right, + = clockwise).
static func frame_of(angle: float) -> int:
	return posmod(roundi(angle / (TAU / float(DIRS))), DIRS)


## Heading on the ground plane for a screen-space motion vector, undoing the vertical squash.
static func ground_angle(screen_dir: Vector2, squash: float) -> float:
	return atan2(screen_dir.y / maxf(0.1, squash), screen_dir.x)


## Draw frame `frame` of `id` on `ci` with its ground centre at `at` (whole pixels).
static func draw(ci: CanvasItem, id: String, at: Vector2, frame: int, tint: Color = Color.WHITE) -> bool:
	var s: Dictionary = sheet(id)
	if s.is_empty():
		return false
	var fw: int = int(s["fw"])
	var fh: int = int(s["fh"])
	var anchor: Array = s["anchor"]
	var src: Rect2 = Rect2(float(posmod(frame, DIRS) * fw), 0.0, float(fw), float(fh))
	var pos: Vector2 = at.floor() - Vector2(float(anchor[0]), float(anchor[1]))
	ci.draw_texture_rect_region(s["tex"] as Texture2D, Rect2(pos, Vector2(float(fw), float(fh))), src, tint)
	return true


## True when `id` is a two-part prop whose sheets are all present.
static func has_parts(id: String) -> bool:
	if not PARTS.has(id):
		return false
	for part: Variant in (PARTS[id] as Dictionary).values():
		if sheet(str(part)).is_empty():
			return false
	return true


## Draw a two-part prop: the base at its fixed frame 0, then the gun turned to `frame` (or its
## recoil pose). False, and nothing drawn, when `id` has no parts, so callers fall back to draw().
static func draw_parts(ci: CanvasItem, id: String, at: Vector2, frame: int, recoil: bool = false, tint: Color = Color.WHITE) -> bool:
	if not has_parts(id):
		return false
	var parts: Dictionary = PARTS[id]
	draw(ci, str(parts["base"]), at, 0, tint)
	draw(ci, str(parts["recoil"] if recoil else parts["gun"]), at, frame, tint)
	return true


## Heading chip: a dark plate holding the hull turned to `angle` (radians), inside `rect`.
static func draw_chip(ci: CanvasItem, ship_id: String, rect: Rect2, angle: float, edge: Color) -> bool:
	var id: String = str(HULLS.get(ship_id, ""))
	var s: Dictionary = sheet(id) if id != "" else {}
	if s.is_empty():
		return false
	ci.draw_rect(rect, Color(0.03, 0.04, 0.06, 0.8))
	ci.draw_rect(rect, edge, false, 1.0)
	var anchor: Array = s["anchor"]
	var at: Vector2 = rect.get_center() - Vector2(float(s["fw"]) * 0.5, float(s["fh"]) * 0.5) + Vector2(float(anchor[0]), float(anchor[1]))
	return draw(ci, id, at, frame_of(angle))


## Chip size for a hull (sheet frame plus a 2px margin), or Vector2.ZERO without a sheet.
static func chip_size(ship_id: String) -> Vector2:
	var s: Dictionary = sheet(str(HULLS.get(ship_id, "")))
	if s.is_empty():
		return Vector2.ZERO
	return Vector2(float(s["fw"]) + 4.0, float(s["fh"]) + 4.0)


## Visual heading while folding: the player's hull starts facing east (toward the foe) and turns
## up and away to west as its fold charge fills; the enemy starts facing west and turns to east.
static func fold_heading(is_enemy: bool, charge_milli: int) -> float:
	var f: float = clampf(float(charge_milli) / 1000.0, 0.0, 1.0)
	return PI + PI * f if is_enemy else -PI * f
