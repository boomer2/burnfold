class_name CqbTopBoard
extends Node2D
## Art-QM-1: the default CQB board, seen from above. 16px tiles; walls are a top face plus a
## short south face (QmTilePainter); units are 3/4 slice-stacked figures (QmCrewPainter,
## Art-QM-6) y-sorted on the deck. Same public surface as CqbIsoBoard (sync, play_action,
## cell_at, camera, move range, line of fire, shot fx) so the screen and the iso HUD drive either.
## Art-QM-2/3/4 (QmLight): flashlight cones, room lamps, 7 dithered light levels, three-state fog.
## Art-QM-5: the deck, wall, door and fog colours come from a sector palette (QmPalettes).
## Art-QM-7: permanent decals (QmDecals) in a layer under the light overlay. Remembered doors keep
## the state they were last seen in.
## Visual only: reads the battle, never changes it.

const T: int = QmTilePainter.T
const DIM: Color = CqbIsoBoard.DIM
## Art-QM-8: a light fill (the edge line carries the range) so the flashlight cones stay readable.
const RANGE_FILL: Color = Color(0.16, 0.62, 0.78, 0.07)
const RANGE_EDGE: Color = CqbIsoBoard.RANGE_EDGE
const FOG_SEEN: Color = CqbIsoBoard.FOG_SEEN
const VOID: Color = Color8(6, 7, 10)
const SHIELD_FULL: Color = CqbIsoBoard.SHIELD_FULL
const SHOT_FX_SEC: float = CqbIsoBoard.SHOT_FX_SEC
const RELOAD_SEC: float = CqbIsoBoard.RELOAD_SEC
const CAM_RATE: float = CqbIsoBoard.CAM_RATE
const CAM_COMFORT: float = CqbIsoBoard.CAM_COMFORT
## Shot effects are drawn at this tile width (IsoFxPainter scales by it).
const FX_TW: int = 24
## Chest height over the feet (px).
const CHEST: float = 7.0

var tw: int = T
var zoom: int = clampi(start_zoom, ZOOM_MIN, ZOOM_MAX)
var hull: String = IsoCqbPainter.HULL_FOE
var battle: CqbBattle
var seen: Dictionary = {}
var visible_now: Dictionary = {}
var cursor: Vector2i = Vector2i.ZERO
var path: Array[Vector2i] = []
var selected_id: String = ""
var font: Font
var ext: Rect2 = Rect2()
var sfx: ShotSfx
var feel: BoardFeel = BoardFeel.new()

## Dev / test override of the sector palette ("" = pick from the battle; `--cqb-sector=<id>`).
static var force_palette: String = ""
var palette_id: String = QmPalettes.FALLBACK
var _pal: Dictionary = QmTilePainter.PAL
var _shade: Color = QmLight.SHADOW
var _memory: Color = QmLight.REMEMBERED
var _decal: Sprite2D
var _decal_img: Image
var _decals: Array[Dictionary] = []
var _deck: Sprite2D
var _deck_img: Image
var _fog: Sprite2D
var _fog_img: Image
var _field: PackedFloat32Array = PackedFloat32Array()
var _lamps: Array[Dictionary] = []
var _lamp_patch: Dictionary = {}   # lamp index -> patch (cached until a door changes)
var _vis_sig: int = 0
var _light_sig: String = ""
var _light_runs: int = 0
var _unit_light: Dictionary = {}   # unit id -> stepped level at its cell
var _ground: _Layer
var _sorted: Node2D
var _top: _Layer
var _door_open: Dictionary = {}  # Vector2i -> bool shown
var _units: Dictionary = {}      # unit id -> QmCrewSprite
var _stack_props: Array[QmStackProp] = []   # sprite-stacking pilot (dev flag only)
var _retro_floor: Sprite2D
var _retro_props: Array[Sprite2D] = []
var _retro_img: Image
var _queues: Dictionary = {}     # unit id -> Array[Vector2] waypoints still to walk
var _work_left: Dictionary = {}  # unit id -> seconds of the reload pose
var _effects: Array[Dictionary] = []
var _range: Dictionary = {}
var _range_key: String = ""
var _built: bool = false
var _cam_pos: Vector2 = Vector2.ZERO
var _cam_ready: bool = false
var _manual: bool = false
var _pan: Vector2 = Vector2.ZERO
var _fast: float = 0.0
var _look_id: String = ""
var _look_left: float = 0.0


class _Layer:
	extends Node2D
	var painter: Callable

	func _draw() -> void:
		if painter.is_valid():
			painter.call(self)


func _init() -> void:
	name = "TopBoard"
	scale = Vector2(zoom, zoom)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_deck = Sprite2D.new()
	_deck.name = "Deck"
	_deck.centered = false
	add_child(_deck)
	_decal = Sprite2D.new()
	_decal.name = "Decals"
	_decal.centered = false
	add_child(_decal)
	_fog = Sprite2D.new()
	_fog.name = "Fog"
	_fog.centered = false
	add_child(_fog)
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


func build(b: CqbBattle) -> void:
	if b != battle:
		_decals.clear()  # decals belong to one battle
	battle = b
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
	set_palette(pick_palette())
	_deck_img = QmTilePainter.deck_image(g, _pal)
	_deck.texture = ImageTexture.create_from_image(_deck_img)
	var bs: Vector2i = QmTilePainter.board_size(g)
	_decal_img = Image.create(bs.x, bs.y, false, Image.FORMAT_RGBA8)
	for d: Dictionary in _decals:
		QmDecals.paint(_decal_img, d)
	_decal.texture = ImageTexture.create_from_image(_decal_img)
	ext = Rect2(Vector2.ZERO, Vector2(QmTilePainter.board_size(g)))
	for c: Vector2i in g.door_cells():
		_door_open[c] = g.door_state(c) == CqbGrid.DoorState.OPEN
	_lamps = QmLight.room_lamps(g)
	_lamp_patch.clear()
	_light_sig = ""
	_field = QmLight.new_field(g)
	_fog_img = null
	_build_retro()
	_built = true


func deck_image() -> Image:
	return _deck_img


## Retro tiles sit over the procedural deck (which stays in deck_image for the palette tests).
func _build_retro() -> void:
	for n: Sprite2D in _retro_props:
		n.free()
	_retro_props.clear()
	if battle == null:
		return
	if _retro_floor == null:
		_retro_floor = Sprite2D.new()
		_retro_floor.name = "RetroFloor"
		_retro_floor.centered = false
		_retro_floor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_retro_floor)
		move_child(_retro_floor, _deck.get_index() + 1)
	_rebake_retro()
	for spec: Dictionary in RetroCqb.props(battle.grid):
		var tex: Texture2D = RetroArt.texture(str(spec["id"]))
		if tex == null:
			continue
		var spr: Sprite2D = Sprite2D.new()
		spr.name = "RetroProp"
		spr.centered = false
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.texture = tex
		spr.offset = -Vector2(tex.get_width() * 0.5, tex.get_height())
		spr.position = spec["at"]
		spr.set_meta("cell", spec["cell"])
		_sorted.add_child(spr)
		_retro_props.append(spr)
	_deck.visible = _retro_floor.texture == null


func _rebake_retro() -> void:
	if battle == null or _retro_floor == null:
		return
	_retro_img = RetroCqb.bake(battle.grid, _door_open)
	if _retro_floor.texture == null:
		_retro_floor.texture = ImageTexture.create_from_image(_retro_img)
	else:
		(_retro_floor.texture as ImageTexture).update(_retro_img)


func _sync_retro_props() -> void:
	for spr: Sprite2D in _retro_props:
		var c: Vector2i = spr.get_meta("cell")
		spr.visible = bool(seen.get(c, false))


func unit_sprite(id: String) -> QmCrewSprite:
	return _units.get(id, null) as QmCrewSprite


func unit_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in _units.keys():
		out.append(str(k))
	return out


static func cell_center(c: Vector2i) -> Vector2:
	return QmTilePainter.cell_center(c)


func sync(p_seen: Dictionary, p_visible: Dictionary, p_cursor: Vector2i, p_path: Array[Vector2i], p_selected: String) -> void:
	seen = p_seen
	visible_now = p_visible
	cursor = p_cursor
	path = p_path
	if p_selected != selected_id:
		recentre()
	selected_id = p_selected
	if battle == null:
		return
	if not _built:
		build(battle)
	_vis_sig = hash([seen.hash(), visible_now.hash()])
	_sync_doors()
	_sync_units()
	_sync_stack_props()
	_sync_retro_props()
	_refresh_light()
	_ground.queue_redraw()
	_top.queue_redraw()


func _sync_doors() -> void:
	var g: CqbGrid = battle.grid
	var dirty: bool = false
	for c: Vector2i in g.door_cells():
		# A remembered door (seen before, not in view now) keeps the state it was last seen in.
		if bool(seen.get(c, false)) and not bool(visible_now.get(c, false)):
			continue
		var open: bool = g.door_state(c) == CqbGrid.DoorState.OPEN
		if bool(_door_open.get(c, not open)) == open:
			continue
		QmTilePainter.paint_cell(_deck_img, g, c, _pal, 1 if open else 0)
		_door_open[c] = open
		dirty = true
	if dirty:
		(_deck.texture as ImageTexture).update(_deck_img)
		_lamp_patch.clear()  # a door opening or closing moves the shadows
		_rebake_retro()


func door_shown_open(c: Vector2i) -> bool:
	return bool(_door_open.get(c, false))


## Pose for a unit: lying when down or out, kneeling when surrendered or restrained or
## reloading, else standing (QmCrewPainter.POSES).
func pose_for(u: CqbUnit) -> String:
	if u.downed or u.knocked_out:
		return "dead"
	if u.restrained or u.surrendered or _work_left.has(u.id):
		return "kneel"
	return "idle"


func _sync_units() -> void:
	var live: Dictionary = {}
	var crew_n: int = 0
	for u: CqbUnit in battle.units:
		var slot: int = crew_n
		if u.side != CqbUnit.Side.ENEMY:
			crew_n += 1
		if u.dead and not u.turret:
			continue
		live[u.id] = true
		var spr: QmCrewSprite = _units.get(u.id, null) as QmCrewSprite
		if spr == null:
			spr = _spawn(u, slot)
		if not _queues.has(u.id) and not spr.is_walking():
			spr.go_to(cell_center(u.cell))
		spr.visible = QmLight.unit_shown(u.side == CqbUnit.Side.ENEMY, seen, visible_now, u.cell)
		if u.turret and spr.has_node("stack_turret"):
			# T6/T7: a wreck stays at the cell (visual only; dead turrets do not occupy or block sight).
			var gun: QmStackProp = spr.get_node("stack_turret") as QmStackProp
			gun.art_id = "turret_wreck" if u.dead else "turret"
			gun.set_frame(u.facing)
			gun.queue_redraw()
		if u.dead:
			continue
		spr.pose = pose_for(u)
		if u.side != CqbUnit.Side.ENEMY:
			spr.tag = crew_n
			spr.tag_selected = u.id == selected_id
		spr.refresh()
	for id: Variant in _units.keys():
		if not live.has(str(id)):
			(_units[id] as Node).queue_free()
			_units.erase(id)
			_queues.erase(id)


## Sprite-stacking pilot: a baked prop (crate, barrel, console) or a turret (`aims`) standing in
## `at`. Visual only; the sim has no turret unit, so a turret just turns toward the nearest
## visible hostile. Shown once the cell has been seen.
func add_stack_prop(art_id: String, at: Vector2i, aims: bool = false, face: int = 0) -> QmStackProp:
	var p: QmStackProp = QmStackProp.new()
	p.art_id = art_id
	p.cell = at
	p.aims = aims
	p.frame = posmod(face, StackArt.DIRS)
	p.name = "stack_%s_%d_%d" % [art_id, at.x, at.y]
	p.position = cell_center(at)
	p.visible = false
	_sorted.add_child(p)
	_stack_props.append(p)
	if battle != null and _built:
		_sync_stack_props()
		_apply_unit_light()
	return p


## A turret's gun kicks back after it fires (visual only). `hold` freezes the pose for dev previews.
func kick_turret(unit_id: String, hold: bool = false) -> void:
	var spr: QmCrewSprite = _units.get(unit_id, null) as QmCrewSprite
	if spr != null and spr.has_node("stack_turret"):
		(spr.get_node("stack_turret") as QmStackProp).kick(QmStackProp.RECOIL_SEC, hold)


func stack_props() -> Array[QmStackProp]:
	return _stack_props


func _sync_stack_props() -> void:
	for p: QmStackProp in _stack_props:
		p.visible = bool(seen.get(p.cell, false))
		if not p.aims or battle == null:
			continue
		var best: Vector2i = Vector2i(-1, -1)
		var best_d: int = 1 << 30
		for u: CqbUnit in battle.units:
			if u.side != CqbUnit.Side.ENEMY or u.dead or not bool(visible_now.get(u.cell, false)):
				continue
			var d: int = (u.cell - p.cell).length_squared()
			if d < best_d:
				best_d = d
				best = u.cell
		if best != Vector2i(-1, -1):
			var dv: Vector2 = Vector2(best - p.cell)
			p.set_frame(StackArt.frame_of(atan2(dv.y, dv.x)))


func _spawn(u: CqbUnit, slot: int) -> QmCrewSprite:
	var spr: QmCrewSprite = QmCrewSprite.new()
	spr.look = QmCrewPainter.look_for_unit(u, slot)
	spr.retro_role = RetroCqb.role_for(u, slot)
	# Crew face into the ship (+x); boarders face the airlock (-x).
	spr.dir8 = 4 if u.side == CqbUnit.Side.ENEMY else 0
	spr.name = "unit_" + u.id
	_sorted.add_child(spr)
	if u.turret:
		# T1: a turret is drawn by its baked 16-direction sheet. The crew sprite stays as its anchor
		# (position, light, visibility) and is not drawn itself.
		spr.self_modulate = Color(1, 1, 1, 0)
		var gun: QmStackProp = QmStackProp.new()
		gun.name = "stack_turret"
		gun.art_id = "turret"
		gun.cell = u.cell
		gun.frame = u.facing
		spr.add_child(gun)
	spr.snap_to(cell_center(u.cell))
	spr.refresh()
	_units[u.id] = spr
	return spr


func _process(delta: float) -> void:
	if battle == null:
		return
	if _built and _light_state() != _light_sig:
		_refresh_light()  # a figure turned or a door moved between syncs
	feel.tick(delta)
	var vis: float = feel.visual_delta(delta)
	for id: Variant in _queues.keys():
		var spr: QmCrewSprite = _units.get(id, null) as QmCrewSprite
		if spr == null or spr.is_walking():
			continue
		var q: Array = _queues[id]
		if q.is_empty():
			_queues.erase(id)
			continue
		spr.go_to(q.pop_front())
	var done: Array[String] = []
	for id2: Variant in _work_left.keys():
		var left: float = float(_work_left[id2]) - vis
		if left <= 0.0:
			done.append(str(id2))
		else:
			_work_left[id2] = left
	for id3: String in done:
		_work_left.erase(id3)
		var u3: CqbUnit = battle.unit(id3)
		var s3: QmCrewSprite = _units.get(id3, null) as QmCrewSprite
		if s3 != null and u3 != null:
			s3.pose = pose_for(u3)
	if not _effects.is_empty():
		var keep: Array[Dictionary] = []
		for e: Dictionary in _effects:
			if bool(e.get("frozen", false)):
				keep.append(e)
				continue
			e["t"] = float(e["t"]) - vis
			if float(e["t"]) > 0.0:
				keep.append(e)
		_effects = keep
		_top.queue_redraw()


func _play_shot_sounds(hit: bool) -> void:
	if sfx == null:
		sfx = ShotSfx.new()
		add_child(sfx)
	sfx.play("cqb_shot")
	if is_inside_tree():
		get_tree().create_timer(0.1).timeout.connect(func() -> void:
			if is_instance_valid(sfx):
				sfx.play("hit" if hit else "miss"))


func play_action(unit_id: String, action: Dictionary, res: Dictionary, prev_path: Array[Vector2i]) -> void:
	if battle == null or not bool(res.get("ok", false)):
		return
	var u: CqbUnit = battle.unit(unit_id)
	if u == null:
		return
	var spr: QmCrewSprite = _units.get(unit_id, null) as QmCrewSprite
	if spr == null:
		spr = _spawn(u, _slot_of(u))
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
				q.append(cell_center(c))
			_queues[unit_id] = q
		CqbAction.SHOOT:
			var t: CqbUnit = battle.unit(str(action.get("target", "")))
			if t != null:
				if t.cell != u.cell:
					spr.dir8 = QmCrewPainter.dir_of(Vector2(t.cell - u.cell))
				spr.retro_fire = 0.36
				_effects.append(shot_fx(u.cell, t.cell, bool(res.get("hit", false)), battle.turn * 31 + u.ammo))
				kick_turret(unit_id)
				_play_shot_sounds(bool(res.get("hit", false)))
				record_combat(unit_id, action, res)
				if not (res.get("dead_units", []) as Array).is_empty() or not (res.get("downed_units", []) as Array).is_empty():
					feel.punch()
				var puffed: Dictionary = {}
				for did: Variant in res.get("dead_units", []):
					var id: String = str(did)
					if puffed.has(id):
						continue
					puffed[id] = true
					var du: CqbUnit = battle.unit(id)
					if du != null and du.turret:
						_effects.append(wreck_puff(du.cell))
		CqbAction.RELOAD:
			_work_left[unit_id] = RELOAD_SEC
			spr.pose = "kneel"
		_:
			pass
	spr.refresh()
	_top.queue_redraw()


# --------------------------------------------------- palette and decals ----

## Art-QM-5: the palette for this battle (QmPalettes.pick on the setup, hull and enemy types).
func pick_palette() -> String:
	if QmPalettes.has(force_palette):
		return force_palette
	if battle == null:
		return QmPalettes.default_id()
	var types: Array = []
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY:
			types.append(u.enemy_type)
	return QmPalettes.pick(battle.setup, "own" if hull == IsoCqbPainter.HULL_OWN else "foe", types)


func set_palette(id: String) -> void:
	palette_id = id if QmPalettes.has(id) else QmPalettes.default_id()
	_pal = QmPalettes.colors(palette_id)
	_shade = QmPalettes.shade(palette_id)
	_memory = QmPalettes.memory(palette_id)


func palette() -> Dictionary:
	return _pal


func memory_tint() -> Color:
	return _memory


func shade_tint() -> Color:
	return _shade


func decals() -> Array[Dictionary]:
	return _decals


func decal_image() -> Image:
	return _decal_img


## Art-QM-7: stamp the decals of one accepted action (shots; the enemy turn calls this too).
## The variant is seeded from the battle seed and the shot itself, so a replay paints the same.
func record_combat(unit_id: String, action: Dictionary, res: Dictionary) -> void:
	if battle == null or not bool(res.get("ok", false)) or str(action.get("kind", "")) != CqbAction.SHOOT:
		return
	var u: CqbUnit = battle.unit(unit_id)
	var t: CqbUnit = battle.unit(str(action.get("target", "")))
	if u == null or t == null:
		return
	var seed: int = QmDecals.seed_of([int(battle.setup.get("seed", 0)), battle.turn, unit_id, t.id, u.ammo, int(res.get("roll", 0))])
	var add: Array[Dictionary] = QmDecals.from_shot(battle.grid, u.cell, t.cell, t.id, res, seed)
	_decals.append_array(add)
	if _decal_img != null:
		for d: Dictionary in add:
			QmDecals.paint(_decal_img, d)
		(_decal.texture as ImageTexture).update(_decal_img)


func _slot_of(u: CqbUnit) -> int:
	var n: int = 0
	for o: CqbUnit in battle.units:
		if o == u:
			return n
		if o.side != CqbUnit.Side.ENEMY:
			n += 1
	return n


func settle() -> void:
	for id: Variant in _queues.keys():
		var spr: QmCrewSprite = _units.get(id, null) as QmCrewSprite
		var q: Array = _queues[id]
		if spr != null and not q.is_empty():
			var last: Vector2 = q[q.size() - 1]
			var prev: Vector2 = q[q.size() - 2] if q.size() > 1 else spr.position
			if last.distance_to(prev) > 0.5:
				spr.dir8 = QmCrewPainter.dir_of(last - prev)
	_queues.clear()
	_look_left = 0.0  # a finished scene: the enemy-turn glance is over
	for id2: Variant in _units.keys():
		var u: CqbUnit = battle.unit(str(id2)) if battle != null else null
		if u != null:
			var s: QmCrewSprite = _units[id2] as QmCrewSprite
			s.snap_to(cell_center(u.cell))
			s.refresh()
	_ground.queue_redraw()
	_top.queue_redraw()


func effects() -> Array[Dictionary]:
	return _effects


func chest(c: Vector2i) -> Vector2:
	return cell_center(c) - Vector2(0.0, CHEST)


## Figures first (front-most unit whose painted pixels are under the pointer), then the tile.
func cell_at(local: Vector2) -> Vector2i:
	var best: QmCrewSprite = null
	var best_id: String = ""
	for id: Variant in _units.keys():
		var spr: QmCrewSprite = _units[id] as QmCrewSprite
		if not spr.visible or not spr.covers(local):
			continue
		if best == null or spr.position.y > best.position.y:
			best = spr
			best_id = str(id)
	if best != null:
		var u: CqbUnit = battle.unit(best_id)
		if u != null:
			return u.cell
	return QmTilePainter.cell_at(local)


func is_faded(_c: Vector2i) -> bool:
	return false


# ----------------------------------------------------------------- camera ----
## Art-QM zoom/camera: the board node is scaled by a whole number (1x-3x, default 2x) and kept
## on whole screen pixels, so the deck, light dither and fog stay crisp (nearest filter, no
## sub-pixel shimmer). The camera is a screen-space offset: it centres the selected unit, eases
## after it, jumps quickly on a selection change, and can be panned by hand until the next key
## or selection. Everything is clamped to the map plus a margin; small maps sit centred.

const ZOOM_MIN: int = 1
const ZOOM_MAX: int = 3
## Zoom a new board starts at (remembered across battles for the session).
static var start_zoom: int = 2
## Margin beyond the map edge the camera may show (board px).
const CAM_MARGIN: float = 16.0
const CAM_FAST_RATE: float = 18.0
const CAM_FAST_SEC: float = 0.4
const LOOK_SEC: float = 1.4


## Art-QM-8: the board may use the whole screen (the HUD is thin plates in the corners).
static func free_rect(view: Vector2) -> Rect2:
	return Rect2(0.0, 2.0, maxf(64.0, view.x), maxf(64.0, view.y - 4.0))


## Board-local point -> this board's parent space (the map view) and back.
func to_screen(p: Vector2) -> Vector2:
	return position + p * float(zoom)


func to_board(p: Vector2) -> Vector2:
	return (p - position) / float(zoom)


## A board-space rect in the parent's space.
func rect_to_screen(r: Rect2) -> Rect2:
	return Rect2(to_screen(r.position), r.size * float(zoom))


func set_zoom(z: int, view: Vector2 = Vector2(640, 360)) -> bool:
	var nz: int = clampi(z, ZOOM_MIN, ZOOM_MAX)
	if nz == zoom:
		return false
	var free: Rect2 = free_rect(view)
	var world: Vector2 = (free.get_center() - _cam_pos) / float(zoom)  # board point at the view centre
	zoom = nz
	start_zoom = nz
	scale = Vector2(zoom, zoom)
	if _manual:
		_pan = clamp_offset(free.get_center() - world * float(zoom), view)
	_cam_pos = follow_target(view)
	_cam_ready = true
	position = (_cam_pos + Vector2(feel.offset())).round()
	return true


## The map plus a margin, board px.
func camera_bounds() -> Rect2:
	return ext.grow(CAM_MARGIN) if ext.size.x > 0.0 else Rect2(0, 0, 640, 360)


## Clamp a camera offset (screen px): centred on an axis when the map is smaller than the
## view, else inside the map's edges.
func clamp_offset(o: Vector2, view: Vector2) -> Vector2:
	var b: Rect2 = camera_bounds()
	var free: Rect2 = free_rect(view)
	var out: Vector2 = o
	for axis: int in 2:
		var size_px: float = b.size[axis] * float(zoom)
		if size_px <= free.size[axis]:
			out[axis] = free.get_center()[axis] - b.get_center()[axis] * float(zoom)
		else:
			out[axis] = clampf(o[axis], free.end[axis] - b.end[axis] * float(zoom), free.position[axis] - b.position[axis] * float(zoom))
	return out.round()


## The offset that puts a board point in the middle of the view (clamped).
func camera_offset(focus: Vector2, view: Vector2) -> Vector2:
	return clamp_offset(free_rect(view).get_center() - focus * float(zoom), view)


## Where the camera wants to be: the manual pan, else centred on the focus.
func follow_target(view: Vector2) -> Vector2:
	if _manual:
		return clamp_offset(_pan, view)
	return camera_offset(focus_point(), view)


func update_camera(view: Vector2, delta: float) -> Vector2:
	if not _cam_ready:
		_cam_pos = follow_target(view)
		_cam_ready = true
	elif delta > 0.0:
		_fast = maxf(0.0, _fast - delta)
		_look_left = maxf(0.0, _look_left - delta)
		var target: Vector2 = follow_target(view)
		var rate: float = CAM_FAST_RATE if _fast > 0.0 else CAM_RATE
		_cam_pos = _cam_pos.lerp(target, 1.0 - exp(-rate * delta))
		if _cam_pos.distance_to(target) < 0.5:
			_cam_pos = target
	return (_cam_pos + Vector2(feel.offset())).round()


func snap_camera(view: Vector2) -> Vector2:
	_cam_pos = follow_target(view)
	_cam_ready = true
	return _cam_pos


func camera_settled(view: Vector2) -> bool:
	return _cam_ready and _cam_pos.distance_to(follow_target(view)) < 0.5


func is_manual() -> bool:
	return _manual


## Hand panning (middle-drag, edge-pan, Shift+arrows): `d` screen px, applied at once.
func pan_by(d: Vector2, view: Vector2) -> void:
	if not _manual:
		_manual = true
		_pan = _cam_pos
	_pan = clamp_offset(_pan + d, view)
	_cam_pos = _pan
	_cam_ready = true


## Back to following the selected unit (any key, any selection change), at a quick pace.
func recentre() -> void:
	_manual = false
	_look_left = 0.0
	_fast = CAM_FAST_SEC


## Enemy turn: look at a visible enemy for a moment, then go back to the squad.
func look_at_id(id: String) -> void:
	if not _units.has(id):
		return
	_manual = false
	_look_id = id
	_look_left = LOOK_SEC
	_fast = CAM_FAST_SEC


## A cursor moved by key: pan just enough to keep it inside the view.
func ensure_cursor_visible(view: Vector2, pad: float = 28.0) -> void:
	var o: Vector2 = follow_target(view)
	var c: Vector2 = cell_center(cursor) * float(zoom) + o
	var free: Rect2 = free_rect(view).grow(-pad)
	var shift: Vector2 = Vector2.ZERO
	for axis: int in 2:
		if c[axis] < free.position[axis]:
			shift[axis] = free.position[axis] - c[axis]
		elif c[axis] > free.end[axis]:
			shift[axis] = free.end[axis] - c[axis]
	if shift != Vector2.ZERO:
		_manual = true
		_pan = clamp_offset(o + shift, view)


## Pixel bounds of the seen cells (plus head room for figures on the top row).
func seen_bounds() -> Rect2:
	if battle == null or seen.is_empty():
		return ext
	var lo: Vector2i = Vector2i(1048576, 1048576)
	var hi: Vector2i = Vector2i(-1048576, -1048576)
	var any: bool = false
	for k: Variant in seen.keys():
		var c: Vector2i = k
		if not battle.grid.in_bounds(c):
			continue
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		any = true
	if not any:
		return ext
	return Rect2(Vector2(lo * T) - Vector2(0, 8), Vector2((hi - lo + Vector2i.ONE) * T) + Vector2(0, 8))


## The board point the camera centres: the unit being looked at (enemy turn), else the
## selected unit's body, else the cursor tile.
func focus_point() -> Vector2:
	if _look_left > 0.0:
		var look: QmCrewSprite = _units.get(_look_id, null) as QmCrewSprite
		if look != null and look.visible:
			return look.position - Vector2(0.0, CHEST)
	var spr: QmCrewSprite = _units.get(selected_id, null) as QmCrewSprite
	if spr != null:
		return spr.position - Vector2(0.0, CHEST)
	return cell_center(cursor)


# ------------------------------------------------------------- move range ----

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

static func _cell_rect(c: Vector2i, inset: float = 0.0) -> Rect2:
	return QmTilePainter.cell_rect(c).grow(-inset)


static func _box(ci: CanvasItem, r: Rect2, col: Color) -> void:
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), col)
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), col)
	ci.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), col)
	ci.draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), col)


## Corner brackets (`n` px arms) on a rect.
static func _brackets(ci: CanvasItem, r: Rect2, col: Color, n: float = 4.0) -> void:
	var p: Vector2 = r.position
	var e: Vector2 = r.end - Vector2.ONE
	for c: Vector2 in [p, Vector2(e.x, p.y), Vector2(p.x, e.y), e]:
		var sx: float = 1.0 if c.x == p.x else -1.0
		var sy: float = 1.0 if c.y == p.y else -1.0
		ci.draw_rect(Rect2(Vector2(minf(c.x, c.x + sx * (n - 1)), c.y), Vector2(n, 1)), col)
		ci.draw_rect(Rect2(Vector2(c.x, minf(c.y, c.y + sy * (n - 1))), Vector2(1, n)), col)


func _draw_ground(ci: CanvasItem) -> void:
	if battle == null:
		return
	var rng: Dictionary = move_range()
	var sel: CqbUnit = battle.unit(selected_id) if selected_id != "" else null
	for k: Variant in rng.keys():
		var c2: Vector2i = k
		var r: Rect2 = _cell_rect(c2)
		ci.draw_rect(r, RANGE_FILL)
		for n: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var nc: Vector2i = c2 + n
			if rng.has(nc) or (sel != null and sel.cell == nc):
				continue
			var edge: Rect2
			match n:
				Vector2i(0, -1):
					edge = Rect2(r.position, Vector2(T, 1))
				Vector2i(0, 1):
					edge = Rect2(r.position + Vector2(0, T - 1), Vector2(T, 1))
				Vector2i(-1, 0):
					edge = Rect2(r.position, Vector2(1, T))
				_:
					edge = Rect2(r.position + Vector2(T - 1, 0), Vector2(1, T))
			ci.draw_rect(edge, RANGE_EDGE)
	for u: CqbUnit in battle.units:
		if u.dead or not is_shown(u):
			continue
		var ring: Rect2 = _cell_rect(u.cell, 1.0)
		if u.side == CqbUnit.Side.ENEMY:
			_brackets(ci, ring, CqbHudStyle.RED if u.target else CqbHudStyle.AMBER, 3.0)
		elif u.id == selected_id:
			_box(ci, ring, CqbHudStyle.CYAN)
			_box(ci, ring.grow(-1.0), Color(CqbHudStyle.CYAN, 0.4))
		else:
			_brackets(ci, ring, Color(CqbHudStyle.CYAN, 0.6), 3.0)
	_draw_path(ci)
	_draw_cover_pips(ci)
	_draw_cursor(ci)


func _draw_path(ci: CanvasItem) -> void:
	var u: CqbUnit = battle.unit(selected_id) if selected_id != "" else null
	if u == null or path.is_empty():
		return
	var budget: int = u.ap * battle.cells_per_ap(u) + u.move_left
	var prev: Vector2 = cell_center(u.cell)
	for i: int in path.size():
		var p: Vector2 = cell_center(path[i])
		var col: Color = CqbHudStyle.CYAN if i < budget else CqbHudStyle.RED
		CqbIsoBoard.pix_line(ci, prev + Vector2(0, 1), p + Vector2(0, 1), CqbHudStyle.INK)
		CqbIsoBoard.pix_line(ci, prev, p, col)
		prev = p
	for j: int in path.size():
		var q: Vector2 = cell_center(path[j])
		var col2: Color = CqbHudStyle.CYAN if j < budget else CqbHudStyle.RED
		ci.draw_rect(Rect2(q - Vector2(2, 1), Vector2(4, 3)), CqbHudStyle.INK)
		ci.draw_rect(Rect2(q - Vector2(1, 0), Vector2(2, 1)), col2)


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
	for n: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var nc: Vector2i = c + n
		if not g.in_bounds(nc):
			continue
		var full: bool = g.kind_at(nc) == CqbGrid.Kind.WALL or (g.kind_at(nc) == CqbGrid.Kind.DOOR and g.door_state(nc) == CqbGrid.DoorState.CLOSED)
		if not full and not g.is_low_cover(nc):
			continue
		out.append({"at": cell_center(c) + Vector2(n) * 6.0, "full": full, "dir": n})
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


func cursor_color() -> Color:
	match cursor_mode():
		"attack":
			return CqbHudStyle.RED
		"interact":
			return CqbHudStyle.CYAN
	return CqbHudStyle.HAZARD


func _draw_cursor(ci: CanvasItem) -> void:
	if battle == null or not battle.grid.in_bounds(cursor):
		return
	var col: Color = cursor_color()
	var r: Rect2 = _cell_rect(cursor)
	ci.draw_rect(r, Color(col, 0.14))
	_box(ci, Rect2(r.position + Vector2(0, 1), r.size), CqbHudStyle.INK)
	_box(ci, r, col)
	_brackets(ci, r.grow(1.0), col.lightened(0.3), 4.0)


func _draw_top(ci: CanvasItem) -> void:
	if battle == null:
		return
	_draw_line_of_fire(ci)
	for u: CqbUnit in battle.units:
		if u.dead or not u.target or not is_shown(u):
			continue
		var spr: QmCrewSprite = _units.get(u.id, null) as QmCrewSprite
		if spr == null:
			continue
		var top: Vector2 = target_marker_at(spr)
		_poly(ci, [top + Vector2(0, -5), top + Vector2(5, 0), top + Vector2(0, 5), top + Vector2(-5, 0)], CqbHudStyle.INK)
		_poly(ci, [top + Vector2(0, -4), top + Vector2(4, 0), top + Vector2(0, 4), top + Vector2(-4, 0)], CqbHudStyle.AMBER)
		ci.draw_rect(Rect2(top - Vector2(1, 1), Vector2(2, 2)), CqbHudStyle.INK)
	for v: CqbUnit in battle.units:
		if v.dead or not v.restrained or not is_shown(v):
			continue
		var vs: QmCrewSprite = _units.get(v.id, null) as QmCrewSprite
		if vs != null:
			CqbIsoBoard.draw_cuffs(ci, vs.body_rect().position + Vector2(vs.body_rect().size.x * 0.5, -5.0))
	for e: Dictionary in _effects:
		if str(e["kind"]) == "tracer":
			CqbIsoBoard.draw_shot_fx(ci, e)
			RetroCqb.draw_shot(ci, e)
		elif str(e["kind"]) == "puff":
			_draw_puff(ci, e)


## A short burst of fire and soot at `e.at`, fading over WRECK_PUFF_SEC.
func _draw_puff(ci: CanvasItem, e: Dictionary) -> void:
	var dur: float = maxf(0.01, float(e.get("dur", WRECK_PUFF_SEC)))
	var ph: float = clampf(1.0 - float(e["t"]) / dur, 0.0, 1.0)
	var at: Vector2 = (e["at"] as Vector2).round()
	var r: int = 2 + int(ph * 4.0)
	var fire: Color = Color8(255, 176, 84) if ph < 0.35 else Color8(214, 84, 52)
	var soot: Color = Color8(44, 42, 40)
	if ph < 0.55:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				if dx * dx + dy * dy > r * r:
					continue
				if (dx + dy + int(ph * 8.0)) % 2 != 0 and ph > 0.25:
					continue
				ci.draw_rect(Rect2(at + Vector2(dx, dy - int(ph * 3.0)), Vector2.ONE), fire)
	for i: int in 5:
		var a: float = float(i) * TAU / 5.0 + ph * 0.8
		var d: float = 2.0 + ph * 6.0
		var p: Vector2 = at + Vector2(roundf(cos(a) * d), roundf(sin(a) * d * 0.7 - ph * 5.0))
		if ph < 0.85 or i % 2 == 0:
			ci.draw_rect(Rect2(p, Vector2(2, 2)), soot)


## Where the bounty diamond sits: centred over the figure's head.
func target_marker_at(spr: QmCrewSprite) -> Vector2:
	var br: Rect2 = spr.body_rect()
	return Vector2(roundf(spr.position.x), br.position.y - 7.0)


static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array(pts), col)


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


func _draw_line_of_fire(ci: CanvasItem) -> void:
	var lof: Dictionary = line_of_fire()
	if lof.is_empty():
		return
	var a: Vector2 = lof["from"]
	var b: Vector2 = lof["to"]
	var col: Color = CqbIsoBoard.fire_color(int(lof["pct"]))
	var n: int = maxi(1, int(a.distance_to(b) / 3.0))
	for i: int in n:
		if i % 2 == 1:
			continue
		var p0: Vector2 = a.lerp(b, float(i) / float(n))
		var p1: Vector2 = a.lerp(b, float(i + 1) / float(n))
		CqbIsoBoard.pix_line(ci, p0 + Vector2(0, 1), p1 + Vector2(0, 1), CqbHudStyle.INK)
		CqbIsoBoard.pix_line(ci, p0, p1, col)
	ci.draw_rect(Rect2(b - Vector2(3, 3), Vector2(7, 7)), CqbHudStyle.INK, false, 1.0)
	ci.draw_rect(Rect2(b - Vector2(2, 2), Vector2(5, 5)), col, false, 1.0)
	if bool(lof["cover"]):
		_shield(ci, b + Vector2(-9, -8), false)


## T6: a short fire-and-smoke puff when a turret is destroyed. Visual only (0.45s).
const WRECK_PUFF_SEC: float = 0.45


func wreck_puff(at: Vector2i) -> Dictionary:
	return {"kind": "puff", "t": WRECK_PUFF_SEC, "dur": WRECK_PUFF_SEC, "at": chest(at)}


func shot_fx(from_cell: Vector2i, to_cell: Vector2i, hit: bool, seed: int = 0) -> Dictionary:
	var a: Vector2 = chest(from_cell)
	var t: Vector2 = chest(to_cell)
	var end: Vector2 = t
	var dir: Vector2 = (t - a).normalized() if t != a else Vector2.RIGHT
	if not hit:
		var side: float = 1.0 if posmod(seed, 2) == 0 else -1.0
		end = t + dir * 10.0 + Vector2(-dir.y, dir.x) * side * 6.0
	return {"kind": "tracer", "t": SHOT_FX_SEC, "dur": SHOT_FX_SEC, "from": a, "to": end,
			"target": t, "hit": hit, "dir": dir, "tw": FX_TW}


func preview_shot_fx(from_cell: Vector2i, to_cell: Vector2i, hit: bool, phase: float = 0.45) -> void:
	var e: Dictionary = shot_fx(from_cell, to_cell, hit, 1)
	e["t"] = SHOT_FX_SEC * (1.0 - phase)
	e["frozen"] = true
	_effects.append(e)
	_top.queue_redraw()


func set_reload_hold(id: String) -> void:
	_work_left[id] = INF
	if battle != null and _units.has(id):
		var spr: QmCrewSprite = _units[id] as QmCrewSprite
		spr.pose = "kneel"
		spr.refresh()


# ------------------------------------------------------- light and fog ----
# Art-QM-2/3/4. The state comes only from the screen's seen / visible sets (the existing
# visibility data) and the units' cells and facings; nothing here is written back.

func is_shown(u: CqbUnit) -> bool:
	return QmLight.unit_shown(u.side == CqbUnit.Side.ENEMY, seen, visible_now, u.cell)


## Art-QM-3 state of a cell: QmLight.Fog.VISIBLE / REMEMBERED / UNKNOWN.
func fog_state(c: Vector2i) -> int:
	return QmLight.fog_state(seen, visible_now, c)


func fog_image() -> Image:
	return _fog_img


func light_field() -> PackedFloat32Array:
	return _field


## Stepped light level (one of QmLight.LEVELS) at a cell centre.
func light_at(c: Vector2i) -> float:
	if battle == null or _field.is_empty():
		return QmLight.AMBIENT
	return QmLight.level_at(battle.grid, _field, c)


## How bright a unit's figure is drawn: its cell's level, floored (crew 60%, hostiles 30%).
func figure_level(id: String) -> float:
	var u: CqbUnit = battle.unit(id) if battle != null else null
	if u == null:
		return 1.0
	return QmLight.figure_level(light_at(u.cell), u.side == CqbUnit.Side.ENEMY)


func light_runs() -> int:
	return _light_runs


func _squad_lights() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY or u.dead or u.downed or u.knocked_out:
			continue
		var spr: QmCrewSprite = _units.get(u.id, null) as QmCrewSprite
		out.append(QmLight.flashlight(u.cell, spr.dir8 if spr != null else 0))
		out.append(QmLight.glow(u.cell))
	return out


func _light_state() -> String:
	var s: String = str(_vis_sig)
	for u: CqbUnit in battle.units:
		if u.side == CqbUnit.Side.ENEMY or u.dead:
			continue
		var spr: QmCrewSprite = _units.get(u.id, null) as QmCrewSprite
		s += "|%s:%d,%d:%d%d" % [u.id, u.cell.x, u.cell.y, spr.dir8 if spr != null else 0, 1 if (u.downed or u.knocked_out) else 0]
	for c: Vector2i in battle.grid.door_cells():
		s += str(battle.grid.door_state(c))
	return s


## Recompute the light field and the fog overlay when something that changes them did (a move,
## a turn, a door, newly seen tiles): never on hover or per frame.
func _refresh_light() -> void:
	if battle == null or not _built:
		return
	var sig: String = _light_state()
	if sig == _light_sig:
		_apply_unit_light()
		return
	_light_sig = sig
	_light_runs += 1
	var g: CqbGrid = battle.grid
	_field = QmLight.new_field(g)
	for i: int in _lamps.size():
		var lamp: Dictionary = _lamps[i]
		if not _lamp_matters(lamp):
			continue
		if not _lamp_patch.has(i):
			_lamp_patch[i] = QmLight.light_patch(g, lamp)
		QmLight.blit_add(g, _field, _lamp_patch[i])
	var mask: Dictionary = visible_now
	for l: Dictionary in _squad_lights():
		QmLight.blit_add(g, _field, QmLight.light_patch(g, l, mask))
	_fog_img = QmLight.overlay(g, _field, seen, visible_now, _fog_img, _shade, _memory)
	if _fog.texture == null or _fog.texture.get_size() != Vector2(_fog_img.get_size()):
		_fog.texture = ImageTexture.create_from_image(_fog_img)
	else:
		(_fog.texture as ImageTexture).update(_fog_img)
	_apply_unit_light()


## A lamp is only computed (and then cached) once some visible tile is inside its reach.
func _lamp_matters(lamp: Dictionary) -> bool:
	var pos: Vector2 = lamp["pos"]
	var r: float = float(lamp["radius"])
	for k: Variant in visible_now.keys():
		var c: Vector2i = k
		if QmLight.cell_center_px(c).distance_to(pos) <= r + QmTilePainter.T:
			return true
	return false


func _apply_unit_light() -> void:
	for p: QmStackProp in _stack_props:
		# Props sit in the same light as the crew, floored so they stay readable; a prop that is
		# only remembered (not in view now) is dimmer.
		var lp: float = maxf(light_at(p.cell), QmLight.ENEMY_FLOOR + 0.1)
		p.set_level(lp if bool(visible_now.get(p.cell, false)) else lp * 0.7)
	for u: CqbUnit in battle.units:
		var spr: QmCrewSprite = _units.get(u.id, null) as QmCrewSprite
		if spr == null:
			continue
		var l: float = QmLight.figure_level(light_at(u.cell), u.side == CqbUnit.Side.ENEMY)
		_unit_light[u.id] = l
		spr.modulate = Color(l, l, l, 1.0)
