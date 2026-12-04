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
	if combat == null:
		return
	var y: float = r.position.y + 1.0
	var pause_w: float = _width(tr("UI_PAUSE")) + 8.0
	if combat.paused:
		draw_rect(Rect2(3.0, r.position.y + 2.0, pause_w, r.size.y - 4.0), Color(CqbHudStyle.AMBER, 0.22))
		_text(Vector2(7.0, y), tr("UI_PAUSE"), CqbHudStyle.AMBER, pause_w - 2.0)
	var x: float = 3.0 + pause_w + 8.0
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
		_label_value(Vector2(x, y), str(f["l"]), str(f["v"]), f["col"] as Color, w)
		x += w + 6.0
		draw_rect(Rect2(x - 3.0, r.position.y + 4.0, 1.0, r.size.y - 8.0), Color(IsoHudStyle.NEUTRAL, 0.45))
		x += 4.0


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


## Room for a slot's short name (the pips sit at the right edge of the card / chip).
static func slot_name_room(sr: Rect2, slot: Dictionary) -> float:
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
	# Icon + state.
	var icon: Image = ShipWeaponIcons.image(str(slot.get("kind", "generic")))
	var ix: float = cr.position.x + 3.0
	var iy: float = cr.position.y + 14.0
	draw_texture(_texture(icon), Vector2(ix, iy))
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
	_text(Vector2(cr.position.x + 22.0, cr.position.y + 13.0), state, scol, cr.size.x - 22.0)
	# Charge bar (weapons) or power level (PDC).
	var bar: Rect2 = Rect2(cr.position.x + 3.0, cr.position.y + 29.0, cr.size.x - 6.0, 6.0)
	if weapon:
		var ccol: Color = CHARGE if charge < 1.0 else CqbHudStyle.CRT
		IsoHudStyle.draw_bar(self, bar, charge, ccol, 4)
	elif cap > 0:
		IsoHudStyle.draw_bar(self, bar, float(pwr) / float(cap), CqbHudStyle.CRT if not offline else CqbHudStyle.RED, cap)
	# Target row.
	if weapon:
		var ty: float = cr.position.y + 38.0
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
	if selected:
		draw_rect(cr, Color(CqbHudStyle.CYAN, 0.18))
		draw_rect(cr, CqbHudStyle.CYAN, false)
	var cap: int = int(slot.get("power_cap", 0))
	var pwr: int = int(slot.get("power", 0))
	var offline: bool = bool(slot.get("offline", false))
	var open: bool = bool(slot.get("open", false))
	var ncol: Color = CqbHudStyle.AMBER if open and not offline else _slot_name_color(slot)
	_text(Vector2(cr.position.x + 3.0, cr.position.y - 1.0), str(slot.get("short", "")), ncol, slot_name_room(cr, slot))
	var pip_w: float = float(cap) * 8.0
	if cap > 0:
		CqbHudStyle.draw_pips(self, Vector2(cr.end.x - 2.0 - pip_w + 2.0, cr.position.y + 3.0), cap, pwr, 0, CqbHudStyle.CRT if not offline else CqbHudStyle.RED)
	var mx: float = cr.end.x - 4.0 - pip_w - 6.0
	if open:
		# Deployed radiators: a small amber up-arrow.
		draw_rect(Rect2(mx + 2.0, cr.position.y + 3.0, 1.0, 1.0), CqbHudStyle.AMBER)
		draw_rect(Rect2(mx + 1.0, cr.position.y + 4.0, 3.0, 1.0), CqbHudStyle.AMBER)
		draw_rect(Rect2(mx, cr.position.y + 5.0, 5.0, 1.0), CqbHudStyle.AMBER)
	if bool(slot.get("repairing", false)):
		_wrench(Vector2(mx, cr.position.y + 2.0))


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
	if is_enemy:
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


## Target read-out: aimed room (badge, name, hull pips), the enemy guns (badge, charge, lock),
## and the enemy crew (portrait, hull, task).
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
	# Enemy guns.
	y = r.position.y + 18.0
	if combat.enemy_weapons != null:
		var col_w: float = floorf((r.size.x - 12.0) / 2.0)
		var k: int = 0
		for mv: Variant in combat.enemy_weapons.state_dict().get("mounts", []):
			if typeof(mv) != TYPE_DICTIONARY or k >= 2:
				continue
			var m: Dictionary = mv
			var rid: String = str(m.get("room", ""))
			var gsys: String = str(combat.enemy.rooms.get(rid, {}).get("system", "")) if combat.enemy.rooms.has(rid) else ""
			var cx: float = x + col_w * float(k)
			_icon(gsys, Vector2(cx, y + 2.0))
			_text(Vector2(cx + 11.0, y), _fit_text(_short_system(gsys, rid), 30.0), CqbHudStyle.TEXT, 32.0)
			var c: float = clampf(float(int(m.get("charge_milli", 0))) / 1000.0, 0.0, 1.0)
			IsoHudStyle.draw_bar(self, Rect2(cx + 44.0, y + 4.0, col_w - 50.0, 6.0), c, CqbHudStyle.RED if c >= 1.0 else CqbHudStyle.AMBER, 4)
			var tgt: String = str(m.get("target", ""))
			if tgt != "" and combat.player != null and combat.player.rooms.has(tgt):
				var tsys: String = str(combat.player.rooms[tgt].get("system", ""))
				_text(Vector2(cx + 11.0, y + 11.0), "→", Color(1.0, 0.5, 0.12), 12.0)
				_icon(tsys, Vector2(cx + 24.0, y + 13.0))
				_text(Vector2(cx + 35.0, y + 11.0), _short_system(tsys, tgt), Color(1.0, 0.5, 0.12), col_w - 38.0)
			else:
				_text(Vector2(cx + 11.0, y + 11.0), tr("UI_SHIP_GUN_IDLE"), CqbHudStyle.TEXT_DIM, col_w - 14.0)
			k += 1
	# Separator groove, then the enemy crew.
	var gy: float = r.position.y + 44.0
	draw_rect(Rect2(r.position.x + 4.0, gy, r.size.x - 8.0, 1.0), Color(IsoHudStyle.NEUTRAL, 0.4))
	var crew: Array[Dictionary] = _members_of(combat.enemy_crew)
	var cw: float = floorf((r.size.x - 8.0) / 3.0)
	for i2: int in mini(3, crew.size()):
		var em: Dictionary = crew[i2]
		var cr: Rect2 = Rect2(r.position.x + 4.0 + cw * float(i2), gy + 3.0, cw - 2.0, 38.0)
		var alive: bool = bool(em.get("alive", true))
		var img: Image = CrewPortraitPainter.portrait("enemy", true, i2, not alive)
		draw_texture(_texture(img), cr.position)
		draw_rect(Rect2(cr.position, Vector2(24, 24)), IsoHudStyle.INK, false)
		var tx: float = cr.position.x + 27.0
		var hpm: int = maxi(1, int(em.get("hp_max", em.get("hp", 1))))
		IsoHudStyle.draw_bar(self, Rect2(tx, cr.position.y + 8.0, cr.size.x - 28.0, 5.0), float(int(em.get("hp", 0))) / float(hpm), _hp_color(int(em.get("hp", 0)), hpm), mini(hpm, 10))
		# The task sits under the portrait across the whole cell (short verb, never cut).
		_text(Vector2(cr.position.x, cr.position.y + 25.0), _task_verb(em), CqbHudStyle.RED if not alive else CqbHudStyle.TEXT_DIM, cr.size.x)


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
	var img: Image = CrewPortraitPainter.portrait(CrewPortraitPainter.look_for(m, i), false, i + 1, not alive, i)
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
	var top: float = r.position.y + 15.0
	var hy: float = r.end.y - 14.0
	var rows: int = maxi(1, int((hy - top) / 13.0))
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
	draw_rect(Rect2(r.position.x + 4.0, hy, r.size.x - 8.0, 1.0), Color(IsoHudStyle.NEUTRAL, 0.4))
	_text(Vector2(r.position.x + 5.0, hy + 2.0), tr("UI_SHIP_PROMPT"), CqbHudStyle.TEXT_DIM, r.size.x - 10.0)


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
