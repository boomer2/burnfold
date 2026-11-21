class_name CqbIsoBoard
extends Node2D
## ISO-5: the CQB map as a 2:1 iso board. Plan (0, 0) is this node's origin; the map view moves
## the node (camera). Layers: painted floor -> ground overlay (fog masks, move range, path,
## cover pips, rings, cursor) -> one y-sorted layer with wall / door / cover pieces and the
## crew (IsoCrewSprite, the ISO-3b model) -> top overlay (line of fire, tracers, markers).
## Visual only: reads the battle, never changes it.

const FADE_ALPHA: float = 0.4
const DIM: Color = Color(0.58, 0.6, 0.66)
const RANGE_FILL: Color = Color(0.16, 0.62, 0.78, 0.2)
const RANGE_EDGE: Color = Color(0.12, 0.7, 0.86, 1.0)
const FOG_SEEN: Color = Color(0.0, 0.0, 0.0, 0.45)
const SHIELD_FULL: Color = Color8(214, 222, 230)
const TURGAN_TW_BONUS: int = 4
const TRACER_SEC: float = 0.16
## HUD bands the camera keeps the map clear of (top bar, bottom panels).
const CAM_TOP: float = 22.0
const CAM_BOTTOM: float = 80.0

var tw: int = IsoCqbPainter.TW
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
	var fl: Dictionary = IsoCqbPainter.floor_image(g, tw)
	ext = fl["extent"]
	_floor.texture = ImageTexture.create_from_image(fl["image"])
	_floor.position = ext.position
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			match g.kind_at(c):
				CqbGrid.Kind.WALL:
					_add_piece(c, IsoCqbPainter.wall_image(g, c, tw), IsoCqbPainter.PIECE_WALL)
				CqbGrid.Kind.DOOR:
					var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN
					_add_piece(c, IsoCqbPainter.door_image(g, c, tw, open), IsoCqbPainter.PIECE_DOOR)
					_door_open[c] = open
				CqbGrid.Kind.COVER:
					_add_piece(c, IsoCqbPainter.cover_image(c, tw), IsoCqbPainter.PIECE_COVER)
				_:
					pass
	_built = true


func _add_piece(c: Vector2i, art: Dictionary, kind: String) -> Sprite2D:
	var spr: Sprite2D = Sprite2D.new()
	spr.centered = false
	spr.texture = ImageTexture.create_from_image(art["image"])
	spr.set_meta("used", Rect2((art["image"] as Image).get_used_rect()))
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
			spr.texture = ImageTexture.create_from_image(IsoCqbPainter.door_image(g, c, tw, open)["image"])
		_door_open[c] = open


func _is_down(u: CqbUnit) -> bool:
	return u.downed or u.knocked_out or u.surrendered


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
		var want: String = "dead" if _is_down(u) else ("work" if _work_left.has(u.id) else "idle")
		spr.anim = want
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
		if s3 != null and s3.anim == "work":
			s3.anim = "idle"
	if not _effects.is_empty():
		var keep: Array[Dictionary] = []
		for e: Dictionary in _effects:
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
				_effects.append({"kind": "tracer", "t": TRACER_SEC,
						"from": chest(u.cell), "to": chest(t.cell), "hit": bool(res.get("hit", true))})
		CqbAction.RELOAD:
			_work_left[unit_id] = 0.6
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


## Arrow keys follow the screen. A screen direction lies between two plan axes (45 degrees
## each way); the step alternates between them by cell parity, so every cell is reachable,
## two presses make one exact screen-direction diagonal, and opposite keys undo each other.
static func key_step(from: Vector2i, d: Vector2i) -> Vector2i:
	if d == Vector2i.ZERO:
		return d
	var v: Vector2 = Iso.screen_dir_to_plan(Vector2(d))
	var a: Vector2i = Vector2i(signi(roundi(v.x * 2.0)), 0)
	var b: Vector2i = Vector2i(0, signi(roundi(v.y * 2.0)))
	if a == Vector2i.ZERO:
		return b
	if b == Vector2i.ZERO:
		return a
	var odd: bool = posmod(from.x + from.y, 2) == 1
	# Pairs: right (1,0)/(0,-1), left (0,1)/(-1,0), up (-1,0)/(0,-1), down (0,1)/(1,0).
	var first: Vector2i = a
	var second: Vector2i = b
	if (d.x < 0 and d.y == 0) or (d.x == 0 and d.y > 0):
		first = b
		second = a
	return second if odd else first


## Camera: board offset that keeps `focus` (board px) in view, clamped to the board plus the
## HUD bands; boards smaller than the view are centred.
func camera_offset(focus: Vector2, view: Vector2) -> Vector2:
	var b: Rect2 = seen_bounds()
	var lo: Vector2 = b.position - Vector2(8.0, CAM_TOP)
	var hi: Vector2 = b.end + Vector2(8.0, CAM_BOTTOM)
	var cam: Vector2 = Vector2.ZERO
	for axis: int in 2:
		var span: float = hi[axis] - lo[axis]
		if span <= view[axis]:
			cam[axis] = lo[axis] - (view[axis] - span) * 0.5
		else:
			cam[axis] = clampf(focus[axis] - view[axis] * 0.5, lo[axis], hi[axis] - view[axis])
	return -cam.round()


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
	for e: Dictionary in _effects:
		if str(e["kind"]) == "tracer":
			var a: Vector2 = e["from"]
			var b: Vector2 = e["to"]
			pix_line(ci, a, b, Color(1.0, 0.92, 0.6, 0.9))
			ci.draw_rect(Rect2(a - Vector2(2, 2), Vector2(4, 4)), Color(1.0, 0.85, 0.4))
			ci.draw_rect(Rect2(a - Vector2(1, 3), Vector2(2, 6)), Color(1.0, 0.95, 0.75))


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
