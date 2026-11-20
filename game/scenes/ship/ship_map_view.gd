class_name ShipMapView
extends Control
## Draws both ships as vertical cross-sections and the centre range / Δv bar (M2-09, Q5).

const TILE: int = 16
const ROOM_W: int = 48
const ROOM_H: int = 28

var combat: ShipCombat
var player_cursor: String = "bridge"
var aim_cursor: String = "fold"
var focus_enemy: bool = false

var _room_tex: Texture2D
var _sys_tex: Dictionary = {}
var _fire_tex: Texture2D
var _breach_tex: Texture2D
var font: Font


func _ready() -> void:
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


func _draw() -> void:
	if combat == null or combat.player == null:
		return
	var left: Rect2 = Rect2(8, 28, 232, 260)
	var mid: Rect2 = Rect2(248, 28, 144, 260)
	var right: Rect2 = Rect2(400, 28, 232, 260)
	_draw_ship(combat.player, left, false, player_cursor if not focus_enemy else "")
	_draw_gauges(mid)
	if combat.enemy != null:
		_draw_ship(combat.enemy, right, true, aim_cursor if focus_enemy else aim_cursor)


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
			draw_texture_rect(icon, Rect2(r.position + Vector2(16, 6), Vector2(16, 16)), false)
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
			var col2: Color = Color(0.95, 0.4, 0.2) if is_enemy else Color(0.3, 0.85, 0.95)
			draw_rect(r, col2, false, 1.0)
	if font != null:
		var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
		draw_string(font, area.position + Vector2(2, 8), title, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 12, Color.WHITE)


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



func _layout(ship: ShipState, area: Rect2) -> Dictionary:
	var by_deck: Dictionary = {}
	for rid: String in ship.rooms.keys():
		var deck: int = int(ship.rooms[rid].get("deck", 0))
		if not by_deck.has(deck):
			by_deck[deck] = []
		(by_deck[deck] as Array).append(rid)
	var decks: Array = by_deck.keys()
	decks.sort()
	decks.reverse()
	var out: Dictionary = {}
	var rows: int = maxi(1, decks.size())
	var row_h: float = (area.size.y - 8) / float(rows)
	for i: int in decks.size():
		var ids: Array = by_deck[decks[i]]
		ids.sort()
		var n: int = maxi(1, ids.size())
		var cell_w: float = (area.size.x - 4) / float(n)
		for j: int in n:
			var rid: String = str(ids[j])
			var pos: Vector2 = area.position + Vector2(4 + cell_w * float(j), 14 + row_h * float(i))
			out[rid] = Rect2(pos, Vector2(mini(ROOM_W, int(cell_w) - 2), mini(ROOM_H, int(row_h) - 4)))
	return out


func room_at(pos: Vector2) -> Dictionary:
	if combat == null:
		return {}
	for pair: Array in [[combat.player, false], [combat.enemy, true]]:
		var ship: ShipState = pair[0]
		if ship == null:
			continue
		var area: Rect2 = Rect2(8, 28, 232, 260) if not pair[1] else Rect2(400, 28, 232, 260)
		var layout: Dictionary = _layout(ship, area)
		for rid: String in layout.keys():
			var r: Rect2 = layout[rid]
			if r.has_point(pos):
				return {"ship": "enemy" if pair[1] else "player", "room": rid}
	return {}
