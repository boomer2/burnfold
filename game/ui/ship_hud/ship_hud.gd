class_name ShipHud
extends Control
## A-08/A-11 ship-combat chrome: top bar, ship title strips, system bar, log, hint. Visual only.

var combat: ShipCombat
var player_cursor: String = ""
var aim_cursor: String = ""
var focus_enemy: bool = false
var log_lines: PackedStringArray = PackedStringArray()
var font: Font
## ISO-4: iso boards use the ISO layout (big player board, target read-out).
var iso_layout: bool = false


## Weapon charge fill (A-10): brighter than the A-04 amber so a partial charge reads.
const CHARGE: Color = Color8(255, 196, 64)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _draw() -> void:
	# Space between the two ship panels so the world doesn't peek through.
	for g: Rect2 in ShipHudLayout.gutters(iso_layout):
		draw_rect(g, CqbHudStyle.INK)
	_draw_top()
	_draw_titles(false)
	_draw_titles(true)
	if iso_layout:
		_draw_target()
	_draw_systems()
	_draw_log()
	_draw_hint()


func _draw_top() -> void:
	var r: Rect2 = ShipHudLayout.TOP
	CqbHudStyle.draw_panel(self, r, false)
	if combat == null:
		return
	var x: float = 6.0
	var y: float = r.position.y + 3.0
	# Reserved pause slot so other fields never slide under the badge.
	var pause_w: float = 72.0
	if combat.paused:
		draw_rect(Rect2(4, 3, pause_w - 4.0, 14), Color(CqbHudStyle.AMBER, 0.22))
		_text(Vector2(x, y), tr("UI_PAUSE"), CqbHudStyle.AMBER, pause_w - 8.0)
	x = 6.0 + pause_w

	var ph: int = combat.player.hull if combat.player != null else 0
	var pmax: int = combat.player.hull_max if combat.player != null else 0
	var eh: int = combat.enemy.hull if combat.enemy != null else 0
	var emax: int = combat.enemy.hull_max if combat.enemy != null else 0
	var pcol: Color = _hull_color(ph, pmax, CqbHudStyle.CYAN)
	var ecol: Color = _hull_color(eh, emax, CqbHudStyle.AMBER)
	var pship: String = "%s %d/%d" % [tr("UI_SHIP_PLAYER"), ph, pmax]
	var eship: String = "%s %d/%d" % [tr("UI_SHIP_ENEMY"), eh, emax]
	_text(Vector2(x, y), pship, pcol, 130.0)
	x += 134.0
	_text(Vector2(x, y), eship, ecol, 130.0)
	x += 134.0

	var range_u: int = 0
	var dv: int = 0
	var fold_pct: int = 0
	if combat.pursuit != null:
		range_u = int(combat.pursuit.range_milli / 1000)
		dv = int(combat.pursuit.dv_milli("player") / 1000)
		fold_pct = int(round(float(combat.pursuit.fold_charge_milli("player")) / 10.0))
	var heat: int = combat.player_heat.heat_points() if combat.player_heat != null else 0
	var heat_col: Color = CqbHudStyle.TEXT
	if heat >= 80:
		heat_col = CqbHudStyle.RED
	elif heat >= 50:
		heat_col = CqbHudStyle.AMBER
	_text(Vector2(x, y), "%s %d" % [tr("UI_SHIP_RANGE"), range_u], CqbHudStyle.TEXT, 78.0)
	x += 80.0
	_text(Vector2(x, y), "%s %d%%" % [tr("UI_SHIP_HEAT"), heat], heat_col, 72.0)
	x += 74.0
	_text(Vector2(x, y), "%s %d" % [tr("UI_SHIP_DV"), dv], CqbHudStyle.TEXT_DIM, 70.0)
	x += 72.0
	_text(Vector2(x, y), "%s %d%%" % [tr("UI_SHIP_FOLD"), fold_pct], CqbHudStyle.TEXT, 70.0)


func _draw_titles(is_enemy: bool) -> void:
	var r: Rect2 = ShipHudLayout.title_area(is_enemy, iso_layout)
	CqbHudStyle.draw_panel(self, r, false)
	if combat == null:
		return
	var ship: ShipState = combat.enemy if is_enemy else combat.player
	if ship == null:
		return
	var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
	var tcol: Color = CqbHudStyle.AMBER if is_enemy else CqbHudStyle.CYAN
	if is_enemy == focus_enemy:
		tcol = CqbHudStyle.TEXT
	_text(Vector2(r.position.x + 4.0, r.position.y + 1.0), title, tcol, 56.0)


## ISO-4: under the enemy board: the aimed room (name, hull pips, damage, power) and the enemy
## guns with their charge and what they are locked on.
func _draw_target() -> void:
	var r: Rect2 = ShipHudLayout.ISO_TARGET
	CqbHudStyle.draw_panel(self, r, false)
	if combat == null or combat.enemy == null:
		return
	var x: float = r.position.x + 5.0
	var y: float = r.position.y + 3.0
	var label: String = tr("UI_SHIP_TARGET")
	if combat.enemy.rooms.has(aim_cursor):
		var room: Dictionary = combat.enemy.rooms[aim_cursor]
		label = "%s  %s" % [tr("UI_SHIP_TARGET"), _short_system(str(room.get("system", "")), aim_cursor)]
		_text(Vector2(x, y), label, CqbHudStyle.AMBER, r.size.x - 10.0)
		# Room hull pips: lit = intact, red = damaged.
		var mx: int = int(room.get("max_hp", 0))
		var hp: int = int(room.get("hp", mx))
		var px: float = x
		for i: int in mini(mx, 16):
			var col: Color = CqbHudStyle.CRT if i < hp else CqbHudStyle.RED
			draw_rect(Rect2(px, y + 15.0, 5.0, 5.0), CqbHudStyle.INK)
			draw_rect(Rect2(px + 1.0, y + 16.0, 3.0, 3.0), col)
			px += 6.0
	else:
		_text(Vector2(x, y), label, CqbHudStyle.TEXT_DIM, r.size.x - 10.0)
	# Enemy guns: name, charge bar, and the room they are locked on.
	y += 25.0
	_text(Vector2(x, y), tr("UI_SHIP_ENEMY_GUNS"), CqbHudStyle.TEXT_DIM, r.size.x - 10.0)
	y += 14.0
	if combat.enemy_weapons == null:
		return
	var col_w: float = floorf((r.size.x - 10.0) / 2.0)
	var k: int = 0
	for mv: Variant in combat.enemy_weapons.state_dict().get("mounts", []):
		if typeof(mv) != TYPE_DICTIONARY or k >= 2:
			continue
		var m: Dictionary = mv
		var rid: String = str(m.get("room", ""))
		var sys: String = str(combat.enemy.rooms.get(rid, {}).get("system", "")) if combat.enemy.rooms.has(rid) else ""
		var cx: float = x + col_w * float(k)
		_text(Vector2(cx, y - 2.0), _fit_text(_short_system(sys, rid), 34.0), CqbHudStyle.TEXT, 36.0)
		var bar: Rect2 = Rect2(cx + 36.0, y + 2.0, col_w - 42.0, 6.0)
		draw_rect(bar, CqbHudStyle.INK)
		draw_rect(bar, CqbHudStyle.PANEL_EDGE, false)
		var c: float = clampf(float(int(m.get("charge_milli", 0))) / 1000.0, 0.0, 1.0)
		var fw: float = floorf((bar.size.x - 2.0) * c)
		if fw > 0.0:
			draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(fw, bar.size.y - 2.0)), CqbHudStyle.RED if c >= 1.0 else CqbHudStyle.AMBER)
		# What the gun is locked on (the orange-dashed room on our board).
		var tgt: String = str(m.get("target", ""))
		if tgt != "" and combat.player != null and combat.player.rooms.has(tgt):
			var tname: String = _short_system(str(combat.player.rooms[tgt].get("system", "")), tgt)
			_text(Vector2(cx, y + 12.0), "→ " + tname, Color(1.0, 0.5, 0.12), col_w - 4.0)
		k += 1


func _draw_systems() -> void:
	var r: Rect2 = ShipHudLayout.SYS
	CqbHudStyle.draw_panel(self, r, true)
	if combat == null or combat.player == null:
		return
	var used: int = combat.player.allocated_power()
	var cap: int = combat.player.reactor_power
	_text(Vector2(r.position.x + 6.0, r.position.y + 3.0), "%s %d/%d" % [tr("UI_SHIP_POWER"), used, cap], CqbHudStyle.TEXT, 120.0)
	var rad: String = tr("UI_SHIP_RADIATORS_OPEN") if (combat.player_heat != null and combat.player_heat.radiators_deployed) else tr("UI_SHIP_RADIATORS_STOWED")
	_text(Vector2(r.position.x + 130.0, r.position.y + 3.0), "%s %s" % [tr("SYS_RADIATORS_NAME"), rad], CqbHudStyle.AMBER if (combat.player_heat != null and combat.player_heat.radiators_deployed) else CqbHudStyle.TEXT_DIM, 160.0)
	var repair: String = _repair_label()
	if not repair.is_empty():
		_text(Vector2(r.position.x + 294.0, r.position.y + 3.0), repair, CqbHudStyle.CRT, 108.0)

	var slots: Array[Dictionary] = system_slots()
	if slots.is_empty():
		return
	var inner: Rect2 = Rect2(r.position.x + 4.0, r.position.y + 18.0, r.size.x - 8.0, r.size.y - 22.0)
	var sw: float = inner.size.x / float(slots.size())
	for i in range(slots.size()):
		var slot: Dictionary = slots[i]
		var sr: Rect2 = Rect2(inner.position.x + sw * float(i), inner.position.y, sw - 2.0, inner.size.y)
		_draw_system_slot(sr, slot)


func _draw_system_slot(sr: Rect2, slot: Dictionary) -> void:
	var selected: bool = str(slot.get("id", "")) == player_cursor
	var offline: bool = bool(slot.get("offline", false))
	var damaged: bool = int(slot.get("damaged", 0)) > 0
	if selected:
		draw_rect(sr, Color(CqbHudStyle.CYAN, 0.16))
		draw_rect(sr, CqbHudStyle.CYAN, false)
	var name: String = _fit_text(str(slot.get("short", "")), sr.size.x - 4.0)
	var ncol: Color = CqbHudStyle.TEXT
	if offline:
		ncol = CqbHudStyle.RED
	elif damaged:
		ncol = CqbHudStyle.AMBER
	_text(Vector2(sr.position.x + 2.0, sr.position.y + 1.0), name, ncol, sr.size.x - 3.0)
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	if cap > 0:
		CqbHudStyle.draw_pips(self, Vector2(sr.position.x + 2.0, sr.position.y + 16.0), cap, pwr, 0, CqbHudStyle.CRT if not offline else CqbHudStyle.RED)
	var charge: float = float(slot.get("charge", 0.0))
	if bool(slot.get("weapon", false)):
		# A-10: brighter charge bar — dark well, lit outline, bright fill with a highlight
		# row and quarter ticks; full charge turns CRT green. Meaning also in the length.
		var bar: Rect2 = Rect2(sr.position.x + 2.0, sr.position.y + 26.0, maxf(8.0, sr.size.x - 6.0), 6.0)
		draw_rect(bar, CqbHudStyle.INK)
		draw_rect(bar, CqbHudStyle.PANEL_EDGE, false)
		var fill_w: float = floorf((bar.size.x - 2.0) * clampf(charge, 0.0, 1.0))
		var ccol: Color = CHARGE if charge < 1.0 else CqbHudStyle.CRT
		if fill_w > 0.0:
			draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(fill_w, bar.size.y - 2.0)), ccol)
			draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(fill_w, 1.0)), ccol.lightened(0.45))
		for q: int in range(1, 4):
			var tx: float = bar.position.x + 1.0 + floorf((bar.size.x - 2.0) * float(q) / 4.0)
			draw_rect(Rect2(tx, bar.position.y + 1.0, 1.0, 1.0), CqbHudStyle.TEXT_DIM)
	if bool(slot.get("repairing", false)):
		_text(Vector2(sr.position.x + 2.0, sr.position.y + 34.0), tr("UI_SHIP_REPAIR"), CqbHudStyle.CRT, sr.size.x - 3.0)


func _draw_log() -> void:
	var r: Rect2 = ShipHudLayout.LOG
	CqbHudStyle.draw_panel(self, r, false)
	var y: float = r.position.y + 3.0
	var shown: int = mini(5, log_lines.size())
	var start: int = log_lines.size() - shown
	for i in range(shown):
		_text(Vector2(r.position.x + 4.0, y), log_lines[start + i], CqbHudStyle.TEXT, r.size.x - 8.0)
		y += 13.0


func _draw_hint() -> void:
	var r: Rect2 = ShipHudLayout.HINT
	CqbHudStyle.draw_panel(self, r, false)
	_text(Vector2(r.position.x + 6.0, r.position.y + 3.0), tr("UI_SHIP_PROMPT"), CqbHudStyle.TEXT_DIM, r.size.x - 12.0)


func _text(pos: Vector2, s: String, col: Color, width: float = -1.0) -> void:
	var f: Font = font if font != null else CqbHudStyle.font(self)
	draw_string(f, pos + Vector2(0, 10), s, HORIZONTAL_ALIGNMENT_LEFT, width, CqbHudStyle.FONT_SIZE, col)


func _width(s: String) -> float:
	var f: Font = font if font != null else CqbHudStyle.font(self)
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, CqbHudStyle.FONT_SIZE).x


func _hull_color(hp: int, mx: int, base: Color) -> Color:
	if mx <= 0:
		return base
	var ratio: float = float(hp) / float(mx)
	if ratio <= 0.33:
		return CqbHudStyle.RED
	if ratio <= 0.6:
		return CqbHudStyle.AMBER
	return base


func _crew_members() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if combat == null or combat.player_crew == null:
		return out
	for cid: String in combat.player_crew.member_ids():
		var m: Dictionary = combat.player_crew.member(cid)
		if not m.is_empty():
			out.append(m)
	return out


func _is_repairing(m: Dictionary) -> bool:
	return str(m.get("task", "")) == "repair" or str(m.get("pending_task", "")) == "repair"


func _repair_label() -> String:
	for m: Dictionary in _crew_members():
		if not _is_repairing(m):
			continue
		var room_id: String = str(m.get("target", m.get("room", "")))
		var room_name: String = room_id
		if combat.player != null and combat.player.rooms.has(room_id):
			room_name = tr(str(combat.player.rooms[room_id].get("name_key", room_id)))
		return "%s %s" % [tr("UI_SHIP_REPAIR"), room_name]
	return ""


func system_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if combat == null or combat.player == null:
		return out
	var ids: Array[String] = []
	for rid: String in combat.player.rooms.keys():
		ids.append(rid)
	ids.sort()
	# Prefer a stable combat-relevant order when the ids are the sparrow set.
	var preferred: Array[String] = ["bridge", "rail_a", "rail_b", "pdc", "reactor", "drive", "radiators", "fold", "life", "brig", "pod"]
	var ordered: Array[String] = []
	for pid: String in preferred:
		if ids.has(pid):
			ordered.append(pid)
	for rid: String in ids:
		if not ordered.has(rid):
			ordered.append(rid)
	var mounts: Dictionary = {}
	if combat.player_weapons != null:
		for m: Variant in combat.player_weapons.state_dict().get("mounts", []):
			if typeof(m) == TYPE_DICTIONARY:
				mounts[str(m.get("room", ""))] = m
	var repairing: Dictionary = {}
	for m: Dictionary in _crew_members():
		if _is_repairing(m):
			repairing[str(m.get("target", m.get("room", "")))] = true
	for rid: String in ordered:
		var room: Dictionary = combat.player.rooms[rid]
		var sys: String = str(room.get("system", ""))
		var short_name: String = _short_system(sys, rid)
		var charge: float = 0.0
		var is_weapon: bool = mounts.has(rid)
		if is_weapon:
			charge = float(int(mounts[rid].get("charge_milli", 0))) / 1000.0
		var offline: bool = false
		if combat.player_heat != null:
			offline = combat.player_heat.is_offline(rid)
		out.append({
			"id": rid,
			"system": sys,
			"short": short_name,
			"power": int(room.get("power", 0)),
			"power_cap": int(room.get("power_cap", 0)),
			"damaged": int(room.get("damaged", 0)),
			"offline": offline,
			"charge": charge,
			"weapon": is_weapon,
			"repairing": repairing.has(rid),
		})
	return out


func _short_system(sys: String, rid: String) -> String:
	match sys:
		"bridge":
			return tr("UI_SHIP_SLOT_BRIDGE")
		"railgun_mount":
			var rail: String = tr("UI_SHIP_SLOT_RAIL")
			if rid.ends_with("_a"):
				return rail + "A"
			if rid.ends_with("_b"):
				return rail + "B"
			return rail
		"pdc":
			return tr("UI_SHIP_SLOT_PDC")
		"reactor":
			return tr("UI_SHIP_SLOT_REACTOR")
		"main_drive":
			return tr("UI_SHIP_SLOT_DRIVE")
		"radiators":
			return tr("UI_SHIP_SLOT_RAD")
		"fold_drive":
			return tr("UI_SHIP_SLOT_FOLD")
		"life_support":
			return tr("UI_SHIP_SLOT_LIFE")
		"brig":
			return tr("UI_SHIP_SLOT_BRIG")
		"escape_pod":
			return tr("UI_SHIP_SLOT_POD")
		_:
			return rid


func _fit_text(s: String, max_w: float) -> String:
	if max_w <= 0.0 or _width(s) <= max_w:
		return s
	var t: String = s
	while t.length() > 1 and _width(t) > max_w:
		t = t.substr(0, t.length() - 1)
	return t


## Click on a system slot in the bottom bar.
func system_at(pos: Vector2) -> String:
	var slots: Array[Dictionary] = system_slots()
	if slots.is_empty():
		return ""
	var r: Rect2 = ShipHudLayout.SYS
	var inner: Rect2 = Rect2(r.position.x + 4.0, r.position.y + 18.0, r.size.x - 8.0, r.size.y - 22.0)
	if not inner.has_point(pos):
		return ""
	var sw: float = inner.size.x / float(slots.size())
	var i: int = int((pos.x - inner.position.x) / sw)
	if i < 0 or i >= slots.size():
		return ""
	return str(slots[i].get("id", ""))
