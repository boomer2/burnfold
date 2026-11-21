class_name CqbIsoBoard
extends Node2D
## ISO-5: the CQB map as a 2:1 iso board. Plan (0, 0) is this node's origin; the map view moves
## the node (camera). Layers: painted floor -> ground overlay (fog masks, move range, path,
## cover pips, rings, cursor) -> one y-sorted layer with wall / door / cover pieces and the
## crew (IsoCrewSprite, the ISO-3b model) -> top overlay (line of fire, tracers, markers).
## ISO-6: the deck takes the boarded hull's palette, path / rings / cursor parts hidden behind a
## piece are redrawn dotted on top, shots show a hit burst or a miss ricochet, surrendered and
## restrained crew kneel, reloads have their own pose, and the camera eases to its target.
## Visual only: reads the battle, never changes it.

const FADE_ALPHA: float = 0.4
const DIM: Color = Color(0.58, 0.6, 0.66)
const RANGE_FILL: Color = Color(0.16, 0.62, 0.78, 0.2)
const RANGE_EDGE: Color = Color(0.12, 0.7, 0.86, 1.0)
const FOG_SEEN: Color = Color(0.0, 0.0, 0.0, 0.45)
const SHIELD_FULL: Color = Color8(214, 222, 230)
const TURGAN_TW_BONUS: int = 4
const TRACER_SEC: float = 0.16
## ISO-6: the whole shot effect (tracer, then the impact burst or the ricochet).
const SHOT_FX_SEC: float = 0.36
## HUD bands the camera keeps the map clear of (top bar, bottom panels, ISO-6 right column).
const CAM_TOP: float = 22.0
const CAM_BOTTOM: float = 92.0
const CAM_RIGHT: float = 152.0
## ISO-6: camera easing rate (1/s); the board glides when the seen area grows or focus moves.
const CAM_RATE: float = 7.0
## ISO-8: share of the free area on each side the focus may drift into before the camera follows.
const CAM_COMFORT: float = 0.2
const RELOAD_SEC: float = 0.6

var tw: int = IsoCqbPainter.TW
## ISO-6: whose hull this deck is (IsoCqbPainter.HULL_FOE / HULL_OWN). Rebuild after changing.
var hull: String = IsoCqbPainter.HULL_FOE
var battle: CqbBattle
var seen: Dictionary = {}
var visible_now: Dictionary = {}
var cursor: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var selected_id: String = ""
var font: Font
var ext: Rect2 = Rect2()

var _floor: Sprite2D
var _ground: _Layer
var _sorted: Node2D
var _top: _Layer
var _pieces: Dictionary = {}   # Vector2i -> Sprite2D (walls, doors, cover)
var _door_open: Dictionary = {}  # Vector2i -> bool shown
var _units: Dictionary = {}    # unit id -> IsoCrewSprite
var _queues: Dictionary = {}   # unit id -> Array[Vector2] waypoints still to walk
var _work_left: Dictionary = {}  # unit id -> seconds of the reload pose
var _last_cell: Dictionary = {}  # unit id -> cell the sprite was last synced to
var _effects: Array[Dictionary] = []
var _range: Dictionary = {}
var _range_key: String = ""
var _built: bool = false
var _cam_pos: Vector2 = Vector2.ZERO
var _cam_ready: bool = false


class _Layer:
	extends Node2D
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


func _init() -> void:
	name = "IsoBoard"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_floor = Sprite2D.new()
	_floor.name = "Floor"
	_floor.centered = false
	add_child(_floor)
	_ground = _Layer.new()
	_ground.name = "Ground"
	_ground.painter = _draw_ground
	add_child(_ground)
	_sorted = Node2D.new()
	_sorted.name = "Sorted"
	_sorted.y_sort_enabled = true
	add_child(_sorted)
	_top = _Layer.new()
	_top.name = "Top"
	_top.painter = _draw_top
	add_child(_top)


func is_built() -> bool:
	return _built


## (Re)build the floor and the pieces for the battle's grid.
func build(b: CqbBattle) -> void:
	battle = b
	for k: Variant in _pieces.keys():
		(_pieces[k] as Node).free()
	_pieces.clear()
	_door_open.clear()
	for id: Variant in _units.keys():
		(_units[id] as Node).free()
	_units.clear()
	_queues.clear()
	_range_key = ""
	if battle == null:
		_built = false
		return
	var g: CqbGrid = battle.grid
	var fl: Dictionary = IsoCqbPainter.floor_image(g, tw, hull)
	ext = fl["extent"]
	_floor.texture = ImageTexture.create_from_image(fl["image"])
	_floor.position = ext.position
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			match g.kind_at(c):
				CqbGrid.Kind.WALL:
					_add_piece(c, IsoCqbPainter.wall_image(g, c, tw, hull), IsoCqbPainter.PIECE_WALL)
				CqbGrid.Kind.DOOR:
					var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN
					_add_piece(c, IsoCqbPainter.door_image(g, c, tw, open, hull), IsoCqbPainter.PIECE_DOOR)
					_door_open[c] = open
				CqbGrid.Kind.COVER:
					var room: String = IsoCqbPainter.room_near(g, c)
					_add_piece(c, IsoCqbPainter.cover_image(c, tw, room, hull), IsoCqbPainter.PIECE_COVER)
				_:
					pass
	_built = true


func _add_piece(c: Vector2i, art: Dictionary, kind: String) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.centered = false
	spr.texture = ImageTexture.create_from_image(art["image"])
	spr.set_meta("used", Rect2((art["image"] as Image).get_used_rect()))
	spr.set_meta("img", art["image"])
	var anchor: Vector2 = Vector2(art["anchor"] as Vector2i)
	var pos: Vector2 = Iso.cell_center(c, tw)
	# Doors sort just behind a unit standing in the doorway.
	var lift: float = 1.0 if kind == IsoCqbPainter.PIECE_DOOR else 0.0
	spr.position = pos - Vector2(0.0, lift)
	spr.offset = -anchor + Vector2(0.0, lift)
	spr.set_meta("kind", kind)
	spr.set_meta("cell", c)
	spr.set_meta("high", bool(art.get("high", false)))
	spr.name = "%s_%d_%d" % [kind, c.x, c.y]
	_sorted.add_child(spr)
	_pieces[c] = spr
	return spr


func piece(c: Vector2i) -> Sprite2D:
	return _pieces.get(c, null) as Sprite2D


func unit_sprite(id: String) -> IsoCrewSprite:
	return _units.get(id, null) as IsoCrewSprite


func unit_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _units.keys():
		out.append(str(k))
	return out


## Push the screen's state in and refresh everything that depends on it.
func sync(p_seen: Dictionary, p_visible: Dictionary, p_cursor: Vector2i, p_path: Array[Vector2i], p_selected: String) -> void:
	seen = p_seen
	visible_now = p_visible
	cursor = p_cursor
	path = p_path
	selected_id = p_selected
	if battle == null:
		return
	if not _built:
		build(battle)
	_sync_doors()
	_sync_units()
	_sync_fog()
	_update_fade()
	_ground.queue_redraw()
	_top.queue_redraw()


func _sync_doors() -> void:
	var g: CqbGrid = battle.grid
	for c: Vector2i in g.door_cells():
		var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN
		if bool(_door_open.get(c, not open)) == open:
			continue
		var spr: Sprite2D = _pieces.get(c, null) as Sprite2D
		if spr != null:
			var art: Dictionary = IsoCqbPainter.door_image(g, c, tw, open, hull)
			spr.texture = ImageTexture.create_from_image(art["image"])
			spr.set_meta("img", art["image"])
		_door_open[c] = open


## Pose for a unit: down (lying), surrendered (kneel, hands up), restrained (kneel, hands
## behind), reloading, or standing.
func pose_for(u: CqbUnit) -> String:
	if u.downed or u.knocked_out:
		return "dead"
	if u.restrained:
		return "bound"
	if u.surrendered:
		return "kneel"
	if _work_left.has(u.id):
		return "reload"
	return "idle"


func _sync_units() -> void:
	var live: Dictionary = {}
	var crew_n: int = 0
	for u: CqbUnit in battle.units:
		if u.side != CqbUnit.Side.ENEMY:
			crew_n += 1
		if u.dead:
			continue
		live[u.id] = true
		var spr: IsoCrewSprite = _units.get(u.id, null) as IsoCrewSprite
		if spr == null:
			spr = _spawn(u)
		var dest: Vector2 = Iso.cell_center(u.cell, tw)
		if not _queues.has(u.id) and not spr.is_walking():
			spr.go_to(dest)
		_last_cell[u.id] = u.cell
		spr.visible = bool(seen.get(u.cell, false))
		spr.anim = pose_for(u)
		if u.side != CqbUnit.Side.ENEMY:
			spr.tag = crew_n
			spr.tag_selected = u.id == selected_id
		var vis: bool = bool(visible_now.get(u.cell, false))
		spr.modulate = Color.WHITE if vis or u.side != CqbUnit.Side.ENEMY else DIM
		spr.refresh()
	for id: Variant in _units.keys():
		if not live.has(str(id)):
			(_units[id] as Node).queue_free()
			_units.erase(id)
			_queues.erase(id)


func _spawn(u: CqbUnit) -> IsoCrewSprite:
	var spr: IsoCrewSprite = IsoCrewSprite.new()
	spr.is_enemy = u.side == CqbUnit.Side.ENEMY
	spr.variant = variant_for(u)
	spr.tw = tw + (TURGAN_TW_BONUS if spr.variant == "turgan" else 0)
	spr.walk_sec = 0.18
	# Crew face into the ship (+x); boarders face the airlock (-x).
	spr.dir8 = 4 if spr.is_enemy else 0
	spr.name = "unit_" + u.id
	_sorted.add_child(spr)
	spr.go_to(Iso.cell_center(u.cell, tw))
	_units[u.id] = spr
	return spr


## Turgan (option A) keeps its colours and bulk on the shared crew model.
static func variant_for(u: CqbUnit) -> String:
	if u == null or u.side != CqbUnit.Side.ENEMY:
		return ""
	if u.species == "turgan" or u.enemy_type.begins_with("turgan"):
		return "turgan"
	return ""


func _sync_fog() -> void:
	for k: Variant in _pieces.keys():
		var c: Vector2i = k
		var spr: Sprite2D = _pieces[k] as Sprite2D
		spr.visible = bool(seen.get(c, false))
		var lit: bool = bool(visible_now.get(c, false))
		var a: float = spr.modulate.a
		spr.modulate = Color(1, 1, 1, a) if lit else Color(DIM.r, DIM.g, DIM.b, a)


## Fade walls, doors and cover that stand in front of a visible unit and overlap its body.
func _update_fade() -> void:
	var bodies: Array[Rect2] = []
	var feet: Array[float] = []
	for id: Variant in _units.keys():
		var spr: IsoCrewSprite = _units[id] as IsoCrewSprite
		if spr.visible:
			bodies.append(spr.body_rect())
			feet.append(spr.position.y)
	for k: Variant in _pieces.keys():
		var p: Sprite2D = _pieces[k] as Sprite2D
		var fade: bool = false
		if p.visible and p.texture != null:
			var used: Rect2 = Rect2(p.get_meta("used", Rect2(Vector2.ZERO, p.texture.get_size())))
			var r: Rect2 = Rect2(p.position + p.offset + used.position, used.size)
			for i: int in bodies.size():
				if p.position.y <= feet[i] + 0.5:
					continue
				# Only when the piece really hides the body (a quarter of its height or more),
				# not when it just touches the boots.
				var ov: Rect2 = r.intersection(bodies[i])
				if ov.size.x >= 2.0 and ov.size.y >= bodies[i].size.y * 0.25:
					fade = true
					break
		p.modulate.a = FADE_ALPHA if fade else 1.0


func is_faded(c: Vector2i) -> bool:
	var p: Sprite2D = _pieces.get(c, null) as Sprite2D
	return p != null and p.modulate.a < 1.0


func _process(delta: float) -> void:
	if battle == null:
		return
	for id: Variant in _queues.keys():
		var spr: IsoCrewSprite = _units.get(id, null) as IsoCrewSprite
		if spr == null:
			continue
		if spr.is_walking():
			continue
		var q: Array = _queues[id]
		if q.is_empty():
			_queues.erase(id)
			continue
		var nxt: Vector2 = q.pop_front()
		spr.go_to(nxt)
	var done: Array[String] = []
	for id2: Variant in _work_left.keys():
		var left: float = float(_work_left[id2]) - delta
		if left <= 0.0:
			done.append(str(id2))
		else:
			_work_left[id2] = left
	for id3: String in done:
		_work_left.erase(id3)
		var s3: IsoCrewSprite = _units.get(id3, null) as IsoCrewSprite
		if s3 != null and s3.anim == "reload":
			s3.anim = "idle"
	if not _effects.is_empty():
		var keep: Array[Dictionary] = []
		for e: Dictionary in _effects:
			if bool(e.get("frozen", false)):
				keep.append(e)
				continue
			e["t"] = float(e["t"]) - delta
			if float(e["t"]) > 0.0:
				keep.append(e)
		_effects = keep
		_top.queue_redraw()
	_update_fade()


## Animate a resolved action (move along its path, turn and fire, reload pose).
func play_action(unit_id: String, action: Dictionary, res: Dictionary, prev_path: Array[Vector2i]) -> void:
	if battle == null or not bool(res.get("ok", false)):
		return
	var u: CqbUnit = battle.unit(unit_id)
	var spr: IsoCrewSprite = _units.get(unit_id, null) as IsoCrewSprite
	if u == null:
		return
	if spr == null:
		spr = _spawn(u)
	match str(action.get("kind", "")):
		CqbAction.MOVE:
			var cells: Array[Vector2i] = []
			var raw: Variant = res.get("path", prev_path)
			if raw is Array:
				for v: Variant in raw:
					if v is Vector2i:
						cells.append(v)
			if cells.is_empty() or cells[cells.size() - 1] != u.cell:
				cells = [u.cell]
			var q: Array = []
			for c: Vector2i in cells:
				q.append(Iso.cell_center(c, tw))
			_queues[unit_id] = q
			var last: Vector2i = cells[cells.size() - 1]
			var from_cell: Vector2i = _last_cell.get(unit_id, last)
			var before: Vector2i = cells[cells.size() - 2] if cells.size() > 1 else from_cell
			_last_cell[unit_id] = u.cell
			if last != before:
				spr.dir8 = IsoShipPainter.dir8(Vector2(last - before))
		CqbAction.SHOOT:
			var t: CqbUnit = battle.unit(str(action.get("target", "")))
			if t != null:
				if t.cell != u.cell:
					spr.dir8 = IsoShipPainter.dir8(Vector2(t.cell - u.cell))
				_effects.append(shot_fx(u.cell, t.cell, bool(res.get("hit", false)), battle.turn * 31 + u.ammo))
		CqbAction.RELOAD:
			_work_left[unit_id] = RELOAD_SEC
		_:
			pass
	spr.refresh()
	_top.queue_redraw()


## Finish every queued walk at once (screenshots and tests).
func settle() -> void:
	for id: Variant in _queues.keys():
		var spr: IsoCrewSprite = _units.get(id, null) as IsoCrewSprite
		var q: Array = _queues[id]
		if spr != null and not q.is_empty():
			spr.snap_to(q[q.size() - 1])
		elif spr != null:
			spr.snap_to(spr.target_pos)
	_queues.clear()
	for id2: Variant in _units.keys():
		var u: CqbUnit = battle.unit(str(id2)) if battle != null else null
		if u != null:
			(_units[id2] as IsoCrewSprite).snap_to(Iso.cell_center(u.cell, tw))
	_update_fade()
	_ground.queue_redraw()
	_top.queue_redraw()


func effects() -> Array[Dictionary]:
	return _effects


func chest(c: Vector2i) -> Vector2:
	return Iso.cell_center(c, tw) - Vector2(0.0, float(IsoCrewPainter.body_h(tw)) * 0.6)


## ISO_PLAN rule 9: sprite rects first (front-most unit wins), then the deck diamond.
func cell_at(local: Vector2) -> Vector2i:
	var best: IsoCrewSprite = null
	for id: Variant in _units.keys():
		var spr: IsoCrewSprite = _units[id] as IsoCrewSprite
		if not spr.visible or not spr.body_rect().has_point(local):
			continue
		if best == null or spr.position.y > best.position.y:
			best = spr
	if best != null:
		for id2: Variant in _units.keys():
			if _units[id2] == best:
				var u: CqbUnit = battle.unit(str(id2))
				if u != null:
					return u.cell
	return Iso.cell_at(local, tw)


## ISO-8: one key press = one cell along one plan axis, no zigzag. The four arrows are the
## four screen diagonals of the 2:1 board turned 45 degrees clockwise: up = up-right (-y),
## right = down-right (+x), down = down-left (+y), left = up-left (-x). A diagonal input (stick,
## or two keys together) is taken as that screen diagonal directly (right+up = up-right = -y).
## Every cell is reachable and the opposite key undoes a step.
static func key_step(_from: Vector2i, d: Vector2i) -> Vector2i:
	if d == Vector2i.ZERO:
		return d
	var sd: Vector2i = d
	if d.x == 0 or d.y == 0:
		sd = Vector2i(d.x - d.y, d.x + d.y)
	sd = Vector2i(signi(sd.x), signi(sd.y))
	# Screen diagonal -> plan axis: (1,1) +x, (-1,-1) -x, (1,-1) -y, (-1,1) +y.
	@warning_ignore("integer_division")
	return Vector2i((sd.x + sd.y) / 2, (sd.y - sd.x) / 2)


## Camera: board offset that keeps `focus` (board px) in view inside the free area (the view
## minus the HUD bands), clamped to the seen bounds; a seen area smaller than the free area is
## centred in it.
func camera_offset(focus: Vector2, view: Vector2) -> Vector2:
	var b: Rect2 = seen_bounds().grow(8.0)
	var free: Rect2 = free_rect(view)
	var cam: Vector2 = Vector2.ZERO
	for axis: int in 2:
		if b.size[axis] <= free.size[axis]:
			cam[axis] = b.get_center()[axis] - free.get_center()[axis]
		else:
			cam[axis] = clampf(focus[axis] - free.get_center()[axis], b.position[axis] - free.position[axis], b.end[axis] - free.end[axis])
	return -cam.round()


## Screen area the board may use (between the HUD bands).
static func free_rect(view: Vector2) -> Rect2:
	return Rect2(0.0, CAM_TOP, maxf(64.0, view.x - CAM_RIGHT), maxf(64.0, view.y - CAM_TOP - CAM_BOTTOM))


## ISO-6: eased camera. `delta` > 0 moves toward the target; `delta` < 0 keeps the current
## position (snaps only the first time). Returns the board position to use.
func update_camera(view: Vector2, delta: float) -> Vector2:
	if not _cam_ready:
		_cam_pos = camera_offset(focus_point(), view)
		_cam_ready = true
	elif delta > 0.0:
		var target: Vector2 = follow_target(view)
		_cam_pos = _cam_pos.lerp(target, 1.0 - exp(-CAM_RATE * delta))
		if _cam_pos.distance_to(target) < 0.5:
			_cam_pos = target
	return _cam_pos.round()


## ISO-8: dead-zone follow. From where the camera is now, the smallest move that (a) keeps the
## focus inside the middle of the free area (CAM_COMFORT of it on each side is slack) and
## (b) keeps the seen area framed (whole seen area on screen when it fits, no dark void past
## its edges when it does not). Seeing a new room no longer re-centres the whole view.
func follow_target(view: Vector2) -> Vector2:
	if not _cam_ready:
		return camera_offset(focus_point(), view)
	var b: Rect2 = seen_bounds().grow(8.0)
	var free: Rect2 = free_rect(view)
	var comfort: Rect2 = free.grow_individual(-free.size.x * CAM_COMFORT, -free.size.y * CAM_COMFORT,
			-free.size.x * CAM_COMFORT, -free.size.y * CAM_COMFORT)
	var f: Vector2 = focus_point()
	var o: Vector2 = _cam_pos
	for axis: int in 2:
		var lo: float
		var hi: float
		if b.size[axis] <= free.size[axis]:
			lo = free.position[axis] - b.position[axis]
			hi = free.end[axis] - b.end[axis]
		else:
			lo = free.end[axis] - b.end[axis]
			hi = free.position[axis] - b.position[axis]
			o[axis] = clampf(o[axis], comfort.position[axis] - f[axis], comfort.end[axis] - f[axis])
		o[axis] = clampf(o[axis], lo, hi)
	return o.round()


func snap_camera(view: Vector2) -> Vector2:
	_cam_pos = camera_offset(focus_point(), view)
	_cam_ready = true
	return _cam_pos


func camera_settled(view: Vector2) -> bool:
	return _cam_ready and _cam_pos.distance_to(follow_target(view)) < 0.5


## Screen bounds of the cells seen so far (walls' full height included); the whole board
## before anything is seen. The camera frames what the crew knows, not the dark.
func seen_bounds() -> Rect2:
	if battle == null or seen.is_empty():
		return ext
	var up: float = float(IsoCqbPainter.heights(tw)["wall_hi"]) + 3.0
	var slab: float = float(IsoCqbPainter.heights(tw)["slab"]) + 3.0
	var r: Rect2 = Rect2()
	var first: bool = true
	for k: Variant in seen.keys():
		var c: Vector2i = k
		if not battle.grid.in_bounds(c):
			continue
		for p: Vector2 in IsoCqbPainter.diamond(c, tw):
			r = Rect2(p, Vector2.ZERO) if first else r.expand(p)
			first = false
	if first:
		return ext
	return Rect2(r.position.x - 2.0, r.position.y - up, r.size.x + 4.0, r.size.y + up + slab)


func focus_point() -> Vector2:
	var f: Vector2 = Iso.cell_center(cursor, tw)
	var spr: IsoCrewSprite = _units.get(selected_id, null) as IsoCrewSprite
	if spr != null:
		f = (spr.position + f) * 0.5
	return f


# ------------------------------------------------------------- move range ----

## Cells the selected crew member can still reach this turn (same check as the move preview).
func move_range() -> Dictionary:
	if battle == null or selected_id == "":
		return {}
	var u: CqbUnit = battle.unit(selected_id)
	if u == null or u.side == CqbUnit.Side.ENEMY or not u.can_act() or battle.side_to_act != CqbUnit.Side.PLAYER:
		return {}
	var g: CqbGrid = battle.grid
	var doors: String = ""
	for dc: Vector2i in g.door_cells():
		doors += str(g.door_state(dc))
	var occ: String = str(battle.occupied_cells(u))
	var budget: int = u.ap * battle.cells_per_ap(u) + u.move_left
	var key: String = "%s|%s|%d|%d|%s|%s|%s" % [u.id, u.cell, u.ap, u.move_left, u.stance, doors, occ]
	if key == _range_key:
		return _range
	_range_key = key
	_range = {}
	for y: int in range(u.cell.y - budget, u.cell.y + budget + 1):
		for x: int in range(u.cell.x - budget, u.cell.x + budget + 1):
			var c: Vector2i = Vector2i(x, y)
			if c == u.cell or not g.in_bounds(c) or not g.is_walkable(c):
				continue
			if bool(battle.preview_move(u.id, c).get("ok", false)):
				_range[c] = true
	return _range


# ---------------------------------------------------------------- drawing ----

## Pixel-exact 1px line (one square per step). Godot's line primitive can drop exact 2:1
## iso diagonals that run along pixel corners, so the overlays plot their own pixels.
static func pix_line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		ci.draw_rect(Rect2(Vector2(floorf(p.x), floorf(p.y)), Vector2.ONE), col)


func _poly(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)


func _outline(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	for i: int in pts.size():
		pix_line(ci, pts[i], pts[(i + 1) % pts.size()], col)


func _draw_ground(ci: CanvasItem) -> void:
	if battle == null:
		return
	var g: CqbGrid = battle.grid
	# Fog: unseen cells are void (the layout is not leaked), seen-but-not-visible cells dim.
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			if not bool(seen.get(c, false)):
				var pts: PackedVector2Array = IsoCqbPainter.diamond(c, tw)
				_poly(ci, pts, IsoCqbPainter.VOID)
				var slab: float = float(IsoCqbPainter.heights(tw)["slab"]) + 1.0
				if not g.in_bounds(c + Vector2i(0, 1)):
					_poly(ci, PackedVector2Array([pts[3], pts[2], pts[2] + Vector2(0, slab), pts[3] + Vector2(0, slab)]), IsoCqbPainter.VOID)
				if not g.in_bounds(c + Vector2i(1, 0)):
					_poly(ci, PackedVector2Array([pts[2], pts[1], pts[1] + Vector2(0, slab), pts[2] + Vector2(0, slab)]), IsoCqbPainter.VOID)
			elif not bool(visible_now.get(c, false)) and g.kind_at(c) != CqbGrid.Kind.WALL:
				_poly(ci, IsoCqbPainter.diamond(c, tw), FOG_SEEN)
	# Move range: a soft fill and an edge where the reachable area ends.
	var rng: Dictionary = move_range()
	for k: Variant in rng.keys():
		var c2: Vector2i = k
		var d: PackedVector2Array = IsoCqbPainter.diamond(c2, tw)
		_poly(ci, d, RANGE_FILL)
		var nbs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for i: int in 4:
			var n: Vector2i = c2 + nbs[i]
			if rng.has(n) or (battle.unit(selected_id) != null and battle.unit(selected_id).cell == n):
				continue
			pix_line(ci, d[i], d[(i + 1) % 4], RANGE_EDGE)
	# Rings under units: selected crew cyan, other crew dim cyan, hostiles amber corners.
	for u: CqbUnit in battle.units:
		if u.dead or not bool(seen.get(u.cell, false)):
			continue
		var ring: PackedVector2Array = IsoCqbPainter.diamond(u.cell, tw, 0.12)
		if u.side == CqbUnit.Side.ENEMY:
			_corners(ci, ring, CqbHudStyle.RED if u.target else CqbHudStyle.AMBER)
		elif u.id == selected_id:
			_outline(ci, ring, CqbHudStyle.CYAN)
			_outline(ci, IsoCqbPainter.diamond(u.cell, tw, 0.2), Color(CqbHudStyle.CYAN, 0.45))
		else:
			_corners(ci, ring, Color(CqbHudStyle.CYAN, 0.6))
	_draw_path(ci)
	_draw_cover_pips(ci)
	_draw_cursor(ci)


func _corners(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	for i: int in 4:
		var p: Vector2 = pts[i]
		pix_line(ci, p, p.lerp(pts[(i + 1) % 4], 0.3), col)
		pix_line(ci, p, p.lerp(pts[(i + 3) % 4], 0.3), col)


func _draw_path(ci: CanvasItem) -> void:
	var u: CqbUnit = battle.unit(selected_id) if selected_id != "" else null
	if u == null or path.is_empty():
		return
	var budget: int = u.ap * battle.cells_per_ap(u) + u.move_left
	var prev: Vector2 = Iso.cell_center(u.cell, tw)
	for i: int in path.size():
		var p: Vector2 = Iso.cell_center(path[i], tw)
		var col: Color = CqbHudStyle.CYAN if i < budget else CqbHudStyle.RED
		# Two-pixel line with an ink drop shadow so it reads on light and dark decks.
		pix_line(ci, prev + Vector2(0, 1), p + Vector2(0, 1), CqbHudStyle.INK)
		pix_line(ci, prev, p, col)
		pix_line(ci, prev - Vector2(0, 1), p - Vector2(0, 1), col.lightened(0.25))
		prev = p
	for j: int in path.size():
		var q: Vector2 = Iso.cell_center(path[j], tw)
		var col2: Color = CqbHudStyle.CYAN if j < budget else CqbHudStyle.RED
		ci.draw_rect(Rect2(q - Vector2(2, 1), Vector2(4, 3)), CqbHudStyle.INK)
		ci.draw_rect(Rect2(q - Vector2(1, 0), Vector2(2, 1)), col2)


## Cover pips at the cursor: a half shield toward low cover, a full shield toward a wall or a
## shut door (only when the cursor sits on a walkable cell and the crew could stand there).
func _draw_cover_pips(ci: CanvasItem) -> void:
	for pip: Dictionary in cover_pips(cursor):
		_shield(ci, pip["at"], bool(pip["full"]))


func cover_pips(c: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if battle == null or not battle.grid.in_bounds(c) or not battle.grid.is_walkable(c):
		return out
	if not bool(seen.get(c, false)):
		return out
	var g: CqbGrid = battle.grid
	var d: PackedVector2Array = IsoCqbPainter.diamond(c, tw)
	var nbs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i: int in 4:
		var n: Vector2i = c + nbs[i]
		if not g.in_bounds(n):
			continue
		var full: bool = g.kind_at(n) == CqbGrid.Kind.WALL or (g.kind_at(n) == CqbGrid.Kind.DOOR and g.door_state(n) == CqbGrid.DoorState.CLOSED)
		var low: bool = g.is_low_cover(n)
		if not full and not low:
			continue
		out.append({"at": d[i].lerp(d[(i + 1) % 4], 0.5) - Vector2(0, 4), "full": full, "dir": nbs[i]})
	return out


func _shield(ci: CanvasItem, at: Vector2, full: bool) -> void:
	var p: Vector2 = at.round()
	var col: Color = SHIELD_FULL if full else CqbHudStyle.AMBER
	ci.draw_rect(Rect2(p + Vector2(-3, -3), Vector2(7, 6)), CqbHudStyle.INK)
	ci.draw_rect(Rect2(p + Vector2(-2, 3), Vector2(5, 1)), CqbHudStyle.INK)
	ci.draw_rect(Rect2(p + Vector2(-1, 4), Vector2(3, 1)), CqbHudStyle.INK)
	ci.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 4)), col if full else col.darkened(0.55))
	ci.draw_rect(Rect2(p + Vector2(-1, 2), Vector2(3, 1)), col if full else col.darkened(0.55))
	if not full:
		ci.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(2, 4)), col)
		ci.draw_rect(Rect2(p + Vector2(-1, 2), Vector2(1, 1)), col)


func cursor_mode() -> String:
	if battle == null:
		return "move"
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY and not u.dead and u.cell == cursor and bool(seen.get(u.cell, false)):
			return "attack"
	if battle.grid.in_bounds(cursor) and battle.grid.kind_at(cursor) == CqbGrid.Kind.DOOR:
		return "interact"
	return "move"


func _draw_cursor(ci: CanvasItem) -> void:
	if battle == null or not battle.grid.in_bounds(cursor):
		return
	var mode: String = cursor_mode()
	var col: Color = CqbHudStyle.HAZARD
	if mode == "attack":
		col = CqbHudStyle.RED
	elif mode == "interact":
		col = CqbHudStyle.CYAN
	var d: PackedVector2Array = IsoCqbPainter.diamond(cursor, tw)
	_poly(ci, d, Color(col, 0.14))
	for off: Vector2 in [Vector2(0, 1), Vector2.ZERO]:
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in d:
			pts.append(p + off)
		_outline(ci, pts, CqbHudStyle.INK if off != Vector2.ZERO else col)
	_corners(ci, IsoCqbPainter.diamond(cursor, tw, -0.06), col.lightened(0.3))


func _draw_top(ci: CanvasItem) -> void:
	if battle == null:
		return
	_draw_line_of_fire(ci)
	# Bounty target marker over the head.
	for u: CqbUnit in battle.units:
		if u.dead or not u.target or not bool(seen.get(u.cell, false)):
			continue
		var spr: IsoCrewSprite = _units.get(u.id, null) as IsoCrewSprite
		if spr == null:
			continue
		var top: Vector2 = spr.position - Vector2(0, float(IsoCrewPainter.body_h(spr.tw)) + 8.0)
		var pts: PackedVector2Array = PackedVector2Array([top + Vector2(0, -4), top + Vector2(4, 0), top + Vector2(0, 4), top + Vector2(-4, 0)])
		_poly(ci, PackedVector2Array([top + Vector2(0, -5), top + Vector2(5, 0), top + Vector2(0, 5), top + Vector2(-5, 0)]), CqbHudStyle.INK)
		_poly(ci, pts, CqbHudStyle.AMBER)
		ci.draw_rect(Rect2(top - Vector2(1, 1), Vector2(2, 2)), CqbHudStyle.INK)
	_draw_hidden(ci)
	# ISO-6: restrained hostiles carry a cuffs glyph over the helmet (the kneel alone does not
	# say who is already in restraints).
	for v: CqbUnit in battle.units:
		if v.dead or not v.restrained or not bool(seen.get(v.cell, false)):
			continue
		var vs: IsoCrewSprite = _units.get(v.id, null) as IsoCrewSprite
		if vs != null:
			draw_cuffs(ci, vs.position - Vector2(0, float(IsoCrewPainter.body_h(vs.tw)) * 0.84 + 9.0))
	for e: Dictionary in _effects:
		if str(e["kind"]) == "tracer":
			draw_shot_fx(ci, e)


## Line of fire from the selected crew to a visible hostile under the cursor: dashed, coloured by
## the hit chance; a cover shield at the target when the shot passes low cover.
func line_of_fire() -> Dictionary:
	if battle == null or selected_id == "":
		return {}
	var u: CqbUnit = battle.unit(selected_id)
	if u == null or u.side == CqbUnit.Side.ENEMY:
		return {}
	for t: CqbUnit in battle.units:
		if t.side == CqbUnit.Side.ENEMY and not t.dead and t.cell == cursor and bool(seen.get(t.cell, false)):
			var shot: Dictionary = battle.preview_shot(u.id, t.id)
			if not bool(shot.get("ok", false)):
				return {}
			return {"from": chest(u.cell), "to": chest(t.cell), "pct": int(shot.get("pct", 0)), "cover": bool(shot.get("cover", false)), "target": t.cell}
	return {}


static func fire_color(pct: int) -> Color:
	if pct >= 65:
		return CqbHudStyle.CYAN
	if pct >= 35:
		return CqbHudStyle.AMBER
	return CqbHudStyle.RED


func _draw_line_of_fire(ci: CanvasItem) -> void:
	var lof: Dictionary = line_of_fire()
	if lof.is_empty():
		return
	var a: Vector2 = lof["from"]
	var b: Vector2 = lof["to"]
	var col: Color = fire_color(int(lof["pct"]))
	var n: int = maxi(1, int(a.distance_to(b) / 3.0))
	for i: int in n:
		if i % 2 == 1:
			continue
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		pix_line(ci, p0 + Vector2(0, 1), p1 + Vector2(0, 1), CqbHudStyle.INK)
		pix_line(ci, p0, p1, col)
	ci.draw_rect(Rect2(b - Vector2(3, 3), Vector2(7, 7)), CqbHudStyle.INK, false, 1.0)
	ci.draw_rect(Rect2(b - Vector2(2, 2), Vector2(5, 5)), col, false, 1.0)
	if bool(lof["cover"]):
		_shield(ci, b + Vector2(-9, -8), false)


# ------------------------------------------------------------- ISO-6 fx ----

## A shot effect: the tracer runs to the target's chest on a hit, or past it with a sideways
## kick on a miss; `seed` picks the miss side. Duration SHOT_FX_SEC.
func shot_fx(from_cell: Vector2i, to_cell: Vector2i, hit: bool, seed: int = 0) -> Dictionary:
	var a: Vector2 = chest(from_cell) + Vector2(0, 2)
	var t: Vector2 = chest(to_cell)
	var end: Vector2 = t
	var dir: Vector2 = (t - a).normalized() if t != a else Vector2.RIGHT
	if not hit:
		var side: float = 1.0 if posmod(seed, 2) == 0 else -1.0
		end = t + dir * 16.0 + Vector2(-dir.y, dir.x) * side * 8.0
	return {"kind": "tracer", "t": SHOT_FX_SEC, "dur": SHOT_FX_SEC, "from": a, "to": end,
			"target": t, "hit": hit, "dir": dir}


## Screenshots: a frozen shot effect (never expires) from one cell to another.
func preview_shot_fx(from_cell: Vector2i, to_cell: Vector2i, hit: bool, phase: float = 0.45) -> void:
	var e: Dictionary = shot_fx(from_cell, to_cell, hit, 1)
	e["dur"] = SHOT_FX_SEC
	e["t"] = SHOT_FX_SEC * (1.0 - phase)
	e["frozen"] = true
	_effects.append(e)
	_top.queue_redraw()


## Draw one shot effect by phase (0 = fired): tracer + muzzle flash first, then a hit burst
## (orange-white star and sparks) or a miss ricochet (grey puff and a white skip off the deck).
static func draw_shot_fx(ci: CanvasItem, e: Dictionary) -> void:
	var dur: float = float(e.get("dur", SHOT_FX_SEC))
	var ph: float = clampf(1.0 - float(e["t"]) / maxf(0.01, dur), 0.0, 1.0)
	var a: Vector2 = (e["from"] as Vector2).round()
	var b: Vector2 = (e["to"] as Vector2).round()
	var hit: bool = bool(e.get("hit", false))
	if ph < 0.55:
		var head: float = clampf(ph / 0.3, 0.0, 1.0)
		var tail: float = clampf((ph - 0.2) / 0.35, 0.0, 1.0)
		var p0: Vector2 = a.lerp(b, tail)
		var p1: Vector2 = a.lerp(b, head)
		pix_line(ci, p0 + Vector2(0, 1), p1 + Vector2(0, 1), Color(0.55, 0.3, 0.1, 0.6))
		pix_line(ci, p0, p1, Color(1.0, 0.9, 0.55, 0.95))
		ci.draw_rect(Rect2(p1 - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 1.0, 0.85))
	if ph < 0.25:
		ci.draw_rect(Rect2(a - Vector2(2, 2), Vector2(5, 5)), Color(1.0, 0.8, 0.35))
		ci.draw_rect(Rect2(a - Vector2(1, 4), Vector2(3, 9)), Color(1.0, 0.95, 0.75))
		ci.draw_rect(Rect2(a - Vector2(4, 1), Vector2(9, 3)), Color(1.0, 0.95, 0.75))
	if ph < 0.25:
		return
	var k: float = clampf((ph - 0.25) / 0.75, 0.0, 1.0)
	if hit:
		# Burst: a white core, an orange star that grows, and four sparks flying out.
		var r: float = 2.0 + 4.0 * k
		var col: Color = Color(1.0, 0.62, 0.2, 1.0 - k * 0.6)
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			pix_line(ci, b, b + d * r, col)
		for d2: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			pix_line(ci, b, b + d2 * r * 0.6, col.lightened(0.2))
		if k < 0.5:
			ci.draw_rect(Rect2(b - Vector2(2, 2), Vector2(5, 5)), Color(1.0, 1.0, 0.9))
		for i: int in 4:
			var ang: float = -PI * 0.15 - float(i) * PI * 0.23
			var sp: Vector2 = b + Vector2(cos(ang), sin(ang)) * (4.0 + 9.0 * k) + Vector2(0, 6.0 * k * k)
			ci.draw_rect(Rect2(sp.round(), Vector2(2, 1)), Color(1.0, 0.75, 0.3, 1.0 - k))
	else:
		# Miss: a grey puff where the round struck, and a short white skip.
		var pr: float = 2.0 + 3.0 * k
		var puff: Color = Color(0.72, 0.74, 0.76, 0.85 - 0.6 * k)
		ci.draw_rect(Rect2(b - Vector2(pr, pr * 0.6), Vector2(pr * 2.0, pr * 1.2)), puff)
		ci.draw_rect(Rect2(b - Vector2(pr * 0.5, pr * 1.1), Vector2(pr, pr * 0.6)), puff.lightened(0.15))
		var dir: Vector2 = e.get("dir", Vector2.RIGHT)
		var skip: Vector2 = Vector2(dir.x, -absf(dir.y) - 0.6).normalized()
		pix_line(ci, b, b + skip * (5.0 + 6.0 * k), Color(1.0, 1.0, 1.0, 1.0 - k))


## ISO-6: is board point `p` (on the deck of a cell whose sort y is `ground_y`) hidden by an
## opaque pixel of a wall / door / cover piece (ISO-8: or a unit body) standing in front of it?
func occluded(p: Vector2, ground_y: float, by_units: bool = false) -> bool:
	for k: Variant in _pieces.keys():
		var spr: Sprite2D = _pieces[k] as Sprite2D
		if not spr.visible or spr.position.y <= ground_y + 0.5:
			continue
		var img: Image = spr.get_meta("img", null) as Image
		if img == null:
			continue
		var local: Vector2 = p - (spr.position + spr.offset)
		var li: Vector2i = Vector2i(floori(local.x), floori(local.y))
		if li.x < 0 or li.y < 0 or li.x >= img.get_width() or li.y >= img.get_height():
			continue
		if img.get_pixelv(li).a > 0.5:
			return true
	# ISO-8: unit bodies standing in front hide the deck too (their 32% shadow does not count).
	# Only for the path and the cursor; rings of units behind units would just speckle a body.
	if not by_units:
		return false
	for id: Variant in _units.keys():
		var us: IsoCrewSprite = _units[id] as IsoCrewSprite
		if us == null or not us.visible or us.position.y <= ground_y + 0.5:
			continue
		if us.covers(p):
			return true
	return false


## Dotted redraw (top layer) of the path, the crew / hostile rings and the cursor where a piece
## in front hides them: every other pixel, so the piece still reads.
func _draw_hidden(ci: CanvasItem) -> void:
	if battle == null:
		return
	var u: CqbUnit = battle.unit(selected_id) if selected_id != "" else null
	if u != null and not path.is_empty():
		var budget: int = u.ap * battle.cells_per_ap(u) + u.move_left
		var prev: Vector2 = Iso.cell_center(u.cell, tw)
		var prev_y: float = prev.y
		for i: int in path.size():
			var p: Vector2 = Iso.cell_center(path[i], tw)
			var col: Color = CqbHudStyle.CYAN if i < budget else CqbHudStyle.RED
			_dotted(ci, prev, p, col, minf(prev_y, p.y), true)
			prev = p
			prev_y = p.y
	for v: CqbUnit in battle.units:
		if v.dead or not bool(seen.get(v.cell, false)):
			continue
		var col2: Color = CqbHudStyle.CYAN
		if v.side == CqbUnit.Side.ENEMY:
			col2 = CqbHudStyle.RED if v.target else CqbHudStyle.AMBER
		elif v.id != selected_id:
			continue
		var ring: PackedVector2Array = IsoCqbPainter.diamond(v.cell, tw, 0.12)
		var gy: float = Iso.cell_center(v.cell, tw).y
		for j: int in 4:
			_dotted(ci, ring[j], ring[(j + 1) % 4], col2, gy)
	if battle.grid.in_bounds(cursor):
		var d: PackedVector2Array = IsoCqbPainter.diamond(cursor, tw)
		var cy: float = Iso.cell_center(cursor, tw).y
		var cc: Color = CqbHudStyle.HAZARD
		match cursor_mode():
			"attack":
				cc = CqbHudStyle.RED
			"interact":
				cc = CqbHudStyle.CYAN
		for m: int in 4:
			_dotted(ci, d[m], d[(m + 1) % 4], cc, cy, true)


func _dotted(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, ground_y: float, by_units: bool = false) -> void:
	var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		var q: Vector2 = Vector2(floorf(p.x), floorf(p.y))
		if int(q.x + q.y) % 2 != 0:
			continue
		if occluded(q + Vector2(0.5, 0.5), ground_y, by_units):
			ci.draw_rect(Rect2(q - Vector2(0, -1), Vector2.ONE), CqbHudStyle.INK)
			ci.draw_rect(Rect2(q, Vector2.ONE), col)


## How many dotted pixels the hidden-overlay pass would draw for the current path (tests).
func hidden_path_pixels() -> int:
	var n: int = 0
	var u: CqbUnit = battle.unit(selected_id) if battle != null and selected_id != "" else null
	if u == null:
		return 0
	var prev: Vector2 = Iso.cell_center(u.cell, tw)
	for c: Vector2i in path:
		var p: Vector2 = Iso.cell_center(c, tw)
		var steps: int = maxi(1, int(maxf(absf(p.x - prev.x), absf(p.y - prev.y))))
		for i: int in steps + 1:
			var q: Vector2 = prev.lerp(p, float(i) / float(steps)).floor()
			if int(q.x + q.y) % 2 == 0 and occluded(q + Vector2(0.5, 0.5), minf(prev.y, p.y), true):
				n += 1
		prev = p
	return n


## Screenshots: keep a unit in the reload pose.
func set_reload_hold(id: String) -> void:
	_work_left[id] = INF
	if battle != null and _units.has(id):
		var spr: IsoCrewSprite = _units[id] as IsoCrewSprite
		spr.anim = "reload"
		spr.refresh()


## 11x6 cuffs glyph (two linked rings), cyan on an ink backing, centred on `at`.
static func draw_cuffs(ci: CanvasItem, at: Vector2) -> void:
	var o: Vector2 = (at - Vector2(5, 3)).round()
	ci.draw_rect(Rect2(o - Vector2(1, 1), Vector2(13, 8)), CqbHudStyle.INK)
	for cx: float in [0.0, 6.0]:
		ci.draw_rect(Rect2(o + Vector2(cx + 1, 0), Vector2(3, 1)), CqbHudStyle.CYAN)
		ci.draw_rect(Rect2(o + Vector2(cx + 1, 5), Vector2(3, 1)), CqbHudStyle.CYAN)
		ci.draw_rect(Rect2(o + Vector2(cx, 1), Vector2(1, 4)), CqbHudStyle.CYAN)
		ci.draw_rect(Rect2(o + Vector2(cx + 4, 1), Vector2(1, 4)), CqbHudStyle.CYAN)
	ci.draw_rect(Rect2(o + Vector2(5, 2), Vector2(1, 2)), CqbHudStyle.CYAN.lightened(0.3))
