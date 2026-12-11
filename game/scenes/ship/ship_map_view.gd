class_name ShipMapView
extends Control
## Ship battle boards (ISO-1..4b): each ship is a painted 2:1 iso slab board (IsoShipPainter) with
## y-sorted machines, turrets and IsoCrewSprite crew in a SubViewport. ISO-7 removed the A-06..A-12
## top-down stack view (`--topdown`). `--placeholder` keeps the M2 look (flat boxes, A-08 layout).

const TILE: int = 16
const ROOM_W: int = 48
const ROOM_H: int = 28
## Equal ship panels (A-08). Aliases point at the tile area under the title strip.
const PLACEHOLDER_LEFT := Rect2(8, 28, 232, 260)
const PLACEHOLDER_MID := Rect2(248, 28, 144, 260)
const PLACEHOLDER_RIGHT := Rect2(400, 28, 232, 260)

## ISO-4b: roster selection (player crew id) for the board tag highlight.
var selected_crew: String = ""
var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false
var use_placeholder: bool = false

var _room_tex: Texture2D
var _sys_tex: Dictionary = {}
var _fire_tex: Texture2D
var _breach_tex: Texture2D
var font: Font

var _viewport: SubViewport
var _world: Node2D
var _player_world: Node2D
var _enemy_world: Node2D
## ISO-8e: the enemy board shows only the aimed room's badge.
var _enemy_badges: Sprite2D
var _enemy_badge_room: String = "__unset__"
var _crew_nodes: Dictionary = {}  # "player:id" / "enemy:id" -> IsoCrewSprite
var _built_key: String = ""
var _built: bool = false

## Cells of hull around the rooms in zoom-to-fit (A-10: 2 so prow/engines show).
const HULL_PAD: int = 2
## A-12: margin (cells) around a painted exterior when fitting it to a panel.
const EXT_PAD: float = 0.25


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _has_arg("--placeholder"):
		use_placeholder = true
	_room_tex = load("res://art/placeholder/ship_room.png") as Texture2D
	_fire_tex = load("res://art/placeholder/hazard_fire.png") as Texture2D
	_breach_tex = load("res://art/placeholder/hazard_breach.png") as Texture2D
	for id: String in [
		"bridge", "railgun", "pdc", "life", "brig", "drive", "reactor",
		"radiators", "fold", "pod", "armor", "ecm", "torpedo", "medbay",
		"sensors", "harpoon"]:
		var tex: Resource = load("res://art/placeholder/sys_%s.png" % id)
		if tex is Texture2D:
			_sys_tex[id] = tex
	add_child(sfx)
	set_process(true)


func _icon_for(system_id: String) -> Texture2D:
	var key: String = system_id
	if system_id == "railgun_mount":
		key = "railgun"
	elif system_id == "main_drive":
		key = "drive"
	elif system_id == "fold_drive":
		key = "fold"
	elif system_id == "life_support":
		key = "life"
	elif system_id == "escape_pod":
		key = "pod"
	elif system_id == "torpedo_bay":
		key = "torpedo"
	return _sys_tex.get(key, _sys_tex.get("bridge", null)) as Texture2D


func _process(delta: float) -> void:
	if use_placeholder or combat == null:
		return
	_ensure_world()
	if _viewport != null:
		var s: Vector2i = Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
		if _viewport.size != s:
			_viewport.size = s
	var key: String = _build_key()
	if key != _built_key:
		_rebuild()
	_sync_crew()
	_sync_turrets()
	_sync_enemy_badges()
	_warm_step()
	shot_fx.tw_of = _fx_tw
	shot_fx.observe(combat, fx_pos, delta)
	_demo_step()
	for cue: String in shot_fx.take_events():
		sfx.play(cue)
	_apply_feel()
	queue_redraw()


## SH-FURN screenshots only: --fx-demo=flight|impact[:kinetic|laser|missile] freezes a volley of one shot per weapon
## kind (kinetic, laser, missile) two frames after the boards are built. Changes no sim state.
var demo_fx: String = ""
var _demo_frames: int = 0


func _demo_step() -> void:
	if demo_fx == "" or combat == null or combat.enemy == null:
		return
	_demo_frames += 1
	if _demo_frames < 2:
		return
	var mode: PackedStringArray = demo_fx.split(":")
	var only: String = mode[1] if mode.size() > 1 else ""
	var impact: bool = mode[0] == "impact"
	var at: float = 1.0 if impact else 0.55
	var shots: Array = []
	var rooms: Array[String] = []
	for rid: String in combat.player.rooms.keys():
		if str((combat.player.rooms[rid] as Dictionary).get("system", "")) in ["railgun_mount", "pdc"]:
			rooms.append(rid)
	var targets: Array[String] = []
	for rid2: String in combat.enemy.rooms.keys():
		if str((combat.enemy.rooms[rid2] as Dictionary).get("system", "")) in ["life_support", "reactor", "bridge"]:
			targets.append(rid2)
	var weapons: Array[String] = ["rail_light", "laser_light", "torpedo_std"]
	for i: int in mini(3, mini(rooms.size(), targets.size())):
		if only == "" or IsoFxPainter.kind_of(weapons[i]) == only:
			shots.append({"from": rooms[i], "target": targets[i], "weapon": weapons[i], "at": at, "impact": impact})
	shot_fx.demo_volley(fx_pos, shots)
	demo_fx = ""


## ISO-8d: shot effects (muzzle flash, tracer, hit burst / miss) read from the sim state.
var shot_fx: ShipShotFx = ShipShotFx.new()
var fx_pos: Callable = _fx_room_pos
## ISO-8d: shot sounds (audio/sfx), played from the cues the effects queue. Visual/audio only.
var sfx: ShotSfx = ShotSfx.new()


## ISO-8d: move the painted ships by the whole-pixel feel offset (the overlay uses the same
## offset in `_draw`). Input picking keeps the unshaken room positions.
func _apply_feel() -> void:
	if _world != null:
		_world.position = Vector2(shot_fx.feel.offset())


## Tile width of a board for effect sizes: the board's own zoom-to-fit (28px player, 20px enemy).
func _fx_tw(side: String) -> int:
	if combat == null or use_placeholder:
		return ShipShotFx.default_tw(side)
	var ship: ShipState = combat.player if side == "player" else combat.enemy
	if ship == null:
		return ShipShotFx.default_tw(side)
	return int(view_metrics(ship, area_for(side == "enemy")).get("tw", ShipShotFx.default_tw(side)))


## Screen position of a room on its board for shot effects (Vector2.INF when unknown).
func _fx_room_pos(side: String, room: String) -> Vector2:
	if combat == null or room == "":
		return Vector2.INF
	var ship: ShipState = combat.player if side == "player" else combat.enemy
	if ship == null:
		return Vector2.INF
	var c: Dictionary = room_centers(ship, side == "enemy")
	return (c[room] as Vector2) if c.has(room) else Vector2.INF


## ISO-8: looks (side|tile|variant) of crew on the board whose frames are still being painted.
var _warm: Dictionary = {}
var _warm_done: Dictionary = {}
## Paint budget per frame for the pre-warm (one frame is always painted).
const WARM_BUDGET_USEC: int = 3000
## ISO-8: z of the crew number plates on the ship board (above Badges at 5).
const TAG_Z: int = 6


## ISO-8: pre-paint the crew frames a fight will need (walk, work, fallen in all 8 directions)
## a few per frame, so the first walk or work pose does not hitch.
func _warm_step() -> void:
	if _warm.is_empty():
		return
	var k: String = str(_warm.keys()[0])
	var a: Array = _warm[k]
	if IsoCrewPainter.warm(bool(a[0]), int(a[1]), str(a[2]), WARM_BUDGET_USEC) == 0:
		_warm.erase(k)


func warm_pending() -> int:
	return _warm.size()


func _draw() -> void:
	if combat == null or combat.player == null:
		return
	if use_placeholder:
		_draw_placeholder()
		return
	_ensure_world()
	if _build_key() != _built_key:
		_rebuild()
	# Hard-SF hulls, kinetic mounts and FX. The iso room overlay stays off this plate
	# so it does not draw shield-like rings or laser blooms over the sprites.
	draw_set_transform(Vector2.ZERO)
	RetroShips.draw(self, combat, shot_fx, Vector2(shot_fx.feel.offset()))


## Sprite-stacking pilot: a small chip in the free top corner of each board with the hull turned
## to its heading (turns away while the fold charges). Read-only: the sim has no heading field.
func _draw_heading_chips() -> void:
	if not iso_layout() or combat.pursuit == null:
		return
	for is_enemy: bool in [false, true]:
		var ship: ShipState = combat.enemy if is_enemy else combat.player
		if ship == null:
			continue
		var sz: Vector2 = StackArt.chip_size(ship.ship_id)
		if sz == Vector2.ZERO:
			continue
		var panel: Rect2 = area_for(is_enemy)
		var rect: Rect2 = Rect2(Vector2(panel.end.x - sz.x - 4.0, panel.position.y + 4.0), sz)
		var side: String = ShipPursuit.SIDE_ENEMY if is_enemy else ShipPursuit.SIDE_PLAYER
		var edge: Color = Color(0.95, 0.65, 0.2, 0.55) if is_enemy else Color(0.3, 0.8, 0.9, 0.55)
		StackArt.draw_chip(self, ship.ship_id, rect, StackArt.fold_heading(is_enemy, combat.pursuit.fold_charge_milli(side)), edge)


func _draw_placeholder() -> void:
	_draw_ship(combat.player, PLACEHOLDER_LEFT, false, player_cursor if not focus_enemy else "")
	_draw_gauges(PLACEHOLDER_MID)
	if combat.enemy != null:
		_draw_ship(combat.enemy, PLACEHOLDER_RIGHT, true, aim_cursor if focus_enemy else aim_cursor)


func _draw_ship(ship: ShipState, area: Rect2, is_enemy: bool, cursor: String) -> void:
	var layout: Dictionary = _layout(ship, area)
	for rid: String in layout.keys():
		var r: Rect2 = layout[rid]
		var room: Dictionary = ship.rooms[rid]
		if _room_tex != null:
			draw_texture_rect(_room_tex, r, false)
		else:
			draw_rect(r, Color(0.15, 0.18, 0.22))
		var icon: Texture2D = _icon_for(str(room["system"]))
		if icon != null:
			var isz: float = minf(16.0, minf(r.size.x, r.size.y) - 8.0)
			if isz > 4.0:
				draw_texture_rect(icon, Rect2(r.position + Vector2((r.size.x - isz) * 0.5, 3.0), Vector2(isz, isz)), false)
		_draw_room_pips(r, room, is_enemy, rid, cursor)
	if font != null:
		var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
		draw_string(font, area.position + Vector2(2, 8), title, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 12, Color.WHITE)


func _draw_room_pips(r: Rect2, room: Dictionary, is_enemy: bool, rid: String, cursor: String) -> void:
	var cap: int = int(room["power_cap"])
	var pwr: int = int(room["power"])
	for i: int in cap:
		var col: Color = Color(0.95, 0.85, 0.2) if i < pwr else Color(0.25, 0.25, 0.25)
		draw_rect(Rect2(r.position + Vector2(2 + i * 5, r.size.y - 5), Vector2(4, 3)), col)
	var dmg: int = int(room["damaged"])
	if dmg > 0:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(0.8, 0.2, 0.1))
	if combat != null:
		var hazards: ShipHazards = combat.enemy_hazards if is_enemy else combat.player_hazards
		if hazards != null:
			if hazards.is_on_fire(rid) and _fire_tex != null:
				draw_texture_rect(_fire_tex, Rect2(r.position, Vector2(8, 8)), false)
			if hazards.is_breached(rid) and _breach_tex != null:
				draw_texture_rect(_breach_tex, Rect2(r.position + Vector2(r.size.x - 8, 0), Vector2(8, 8)), false)
	if rid == cursor:
		var col2: Color = Color(0.95, 0.55, 0.15) if is_enemy else Color(0.3, 0.85, 0.95)
		_draw_reticle(r, col2)


func _draw_reticle(r: Rect2, col: Color) -> void:
	var arm: float = minf(7.0, minf(r.size.x, r.size.y) * 0.35)
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	# Corner brackets, 1px, A-04 style. Meaning is not colour alone: the brackets sit on the aimed room.
	for pair: Array in [
			[Vector2(x0, y0), Vector2(x0 + arm, y0), Vector2(x0, y0 + arm)],
			[Vector2(x1, y0), Vector2(x1 - arm, y0), Vector2(x1, y0 + arm)],
			[Vector2(x0, y1), Vector2(x0 + arm, y1), Vector2(x0, y1 - arm)],
			[Vector2(x1, y1), Vector2(x1 - arm, y1), Vector2(x1, y1 - arm)]]:
		draw_line(pair[0], pair[1], col)
		draw_line(pair[0], pair[2], col)
	draw_rect(r, Color(col, 0.35), false)


func _draw_ship_hud(ship: ShipState, area: Rect2, is_enemy: bool, cursor: String) -> void:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	_draw_ship_hud_iso(ship, plan, origin, tile, is_enemy, cursor)


func _draw_gauges(area: Rect2) -> void:
	draw_rect(area, Color(0.05, 0.06, 0.08))
	if combat == null or combat.pursuit == null or font == null:
		return
	var range_now: float = float(combat.pursuit.range_milli) / 1000.0
	var start: float = 40.0
	var y: float = area.position.y + 12
	var x: float = area.position.x + 8
	var w: float = area.size.x - 16
	draw_string(font, Vector2(x, y), tr("UI_SHIP_RANGE"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var fill: float = clampf(range_now / start, 0.0, 1.0)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * fill, 8), Color(0.4, 0.75, 0.95))
	y += 22
	draw_string(font, Vector2(x, y), tr("UI_SHIP_DV"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var dv: int = combat.pursuit.dv_milli(ShipPursuit.SIDE_PLAYER)
	var dv2: int = combat.pursuit.dv_milli(ShipPursuit.SIDE_ENEMY)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * clampf(float(dv) / 40000.0, 0.0, 1.0), 4), Color(0.3, 0.9, 0.5))
	draw_rect(Rect2(x, y + 4, w * clampf(float(dv2) / 40000.0, 0.0, 1.0), 4), Color(0.9, 0.4, 0.3))
	y += 22
	if combat.player_heat != null:
		draw_string(font, Vector2(x, y), tr("UI_SHIP_HEAT"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
		y += 6
		var hpct: float = float(combat.player_heat.heat_points()) / 100.0
		draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
		draw_rect(Rect2(x, y, w * clampf(hpct, 0.0, 1.0), 8), Color(0.9, 0.35, 0.15))
		y += 22
	if combat.pursuit.fold_ready(ShipPursuit.SIDE_ENEMY) or combat.pursuit.is_fold_charging(ShipPursuit.SIDE_ENEMY):
		pass
	draw_string(font, Vector2(x, y), tr("UI_SHIP_FOLD"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, Color.WHITE)
	y += 6
	var fold_m: int = combat.pursuit.fold_charge_milli(ShipPursuit.SIDE_ENEMY)
	draw_rect(Rect2(x, y, w, 8), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(x, y, w * clampf(float(fold_m) / 1000.0, 0.0, 1.0), 8), Color(0.7, 0.5, 0.95))


## Placeholder look: the real floor plan scaled into `area` (room rects, no stacks).
func _layout(ship: ShipState, area: Rect2) -> Dictionary:
	var plan: Dictionary = _plan(ship)
	var out: Dictionary = {}
	if plan.is_empty():
		return out
	var grid: Vector2i = ShipLayout.grid_size(plan)
	var top: float = 14.0
	var cell: float = floorf(minf((area.size.x - 4.0) / float(maxi(1, grid.x)), (area.size.y - top - 4.0) / float(maxi(1, grid.y))))
	cell = maxf(cell, 4.0)
	var org: Vector2 = area.position + Vector2(2.0 + maxf(0.0, (area.size.x - 4.0 - cell * float(grid.x)) * 0.5), top)
	for rid: String in ship.rooms.keys():
		var src: Dictionary = ShipLayout.room(plan, rid)
		if src.is_empty():
			continue
		var rc: Rect2i = ShipLayout.rect(src)
		out[rid] = Rect2(org + Vector2(rc.position) * cell + Vector2(1, 1), Vector2(rc.size) * cell - Vector2(2, 2))
	return out


func room_at(pos: Vector2) -> Dictionary:
	if combat == null:
		return {}
	for pair: Array in [[combat.player, false], [combat.enemy, true]]:
		var ship: ShipState = pair[0]
		if ship == null:
			continue
		if use_placeholder:
			var area_p: Rect2 = PLACEHOLDER_LEFT if not pair[1] else PLACEHOLDER_RIGHT
			var layout: Dictionary = _layout(ship, area_p)
			for rid: String in layout.keys():
				var r: Rect2 = layout[rid]
				if r.has_point(pos):
					return {"ship": "enemy" if pair[1] else "player", "room": rid}
		else:
			var area: Rect2 = area_for(bool(pair[1]))
			var hit: String = _room_at_plan(ship, area, pos)
			if hit != "":
				return {"ship": "enemy" if pair[1] else "player", "room": hit}
	return {}


func _room_at_plan(ship: ShipState, area: Rect2, pos: Vector2) -> String:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return ""
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var local: Vector2 = pos - origin
	# Tall sprites (machines, badges) first, then inverse projection on the deck plane.
	if not area.has_point(pos):
		return ""
	var tall: String = _tall_hit(ship, plan, origin, tile, pos)
	if tall != "":
		return tall
	return str(ShipLayout.room_at(plan, Iso.cell_at(local, tile)).get("id", ""))


func _ensure_world() -> void:
	if _world != null:
		return
	var host: SubViewportContainer = SubViewportContainer.new()
	host.name = "ViewportHost"
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.offset_left = 0.0
	host.offset_top = 0.0
	host.offset_right = 0.0
	host.offset_bottom = 0.0
	host.stretch = true
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The retro hull plate is the combat view. The iso world stays in the tree for the
	# layout tests; it is not drawn over the space backdrop.
	# show_behind_parent ignores visible/modulate in this engine, so the iso plate
	# would draw through the retro hulls. Keep the world in the tree and don't show it.
	host.show_behind_parent = false
	host.visible = false
	host.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(host)
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.size = Vector2i(640, 360)
	host.add_child(_viewport)
	_world = Node2D.new()
	_world.name = "World"
	_world.y_sort_enabled = true
	_viewport.add_child(_world)
	_player_world = Node2D.new()
	_player_world.y_sort_enabled = true
	_world.add_child(_player_world)
	_enemy_world = Node2D.new()
	_enemy_world.y_sort_enabled = true
	_world.add_child(_enemy_world)


func _build_key() -> String:
	if combat == null or combat.player == null:
		return ""
	return "%s:%s:%s:%s" % [combat.player.ship_id, combat.enemy.ship_id if combat.enemy else "", "e" if focus_enemy else "p", _radiator_key()]


func _radiators_out(is_enemy: bool) -> bool:
	if combat == null:
		return false
	var heat: ShipHeat = combat.enemy_heat if is_enemy else combat.player_heat
	return heat != null and heat.radiators_deployed


func _radiator_key() -> String:
	return "%d%d" % [int(_radiators_out(false)), int(_radiators_out(true))]


func _rebuild() -> void:
	_ensure_world()
	_clear_world(_player_world)
	_clear_world(_enemy_world)
	_enemy_badges = null
	_enemy_badge_room = "__unset__"
	_crew_nodes.clear()
	_turret_nodes.clear()
	if combat == null or combat.player == null:
		return
	_build_ship(combat.player, area_for(false), _player_world, false)
	if combat.enemy != null:
		_build_ship(combat.enemy, area_for(true), _enemy_world, true)
	_sync_crew()
	_built_key = _build_key()
	_built = true


func _clear_world(node: Node2D) -> void:
	if node == null:
		return
	for c: Node in node.get_children():
		c.queue_free()


func _build_ship(ship: ShipState, area: Rect2, parent: Node2D, is_enemy: bool) -> void:
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	parent.position = Vector2.ZERO
	_build_ship_iso(ship, area, parent, is_enemy)


## ISO-1: one painted slab-board image per panel; crew stay sprites on top. No stacks, no lights.
func _build_ship_iso(ship: ShipState, area: Rect2, parent: Node2D, is_enemy: bool) -> void:
	var img: Image = paint_panel(ship, area, is_enemy)
	var painted: Sprite2D = Sprite2D.new()
	painted.name = "Painted"
	painted.centered = false
	painted.texture = ImageTexture.create_from_image(img)
	painted.position = area.position
	painted.z_index = -10
	parent.add_child(painted)
	# ISO-3b: room badges are repeated above the (now taller) crew and turrets so they stay readable.
	var badges: Sprite2D = Sprite2D.new()
	badges.name = "Badges"
	badges.centered = false
	badges.texture = ImageTexture.create_from_image(badge_panel(ship, area, is_enemy, aim_cursor if is_enemy else ""))
	badges.position = area.position
	badges.z_index = 5
	parent.add_child(badges)
	if is_enemy:
		_enemy_badges = badges
		_enemy_badge_room = aim_cursor
	# ISO-3b: machines are repeated as y-sorted sprites (sorted at their back-corner cell), so a
	# crew member standing behind another room's machine is drawn behind it.
	var mplan: Dictionary = _plan(ship)
	var mm: Dictionary = view_metrics(ship, area)
	var mo: Vector2 = mm["origin"]
	var img_o: Vector2i = Vector2i(int(mo.x - area.position.x), int(mo.y - area.position.y))
	var mtile: int = int(mm["cell"])
	for rv: Variant in mplan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var layer: Dictionary = IsoShipPainter.machine_layer(room, mtile, img_o, Vector2i(int(area.size.x), int(area.size.y)), is_enemy)
		if layer["image"] == null:
			continue
		var used: Rect2i = layer["rect"]
		var sort_at: Vector2 = (mo + Iso.cell_center(ShipLayout.rect(room).position, mtile)).floor() + Vector2(0.0, float(Iso.half_h(mtile)) * 0.5).floor()
		var ms: Sprite2D = Sprite2D.new()
		ms.name = "Machine_" + str(room.get("id", ""))
		ms.centered = false
		ms.texture = ImageTexture.create_from_image(layer["image"])
		ms.position = sort_at
		ms.offset = area.position + Vector2(used.position) - sort_at
		ms.set_meta("machine_room", str(room.get("id", "")))
		parent.add_child(ms)
	# Fire / breach overlays sit on the deck, under the crew.
	var hz_layer: _IsoHazardLayer = _IsoHazardLayer.new()
	hz_layer.name = "Hazards"
	hz_layer.map = self
	hz_layer.enemy = is_enemy
	hz_layer.z_index = -5
	parent.add_child(hz_layer)
	# ISO-2: turrets are 8-direction sprites, y-sorted with the crew, aimed in _sync_turrets.
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area)
	var idx: int = 0
	for mv: Variant in ShipExterior.exterior_of(plan).get("modules", []):
		if typeof(mv) != TYPE_DICTIONARY or str((mv as Dictionary).get("kind", "")) != "turret":
			continue
		var md: Dictionary = mv
		var spr: Sprite2D = Sprite2D.new()
		spr.name = "Turret%d" % idx
		spr.centered = false
		spr.set_meta("module", md)
		spr.set_meta("dir8", -1)
		spr.position = ((m["origin"] as Vector2) + Iso.to_screen(Vector2(float(md.get("x", 0)), float(md.get("y", 0))), int(m["cell"]))).floor()
		parent.add_child(spr)
		_turret_nodes["%s:%d" % ["enemy" if is_enemy else "player", idx]] = spr
		idx += 1
	_sync_turrets()


var _turret_nodes: Dictionary = {}  # "player:0" -> Sprite2D
var _turret_tex: Dictionary = {}


## Point every turret at its target: player guns at the aimed enemy room, enemy guns at the
## selected player room. Visual only (the sim has no turret facing).
func _sync_turrets() -> void:
	if combat == null or combat.enemy == null:
		return
	var enemy_c: Dictionary = room_centers(combat.enemy, true)
	var player_c: Dictionary = room_centers(combat.player, false)
	for k: Variant in _turret_nodes.keys():
		var spr: Sprite2D = _turret_nodes[k] as Sprite2D
		if spr == null or not is_instance_valid(spr):
			continue
		var enemy_side: bool = str(k).begins_with("enemy")
		var md: Dictionary = spr.get_meta("module", {})
		var target: Vector2 = Vector2.ZERO
		var has_target: bool = false
		if not enemy_side and enemy_c.has(aim_cursor):
			target = enemy_c[aim_cursor]
			has_target = true
		elif enemy_side and player_c.has(player_cursor):
			target = player_c[player_cursor]
			has_target = true
		var d: int = IsoShipPainter.data_dir8(md)
		if has_target:
			d = IsoShipPainter.dir8(Iso.screen_dir_to_plan((target - spr.position).normalized()))
		if int(spr.get_meta("dir8", -1)) == d and spr.texture != null:
			continue
		var m: Dictionary = view_metrics(combat.enemy if enemy_side else combat.player, area_for(enemy_side))
		var tw: int = int(m["cell"])
		var tkey: String = "%s|%d|%d" % [JSON.stringify(md), d, tw]
		var t: Dictionary = IsoShipPainter.turret_image(md, d, tw, enemy_side)
		if not _turret_tex.has(tkey + str(enemy_side)):
			_turret_tex[tkey + str(enemy_side)] = ImageTexture.create_from_image(t["image"])
		spr.texture = _turret_tex[tkey + str(enemy_side)]
		spr.offset = -Vector2(t["anchor"])
		spr.set_meta("dir8", d)


## Clicks on tall things (crew bodies, machines and their badges) select that room.
func _tall_hit(ship: ShipState, plan: Dictionary, origin: Vector2, tw: int, pos: Vector2) -> String:
	var side: String = "enemy" if ship != combat.player else "player"
	# Crew bodies first (they stand in front of everything on their cell).
	var best_y: float = -INF
	var crew_room: String = ""
	for k: Variant in _crew_nodes.keys():
		if not str(k).begins_with(side + ":"):
			continue
		var spr: Node2D = _crew_nodes[k] as Node2D
		if spr == null or not is_instance_valid(spr) or not spr.visible:
			continue
		var body: Rect2
		if spr is IsoCrewSprite:
			body = (spr as IsoCrewSprite).body_rect()
		else:
			var sc: float = spr.scale.x
			body = Rect2(spr.position + Vector2(-6.0, -26.0) * sc, Vector2(12.0, 27.0) * sc)
		if body.has_point(pos) and spr.position.y > best_y:
			best_y = spr.position.y
			crew_room = str(spr.get_meta("room", ""))
	if crew_room != "":
		return crew_room
	# Front-most machine wins (larger depth is drawn later, i.e. on top).
	var best: String = ""
	var best_depth: int = -1
	for rid: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		if IsoShipPainter.machine_hit(src, tw, pos - origin, side == "enemy"):
			var d: int = Iso.depth(ShipLayout.rect(src).position)
			if d > best_depth:
				best_depth = d
				best = rid
	return best


## Fire (3-frame flicker) and breach holes drawn on room tiles, under the crew.
func draw_hazards_iso(node: CanvasItem, is_enemy: bool) -> void:
	var frame: int = int(Time.get_ticks_msec() / 160) % IsoShipPainter.HAZARD_FRAMES
	for it: Dictionary in hazard_draw_list(is_enemy, frame):
		var tw: int = int(it["tw"])
		var key: String = "%s|%d|%d" % [it["kind"], int(it["frame"]), tw]
		if not _turret_tex.has(key):
			_turret_tex[key] = ImageTexture.create_from_image(IsoShipPainter.hazard_image(str(it["kind"]), int(it["frame"]), tw))
		node.draw_texture(_turret_tex[key], it["pos"])
	# ISO-8: a breached room gets a faint red floor tint and a red alarm dash that marches
	# (venting air), so the breach reads at board size, not only the hole in one cell.
	var phase: int = int(Time.get_ticks_msec() / 120) % 6
	for poly: PackedVector2Array in breach_outlines(is_enemy):
		node.draw_colored_polygon(poly, BREACH_TINT)
		for i: int in 4:
			_dash_edge(node, poly[i], poly[(i + 1) % 4], phase)


const BREACH_ALARM: Color = Color(1.0, 0.28, 0.22, 0.95)
const BREACH_TINT: Color = Color(1.0, 0.2, 0.15, 0.22)


func _dash_edge(node: CanvasItem, a: Vector2, b: Vector2, phase: int) -> void:
	var steps: int = maxi(1, int(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i: int in steps:
		if (i + phase) % 6 < 3:
			var p: Vector2 = a.lerp(b, float(i) / float(steps)).floor()
			node.draw_rect(Rect2(p, Vector2.ONE), BREACH_ALARM)


## ISO-8: floor outline (4 screen points, inset 0.16 cell so rails and walls do not hide it) of
## every breached room.
func breach_outlines(is_enemy: bool) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if combat == null:
		return out
	var ship: ShipState = combat.enemy if is_enemy else combat.player
	var hz: ShipHazards = combat.enemy_hazards if is_enemy else combat.player_hazards
	if ship == null or hz == null:
		return out
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area_for(is_enemy))
	var tw: int = int(m["cell"])
	var origin: Vector2 = m["origin"]
	for rid: String in ship.rooms.keys():
		if not hz.is_breached(rid):
			continue
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var rc: Rect2 = Rect2(ShipLayout.rect(src))
		var inset: float = 0.16
		var corners: Array[Vector2] = [rc.position + Vector2(inset, inset), Vector2(rc.end.x - inset, rc.position.y + inset),
			rc.end - Vector2(inset, inset), Vector2(rc.position.x + inset, rc.end.y - inset)]
		var poly: PackedVector2Array = PackedVector2Array()
		for c: Vector2 in corners:
			poly.append((origin + Iso.to_screen(c, tw)).floor())
		out.append(poly)
	return out


## What the hazard layer draws: [{kind, frame, tw, pos (top-left), room}] (tests read this too).
func hazard_draw_list(is_enemy: bool, frame: int = 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if combat == null:
		return out
	var ship: ShipState = combat.enemy if is_enemy else combat.player
	var hz: ShipHazards = combat.enemy_hazards if is_enemy else combat.player_hazards
	if ship == null or hz == null:
		return out
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area_for(is_enemy))
	var tw: int = int(m["cell"])
	var origin: Vector2 = m["origin"]
	for rid: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var cells: Array[Vector2i] = hazard_cells(src)
		if cells.is_empty():
			continue
		var items: Array = []
		if hz.is_on_fire(rid):
			for i: int in mini(3, cells.size()):
				items.append(["fire", frame + i, cells[i]])
		if hz.is_breached(rid):
			items.append(["breach", frame, cells[cells.size() - 1]])
		for itv: Variant in items:
			var a: Array = itv
			var n: Vector2 = origin + Iso.to_screen(Vector2(a[2] as Vector2i), tw)
			out.append({"kind": a[0], "frame": posmod(int(a[1]), IsoShipPainter.HAZARD_FRAMES), "tw": tw, "room": rid,
				"pos": (n - Vector2(float(tw) * 0.5, float(tw) * 0.5)).floor()})
	return out


## Cells hazards use in a room: the open floor (not the machine corner), back to front.
func hazard_cells(src: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = _iso_slots(src)
	out.reverse()
	return out


class _IsoHazardLayer:
	extends Node2D
	var map: ShipMapView
	var enemy: bool = false

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if map != null:
			map.draw_hazards_iso(self, enemy)


## ISO-3b: crew slots: the open cells, but cells standing right behind another room's machine
## (the machine's cell is one step in front: +x, +y or both) go last, so the taller crew are not
## hidden behind it. Hazards keep _iso_slots.
func _crew_slots(src: Dictionary, plan: Dictionary) -> Array[Vector2i]:
	var machines: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) == TYPE_DICTIONARY and str((rv as Dictionary).get("id", "")) != str(src.get("id", "")):
			machines[ShipLayout.rect(rv).position] = true
	var open: Array[Vector2i] = []
	var hidden: Array[Vector2i] = []
	for c: Vector2i in _iso_slots(src):
		if machines.has(c + Vector2i(1, 0)) or machines.has(c + Vector2i(0, 1)) or machines.has(c + Vector2i(1, 1)):
			hidden.append(c)
		else:
			open.append(c)
	open.append_array(hidden)
	return open


## Cells a room's crew stand on, front-most last; the back corner holds the machine.
func _iso_slots(src: Dictionary) -> Array[Vector2i]:
	var rc: Rect2i = ShipLayout.rect(src)
	var out: Array[Vector2i] = []
	for y: int in range(rc.position.y, rc.end.y):
		for x: int in range(rc.position.x, rc.end.x):
			var c: Vector2i = Vector2i(x, y)
			if c != rc.position:
				out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Iso.depth(a) > Iso.depth(b))
	return out


## Screen-space corners of a room's footprint on the deck (N, E, S, W).
func iso_room_quad(origin: Vector2, tw: int, src: Dictionary) -> PackedVector2Array:
	var rc: Rect2i = ShipLayout.rect(src)
	var a: Vector2 = Vector2(rc.position)
	var b: Vector2 = Vector2(rc.end)
	return PackedVector2Array([origin + Iso.to_screen(a, tw), origin + Iso.to_screen(Vector2(b.x, a.y), tw),
		origin + Iso.to_screen(b, tw), origin + Iso.to_screen(Vector2(a.x, b.y), tw)])


## Room centres in screen space (arrow-key navigation follows the screen, so it is diagonal
## on the plan in iso). Placeholder: the flat layout centres, as before.
func room_centers(ship: ShipState, is_enemy: bool) -> Dictionary:
	var out: Dictionary = {}
	if use_placeholder:
		var layout: Dictionary = _layout(ship, area_for(is_enemy))
		for rid: String in layout.keys():
			out[rid] = (layout[rid] as Rect2).get_center()
		return out
	var plan: Dictionary = _plan(ship)
	var m: Dictionary = view_metrics(ship, area_for(is_enemy))
	for rid2: String in ship.rooms.keys():
		var src: Dictionary = _room_src(plan, rid2)
		if src.is_empty():
			continue
		var rc: Rect2i = ShipLayout.rect(src)
		out[rid2] = (m["origin"] as Vector2) + Iso.to_screen(Vector2(rc.position) + Vector2(rc.size) * 0.5, int(m["cell"]))
	return out


const ISO_PLAYER_CURSOR: Color = Color(1.0, 0.82, 0.22)
const ISO_TARGET: Color = Color(0.92, 0.22, 0.16)


func _draw_ship_hud_iso(ship: ShipState, plan: Dictionary, origin: Vector2, tw: int, is_enemy: bool, cursor: String) -> void:
	var hz: ShipHazards = null
	if combat != null:
		hz = combat.enemy_hazards if is_enemy else combat.player_hazards
	var danger: Dictionary = {} if is_enemy else danger_rooms()
	for rid: String in ship.rooms.keys():
		var room: Dictionary = ship.rooms[rid]
		var src: Dictionary = _room_src(plan, rid)
		if src.is_empty():
			continue
		var q: PackedVector2Array = iso_room_quad(origin, tw, src)
		if rid == cursor:
			if is_enemy:
				_draw_hatch(src, origin, tw, ISO_TARGET)
			else:
				_draw_cell_tiles(src, origin, tw, ISO_PLAYER_CURSOR)
		if not is_enemy and danger.has(rid):
			_draw_danger(q)
		if int(room["damaged"]) > 0:
			_draw_quad_outline(q, Color(0.85, 0.2, 0.12), 1.0)
		# Power pips just inside the room's front (S) corner, left to right.
		# ISO-8e: the enemy board skips pips so they don't sit on the targeting hatch.
		if not is_enemy:
			var cap: int = int(room["power_cap"])
			var pwr: int = int(room["power"])
			var s: Vector2 = q[2]
			var x0: float = floorf(s.x - float(cap) * 2.5)
			for i: int in cap:
				var col: Color = Color(1.0, 0.86, 0.24) if i < pwr else Color(0.18, 0.2, 0.24)
				draw_rect(Rect2(x0 + float(i) * 5.0, s.y - 6.0, 4.0, 3.0), Color(0.05, 0.06, 0.08))
				draw_rect(Rect2(x0 + float(i) * 5.0 + 1.0, s.y - 5.0, 2.0, 1.0), col)
		# ISO-2: fire and breach are drawn on the board by the hazard layer (under the crew).


## Yellow tile outlines on every cell of the room (the "your move / your room" tiles).
func _draw_cell_tiles(src: Dictionary, origin: Vector2, tw: int, col: Color) -> void:
	var rc: Rect2i = ShipLayout.rect(src)
	draw_colored_polygon(iso_room_quad(origin, tw, src), Color(col, 0.18))
	for y: int in range(rc.position.y, rc.end.y):
		for x: int in range(rc.position.x, rc.end.x):
			var a: Vector2 = Vector2(x, y)
			var inset: float = 0.12
			var pts: PackedVector2Array = PackedVector2Array([
				origin + Iso.to_screen(a + Vector2(inset, inset), tw), origin + Iso.to_screen(a + Vector2(1.0 - inset, inset), tw),
				origin + Iso.to_screen(a + Vector2(1.0 - inset, 1.0 - inset), tw), origin + Iso.to_screen(a + Vector2(inset, 1.0 - inset), tw)])
			_draw_quad_outline(pts, col, 1.0)


## Red hatched danger tiles on the targeted room.
func _draw_hatch(src: Dictionary, origin: Vector2, tw: int, col: Color) -> void:
	var rc: Rect2i = ShipLayout.rect(src)
	var q: PackedVector2Array = iso_room_quad(origin, tw, src)
	draw_colored_polygon(q, Color(col, 0.2))
	var step: float = 0.25
	var x: float = float(rc.position.x) + step * 0.5
	while x < float(rc.end.x):
		draw_line(origin + Iso.to_screen(Vector2(x, rc.position.y), tw), origin + Iso.to_screen(Vector2(x, rc.end.y), tw), Color(col, 0.85), 1.0)
		x += step * 2.0
	_draw_quad_outline(q, col, 1.0)


const ISO_DANGER: Color = Color(1.0, 0.5, 0.12)


## ISO-4: player rooms an enemy gun is locked on (or a shot is flying at). Read from the sim
## state only; nothing new is simulated.
func danger_rooms() -> Dictionary:
	var out: Dictionary = {}
	if combat == null or combat.enemy_weapons == null:
		return out
	var st: Dictionary = combat.enemy_weapons.state_dict()
	for mv: Variant in st.get("mounts", []):
		if typeof(mv) == TYPE_DICTIONARY and str((mv as Dictionary).get("target", "")) != "":
			out[str((mv as Dictionary)["target"])] = true
	for sv: Variant in st.get("shots", []):
		if typeof(sv) == TYPE_DICTIONARY and str((sv as Dictionary).get("target", "")) != "":
			out[str((sv as Dictionary)["target"])] = true
	return out


## Orange dashed room outline plus a small warning wedge on the room's back (N) corner.
func _draw_danger(q: PackedVector2Array) -> void:
	for i: int in q.size():
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % q.size()]
		var n: int = maxi(2, int(a.distance_to(b) / 4.0))
		for k: int in n:
			if k % 2 == 0:
				draw_line(a.lerp(b, float(k) / float(n)), a.lerp(b, float(k + 1) / float(n)), ISO_DANGER, 2.0)
	var t: Vector2 = q[0] + Vector2(0, -3)
	draw_colored_polygon(PackedVector2Array([t + Vector2(0, -7), t + Vector2(4, 0), t + Vector2(-4, 0)]), CqbHudStyle.INK)
	draw_colored_polygon(PackedVector2Array([t + Vector2(0, -6), t + Vector2(3, -1), t + Vector2(-3, -1)]), ISO_DANGER)


func _draw_quad_outline(q: PackedVector2Array, col: Color, w: float) -> void:
	for i: int in q.size():
		draw_line(q[i], q[(i + 1) % q.size()], col, w)


## Dotted ballistic arc from the firing mount to the targeted room, with an arrowhead.
func _draw_attack_arrow() -> void:
	if combat == null or combat.enemy == null or aim_cursor == "" or not combat.enemy.rooms.has(aim_cursor):
		return
	var from_id: String = ""
	if combat.player.rooms.has(player_cursor) and ["railgun_mount", "pdc"].has(str(combat.player.rooms[player_cursor].get("system", ""))):
		from_id = player_cursor
	else:
		var ids: Array = combat.player.rooms.keys()
		ids.sort()
		for rid: Variant in ids:
			if str(combat.player.rooms[rid].get("system", "")) == "railgun_mount":
				from_id = str(rid)
				break
	if from_id == "":
		return
	var a: Vector2 = room_centers(combat.player, false).get(from_id, Vector2.ZERO)
	var b: Vector2 = room_centers(combat.enemy, true).get(aim_cursor, Vector2.ZERO)
	a.y -= 6.0
	var lift: float = maxf(30.0, absf(b.x - a.x) * 0.3)
	var ctrl: Vector2 = (a + b) * 0.5 - Vector2(0.0, lift)
	var n: int = 22
	var prev: Vector2 = a
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		var p: Vector2 = a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t)
		if i % 2 == 0 and i < n:
			draw_rect(Rect2(p.floor() - Vector2(1, 1), Vector2(4, 4)), Color(0.06, 0.07, 0.09))
			draw_rect(Rect2(p.floor(), Vector2(2, 2)), ISO_PLAYER_CURSOR)
		if i == n:
			var d: Vector2 = (p - prev).normalized()
			var perp: Vector2 = Vector2(-d.y, d.x)
			var tri: PackedVector2Array = PackedVector2Array([p, p - d * 8.0 + perp * 4.5, p - d * 8.0 - perp * 4.5])
			draw_colored_polygon(tri, ISO_PLAYER_CURSOR)
			_draw_quad_outline(tri, Color(0.06, 0.07, 0.09), 1.0)
		prev = p


## The painted hull + floor image for one panel (cached in ShipPainter / IsoShipPainter).
func paint_panel(ship: ShipState, area: Rect2, is_enemy: bool) -> Image:
	var plan: Dictionary = _plan(ship)
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var img_origin: Vector2i = Vector2i(int(origin.x - area.position.x), int(origin.y - area.position.y))
	# ISO-8e: the enemy hull is painted without baked badges; the overlay keeps only the aimed room.
	IsoShipPainter.omit_badges = is_enemy
	var img: Image = IsoShipPainter.paint(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy, _radiators_out(is_enemy))
	IsoShipPainter.omit_badges = false
	return img


## ISO-3b: the badge-only layer matching paint_panel (iso boards only).

## ISO-8e: enemy badges stay off except for the room under the target cursor.
func _sync_enemy_badges() -> void:
	if _enemy_badges == null or combat == null or combat.enemy == null:
		return
	if aim_cursor == _enemy_badge_room:
		return
	_enemy_badge_room = aim_cursor
	var area: Rect2 = area_for(true)
	_enemy_badges.texture = ImageTexture.create_from_image(badge_panel(combat.enemy, area, true, aim_cursor))


## Rooms that show power pips: every room on the player board; none on the enemy board
## (the target panel already shows the aimed room's HP, and pips were colliding with the hatch).
func pip_rooms(ship: ShipState, is_enemy: bool) -> Array[String]:
	var out: Array[String] = []
	if ship == null or is_enemy:
		return out
	for rid: String in ship.rooms.keys():
		if int((ship.rooms[rid] as Dictionary).get("power_cap", 0)) > 0:
			out.append(rid)
	out.sort()
	return out


func badge_panel(ship: ShipState, area: Rect2, is_enemy: bool, only_id: String = "") -> Image:
	var plan: Dictionary = _plan(ship)
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var img_origin: Vector2i = Vector2i(int(origin.x - area.position.x), int(origin.y - area.position.y))
	return IsoShipPainter.badge_layer(plan, int(metrics["cell"]), img_origin, Vector2i(int(area.size.x), int(area.size.y)), is_enemy, only_id)


func _sync_crew() -> void:
	if combat == null:
		return
	_sync_crew_side(combat.player, combat.player_crew, area_for(false), _player_world, "player")
	if combat.enemy != null:
		_sync_crew_side(combat.enemy, combat.enemy_crew, area_for(true), _enemy_world, "enemy")


func _sync_crew_side(ship: ShipState, crew: ShipCrew, area: Rect2, parent: Node2D, side: String) -> void:
	if ship == null or crew == null or parent == null:
		return
	var plan: Dictionary = _plan(ship)
	if plan.is_empty():
		return
	var metrics: Dictionary = view_metrics(ship, area)
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var st: Dictionary = crew.state_dict()
	var members: Array = st.get("members", [])
	var seen: Dictionary = {}
	var slot_in_room: Dictionary = {}
	for m: Variant in members:
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var md: Dictionary = m
		var cid: String = str(md.get("id", ""))
		var room_id: String = str(md.get("room", ""))
		var key: String = "%s:%s" % [side, cid]
		seen[key] = true
		_sync_iso_crew(md, key, side, plan, origin, tile, parent, slot_in_room)
	var gone: Array[String] = []
	for k: Variant in _crew_nodes.keys():
		if str(k).begins_with(side + ":") and not seen.has(str(k)):
			gone.append(str(k))
	for g: String in gone:
		var node: Node = _crew_nodes[g] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
		_crew_nodes.erase(g)


## ISO-3: crew are IsoCrewSprite nodes drawn at the board's tile width. They face the move while
## walking, the room's machine while repairing / fighting a fire / sealing, and otherwise the
## side's resting direction (player: toward the prow, screen down-right; enemy: toward us).
const ISO_CREW_REST_PLAYER: int = 1
const ISO_CREW_REST_ENEMY: int = 2
const ISO_WORK_TASKS: Array[String] = ["repair", "extinguish", "seal"]


func _sync_iso_crew(md: Dictionary, key: String, side: String, plan: Dictionary, origin: Vector2, tile: int, parent: Node2D, slot_in_room: Dictionary) -> void:
	var room_id: String = str(md.get("room", ""))
	var spr: IsoCrewSprite = _crew_nodes.get(key, null) as IsoCrewSprite
	if spr == null:
		var stale: Node = _crew_nodes.get(key, null) as Node
		if stale != null and is_instance_valid(stale):
			stale.queue_free()
		spr = IsoCrewSprite.new()
		spr.name = "Crew_" + key.replace(":", "_")
		# ISO-8: plates sit over other rooms' machines and the badge layer (z 5).
		spr.tag_z = TAG_Z
		parent.add_child(spr)
		_crew_nodes[key] = spr
	spr.is_enemy = side == "enemy"
	# SH-CREW: player crew wear the work suit of their roster slot (tag / card colour).
	# SH-LAYOUT2: enemy crew get the same slim figures (it was only set for the player, so enemies
	# kept the old bulky helmeted hardsuit); the enemy palette tints them (IsoCrewPainter.ENEMY_SUIT_BASE).
	var slot: int = crew_ids_of(side).find(str(md.get("id", "")))
	spr.variant = IsoCrewPainter.work_suit_variant(slot, CrewPortraitPainter.look_for(md, slot))
	spr.tw = tile
	var wk: String = "%d|%d|%s" % [int(spr.is_enemy), tile, spr.variant]
	if not _warm_done.has(wk):
		_warm_done[wk] = true
		_warm[wk] = [spr.is_enemy, tile, spr.variant]
	spr.set_meta("room", room_id)
	# ISO-4b: player crew carry a small number tag (roster order) over the helmet.
	if side == "player":
		var ids: Array[String] = crew_ids_of(side)
		spr.tag = ids.find(str(md.get("id", ""))) + 1
		spr.tag_selected = str(md.get("id", "")) == selected_crew
	else:
		spr.tag = 0
	var alive: bool = bool(md.get("alive", true))
	var src: Dictionary = _room_src(plan, room_id)
	if src.is_empty():
		return
	var n: int = int(slot_in_room.get(room_id, 0))
	slot_in_room[room_id] = n + 1
	var slots: Array[Vector2i] = _crew_slots(src, plan)
	var cell: Vector2i = slots[n % slots.size()] if not slots.is_empty() else ShipLayout.rect(src).position
	var feet: Vector2 = (origin + Iso.cell_center(cell, tile)).floor() + Vector2(0.0, float(Iso.half_h(tile)) * 0.3).floor()
	# ISO-8e: on the small enemy board (16px since SH-UI), fan crew in the same room a few pixels apart so
	# their 15px bodies don't merge into one clump. Sim rooms are unchanged.
	if side == "enemy":
		var fan: Array[Vector2] = [Vector2(0, 0), Vector2(5, -1), Vector2(-5, 1), Vector2(3, 3)]
		feet = (feet + fan[n % fan.size()]).floor()
	spr.go_to(feet)
	var task: String = str(md.get("task", "idle"))
	if not alive:
		# ISO-3b: the fallen pose stays on the deck (lying toward the side's resting direction).
		spr.dir8 = ISO_CREW_REST_ENEMY if side == "enemy" else ISO_CREW_REST_PLAYER
		spr.anim = "dead"
	elif ISO_WORK_TASKS.has(task) and str(md.get("target", room_id)) == room_id:
		# Work at the machine in the room's back corner, side-on (ISO-8).
		var mc: Vector2 = Vector2(ShipLayout.rect(src).position) + Vector2(0.5, 0.5)
		spr.dir8 = work_dir8(mc - (Vector2(cell) + Vector2(0.5, 0.5)), n)
		spr.anim = "work"
	else:
		spr.dir8 = ISO_CREW_REST_ENEMY if side == "enemy" else ISO_CREW_REST_PLAYER
		spr.anim = "idle"
	spr.refresh()


## ISO-8: facing for the work pose. Straight at the machine (always toward the back corner)
## shows the back and hides the tool, so a crew member turns one step toward the camera:
## up-left (4) -> screen left (3), up-right (6) -> screen right (7), straight up (5) -> left or
## right by slot. Any other direction (never for a back-corner machine) is kept.
static func work_dir8(to_machine: Vector2, slot: int = 0) -> int:
	var d: int = IsoShipPainter.dir8(to_machine)
	match d:
		4:
			return 3
		6:
			return 7
		5:
			return 3 if slot % 2 == 0 else 7
	return d


func crew_ids_of(side: String) -> Array[String]:
	var out: Array[String] = []
	if combat == null:
		return out
	var crew: ShipCrew = combat.player_crew if side == "player" else combat.enemy_crew
	if crew != null:
		out = crew.member_ids()
	return out


func _plan(ship: ShipState) -> Dictionary:
	if combat == null or combat.registry == null or ship == null:
		return {}
	return combat.registry.ship(ship.ship_id)


func _room_src(plan: Dictionary, rid: String) -> Dictionary:
	return ShipLayout.room(plan, rid)


func area_for(is_enemy: bool) -> Rect2:
	# Equal panels in the A-08 layout; ISO-4 gives the player board the big panel.
	return ShipHudLayout.ship_tile_area(is_enemy, iso_layout())


## ISO-4: the iso boards use their own layout; `--placeholder` keeps A-08.
func iso_layout() -> bool:
	return not use_placeholder


## Area of the plan (in cells) a panel must show: the painted exterior (A-12, radiators counted
## fully deployed so the zoom never jumps) or, without one, all rooms plus a HULL_PAD-cell margin.
func view_bounds(ship: ShipState) -> Rect2:
	var plan: Dictionary = _plan(ship)
	var ext_r: Rect2 = ShipExterior.exterior_bounds(plan)
	if ext_r.size != Vector2.ZERO:
		return ext_r.grow(EXT_PAD)
	var min_x: int = 99
	var min_y: int = 99
	var max_x: int = -99
	var max_y: int = -99
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var src: Dictionary = rv
		var x0: int = int(src.get("x", 0))
		var y0: int = int(src.get("y", 0))
		min_x = mini(min_x, x0)
		min_y = mini(min_y, y0)
		max_x = maxi(max_x, x0 + int(src.get("w", 1)) - 1)
		max_y = maxi(max_y, y0 + int(src.get("h", 1)) - 1)
	if max_x < min_x:
		min_x = 0
		min_y = 0
		max_x = 0
		max_y = 0
	return Rect2(min_x - HULL_PAD, min_y - HULL_PAD, max_x - min_x + 1 + 2 * HULL_PAD, max_y - min_y + 1 + 2 * HULL_PAD)


## Zoom-to-fit the whole ship into `area` (iso board metrics).
func view_metrics(ship: ShipState, area: Rect2) -> Dictionary:
	return _iso_metrics(ship, area)


## ISO-1/ISO-4: each board takes the largest tile width (a multiple of 4) that fits its panel.
func _iso_metrics(ship: ShipState, area: Rect2) -> Dictionary:
	var plan: Dictionary = _plan(ship)
	var avail: Vector2 = area.size - Vector2(4, 4)
	var tw: int = IsoShipPainter.fit_tw(plan, avail)
	# SH-LAYOUT2: both boards share one tile width (the smaller of the two fits) so the ships
	# are shown at the same scale side by side.
	if combat != null and combat.player != null and combat.enemy != null:
		tw = mini(
			IsoShipPainter.fit_tw(_plan(combat.player), area_for(false).size - Vector2(4, 4)),
			IsoShipPainter.fit_tw(_plan(combat.enemy), area_for(true).size - Vector2(4, 4)))
	var e: Rect2 = IsoShipPainter.extent(plan, tw)
	var origin: Vector2 = (area.position + (area.size - e.size) * 0.5 - e.position).floor()
	return {"origin": origin, "cell": tw, "tw": tw, "th": tw / 2, "iso": true, "extent": e, "bounds": view_bounds(ship)}


func _has_arg(flag: String) -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == flag:
			return true
	return false
