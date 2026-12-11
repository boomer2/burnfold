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
## ISO-4b: the crew member picked in the roster (empty = none).
var selected_crew: String = ""
## SH-UI3: visual playback multiplier (1, 2 or 3). Does not change sim rules.
var playback_speed: int = 1
## SH-UI3 screenshot hook: if set, tooltips use this instead of the mouse.
var debug_hover: Vector2 = Vector2(-1, -1)
var _hover_pos: Vector2 = Vector2(-1, -1)

var _tex: Dictionary = {}
## SH-UI2: text that had to be cut during the last draw (elided or clipped). Tests keep it at 0
## for every locale; a cut label would be a layout bug.
var cut_count: int = 0
## What was cut (for the failing-test message); cleared with cut_count.
var cut_log: PackedStringArray = PackedStringArray()


## Weapon charge fill (A-10): brighter than the A-04 amber so a partial charge reads.
const CHARGE: Color = Color8(255, 196, 64)
## SH-UI2 frameless HUD: floating translucent plates with one thin accent line.
const PLATE: Color = Color(0.035, 0.045, 0.06, 0.66)
const CARD: Color = Color(0.07, 0.09, 0.12, 0.72)
const CARD_SEL: Color = Color(0.08, 0.2, 0.24, 0.8)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_NEAREST
	set_process(true)


func _process(_delta: float) -> void:
	if not iso_layout:
		return
	var pos: Vector2 = debug_hover if debug_hover.x >= 0.0 else get_local_mouse_position()
	if pos != _hover_pos:
		_hover_pos = pos
		queue_redraw()


func _draw() -> void:
	cut_count = 0
	cut_log = PackedStringArray()
	if iso_layout:
		_draw_iso()
		return
	# Space between the two ship panels so the world doesn't peek through.
	for g: Rect2 in ShipHudLayout.gutters(iso_layout):
		draw_rect(g, CqbHudStyle.INK)
	_draw_top()
	_draw_titles(false)
	_draw_titles(true)
	_draw_systems()
	_draw_log()
	_draw_hint()


## SH-UI2: the iso top bar is one thin translucent plate; every field has a slot as wide as its
## worst case in the current language, so labels are never cut and never jump.
func _draw_top_iso() -> void:
	var r: Rect2 = ShipHudLayout.ISO_TOP
	_plate(r, IsoHudStyle.NEUTRAL, false)
	_draw_speed_cluster()
	if combat == null:
		return
	var y: float = r.position.y + 1.0
	var x: float = 3.0
	var limit: float = ShipHudLayout.speed_cluster().position.x - 6.0
	var ph: int = combat.player.hull if combat.player != null else 0
	var pmax: int = combat.player.hull_max if combat.player != null else 0
	var eh: int = combat.enemy.hull if combat.enemy != null else 0
	var emax: int = combat.enemy.hull_max if combat.enemy != null else 0
	var used: int = combat.player.allocated_power() if combat.player != null else 0
	var cap: int = combat.player.reactor_power if combat.player != null else 0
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
	var fields: Array[Dictionary] = [
		{"l": tr("UI_SHIP_PLAYER"), "v": "%d/%d" % [ph, pmax], "worst": "99/99", "col": _hull_color(ph, pmax, CqbHudStyle.CYAN)},
		{"l": tr("UI_SHIP_ENEMY"), "v": "%d/%d" % [eh, emax], "worst": "99/99", "col": _hull_color(eh, emax, CqbHudStyle.AMBER)},
		{"l": tr("UI_SHIP_POWER"), "v": "%d/%d" % [used, cap], "worst": "9/9", "col": CqbHudStyle.TEXT},
		{"l": tr("UI_SHIP_RANGE"), "v": "%d" % range_u, "worst": "999", "col": CqbHudStyle.TEXT},
		{"l": tr("UI_SHIP_HEAT"), "v": "%d%%" % heat, "worst": "100%", "col": heat_col},
		{"l": tr("UI_SHIP_DV"), "v": "%d" % dv, "worst": "99", "col": CqbHudStyle.TEXT_DIM},
		{"l": tr("UI_SHIP_FOLD"), "v": "%d%%" % fold_pct, "worst": "100%", "col": CqbHudStyle.TEXT},
	]
	for f: Dictionary in fields:
		var w: float = _width("%s %s" % [str(f["l"]), str(f["worst"])])
		if x + w > limit:
			# Should not happen (tests keep the cluster and worst-case fields in 640). Skip
			# rather than cut a number.
			break
		_label_value(Vector2(x, y), str(f["l"]), str(f["v"]), f["col"] as Color, w)
		x += w + 6.0
		if x + 1.0 < limit:
			draw_rect(Rect2(x - 3.0, r.position.y + 4.0, 1.0, r.size.y - 8.0), Color(IsoHudStyle.NEUTRAL, 0.45))
			x += 4.0


func _draw_speed_cluster() -> void:
	var paused: bool = combat != null and combat.paused
	for id: String in ["pause", "1", "2", "3"]:
		var br: Rect2 = ShipHudLayout.speed_button(id)
		var on: bool = (id == "pause" and paused) or (id != "pause" and playback_speed == id.to_int())
		var col: Color = CqbHudStyle.AMBER if (id == "pause" and paused) else (CqbHudStyle.CYAN if on else CqbHudStyle.TEXT)
		draw_rect(br, Color(col, 0.22) if on else Color(CARD.r, CARD.g, CARD.b, 0.55))
		if on:
			draw_rect(br, Color(col, 0.85), false)
		if id == "pause":
			var c: Vector2 = br.get_center()
			if paused:
				_icon_pause(c - Vector2(4.0, 4.0), col)
			else:
				_icon_play(c - Vector2(3.0, 4.0), col)
		else:
			var lab: String = "%s×" % id
			var tw: float = _width(lab)
			_text(Vector2(br.position.x + floorf((br.size.x - tw) * 0.5), br.position.y - 1.0), lab, col, br.size.x)


func _icon_pause(at: Vector2, col: Color) -> void:
	draw_rect(Rect2(at.x, at.y, 2.0, 8.0), col)
	draw_rect(Rect2(at.x + 4.0, at.y, 2.0, 8.0), col)


func _icon_play(at: Vector2, col: Color) -> void:
	for i: int in 7:
		var inset: int = i if i < 4 else 6 - i
		draw_rect(Rect2(at.x, at.y + float(i), 2.0 + float(inset), 1.0), col)


func _draw_top(framed: bool = false) -> void:
	var r: Rect2 = ShipHudLayout.top_rect(framed)
	CqbHudStyle.draw_panel(self, r, false)
	if combat == null:
		return
	var x: float = 6.0
	var y: float = r.position.y + 3.0
	# Reserved pause slot so other fields never slide under the badge.
	var pause_w: float = 72.0
	if combat.paused:
		draw_rect(Rect2(4, r.position.y + 2.0, pause_w - 4.0, r.size.y - 4.0), Color(CqbHudStyle.AMBER, 0.22))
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
	_label_value(Vector2(x, y), tr("UI_SHIP_RANGE"), "%d" % range_u, CqbHudStyle.TEXT, 78.0)
	x += 80.0
	_label_value(Vector2(x, y), tr("UI_SHIP_HEAT"), "%d%%" % heat, heat_col, 72.0)
	x += 74.0
	_label_value(Vector2(x, y), tr("UI_SHIP_DV"), "%d" % dv, CqbHudStyle.TEXT_DIM, 70.0)
	x += 72.0
	_label_value(Vector2(x, y), tr("UI_SHIP_FOLD"), "%d%%" % fold_pct, CqbHudStyle.TEXT, 70.0)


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


func _draw_systems() -> void:
	var r: Rect2 = ShipHudLayout.sys_rect(false)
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
	for i in range(slots.size()):
		_draw_system_slot(slot_rect(i, slots.size()), slots[i])


## Room for a system's short name in a power-bar slot (tests use it with the same slot rect).
static func slot_name_width(sr: Rect2) -> float:
	return sr.size.x - 4.0


## Power-bar slot rect `i` of `n`: the A-08 split, or (iso) a weapon card / system chip.
func slot_rect(i: int, n: int) -> Rect2:
	if iso_layout:
		var rects: Array[Rect2] = _slot_rects(system_slots())
		return rects[i] if i >= 0 and i < rects.size() else Rect2()
	var inner: Rect2 = ShipHudLayout.sys_inner(false)
	var sw: float = inner.size.x / float(maxi(1, n))
	return Rect2(inner.position.x + sw * float(i), inner.position.y, sw - 2.0, inner.size.y)


## SH-UI2: weapons and the PDC get cards, every other system a compact chip.
func _slot_rects(slots: Array[Dictionary]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var cards: int = 0
	var chips: int = 0
	for sl: Dictionary in slots:
		if bool(sl.get("card", false)):
			cards += 1
		else:
			chips += 1
	var ci: int = 0
	var hi: int = 0
	for sl: Dictionary in slots:
		if bool(sl.get("card", false)):
			out.append(ShipHudLayout.weapon_card(ci, cards))
			ci += 1
		else:
			out.append(ShipHudLayout.chip_rect(hi, chips))
			hi += 1
	return out


## Room for a slot's short name. Weapon cards keep name + pips on the top row; chips put
## pips/power on the second row so the name can use the full chip width.
static func slot_name_room(sr: Rect2, slot: Dictionary) -> float:
	if not bool(slot.get("card", false)):
		return sr.size.x - 8.0
	var pips: float = float(int(slot.get("power_cap", 0))) * 8.0
	var marker: float = 8.0 if (bool(slot.get("repairing", false)) or bool(slot.get("open", false))) else 0.0
	return sr.size.x - 6.0 - pips - marker


func _draw_system_slot(sr: Rect2, slot: Dictionary) -> void:
	var selected: bool = str(slot.get("id", "")) == player_cursor
	var offline: bool = bool(slot.get("offline", false))
	var damaged: bool = int(slot.get("damaged", 0)) > 0
	if selected:
		draw_rect(sr, Color(CqbHudStyle.CYAN, 0.16))
		draw_rect(sr, CqbHudStyle.CYAN, false)
	var name: String = _fit_text(str(slot.get("short", "")), slot_name_width(sr))
	var ncol: Color = CqbHudStyle.TEXT
	if offline:
		ncol = CqbHudStyle.RED
	elif damaged:
		ncol = CqbHudStyle.AMBER
	_text(Vector2(sr.position.x + 2.0, sr.position.y + 1.0), name, ncol, sr.size.x - 3.0)
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	if cap > 0:
		CqbHudStyle.draw_pips(self, Vector2(sr.position.x + 2.0, sr.position.y + (14.0 if iso_layout else 16.0)), cap, pwr, 0, CqbHudStyle.CRT if not offline else CqbHudStyle.RED)
	var charge: float = float(slot.get("charge", 0.0))
	if bool(slot.get("weapon", false)):
		# A-10: brighter charge bar — dark well, lit outline, bright fill with a highlight
		# row and quarter ticks; full charge turns CRT green. Meaning also in the length.
		var bar: Rect2 = Rect2(sr.position.x + 2.0, sr.position.y + (22.0 if iso_layout else 26.0), maxf(8.0, sr.size.x - 6.0), 6.0)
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
		_text(Vector2(sr.position.x + 2.0, sr.position.y + (27.0 if iso_layout else 34.0)), tr("UI_SHIP_REPAIR"), CqbHudStyle.CRT, sr.size.x - 3.0)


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
	draw_string(f, pos + Vector2(0, 10), _elide(s, width), HORIZONTAL_ALIGNMENT_LEFT, width, CqbHudStyle.FONT_SIZE, col)


## ISO-8 (playtest): text wider than `width` ends in "…" (same rule as the CQB HUD).
func _elide(s: String, width: float) -> String:
	if width <= 0.0 or _width(s) <= width:
		return s
	cut_count += 1
	cut_log.append(s)
	var dots: String = "\u2026"
	var n: int = s.length()
	while n > 0 and _width(s.substr(0, n).strip_edges(false, true) + dots) > width:
		n -= 1
	return s.substr(0, n).strip_edges(false, true) + dots if n > 0 else dots


## ISO-8 (playtest): "label value" in `width`; when it does not fit the label is cut, never
## the number (the JA fold gauge used to lose its percent).
func label_value_text(label: String, value: String, width: float) -> String:
	var full: String = "%s %s" % [label, value]
	if width <= 0.0 or _width(full) <= width:
		return full
	cut_count += 1
	cut_log.append(full)
	var room: float = width - _width(" " + value)
	return "%s %s" % [_elide(label, room), value] if room > 0.0 else value


func _label_value(pos: Vector2, label: String, value: String, col: Color, width: float) -> void:
	_text(pos, label_value_text(label, value, width), col, width)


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
		var weapon_id: String = ""
		var target: String = ""
		var charging: bool = false
		if is_weapon:
			charge = float(int(mounts[rid].get("charge_milli", 0))) / 1000.0
			weapon_id = str(mounts[rid].get("weapon", ""))
			target = str(mounts[rid].get("target", ""))
			charging = bool(mounts[rid].get("charging", false))
		var rads_open: bool = sys == "radiators" and combat.player_heat != null and combat.player_heat.radiators_deployed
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
			"card": is_weapon or sys == "pdc",
			"kind": ShipWeaponIcons.kind_for(weapon_id, sys),
			"target": target,
			"charging": charging,
			"open": rads_open,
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
	cut_count += 1
	cut_log.append(s)
	var t: String = s
	while t.length() > 1 and _width(t) > max_w:
		t = t.substr(0, t.length() - 1)
	return t


func system_at(pos: Vector2) -> String:
	var slots: Array[Dictionary] = system_slots()
	if slots.is_empty():
		return ""
	if iso_layout:
		var rects: Array[Rect2] = _slot_rects(slots)
		for i: int in rects.size():
			if rects[i].grow(1.0).has_point(pos):
				return str(slots[i].get("id", ""))
		return ""
	var inner: Rect2 = ShipHudLayout.sys_inner(false)
	if not inner.has_point(pos):
		return ""
	var sw: float = inner.size.x / float(slots.size())
	var i2: int = int((pos.x - inner.position.x) / sw)
	if i2 < 0 or i2 >= slots.size():
		return ""
	return str(slots[i2].get("id", ""))


# ------------------------------------------------------------------ ISO-4b ----

## SH-UI2 bottom strip: weapon cards (icon, name, state, charge bar, power pips, target) and a
## block of compact chips for the other systems. Both are floating plates.
func _draw_weapons_and_chips() -> void:
	if combat == null or combat.player == null:
		return
	var slots: Array[Dictionary] = system_slots()
	var rects: Array[Rect2] = _slot_rects(slots)
	var has_chips: bool = false
	for i: int in slots.size():
		if not bool(slots[i].get("card", false)):
			has_chips = true
	if has_chips:
		_plate(ShipHudLayout.ISO_SYS, IsoHudStyle.OWN, true)
	for i2: int in slots.size():
		if bool(slots[i2].get("card", false)):
			_draw_weapon_card(rects[i2], slots[i2])
		else:
			_draw_chip(rects[i2], slots[i2])


func _slot_name_color(slot: Dictionary) -> Color:
	if bool(slot.get("offline", false)):
		return CqbHudStyle.RED
	if int(slot.get("damaged", 0)) > 0:
		return CqbHudStyle.AMBER
	return CqbHudStyle.TEXT


func _draw_weapon_card(cr: Rect2, slot: Dictionary) -> void:
	var selected: bool = str(slot.get("id", "")) == player_cursor
	var offline: bool = bool(slot.get("offline", false))
	var weapon: bool = bool(slot.get("weapon", false))
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	var tgt: String = str(slot.get("target", ""))
	var armed: bool = weapon and tgt != "" and combat.enemy != null and combat.enemy.rooms.has(tgt)
	var accent: Color = CqbHudStyle.AMBER if armed else (CqbHudStyle.CYAN if selected else IsoHudStyle.NEUTRAL)
	_plate(cr, accent, true, CARD_SEL if selected else CARD)
	var pip_w: float = float(cap) * 8.0
	_text(Vector2(cr.position.x + 3.0, cr.position.y), str(slot.get("short", "")), _slot_name_color(slot), cr.size.x - 6.0 - pip_w)
	if cap > 0:
		CqbHudStyle.draw_pips(self, Vector2(cr.end.x - 3.0 - pip_w + 2.0, cr.position.y + 4.0), cap, pwr, 0, CqbHudStyle.CRT if not offline else CqbHudStyle.RED)
	# SH-UI3: 2x nearest icon on a dark well, state beside it when it fits (else the bar colour + tooltip).
	var icon: Image = ShipWeaponIcons.image(str(slot.get("kind", "generic")))
	var iw: float = float(ShipWeaponIcons.W * 2)
	var ih: float = float(ShipWeaponIcons.H * 2)
	var ix: float = cr.position.x + 3.0
	var iy: float = cr.position.y + 13.0
	draw_rect(Rect2(ix - 1.0, iy - 1.0, iw + 2.0, ih + 2.0), Color(0.0, 0.0, 0.0, 0.45))
	draw_texture_rect(_texture(icon), Rect2(ix, iy, iw, ih), false)
	var charge: float = float(slot.get("charge", 0.0))
	var state: String
	var scol: Color
	if offline:
		state = tr("UI_SHIP_WPN_OFFLINE")
		scol = CqbHudStyle.RED
	elif cap > 0 and pwr <= 0:
		state = tr("UI_SHIP_WPN_UNPOWERED")
		scol = CqbHudStyle.AMBER
	elif weapon and charge < 1.0:
		state = "%d%%" % int(floor(charge * 100.0))
		scol = CHARGE
	else:
		state = tr("UI_SHIP_WPN_READY")
		scol = CqbHudStyle.CRT
	var sx: float = ix + iw + 3.0
	var sw: float = cr.end.x - 3.0 - sx
	if sw >= 8.0 and _width(state) <= sw:
		_text(Vector2(sx, iy + 5.0), state, scol, sw)
	# Taller charge / power bar with quarter ticks (weapons) or power segments (PDC).
	var bar: Rect2 = Rect2(cr.position.x + 3.0, cr.position.y + 39.0, cr.size.x - 6.0, 8.0)
	if weapon:
		var ccol: Color = CHARGE if charge < 1.0 else CqbHudStyle.CRT
		if offline or (cap > 0 and pwr <= 0):
			ccol = scol
		IsoHudStyle.draw_bar(self, bar, charge if not offline and pwr > 0 else 0.0, ccol, 4)
	elif cap > 0:
		IsoHudStyle.draw_bar(self, bar, float(pwr) / float(cap), CqbHudStyle.CRT if not offline else CqbHudStyle.RED, cap)
	# Target row, full width so "No lock" / CJK fits.
	if weapon:
		var ty: float = cr.position.y + 49.0
		if armed:
			var tsys: String = str(combat.enemy.rooms[tgt].get("system", ""))
			var acol: Color = Color(1.0, 0.5, 0.12)
			_arrow(Vector2(cr.position.x + 3.0, ty + 4.0), acol)
			_icon(tsys, Vector2(cr.position.x + 13.0, ty + 2.0))
			_text(Vector2(cr.position.x + 24.0, ty), _short_system(tsys, tgt), acol, cr.size.x - 27.0)
		else:
			_text(Vector2(cr.position.x + 3.0, ty), tr("UI_SHIP_GUN_IDLE"), CqbHudStyle.TEXT_DIM, cr.size.x - 6.0)
	if bool(slot.get("repairing", false)):
		_wrench(Vector2(cr.end.x - 8.0, cr.end.y - 8.0))
	if selected:
		_brackets(cr, CqbHudStyle.CYAN)


func _draw_chip(cr: Rect2, slot: Dictionary) -> void:
	var selected: bool = str(slot.get("id", "")) == player_cursor
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	var offline: bool = bool(slot.get("offline", false))
	var open: bool = bool(slot.get("open", false))
	var damaged: bool = int(slot.get("damaged", 0)) > 0
	var fill: Color = Color(0, 0, 0, 0)
	if selected:
		fill = Color(CqbHudStyle.CYAN, 0.18)
	elif offline:
		fill = Color(CqbHudStyle.RED, 0.16)
	elif damaged:
		fill = Color(CqbHudStyle.AMBER, 0.14)
	elif cap > 0 and pwr <= 0:
		fill = Color(CqbHudStyle.TEXT_DIM, 0.12)
	if fill.a > 0.0:
		draw_rect(cr, fill)
	var accent: Color = CqbHudStyle.CYAN if selected else (CqbHudStyle.RED if offline else (CqbHudStyle.AMBER if damaged or (cap > 0 and pwr <= 0) else CqbHudStyle.CRT))
	draw_rect(Rect2(cr.position.x, cr.position.y, 2.0, cr.size.y), accent)
	if selected:
		draw_rect(cr, CqbHudStyle.CYAN, false)
	var ncol: Color = CqbHudStyle.AMBER if open and not offline else _slot_name_color(slot)
	_text(Vector2(cr.position.x + 4.0, cr.position.y - 1.0), str(slot.get("short", "")), ncol, slot_name_room(cr, slot))
	# Second row: readable "used/cap" and a short bar (replaces a crowded pip row on a narrow chip).
	if cap > 0:
		var pcol: Color = CqbHudStyle.RED if offline else (CqbHudStyle.CRT if pwr > 0 else CqbHudStyle.AMBER)
		_text(Vector2(cr.position.x + 4.0, cr.position.y + 12.0), "%d/%d" % [pwr, cap], pcol, cr.size.x - 14.0)
		IsoHudStyle.draw_bar(self, Rect2(cr.position.x + 4.0, cr.end.y - 5.0, cr.size.x - 8.0, 3.0), float(pwr) / float(cap), pcol, 0)
	if open:
		draw_rect(Rect2(cr.end.x - 8.0, cr.position.y + 15.0, 1.0, 1.0), CqbHudStyle.AMBER)
		draw_rect(Rect2(cr.end.x - 9.0, cr.position.y + 16.0, 3.0, 1.0), CqbHudStyle.AMBER)
		draw_rect(Rect2(cr.end.x - 10.0, cr.position.y + 17.0, 5.0, 1.0), CqbHudStyle.AMBER)
	if bool(slot.get("repairing", false)):
		_wrench(Vector2(cr.end.x - 10.0, cr.position.y + 14.0))


## 7x5 right arrow (a font glyph would cost 12px).
func _arrow(at: Vector2, col: Color) -> void:
	draw_rect(Rect2(at.x, at.y + 2.0, 6.0, 1.0), col)
	draw_rect(Rect2(at.x + 4.0, at.y, 1.0, 5.0), col)
	draw_rect(Rect2(at.x + 5.0, at.y + 1.0, 1.0, 3.0), col)
	draw_rect(Rect2(at.x + 6.0, at.y + 2.0, 1.0, 1.0), col)


## Tiny green cross: someone is repairing this system.
func _wrench(at: Vector2) -> void:
	draw_rect(Rect2(at.x + 2.0, at.y, 2.0, 6.0), CqbHudStyle.CRT)
	draw_rect(Rect2(at.x, at.y + 2.0, 6.0, 2.0), CqbHudStyle.CRT)


func _draw_iso() -> void:
	_draw_top_iso()
	_draw_board_frame(false)
	_draw_board_frame(true)
	_draw_target_iso()
	_draw_roster()
	_draw_weapons_and_chips()
	_draw_log_iso()
	_draw_alerts()
	_draw_tooltip()


func _texture(img: Image) -> Texture2D:
	var key: int = img.get_instance_id()
	if not _tex.has(key):
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


## Frameless HUD plate: translucent dark fill, one thin accent line (top or bottom) with brighter
## ends. No bevel, no rim, no rivets.
func _plate(r: Rect2, accent: Color, line_top: bool = true, fill: Color = PLATE) -> void:
	draw_rect(r, fill)
	var ly: float = r.position.y if line_top else r.end.y - 1.0
	draw_rect(Rect2(r.position.x, ly, r.size.x, 1.0), Color(accent, 0.6))
	draw_rect(Rect2(r.position.x, ly, minf(10.0, r.size.x), 1.0), accent)
	draw_rect(Rect2(maxf(r.position.x, r.end.x - 10.0), ly, minf(10.0, r.size.x), 1.0), accent)


## Open-space corner ticks (the enemy ship sits in space, not in a box).
func _ticks(r: Rect2, col: Color) -> void:
	var a: float = 7.0
	for c: Vector2 in [r.position, Vector2(r.end.x - 1.0, r.position.y), Vector2(r.position.x, r.end.y - 1.0), r.end - Vector2(1, 1)]:
		var sx: float = 1.0 if c.x <= r.position.x + 1.0 else -1.0
		var sy: float = 1.0 if c.y <= r.position.y + 1.0 else -1.0
		draw_rect(Rect2(Vector2(c.x if sx > 0.0 else c.x - a + 1.0, c.y), Vector2(a, 1)), col)
		draw_rect(Rect2(Vector2(c.x, c.y if sy > 0.0 else c.y - a + 1.0), Vector2(1, a)), col)


func _icon(sys: String, at: Vector2) -> void:
	var img: Image = IsoShipPainter.badge_icon(sys)
	if img != null:
		draw_texture(_texture(img), at)


func _draw_board_frame(is_enemy: bool) -> void:
	var r: Rect2 = ShipHudLayout.ship_panel(is_enemy, true)
	var title: String = tr("UI_SHIP_ENEMY") if is_enemy else tr("UI_SHIP_PLAYER")
	var accent: Color = IsoHudStyle.FOE if is_enemy else IsoHudStyle.OWN
	# SH-UI2: no frames. The player board has a name tag; the enemy inset has corner ticks.
	_ticks(r, Color(accent, 0.55))
	var tag: Rect2 = Rect2(r.position + Vector2(4, 3), Vector2(_width(title) + 10.0, 14.0))
	draw_rect(tag, Color(0.035, 0.045, 0.06, 0.78))
	draw_rect(Rect2(tag.position, Vector2(2, tag.size.y)), accent)
	if combat == null:
		return
	var tcol: Color = CqbHudStyle.AMBER if is_enemy else CqbHudStyle.CYAN
	if is_enemy == focus_enemy:
		tcol = CqbHudStyle.TEXT
	_text(Vector2(tag.position.x + 6.0, tag.position.y + 1.0), title, tcol, tag.size.x - 8.0)


## Target read-out (SH-LAYOUT2: a wide strip at the top right). Left block: the aimed room
## (badge, name, hull pips) and the enemy guns, one row each (badge, name, charge, lock). Right
## block: the enemy crew (portrait in the enemy suit colour, hull bar, task).
func _draw_target_iso() -> void:
	var r: Rect2 = ShipHudLayout.ISO_TARGET
	var label: String = tr("UI_SHIP_TARGET")
	_plate(r, IsoHudStyle.FOE)
	if combat == null or combat.enemy == null:
		return
	var x: float = r.position.x + 6.0
	var y: float = r.position.y + 2.0
	_text(Vector2(x, y), label, CqbHudStyle.AMBER, 60.0)
	var hx: float = x + _width(label) + 12.0
	if combat.enemy.rooms.has(aim_cursor):
		var room: Dictionary = combat.enemy.rooms[aim_cursor]
		var sys: String = str(room.get("system", ""))
		_icon(sys, Vector2(hx, y + 2.0))
		var nm: String = _short_system(sys, aim_cursor)
		_text(Vector2(hx + 12.0, y), nm, CqbHudStyle.TEXT, 60.0)
		var mx: int = int(room.get("max_hp", 0))
		var hp: int = int(room.get("hp", mx))
		var px: float = hx + 16.0 + _width(nm)
		for i: int in mini(mx, 12):
			draw_rect(Rect2(px, y + 4.0, 5.0, 6.0), IsoHudStyle.INK)
			draw_rect(Rect2(px + 1.0, y + 5.0, 3.0, 4.0), CqbHudStyle.CRT if i < hp else CqbHudStyle.RED)
			px += 6.0
	# Enemy guns, one row each.
	var gun_w: float = TARGET_GUNS_W - 8.0
	if combat.enemy_weapons != null:
		var k: int = 0
		for mv: Variant in combat.enemy_weapons.state_dict().get("mounts", []):
			if typeof(mv) != TYPE_DICTIONARY or k >= 2:
				continue
			var m: Dictionary = mv
			var rid: String = str(m.get("room", ""))
			var gsys: String = str(combat.enemy.rooms.get(rid, {}).get("system", "")) if combat.enemy.rooms.has(rid) else ""
			var gy: float = r.position.y + 18.0 + 17.0 * float(k)
			_icon(gsys, Vector2(x, gy + 2.0))
			_text(Vector2(x + 11.0, gy), _fit_text(_short_system(gsys, rid), 30.0), CqbHudStyle.TEXT, 32.0)
			var c: float = clampf(float(int(m.get("charge_milli", 0))) / 1000.0, 0.0, 1.0)
			IsoHudStyle.draw_bar(self, Rect2(x + 44.0, gy + 4.0, 36.0, 6.0), c, CqbHudStyle.RED if c >= 1.0 else CqbHudStyle.AMBER, 4)
			var tgt: String = str(m.get("target", ""))
			var tx0: float = x + 86.0
			if tgt != "" and combat.player != null and combat.player.rooms.has(tgt):
				var tsys: String = str(combat.player.rooms[tgt].get("system", ""))
				_text(Vector2(tx0, gy), "→", Color(1.0, 0.5, 0.12), 12.0)
				_icon(tsys, Vector2(tx0 + 13.0, gy + 2.0))
				_text(Vector2(tx0 + 24.0, gy), _short_system(tsys, tgt), Color(1.0, 0.5, 0.12), x + gun_w - tx0 - 24.0)
			else:
				_text(Vector2(tx0, gy), tr("UI_SHIP_GUN_IDLE"), CqbHudStyle.TEXT_DIM, x + gun_w - tx0)
			k += 1
		# SH-FURN: a ship with fewer than two guns fills the free rows with its hull (digits + bar).
		if k < 2:
			var hy: float = r.position.y + 18.0 + 17.0 * float(k)
			var hull_txt: String = "%d/%d" % [combat.enemy.hull, combat.enemy.hull_max]
			_text(Vector2(x, hy), hull_txt, CqbHudStyle.TEXT, 44.0)
			IsoHudStyle.draw_bar(self, Rect2(x + 48.0, hy + 4.0, gun_w - 52.0, 6.0), float(combat.enemy.hull) / float(maxi(1, combat.enemy.hull_max)), _hp_color(combat.enemy.hull, combat.enemy.hull_max), 10)
	# Separator groove, then the enemy crew.
	var sx: float = r.position.x + TARGET_GUNS_W
	draw_rect(Rect2(sx, r.position.y + 4.0, 1.0, r.size.y - 8.0), Color(IsoHudStyle.NEUTRAL, 0.4))
	var crew: Array[Dictionary] = _members_of(combat.enemy_crew)
	var cw: float = target_crew_cell_w()
	for i2: int in mini(3, crew.size()):
		var em: Dictionary = crew[i2]
		var cr: Rect2 = Rect2(sx + 4.0 + cw * float(i2), r.position.y + 5.0, cw - 2.0, 38.0)
		var alive: bool = bool(em.get("alive", true))
		# SH-LAYOUT2: the same bare-headed bust as the player's, in the enemy suit colour.
		var img: Image = RetroArt.bust(RetroArt.ship_role(em, i2, true), not alive, 24)
		if img == null:
			img = CrewPortraitPainter.portrait(CrewPortraitPainter.look_for(em, i2), true, i2, not alive, i2)
		draw_texture(_texture(img), cr.position)
		draw_rect(Rect2(cr.position, Vector2(24, 24)), RetroArt.OCHRE, false)
		var tx: float = cr.position.x + 27.0
		var hpm: int = maxi(1, int(em.get("hp_max", em.get("hp", 1))))
		IsoHudStyle.draw_bar(self, Rect2(tx, cr.position.y + 8.0, cr.size.x - 28.0, 5.0), float(int(em.get("hp", 0))) / float(hpm), _hp_color(int(em.get("hp", 0)), hpm), mini(hpm, 10))
		# The task sits under the portrait across the whole cell (short verb, never cut).
		_text(Vector2(cr.position.x, cr.position.y + 25.0), _task_verb(em), CqbHudStyle.RED if not alive else CqbHudStyle.TEXT_DIM, cr.size.x)


## Width of the target strip's gun block; the enemy crew cells share the rest.
const TARGET_GUNS_W: float = 176.0


func target_crew_cell_w() -> float:
	return floorf((ShipHudLayout.ISO_TARGET.size.x - TARGET_GUNS_W - 8.0) / 3.0)


func _hp_color(hp: int, mx: int) -> Color:
	var ratio: float = float(hp) / float(maxi(1, mx))
	if ratio <= 0.33:
		return CqbHudStyle.RED
	if ratio <= 0.6:
		return CqbHudStyle.AMBER
	return CqbHudStyle.CRT


func _members_of(crew: ShipCrew) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if crew == null:
		return out
	for cid: String in crew.member_ids():
		var m: Dictionary = crew.member(cid)
		if not m.is_empty():
			out.append(m)
	return out


## Short task line: what the member does and where (room short name).
func _task_text(m: Dictionary, ship: ShipState) -> String:
	var verb: String = _task_verb(m)
	var where: String = _task_where(m, ship)
	return verb if where.is_empty() else "%s · %s" % [verb, where]


## SH-UI2: the verb alone, in the shortest wording (fire-fighting is "Douse", sealing "Seal").
func _task_verb(m: Dictionary) -> String:
	if not bool(m.get("alive", true)):
		return tr("UI_CREW_DEAD")
	match str(m.get("task", "idle")):
		"move":
			return tr("UI_CREW_TASK_MOVE")
		"repair":
			return tr("UI_SHIP_REPAIR")
		"extinguish":
			return tr("UI_CREW_TASK_EXTINGUISH_SHORT")
		"seal":
			return tr("UI_CREW_TASK_SEAL_SHORT")
	return tr("UI_CREW_TASK_IDLE")


## Room short name the member is in / heading to ("" for the dead or an unknown ship).
func _task_where(m: Dictionary, ship: ShipState) -> String:
	if not bool(m.get("alive", true)) or ship == null:
		return ""
	var task: String = str(m.get("task", "idle"))
	var rid: String = str(m.get("target", "")) if task != "idle" and str(m.get("target", "")) != "" else str(m.get("room", ""))
	if ship.rooms.has(rid):
		return _short_system(str(ship.rooms[rid].get("system", "")), rid)
	return ""


func crew_name(m: Dictionary, index: int) -> String:
	if bool(m.get("captain", false)):
		return tr("UI_CREW_NAME_CAPTAIN")
	if str(m.get("species", "human")) == "turgan":
		return tr("SPECIES_TURGAN_NAME")
	return tr("UI_CREW_NAME_DECKHAND")


## Roster strip: one floating card per player crew member (tag, portrait, name, hull, task, room).
func _draw_roster() -> void:
	if combat == null:
		return
	var crew: Array[Dictionary] = _crew_members()
	for i: int in mini(ShipHudLayout.ROSTER_CARDS, crew.size()):
		_draw_roster_card(ShipHudLayout.roster_card(i), crew[i], i)


func _draw_roster_card(cr: Rect2, m: Dictionary, i: int) -> void:
	var alive: bool = bool(m.get("alive", true))
	var sel: bool = str(m.get("id", "")) == selected_crew
	var tag_col: Color = IsoHudStyle.tag_color(i)
	_plate(cr, tag_col if alive else IsoHudStyle.BEVEL_LO, true, CARD_SEL if sel else CARD)
	var hpm: int = maxi(1, int(m.get("hp_max", m.get("hp", 1))))
	var hp: int = int(m.get("hp", 0)) if alive else 0
	var tcol: Color = CqbHudStyle.TEXT_DIM
	if not alive:
		tcol = CqbHudStyle.RED
	elif str(m.get("task", "idle")) not in ["idle", "move"]:
		tcol = CqbHudStyle.CRT
	# Row 1: the name across the whole card (the longest, ja "Turgan", is 60px).
	_text(Vector2(cr.position.x + 4.0, cr.position.y + 1.0), crew_name(m, i), tag_col if alive else CqbHudStyle.TEXT_DIM, cr.size.x - 8.0)
	# Row 2: portrait with its number tag, hull text and bar beside it.
	var img: Image = RetroArt.bust(RetroArt.ship_role(m, i, false), not alive, 24)
	if img == null:
		img = CrewPortraitPainter.portrait(CrewPortraitPainter.look_for(m, i), false, i + 1, not alive, i)
	var pp: Vector2 = cr.position + Vector2(5, 14)
	draw_rect(Rect2(pp - Vector2(1, 1), Vector2(26, 26)), tag_col if alive else IsoHudStyle.BEVEL_LO)
	draw_texture(_texture(img), pp)
	IsoHudStyle.draw_tag(self, pp - Vector2(3, 3), i + 1, tag_col, not alive)
	var tx: float = cr.position.x + 34.0
	var tw: float = cr.size.x - 38.0
	_text(Vector2(tx, cr.position.y + 14.0), "%d/%d" % [hp, hpm], _hp_color(hp, hpm), tw)
	IsoHudStyle.draw_bar(self, Rect2(tx, cr.position.y + 28.0, tw, 6.0), float(hp) / float(hpm), _hp_color(hp, hpm), mini(hpm, 10))
	# Row 3: what they do and where, one line ("Repair · Dv"; moving shows an arrow to the room).
	var ty: float = cr.position.y + 41.0
	var x: float = cr.position.x + 4.0
	var where: String = _task_where(m, combat.player)
	if str(m.get("task", "idle")) == "move" and alive:
		_arrow(Vector2(x, ty + 4.0), tcol)
		x += 10.0
	else:
		var verb: String = _task_verb(m)
		_text(Vector2(x, ty), verb, tcol, cr.size.x - 8.0)
		x += _width(verb) + 4.0
		if not where.is_empty():
			draw_rect(Rect2(x, ty + 6.0, 2.0, 2.0), CqbHudStyle.TEXT_DIM)
			x += 5.0
	if not where.is_empty():
		_text(Vector2(x, ty), where, CqbHudStyle.TEXT_DIM, cr.end.x - 4.0 - x)
	if sel:
		_brackets(cr, CqbHudStyle.CYAN)


func _brackets(cr: Rect2, col: Color) -> void:
	for c: Vector2 in [cr.position, Vector2(cr.end.x - 4.0, cr.position.y), Vector2(cr.position.x, cr.end.y - 4.0), cr.end - Vector2(4, 4)]:
		draw_rect(Rect2(c, Vector2(4, 1)), col)
		draw_rect(Rect2(c, Vector2(1, 4)), col)


## Click on a roster card: that crew member's id (empty when the click is elsewhere).
func crew_at(pos: Vector2) -> String:
	if not iso_layout or combat == null:
		return ""
	var crew: Array[Dictionary] = _crew_members()
	for i: int in mini(ShipHudLayout.ROSTER_CARDS, crew.size()):
		if ShipHudLayout.roster_card(i).has_point(pos):
			return str(crew[i].get("id", ""))
	return ""


func _draw_log_iso() -> void:
	var r: Rect2 = ShipHudLayout.ISO_LOG
	_plate(r, IsoHudStyle.NEUTRAL)
	_text(Vector2(r.position.x + 5.0, r.position.y + 2.0), tr("UI_SHIP_LOG_TITLE"), CqbHudStyle.TEXT_DIM, 80.0)
	# SH-LAYOUT2: the key hint sits on the title row, right-aligned, so the log keeps three rows.
	var hint: String = tr("UI_SHIP_PROMPT")
	var hw: float = minf(_width(hint), r.size.x - 100.0)
	_text(Vector2(r.end.x - 5.0 - hw, r.position.y + 2.0), hint, CqbHudStyle.TEXT_DIM, hw)
	var top: float = r.position.y + 15.0
	var rows: int = maxi(1, int((r.end.y - 3.0 - top) / 13.0))
	# Newest entries first; a long entry wraps onto more rows instead of being cut.
	var shown: Array[String] = []
	var i: int = log_lines.size() - 1
	while i >= 0 and shown.size() < rows:
		var wrapped: PackedStringArray = wrap_text(log_lines[i], r.size.x - 10.0)
		var k: int = wrapped.size() - 1
		while k >= 0 and shown.size() < rows:
			shown.push_front(wrapped[k])
			k -= 1
		i -= 1
	var y: float = top
	for line: String in shown:
		_text(Vector2(r.position.x + 5.0, y), line, CqbHudStyle.TEXT, r.size.x - 10.0)
		y += 13.0


## Greedy wrap into lines no wider than `width`: at spaces for Latin text, between any two
## characters for CJK.
func wrap_text(s: String, width: float) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var cur: String = ""
	for ci: int in s.length():
		var ch: String = s.substr(ci, 1)
		if cur.is_empty() and ch == " ":
			continue
		if _width(cur + ch) <= width or cur.is_empty():
			cur += ch
			continue
		var sp: int = cur.rfind(" ")
		if ch != " " and sp > 0:
			out.append(cur.substr(0, sp))
			cur = cur.substr(sp + 1) + ch
		else:
			out.append(cur.strip_edges(false, true))
			cur = "" if ch == " " else ch
	if not cur.is_empty():
		out.append(cur.strip_edges(false, true))
	return out

# ------------------------------------------------------------------ SH-UI3 ----

func speed_at(pos: Vector2) -> String:
	if not iso_layout:
		return ""
	return ShipHudLayout.speed_at(pos)


## Active fire / breach alerts on the player ship, in room-id order (fire first).
func alert_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if combat == null or combat.player == null or combat.player_hazards == null:
		return out
	var hz: ShipHazards = combat.player_hazards
	var ids: Array[String] = []
	for rid: String in combat.player.rooms.keys():
		ids.append(rid)
	ids.sort()
	for rid: String in ids:
		if hz.is_on_fire(rid):
			var sys: String = str(combat.player.rooms[rid].get("system", ""))
			out.append({
				"kind": "fire", "room": rid,
				"label": tr("UI_SHIP_ALERT_FIRE").format({"room": _short_system(sys, rid)}),
			})
	for rid: String in ids:
		if hz.is_breached(rid):
			var sys2: String = str(combat.player.rooms[rid].get("system", ""))
			out.append({
				"kind": "breach", "room": rid,
				"label": tr("UI_SHIP_ALERT_BREACH").format({"room": _short_system(sys2, rid)}),
			})
	if out.size() > 4:
		out = out.slice(0, 4)
	return out


func alert_rect() -> Rect2:
	var items: Array[Dictionary] = alert_items()
	if items.is_empty() or not iso_layout:
		return Rect2()
	var h: float = 16.0 + 13.0 * float(items.size()) + 3.0
	var y: float = ShipHudLayout.ISO_LOG.position.y - 2.0 - h
	return Rect2(4.0, maxf(ShipHudLayout.ISO_PLAYER.position.y, y), 168.0, h)


func alert_at(pos: Vector2) -> String:
	var r: Rect2 = alert_rect()
	if r == Rect2() or not r.has_point(pos):
		return ""
	var items: Array[Dictionary] = alert_items()
	var y: float = r.position.y + 16.0
	for it: Dictionary in items:
		if Rect2(r.position.x, y, r.size.x, 13.0).has_point(pos):
			return str(it.get("room", ""))
		y += 13.0
	return ""


func _draw_alerts() -> void:
	var items: Array[Dictionary] = alert_items()
	if items.is_empty():
		return
	var r: Rect2 = alert_rect()
	_plate(r, CqbHudStyle.AMBER, true, Color(0.08, 0.03, 0.03, 0.78))
	_text(Vector2(r.position.x + 5.0, r.position.y + 1.0), tr("UI_SHIP_ALERTS").format({"count": items.size()}), CqbHudStyle.AMBER, r.size.x - 10.0)
	var y: float = r.position.y + 16.0
	for it: Dictionary in items:
		var kind: String = str(it.get("kind", ""))
		if kind == "fire":
			_glyph_fire(Vector2(r.position.x + 5.0, y + 2.0))
		else:
			_glyph_breach(Vector2(r.position.x + 5.0, y + 2.0))
		var col: Color = CqbHudStyle.AMBER if kind == "fire" else Color8(160, 200, 230)
		_text(Vector2(r.position.x + 15.0, y), str(it.get("label", "")), col, r.size.x - 20.0)
		y += 13.0


func _glyph_fire(at: Vector2) -> void:
	# Original 5x7 flame: amber body, pale tip. Not traced from any game.
	var a: Color = CqbHudStyle.AMBER
	var h: Color = Color8(255, 230, 160)
	draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 1)), h)
	draw_rect(Rect2(at + Vector2(1, 1), Vector2(3, 1)), a)
	draw_rect(Rect2(at + Vector2(0, 2), Vector2(5, 3)), a)
	draw_rect(Rect2(at + Vector2(2, 2), Vector2(1, 2)), h)
	draw_rect(Rect2(at + Vector2(1, 5), Vector2(3, 1)), a)


func _glyph_breach(at: Vector2) -> void:
	# Original 5x7 hull crack / hole.
	var c: Color = Color8(160, 200, 230)
	draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 7)), c)
	draw_rect(Rect2(at + Vector2(0, 2), Vector2(2, 1)), c)
	draw_rect(Rect2(at + Vector2(3, 4), Vector2(2, 1)), c)
	draw_rect(Rect2(at + Vector2(1, 3), Vector2(1, 1)), c)
	draw_rect(Rect2(at + Vector2(3, 3), Vector2(1, 1)), c)


func hover_tip(pos: Vector2) -> Dictionary:
	if not iso_layout or combat == null:
		return {}
	var sp: String = speed_at(pos)
	if sp != "":
		var br: Rect2 = ShipHudLayout.speed_button(sp)
		if sp == "pause":
			var line: String = tr("UI_SHIP_RESUME") if combat.paused else tr("UI_PAUSE")
			return {"rect": br, "lines": PackedStringArray([line])}
		return {"rect": br, "lines": PackedStringArray(["%s×" % sp])}
	var ar: String = alert_at(pos)
	if ar != "":
		for it: Dictionary in alert_items():
			if str(it.get("room", "")) == ar:
				var sys: String = str(combat.player.rooms[ar].get("system", "")) if combat.player.rooms.has(ar) else ""
				return {"rect": alert_rect(), "lines": PackedStringArray([str(it.get("label", "")), _full_system_name(sys, ar)])}
	if iso_layout:
		var slots: Array[Dictionary] = system_slots()
		var rects: Array[Rect2] = _slot_rects(slots)
		for i: int in slots.size():
			if rects[i].has_point(pos):
				return {"rect": rects[i], "lines": _slot_tip_lines(slots[i])}
		var cid: String = crew_at(pos)
		if cid != "":
			var crew: Array[Dictionary] = _crew_members()
			for j: int in mini(ShipHudLayout.ROSTER_CARDS, crew.size()):
				if str(crew[j].get("id", "")) == cid:
					var m: Dictionary = crew[j]
					var lines: PackedStringArray = PackedStringArray([crew_name(m, j)])
					var task: String = _task_verb(m)
					var where: String = _task_where(m, combat.player)
					if not task.is_empty():
						lines.append(task if where.is_empty() else "%s · %s" % [task, where])
					return {"rect": ShipHudLayout.roster_card(j), "lines": lines}
	return {}


func _slot_tip_lines(slot: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var sys: String = str(slot.get("system", ""))
	var rid: String = str(slot.get("id", ""))
	lines.append(_full_system_name(sys, rid))
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	if cap > 0:
		lines.append("%s %d/%d" % [tr("UI_SHIP_POWER"), pwr, cap])
	if bool(slot.get("offline", false)):
		lines.append(tr("UI_SHIP_WPN_OFFLINE"))
	elif cap > 0 and pwr <= 0 and bool(slot.get("card", false)):
		lines.append(tr("UI_SHIP_WPN_UNPOWERED"))
	if int(slot.get("damaged", 0)) > 0:
		lines.append(tr("UI_SHIP_REPAIR"))
	if bool(slot.get("open", false)):
		lines.append("%s %s" % [tr("SYS_RADIATORS_NAME"), tr("UI_SHIP_RADIATORS_OPEN")])
	if bool(slot.get("weapon", false)):
		var charge: float = float(slot.get("charge", 0.0))
		if charge >= 1.0 and pwr > 0 and not bool(slot.get("offline", false)):
			lines.append(tr("UI_SHIP_WPN_READY"))
		elif pwr > 0 and not bool(slot.get("offline", false)):
			lines.append(tr("UI_SHIP_TIP_CHARGE").format({"pct": int(floor(charge * 100.0))}))
		var tgt: String = str(slot.get("target", ""))
		if tgt != "" and combat.enemy != null and combat.enemy.rooms.has(tgt):
			var tsys: String = str(combat.enemy.rooms[tgt].get("system", ""))
			lines.append("%s %s" % [tr("UI_SHIP_TARGET"), _full_system_name(tsys, tgt)])
		else:
			lines.append(tr("UI_SHIP_GUN_IDLE"))
	return lines


func _full_system_name(sys: String, rid: String) -> String:
	var key: String = "SYS_%s_NAME" % sys.to_upper()
	var t: String = tr(key)
	if t == key:
		return _short_system(sys, rid)
	if sys == "railgun_mount":
		if rid.ends_with("_a"):
			return t + " A"
		if rid.ends_with("_b"):
			return t + " B"
	return t


func _draw_tooltip() -> void:
	var pos: Vector2 = debug_hover if debug_hover.x >= 0.0 else _hover_pos
	if pos.x < 0.0:
		return
	var tip: Dictionary = hover_tip(pos)
	if tip.is_empty():
		return
	var lines: PackedStringArray = tip["lines"]
	if lines.is_empty():
		return
	var tw: float = 0.0
	for line: String in lines:
		tw = maxf(tw, _width(line))
	var size: Vector2 = Vector2(ceilf(tw) + 10.0, 6.0 + 12.0 * float(lines.size()))
	var box: Rect2 = _tooltip_rect(tip["rect"] as Rect2, size)
	draw_rect(box, Color(0.05, 0.07, 0.1, 0.92))
	draw_rect(box, Color(CqbHudStyle.CYAN, 0.7), false)
	var f: Font = font if font != null else CqbHudStyle.font(self)
	var y: float = box.position.y + 2.0
	for line2: String in lines:
		# Draw un-elided (the box is sized to the text) so this never increments cut_count.
		draw_string(f, Vector2(box.position.x + 5.0, y + 10.0), line2, HORIZONTAL_ALIGNMENT_LEFT, -1, CqbHudStyle.FONT_SIZE, CqbHudStyle.TEXT)
		y += 12.0


## Place a tooltip next to `anchor` without covering it when possible, clamped to 640×360.
func _tooltip_rect(anchor: Rect2, size: Vector2) -> Rect2:
	var gap: float = 3.0
	var view: Rect2 = Rect2(2, 2, 636, 356)
	var raw: Array[Rect2] = [
		Rect2(anchor.position.x, anchor.position.y - gap - size.y, size.x, size.y),
		Rect2(anchor.position.x, anchor.end.y + gap, size.x, size.y),
		Rect2(anchor.end.x + gap, anchor.position.y, size.x, size.y),
		Rect2(anchor.position.x - gap - size.x, anchor.position.y, size.x, size.y),
	]
	var best: Rect2 = raw[0]
	var best_score: float = -1.0e9
	for c: Rect2 in raw:
		var r: Rect2 = Rect2(
			clampf(c.position.x, view.position.x, view.end.x - size.x),
			clampf(c.position.y, view.position.y, view.end.y - size.y),
			size.x, size.y)
		var score: float = 0.0
		if view.encloses(c):
			score += 400.0
		if not r.intersects(anchor):
			score += 800.0
		else:
			score -= r.intersection(anchor).get_area()
		# Prefer above, then below, then sides (stable order).
		if score > best_score:
			best_score = score
			best = r
	return best
