class_name CqbThinHud
extends CqbIsoHud
## Art-QM-8: the thin phosphor-green CQB HUD for the top-down board. Small translucent plates
## with a 1px green line sit in the four corners and the board fills the rest of the 640x360 screen:
##   top-left      turn, side, AP pips / selected unit, weapon, ammo; next / end buttons under it
##   top-right     map, contract, ship time, alarm pips; the action list under it
##   bottom-left   log (lines coloured by kind), then the selected unit: 32x32 ASF portrait
##                 (24x24 code-painted fallback when the file is missing), HP, stance
##                 chips, a small body silhouette and three kit slots (weapon, implants, crew
##                 traits, then empty implant slots); hover a slot for its name
##   bottom        part readout: HEAD / TORSO / L.ARM / R.ARM / L.LEG / R.LEG, each coloured by
##                 its state with a state mark (OK green bar, fracture or stabilised bleed amber,
##                 bleeding red drop); hover a part for the words. With part HP on (R4) each cell
##                 shows "R.ARM 3/5" in 3x5 digits coloured ok / wounded / disabled instead
##   bottom-right  squad roster (click to select)
##   shot tooltip  thin amber plate placed beside the target, clear of figures and the line of fire
## Same screen calls as CqbIsoHud (hit_at / click_at / hud_command): every button, hotkey and
## click path is unchanged. Own art only; nothing is traced from any game.

const GREEN: Color = Color8(92, 222, 128)
const GREEN_DIM: Color = Color8(36, 104, 66)
const PLATE: Color = Color(0.01, 0.05, 0.035, 0.74)
const T_MAIN: Color = Color8(214, 244, 222)
const T_DIM: Color = Color8(112, 172, 132)
const T_AMBER: Color = Color8(240, 176, 56)

const TL_R: Rect2 = Rect2(3, 3, 214, 31)
const NEXT_R: Rect2 = Rect2(3, 37, 58, 14)
const END_R: Rect2 = Rect2(64, 37, 96, 14)
const TR_R: Rect2 = Rect2(404, 3, 233, 31)
const LOG_R: Rect2 = Rect2(3, 305, 172, 52)
const UNIT_R: Rect2 = Rect2(179, 300, 192, 57)
## Art-QM-8b: the per-part readout plate, between the unit plate and the roster.
const PART_R: Rect2 = Rect2(374, 300, 114, 57)
const PART_KEYS: Dictionary = {
	"head": "CQB_HUD_PART_HEAD", "torso": "CQB_HUD_PART_TORSO", "left_arm": "CQB_HUD_PART_LEFT_ARM",
	"right_arm": "CQB_HUD_PART_RIGHT_ARM", "left_leg": "CQB_HUD_PART_LEFT_LEG", "right_leg": "CQB_HUD_PART_RIGHT_LEG",
}
## Readout order: two columns (left side of the body, right side), three rows.
const PART_ORDER: Array[String] = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]
const T_RED: Color = Color8(236, 84, 72)
const SLOT_N: int = 3
## Our 3x5 digits (and slash) for the R4 part HP numbers: 4 px advance, so "10/10" is 19 px.
const MINI_DIGITS: Dictionary = {
	"0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
	"2": ["110", "001", "010", "100", "111"], "3": ["110", "001", "010", "001", "110"],
	"4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "110", "001", "110"],
	"6": ["011", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "110"],
	"/": ["001", "001", "010", "100", "100"],
}
const ACT_X: float = 537.0
const ACT_Y: float = 38.0
const ACT_W: float = 99.0
const ACT_ROW: float = 15.0
const RO_X: float = 492.0
const RO_W: float = 145.0
const RO_ROW: float = 14.0
const RO_BOTTOM: float = 357.0
const TIP_W_THIN: float = 156.0
const SCREEN: Rect2 = Rect2(0, 0, 640, 360)


func _init() -> void:
	super._init()
	name = "ThinHud"


# ----------------------------------------------------------------- layout ----

func action_rect(i: int) -> Rect2:
	return Rect2(ACT_X, ACT_Y + 2.0 + float(i) * ACT_ROW, ACT_W, ACT_ROW - 1.0)


func roster_rect(i: int) -> Rect2:
	return Rect2(RO_X, roster_area().position.y + 2.0 + float(i) * RO_ROW, RO_W, RO_ROW - 1.0)


func roster_area() -> Rect2:
	var n: int = maxi(1, crew().size())
	var h: float = float(n) * RO_ROW + 4.0
	return Rect2(RO_X - 2.0, RO_BOTTOM - h, RO_W + 3.0, h)


func actions_area() -> Rect2:
	var n: int = maxi(1, items().size())
	if screen != null and str(screen.mode) == "aim":
		n = 1
	return Rect2(ACT_X - 2.0, ACT_Y, ACT_W + 3.0, float(n) * ACT_ROW + 3.0)


func stance_rect(i: int) -> Rect2:
	var x: float = UNIT_R.position.x + 36.0
	for k: int in i:
		x += _chip_w(k) - 2.0 + 2.0
	return Rect2(x, UNIT_R.position.y + 17.0, _chip_w(i) - 2.0, 12.0)


## Every plate the HUD draws now (screen space): the board shows through everywhere else.
func panels() -> Array[Rect2]:
	var out: Array[Rect2] = [TL_R, NEXT_R, END_R, TR_R, LOG_R, UNIT_R, PART_R, roster_area()]
	if screen != null and screen.battle != null:
		out.append(actions_area())
	return out


## Fraction of the 640x360 screen the plates cover.
func covered_fraction() -> float:
	var a: float = 0.0
	for r: Rect2 in panels():
		a += r.size.x * r.size.y
	return a / (SCREEN.size.x * SCREEN.size.y)


func _has_point(p: Vector2) -> bool:
	for r: Rect2 in panels():
		if r.has_point(p):
			return true
	return false


func hit_at(p: Vector2) -> String:
	for i: int in items().size():
		if action_rect(i).has_point(p):
			return "action:%d" % i
	var cs: Array[CqbUnit] = crew()
	for j: int in cs.size():
		if roster_rect(j).has_point(p):
			return "unit:" + cs[j].id
	for k: int in 3:
		if stance_rect(k).has_point(p):
			return "stance:" + _stance_ids()[k]
	for n: int in SLOT_N:
		if slot_rect(n).grow(1.0).has_point(p):
			return "slot:%d" % n
	for n: int in PART_ORDER.size():
		if part_cell(n).has_point(p):
			return "part:" + PART_ORDER[n]
	if NEXT_R.has_point(p):
		return "next"
	if END_R.has_point(p):
		return "end"
	return ""


# ------------------------------------------------ part readout and kit ----

## Readout row for a part: {"part", "label_key", "state_key", "color"} from the unit's injuries
## (CqbUnitPanel.part_state): OK (green), bleeding (red), stabilised bleed or fracture (amber).
static func part_row(u: CqbUnit, part: String, wounded_pct: int = 50) -> Dictionary:
	if not u.part_hp.is_empty():
		return part_hp_row(u, part, wounded_pct)
	var st: Dictionary = CqbUnitPanel.part_state(u.injuries, part)
	var t: String = str(st["type"])
	var key: String = "CQB_HUD_PART_OK"
	var col: Color = GREEN
	if t == "bleed":
		key = "CQB_HUD_PART_STABLE" if bool(st["stabilized"]) else "CQB_INJURY_BLEED"
		col = T_AMBER if bool(st["stabilized"]) else T_RED
	elif t != "":
		key = "CQB_INJURY_FRACTURE"
		col = T_AMBER
	var mark: String = "ok" if t == "" else ("stable" if t == "bleed" and bool(st["stabilized"]) else t)
	return {"part": part, "label_key": PART_KEYS[part], "name_key": "CQB_PART_" + part.to_upper(),
			"state_key": key, "color": col, "mark": mark}


## R4 row (part HP on): adds "hp"/"max"; colour and words by state (ok green, wounded amber, disabled red).
## "bleeding" turns the side bar red while the numbers keep the state colour.
static func part_hp_row(u: CqbUnit, part: String, wounded_pct: int) -> Dictionary:
	var hp: int = int(u.part_hp.get(part, 0))
	var mx: int = int(u.part_max.get(part, 1))
	var state: String = CqbPartHp.state({"wounded_pct": wounded_pct}, hp, mx)
	var col: Color = {"ok": GREEN, "wounded": T_AMBER, "disabled": T_RED}[state]
	var key: String = {"ok": "CQB_HUD_PART_OK", "wounded": "CQB_HUD_PART_WOUNDED", "disabled": "CQB_HUD_PART_DISABLED"}[state]
	var st: Dictionary = CqbUnitPanel.part_state(u.injuries, part)
	var bleeding: bool = str(st["type"]) == "bleed" and not bool(st["stabilized"])
	return {"part": part, "label_key": PART_KEYS[part], "name_key": "CQB_PART_" + part.to_upper(),
			"state_key": key, "color": col, "mark": "bleed" if bleeding else state, "hp": hp, "max": mx,
			"bar": T_RED if bleeding else col}


func part_cell(i: int) -> Rect2:
	var cw: float = floorf((PART_R.size.x - 8.0) * 0.5)
	return Rect2(PART_R.position.x + 4.0 + float(i % 2) * (cw + 1.0), PART_R.position.y + 3.0 + float(i / 2) * 17.0, cw, 16.0)


func portrait_rect() -> Rect2:
	# 32x32 well: flush with the stance chips on the right and the kit slots below.
	return Rect2(UNIT_R.position + Vector2(4, 3), Vector2(AsfPortrait.SIZE, AsfPortrait.SIZE))


func slot_rect(i: int) -> Rect2:
	return Rect2(UNIT_R.position.x + 36.0 + float(i) * 12.0, UNIT_R.position.y + 35.0, 9, 9)


## What fills the three kit slots, from data the unit already has: its weapon (cqb_weapons),
## then installed implants (R15, cqb_rules.implants), then crew traits (crew_traits), then empty slots.
func slots(u: CqbUnit) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if u == null:
		return out
	var reg: DataRegistry = screen._reg if screen != null else null
	if u.weapon != "":
		var w: Dictionary = reg.cqb_weapon(u.weapon) if reg != null else {}
		out.append({"kind": "weapon", "id": u.weapon, "name_key": str(w.get("name_key", u.weapon)), "class": str(w.get("class", ""))})
	if reg != null:
		for s: String in CqbImplants.slots(reg.cqb_rules()):   # R15: installed implants, slot order
			var iid: String = str(u.implants.get(s, ""))
			if iid != "" and out.size() < SLOT_N:
				var idef: Dictionary = CqbImplants.implant_def(reg.cqb_rules(), iid)
				out.append({"kind": "implant", "id": iid, "name_key": str(idef.get("name_key", iid)), "slot": s})
	for t: String in u.traits:
		if out.size() >= SLOT_N:
			break
		var d: Dictionary = reg.crew_trait(t) if reg != null else {}
		out.append({"kind": "trait", "id": t, "name_key": str(d.get("name_key", t)), "polarity": str(d.get("polarity", "flavor"))})
	while out.size() < SLOT_N:
		out.append({"kind": "empty"})
	return out


## Hover text of a kit slot.
func slot_text(slot: Dictionary) -> String:
	match str(slot.get("kind", "")):
		"weapon":
			return Localization.format(tr("CQB_HUD_SLOT_WEAPON"), {"name": tr(str(slot["name_key"]))})
		"trait":
			return Localization.format(tr("CQB_HUD_SLOT_TRAIT"), {"name": tr(str(slot["name_key"]))})
		"implant":
			return Localization.format(tr("CQB_HUD_SLOT_IMPLANT"), {"name": tr(str(slot["name_key"]))})
	return tr("CQB_HUD_SLOT_EMPTY")


## Log text colour by kind (the mockup colours its log): hits amber, damage to the crew red,
## misses grey, aid green, turns and alarms in their own colours.
static func log_color(kind: String) -> Color:
	match kind:
		"hit":
			return T_AMBER
		"damage", "alarm":
			return T_RED
		"miss":
			return T_DIM
		"aid":
			return GREEN
		"move":
			return CqbHudStyle.CYAN
		"turn":
			return CqbHudStyle.HAZARD
	return T_MAIN


# ---------------------------------------------------------- shot tooltip ----

func _tip_rows(shot: Dictionary) -> int:
	var n: int = 0
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() >= 2 and int(row[1]) != 0:
			n += 1
	return n


func tooltip_size(shot: Dictionary) -> Vector2:
	return Vector2(TIP_W_THIN, 39.0 + 13.0 * float(_tip_rows(shot)) + (14.0 if bool(shot.get("capture_warning", false)) else 0.0))


## Rects (screen space) a tooltip must stay off: every drawn figure, the target tile and the line
## of fire (as small boxes along it), and the HUD plates.
func tooltip_obstacles() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var map: Node = screen._map if screen != null else null
	var board: Node2D = map.board() if map != null and map.has_method("board") else null
	var origin: Vector2 = Vector2.ZERO
	if map != null:
		origin = (map as Control).position
	var z: float = float(map.zoom_level()) if map != null and map.has_method("zoom_level") else 1.0
	if board != null:
		# Board space -> screen space goes through the camera (zoom + offset).
		var cam: Vector2 = origin + board.position
		for id: Variant in board.unit_ids():
			var spr: QmCrewSprite = board.unit_sprite(str(id))
			if spr != null and spr.visible:
				var br: Rect2 = spr.body_rect().grow(2.0)
				out.append(Rect2(br.position * z + cam, br.size * z))
		var lof: Dictionary = board.line_of_fire()
		if not lof.is_empty():
			var a: Vector2 = (lof["from"] as Vector2) * z + cam
			var b: Vector2 = (lof["to"] as Vector2) * z + cam
			var n: int = maxi(1, int(a.distance_to(b) / 4.0))
			for i: int in n + 1:
				var p: Vector2 = a.lerp(b, float(i) / float(n))
				out.append(Rect2(p - Vector2(2, 2), Vector2(4, 4)))
	var c: Vector2 = screen.cell_anchor(screen.cursor)
	out.append(Rect2(c - Vector2(9, 9) * z, Vector2(18, 18) * z))
	for r: Rect2 in panels():
		out.append(r.grow(1.0))
	return out


static func _overlap(a: Rect2, list: Array[Rect2]) -> float:
	var s: float = 0.0
	for r: Rect2 in list:
		var i: Rect2 = a.intersection(r)
		if i.size.x > 0.0 and i.size.y > 0.0:
			s += i.size.x * i.size.y
	return s


## Candidate positions around the target (right, left, above, below, then diagonals and wider
## rings) clamped on screen; the one overlapping figures, the line of fire and the plates least
## wins, near beats far. With room (the usual case) the overlap is zero.
func tooltip_rect() -> Rect2:
	if screen == null or screen.battle == null or str(screen.mode) == "menu":
		return Rect2()
	var shot: Dictionary = screen.shot_preview_at_cursor()
	if not bool(shot.get("ok", false)):
		return Rect2()
	var sz: Vector2 = tooltip_size(shot)
	var anchor: Vector2 = screen.cell_anchor(screen.cursor)
	var obstacles: Array[Rect2] = tooltip_obstacles()
	var zf: float = float((screen._map as CqbMapView).zoom_level()) if screen._map != null and screen._map.has_method("zoom_level") else 1.0
	var best: Rect2 = Rect2()
	var best_score: float = INF
	for ring: int in 3:
		var gap: float = (12.0 + float(ring) * 22.0) * zf
		var up: float = (22.0 + float(ring) * 10.0) * zf
		var spots: Array[Vector2] = [
			Vector2(anchor.x + gap, anchor.y - sz.y * 0.5),
			Vector2(anchor.x - gap - sz.x, anchor.y - sz.y * 0.5),
			Vector2(anchor.x - sz.x * 0.5, anchor.y - up - sz.y),
			Vector2(anchor.x - sz.x * 0.5, anchor.y + 10.0 + float(ring) * 10.0),
			Vector2(anchor.x + gap, anchor.y - up - sz.y + 14.0),
			Vector2(anchor.x - gap - sz.x, anchor.y - up - sz.y + 14.0),
			Vector2(anchor.x + gap, anchor.y + 8.0),
			Vector2(anchor.x - gap - sz.x, anchor.y + 8.0),
		]
		for k: int in spots.size():
			var p: Vector2 = spots[k]
			p.x = clampf(p.x, 2.0, SCREEN.end.x - sz.x - 2.0)
			p.y = clampf(p.y, 2.0, SCREEN.end.y - sz.y - 2.0)
			var r: Rect2 = Rect2(p.round(), sz)
			var score: float = _overlap(r, obstacles) * 10.0 + r.get_center().distance_to(anchor) * 0.05 + float(k) * 0.3
			if score < best_score:
				best_score = score
				best = r
		if best_score < 6.0:
			break
	return best


# ---------------------------------------------------------------- drawing ----

func _plate(r: Rect2, accent: Color = GREEN) -> void:
	draw_rect(r, PLATE)
	var line: Color = Color(accent, 0.8)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), line)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), line)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), line)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), line)
	# Corner ticks stick out one pixel, like the mockup's panel corners.
	for c: Vector2 in [r.position, r.position + Vector2(r.size.x - 3, 0), r.position + Vector2(0, r.size.y - 3), r.end - Vector2(3, 3)]:
		draw_rect(Rect2(c, Vector2(3, 3)), accent)


func _draw() -> void:
	var b: CqbBattle = _battle()
	if b == null:
		return
	_draw_turn(b)
	_draw_buttons()
	_draw_place(b)
	_draw_thin_actions(b)
	_draw_thin_log()
	_draw_unit(b)
	_draw_squad(b)
	_draw_thin_tooltip()
	_draw_slot_tip()


func _draw_turn(b: CqbBattle) -> void:
	var player: bool = b.side_to_act == CqbUnit.Side.PLAYER and not b.over
	_plate(TL_R, GREEN if player else T_AMBER)
	var o: Vector2 = TL_R.position
	var x: float = o.x + 6.0
	var t1: String = Localization.format(tr("CQB_TURN"), {"turn": b.turn})
	_text(Vector2(x, o.y + 2.0), t1, T_MAIN)
	x += _tw(t1) + 8.0
	var side: String
	if b.over:
		side = tr("CQB_OUTCOME_" + b.result.to_upper())
	elif bool(screen.paused):
		side = tr("CQB_PAUSED")
	else:
		side = tr("CQB_SIDE_PLAYER") if player else tr("CQB_SIDE_ENEMY")
	var sc: Color = GREEN if player else T_AMBER
	_text(Vector2(x, o.y + 2.0), side, sc)
	x += _tw(side) + 8.0
	var u: CqbUnit = _sel()
	var max_ap: int = 3
	if b.rules.get("unit", {}) is Dictionary:
		max_ap = int((b.rules["unit"] as Dictionary).get("ap", 3))
	if u != null and x + 70.0 < TL_R.end.x:
		_text(Vector2(x, o.y + 2.0), "AP", T_DIM)
		var prev_ap: int = 0
		var mv: Dictionary = screen.path_preview()
		if bool(mv.get("ok", false)):
			prev_ap = int(mv.get("ap_cost", 0))
		var px: float = CqbHudStyle.draw_pips(self, Vector2(x + 20.0, o.y + 6.0), max_ap, u.ap, mini(prev_ap, u.ap))
		_text(Vector2(px + 2.0, o.y + 2.0), "%d/%d" % [u.ap, max_ap], T_MAIN)
	if u == null:
		return
	var idx: int = crew().find(u)
	var nm: String = screen.unit_name(u)
	var nw: float = minf(_tw(nm), 78.0)
	_text(Vector2(o.x + 6.0, o.y + 16.0), nm, IsoHudStyle.tag_color(maxi(0, idx)) if not u.dead else T_DIM, 78.0)
	var w: Dictionary = b.weapon_def(u)
	var wx: float = o.x + 6.0 + nw + 8.0
	var mag: int = int(w.get("mag", 0))
	var ammo_s: String = "%d/%d" % [u.ammo, mag] if mag > 0 else ""
	var aw: float = _tw(ammo_s)
	_text(Vector2(wx, o.y + 16.0), tr(str(w.get("name_key", ""))), T_DIM, TL_R.end.x - wx - aw - 12.0)
	if mag > 0:
		_text(Vector2(TL_R.end.x - 6.0 - aw, o.y + 16.0), ammo_s, T_MAIN)


func _draw_buttons() -> void:
	_button(NEXT_R, "CQB_NEXT_UNIT", "E", GREEN, hover == "next")
	_button(END_R, "CQB_END_TURN", "T", T_AMBER, hover == "end")


func _button(r: Rect2, key: String, glyph: String, accent: Color, hot: bool) -> void:
	draw_rect(r, Color(PLATE, 0.9 if hot else 0.74))
	draw_rect(r, Color(accent, 1.0 if hot else 0.55), false)
	var ty: float = r.position.y + floorf((r.size.y - 13.0) * 0.5) - 1.0
	_text(Vector2(r.position.x + 4.0, ty), "[%s]" % glyph, T_AMBER)
	var gw: float = _tw("[%s]" % glyph)
	_text(Vector2(r.position.x + 7.0 + gw, ty), tr(key), accent if hot else T_MAIN, r.size.x - gw - 10.0)


func _draw_place(b: CqbBattle) -> void:
	_plate(TR_R, GREEN)
	var o: Vector2 = TR_R.position
	var map_key: String = str(screen._reg.cqb_map(str(b.setup["map"])).get("name_key", "CQB_MAP_M1_THREE_ROOMS_NAME"))
	_text(Vector2(o.x + 6.0, o.y + 2.0), tr(map_key), T_MAIN, TR_R.size.x - 12.0)
	var y: float = o.y + 16.0
	var x: float = o.x + 6.0
	var ck: String = tr("CQB_CONTRACT_" + str(b.contract).to_upper())
	_text(Vector2(x, y), ck, T_AMBER if b.contract == "capture_only" else T_DIM, 100.0)
	x += minf(_tw(ck), 100.0) + 8.0
	var secs: int = int((b.turn - 1) * float(b.rules["time"]["ship_seconds_per_cqb_turn"]))
	_text(Vector2(x, y), Localization.format(tr("CQB_SHIP_TIME"), {"seconds": secs}), T_DIM)
	var ax: float = TR_R.end.x - 8.0 - 3.0 * 8.0
	for i: int in 3:
		var r: Rect2 = Rect2(ax + float(i) * 8.0, y + 3, 6, 6)
		draw_rect(r, GREEN_DIM, false)


func _draw_thin_actions(b: CqbBattle) -> void:
	var list: Array[Dictionary] = items()
	var m: String = str(screen.mode)
	if list.is_empty() and m != "aim":
		return
	_plate(actions_area(), GREEN)
	if m == "aim":
		var r0: Rect2 = action_rect(0)
		draw_rect(r0, Color(CqbHudStyle.RED, 0.25))
		draw_icon(r0.position + Vector2(3, 2), "aim", CqbHudStyle.RED)
		_text(r0.position + Vector2(16, 0), tr("CQB_AIM"), T_MAIN, r0.size.x - 18.0)
		return
	for i: int in list.size():
		var r: Rect2 = action_rect(i)
		var it: Dictionary = list[i]
		var lit: bool = m == "menu" and i == int(screen.menu_index)
		var hot: bool = hover == "action:%d" % i
		if lit or hot:
			draw_rect(r, Color(GREEN, 0.18))
			draw_rect(r, GREEN if lit else GREEN_DIM, false)
		_text(r.position + Vector2(3, 0), str(i + 1), T_AMBER)
		var col: Color = GREEN if (lit or hot) else T_MAIN
		draw_icon(r.position + Vector2(12, 2), icon_id(it), col)
		_text(r.position + Vector2(24, 0), tr(str(it.get("key", ""))), col, r.size.x - 38.0)
		var ap: int = int(it.get("ap", 1))
		for q: int in ap:
			draw_rect(Rect2(r.end.x - 6.0 - float(q) * 5.0, r.position.y + 5, 3, 3), T_DIM)


func _draw_thin_log() -> void:
	_plate(LOG_R, GREEN)
	if screen == null:
		return
	var lines: Array = screen.log_lines
	var kinds: Array = screen.log_kinds
	var f: Font = CqbHudStyle.font(self)
	var lh: float = f.get_height(CqbHudStyle.FONT_SIZE)
	var width: float = LOG_R.size.x - 18.0
	var width_of := func(s: String) -> float:
		return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, CqbHudStyle.FONT_SIZE).x
	var y: float = LOG_R.end.y - 3.0
	var age: int = 0
	for i: int in range(lines.size() - 1, -1, -1):
		var wrapped: PackedStringArray = Localization.wrap_text(str(lines[i]), width, width_of, TranslationServer.get_locale())
		var rows: int = maxi(1, wrapped.size())
		var h: float = float(rows) * lh
		if y - h < LOG_R.position.y + 2.0:
			break
		y -= h
		var fade: float = clampf(1.0 - float(age) * 0.22, 0.4, 1.0)
		var kind: String = str(kinds[i]) if i < kinds.size() else "info"
		_glyph(Vector2(LOG_R.position.x + 5.0, y + 3.0), "hit" if kind == "damage" else kind, fade)
		var col: Color = log_color(kind)
		if age > 0:
			col = col.lerp(T_DIM, 0.35)
		col.a = fade
		draw_multiline_string(f, Vector2(LOG_R.position.x + 14.0, y + f.get_ascent(CqbHudStyle.FONT_SIZE)), "\n".join(wrapped),
				HORIZONTAL_ALIGNMENT_LEFT, width, CqbHudStyle.FONT_SIZE, rows, col, TextServer.BREAK_MANDATORY)
		age += 1


func _draw_unit(b: CqbBattle) -> void:
	var u: CqbUnit = _sel()
	_plate(UNIT_R, GREEN)
	if u == null:
		return
	var o: Vector2 = UNIT_R.position
	var idx: int = maxi(0, crew().find(u))
	var box: Rect2 = portrait_rect()
	draw_rect(box, RetroArt.WELL)
	draw_rect(box, RetroArt.OCHRE, false)
	var bust: Image = RetroCqb.bust_for(u, idx, int(box.size.x))
	blit_portrait(bust if bust != null else AsfPortrait.for_unit(u, idx), box)
	draw_rect(box, GREEN_DIM, false)
	IsoHudStyle.draw_tag(self, o + Vector2(2, 2), idx + 1, IsoHudStyle.tag_color(idx), u.dead)
	# HP: label, segmented thin bar, numbers.
	var hp_col: Color = GREEN
	if u.hp * 4 <= u.max_hp:
		hp_col = CqbHudStyle.RED
	elif u.hp * 2 <= u.max_hp:
		hp_col = T_AMBER
	_text(o + Vector2(36, 2), "HP", T_DIM)
	var hp_s: String = "%d/%d" % [u.hp, u.max_hp]
	_text(o + Vector2(54, 2), hp_s, T_MAIN)
	var bx: float = o.x + 54.0 + _tw(hp_s) + 4.0
	var bar: Rect2 = Rect2(bx, o.y + 6.0, o.x + 164.0 - bx, 6.0)
	draw_rect(bar, GREEN_DIM, false)
	var fw: float = floorf((bar.size.x - 2.0) * float(u.hp) / float(maxi(1, u.max_hp)))
	if fw > 0.0:
		draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(fw, 4)), hp_col)
	# Stance chips (clickable).
	for k: int in 3:
		var sid: String = _stance_ids()[k]
		var r: Rect2 = stance_rect(k)
		var on: bool = u.stance == sid
		var hot: bool = hover == "stance:" + sid
		if on or hot:
			draw_rect(r, Color(GREEN, 0.22 if on else 0.1))
		draw_rect(r, GREEN if on else GREEN_DIM, false)
		var key: String = str(b.stance_def(sid).get("name_key", "CQB_STANCE_" + sid.to_upper()))
		_text(r.position + Vector2(3, -1), tr(key), GREEN if on else T_DIM, r.size.x - 4.0)
	# Kit slots: weapon, crew traits, then empty implant slots (hover shows the name).
	var kit: Array[Dictionary] = slots(u)
	for i: int in kit.size():
		var sr: Rect2 = slot_rect(i)
		var hot_slot: bool = hover == "slot:%d" % i
		if hot_slot:
			draw_rect(sr, Color(GREEN, 0.2))
		draw_rect(sr, GREEN if (hot_slot or str(kit[i]["kind"]) != "empty") else GREEN_DIM, false)
		_slot_icon(sr.position + Vector2(1, 1), kit[i])
	# Status word, right of the implants.
	var sk: String = status_key(u)
	_text(o + Vector2(76, 33), tr(sk), T_DIM if sk == "CQB_HUD_STATUS_DONE" else (GREEN if sk == "CQB_HUD_STATUS_READY" else CqbHudStyle.RED), 86.0)
	# A small silhouette stays; the per-part readout is its own plate.
	_draw_doll(u, o + Vector2(UNIT_R.size.x - 26.0, 6.0))
	_draw_parts(u)


func _draw_parts(u: CqbUnit) -> void:
	_plate(PART_R, GREEN)
	for i: int in PART_ORDER.size():
		var row: Dictionary = part_row(u, PART_ORDER[i])
		var r: Rect2 = part_cell(i)
		var col: Color = row["color"]
		if hover == "part:" + PART_ORDER[i]:
			draw_rect(r, Color(GREEN, 0.15))
		if row.has("hp"):
			var num: String = "%d/%d" % [int(row["hp"]), int(row["max"])]
			var nw: float = float(num.length() * 4 - 1)
			draw_rect(Rect2(r.position + Vector2(0, 5), Vector2(2, 6)), row["bar"])
			_text(r.position + Vector2(4, 0), tr(str(row["label_key"])), T_MAIN if col == GREEN else col, r.size.x - nw - 3.0)
			_mini_number(Vector2(r.end.x - nw, r.position.y + 6.0), num, col)
			continue
		draw_rect(Rect2(r.position + Vector2(0, 5), Vector2(2, 6)), col)
		_text(r.position + Vector2(4, 0), tr(str(row["label_key"])), T_MAIN if col == GREEN else col, r.size.x - 14.0)
		_part_mark(Vector2(r.end.x - 8.0, r.position.y + 4.0), str(row["mark"]), col)


func _mini_number(p: Vector2, s: String, col: Color) -> void:
	for i: int in s.length():
		var rows: Array = MINI_DIGITS.get(s[i], [])
		for y: int in rows.size():
			for x: int in 3:
				if str(rows[y])[x] == "1":
					draw_rect(Rect2(p + Vector2(float(i * 4 + x), float(y)), Vector2.ONE), col)


## 7x8 state marks: a full bar (OK), a drop (bleeding), a hollow drop (stabilised), a break.
func _part_mark(p: Vector2, mark: String, col: Color) -> void:
	match mark:
		"ok":
			for k: int in 3:
				draw_rect(Rect2(p + Vector2(float(k) * 2.5, 2), Vector2(2, 4)), col)
		"bleed", "stable":
			var drop: PackedVector2Array = PackedVector2Array([p + Vector2(3.5, 0), p + Vector2(6, 5),
					p + Vector2(5, 7), p + Vector2(2, 7), p + Vector2(1, 5)])
			if mark == "bleed":
				draw_colored_polygon(drop, col)
			else:
				drop.append(drop[0])
				draw_polyline(drop, col, 1.0)
		_:
			draw_polyline(PackedVector2Array([p + Vector2(0, 2), p + Vector2(3, 2), p + Vector2(4, 5), p + Vector2(7, 5)]), col, 1.0)


## 7x7 original icons: a gun silhouette per weapon class, a polarity mark for a trait, the
## empty-slot cross.
func _slot_icon(p: Vector2, slot: Dictionary) -> void:
	match str(slot.get("kind", "")):
		"weapon":
			var c: Color = T_MAIN
			var long_gun: bool = str(slot.get("class", "")) in ["carbine", "shotgun"]
			draw_rect(Rect2(p + Vector2(0, 2), Vector2(7 if long_gun else 5, 2)), c)
			draw_rect(Rect2(p + Vector2(1 if long_gun else 0, 4), Vector2(2, 2)), c)
			if long_gun:
				draw_rect(Rect2(p + Vector2(4, 4), Vector2(1, 1)), c)
			if str(slot.get("class", "")) == "stun":
				draw_rect(Rect2(p + Vector2(5, 1), Vector2(1, 1)), CqbHudStyle.CYAN)
				draw_rect(Rect2(p + Vector2(6, 0), Vector2(1, 1)), CqbHudStyle.CYAN)
		"trait":
			var pol: String = str(slot.get("polarity", "flavor"))
			var tc: Color = GREEN if pol == "positive" else (T_RED if pol == "negative" else (T_AMBER if pol == "mixed" else T_DIM))
			draw_rect(Rect2(p + Vector2(1, 3), Vector2(5, 1)), tc)
			if pol == "positive" or pol == "mixed":
				draw_rect(Rect2(p + Vector2(3, 1), Vector2(1, 5)), tc)
			if pol == "flavor":
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(3, 3)), tc)
		"implant":
			# a chip: 5x5 hollow square with pins (our own mark)
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(5, 5)), CqbHudStyle.CYAN, false)
			draw_rect(Rect2(p + Vector2(3, 3), Vector2(1, 1)), CqbHudStyle.CYAN)
			for k: int in 2:
				draw_rect(Rect2(p + Vector2(2 + k * 2, 0), Vector2(1, 1)), CqbHudStyle.CYAN)
				draw_rect(Rect2(p + Vector2(2 + k * 2, 6), Vector2(1, 1)), CqbHudStyle.CYAN)
		_:
			draw_rect(Rect2(p + Vector2(3, 1), Vector2(1, 5)), Color(GREEN_DIM, 0.6))
			draw_rect(Rect2(p + Vector2(1, 3), Vector2(5, 1)), Color(GREEN_DIM, 0.6))


## Hover label of a kit slot: a thin plate just above the unit plate.
func _draw_slot_tip() -> void:
	var txt: String = hover_text()
	if txt == "":
		return
	var r: Rect2 = slot_tip_rect(txt)
	_plate(r, GREEN)
	_text(r.position + Vector2(5, 1), txt, T_MAIN)


## Text of the hovered kit slot or body part, "" otherwise.
func hover_text() -> String:
	var u: CqbUnit = _sel()
	if u == null:
		return ""
	if hover.begins_with("slot:"):
		var kit: Array[Dictionary] = slots(u)
		var i: int = hover.substr(5).to_int()
		return slot_text(kit[i]) if i >= 0 and i < kit.size() else ""
	if hover.begins_with("part:") and PART_KEYS.has(hover.substr(5)):
		var row: Dictionary = part_row(u, hover.substr(5))
		if row.has("hp"):
			var words: String = tr(str(row["state_key"]))
			if str(row["mark"]) == "bleed":
				words = tr("CQB_INJURY_BLEED")
			return Localization.format(tr("CQB_HUD_PART_TIP_HP"), {"part": tr(str(row["name_key"])),
					"hp": str(row["hp"]), "max_hp": str(row["max"]), "state": words})
		return Localization.format(tr("CQB_HUD_PART_TIP"), {"part": tr(str(row["name_key"])), "state": tr(str(row["state_key"]))})
	return ""


func slot_tip_rect(txt: String) -> Rect2:
	var w: float = _tw(txt) + 10.0
	var ax: float = slot_rect(0).position.x
	if hover.begins_with("slot:"):
		ax = slot_rect(maxi(0, hover.substr(5).to_int())).position.x
	elif hover.begins_with("part:"):
		ax = part_cell(maxi(0, PART_ORDER.find(hover.substr(5)))).position.x
	return Rect2(clampf(ax - 4.0, 2.0, SCREEN.end.x - w - 2.0), UNIT_R.position.y - 17.0, w, 15.0)


func _draw_squad(b: CqbBattle) -> void:
	var cs: Array[CqbUnit] = crew()
	if cs.is_empty():
		return
	_plate(roster_area(), GREEN)
	var sel: CqbUnit = _sel()
	for i: int in cs.size():
		var u: CqbUnit = cs[i]
		var r: Rect2 = roster_rect(i)
		var on: bool = u == sel
		var hot: bool = hover == "unit:" + u.id
		if on or hot:
			draw_rect(r, Color(GREEN, 0.18 if on else 0.08))
		if on:
			_text(r.position + Vector2(1, -1), ">", T_AMBER)
		var col: Color = IsoHudStyle.tag_color(i) if not u.dead else T_DIM
		if u.dead or u.downed or u.knocked_out:
			col = CqbHudStyle.RED if not u.dead else T_DIM
		elif not u.can_act():
			col = col.darkened(0.45)  # done for the turn
		_text(r.position + Vector2(9, -1), screen.unit_name(u), col, 60.0)
		var hp_col: Color = GREEN
		if u.hp * 4 <= u.max_hp:
			hp_col = CqbHudStyle.RED
		elif u.hp * 2 <= u.max_hp:
			hp_col = T_AMBER
		var segs: int = 8
		var lit: int = ceili(float(segs) * float(u.hp) / float(maxi(1, u.max_hp))) if not u.dead else 0
		for q: int in segs:
			var seg: Rect2 = Rect2(r.end.x - 4.0 - float(segs - q) * 6.0, r.position.y + 4.0, 5, 5)
			if q < lit:
				draw_rect(seg, hp_col)
			else:
				draw_rect(seg, GREEN_DIM, false)


func _draw_thin_tooltip() -> void:
	var tr_: Rect2 = tooltip_rect()
	if tr_.size.x <= 0.0:
		return
	var shot: Dictionary = screen.shot_preview_at_cursor()
	var pct: int = int(shot.get("pct", 0))
	var col: Color = CqbIsoBoard.fire_color(pct)
	_plate(tr_, T_AMBER)
	var o: Vector2 = tr_.position
	var t: CqbUnit = screen._enemy_at(screen.cursor)
	var tx: float = 5.0
	if t != null:
		# Target bust (32x32, 1:1); the wanted target gets a gold frame.
		var box: Rect2 = Rect2(o + Vector2(3, 3), Vector2(AsfPortrait.SIZE, AsfPortrait.SIZE))
		draw_rect(box, RetroArt.WELL)
		draw_rect(box, RetroArt.OCHRE, false)
		var foe: Image = RetroCqb.bust_for(t, 0, int(box.size.x))
		blit_portrait(foe if foe != null else AsfPortrait.for_unit(t, 0, portrait_salt()), box)
		draw_rect(box, CqbHudStyle.HAZARD if t.target else GREEN_DIM, false)
		tx = 39.0
		_text(o + Vector2(tx, 2), screen.unit_name(t), T_DIM, tr_.size.x - tx - 5.0)
	_text(o + Vector2(tx, 15), Localization.format(tr("CQB_HIT_PCT"), {"pct": pct}), col)
	_text(o + Vector2(tx, 15), Localization.format(tr("CQB_HUD_AP_COST"), {"ap": int(shot.get("ap_cost", 0))}), T_DIM, tr_.size.x - tx - 5.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var y: float = o.y + 38.0
	draw_rect(Rect2(o.x + 4, y - 1, tr_.size.x - 8, 1), GREEN_DIM)
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() < 2 or int(row[1]) == 0:
			continue
		var v: int = int(row[1])
		_text(Vector2(o.x + 5, y), tr(str(row[0])), T_DIM, tr_.size.x - 40.0)
		_text(Vector2(o.x + 5, y), ("+%d" % v) if v >= 0 else ("%d" % v), GREEN if v >= 0 else T_AMBER, tr_.size.x - 10.0, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 13.0
	if bool(shot.get("capture_warning", false)):
		_text(Vector2(o.x + 5, y), tr("CQB_HUD_CAPTURE_RISK"), CqbHudStyle.HAZARD, tr_.size.x - 10.0)
