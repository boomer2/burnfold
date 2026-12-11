class_name CqbIsoHud
extends Control
## ISO-6: the CQB HUD for the iso board, in our ISO-4b panel style (IsoHudStyle: gunmetal plate,
## rivet brackets, header tabs, cyan = own / amber = hostile / grey = neutral accents).
##   top bar      turn, whose side acts, ship seconds, contract, alarm pips
##   log          right column, newest line at the bottom, kind glyphs
##   next / end   right column buttons with hotkey chips
##   actions      right column list: hotkey, our own 9x9 icon, label, AP pips
##   unit card    bottom-left: ISO-4b portrait + number plate, weapon, stance chips, AP pips,
##                segmented HP, ammo ticks, 6-part body diagram
##   squad strip  bottom-middle: one card per crew member (plate, portrait, HP, AP, status)
##   shot tooltip framed, next to the target: target portrait, hit % in the line-of-fire colour,
##                AP cost, modifiers, lethal-risk strip
## Reads the screen's state only; clicks call back into the screen (same paths as the keys).
## Nothing is traced from any game; icons and frames are Burnfold's own.

const TOP: Rect2 = Rect2(4, 3, 632, 18)
const LOG: Rect2 = Rect2(492, 24, 144, 104)
const NEXT: Rect2 = Rect2(492, 131, 144, 18)
const END: Rect2 = Rect2(492, 151, 144, 20)
const ACTIONS: Rect2 = Rect2(492, 175, 144, 181)
const CARD: Rect2 = Rect2(4, 270, 232, 86)
const ROSTER: Rect2 = Rect2(240, 270, 248, 86)
const ROW_H: float = 19.0
const TIP_W: float = 150.0

## Our own 9x9 action icons ("#" = lit pixel).
const ICONS: Dictionary = {
	"stance_stealth": [".........", ".........", ".........", "#.......#", ".#######.", "..#.#.#..", ".........", ".........", "........."],
	"stance_normal": ["....#....", "...###...", "....#....", "..#####..", "....#....", "....#....", "...#.#...", "..#...#..", "........."],
	"stance_sprint": [".........", "#...#....", ".#...#...", "..#...#..", "...#...#.", "..#...#..", ".#...#...", "#...#....", "........."],
	"aim": ["....#....", "..#####..", ".#..#..#.", ".#.....#.", "###.#.###", ".#.....#.", ".#..#..#.", "..#####..", "....#...."],
	"reload": ["...###...", "...#.#...", "...###...", "...#.#...", "...###...", ".#.....#.", "..#...#..", "...#.#...", "....#...."],
	"restrain": [".........", ".###.###.", "#...#...#", "#...#...#", "#...#...#", ".###.###.", ".........", ".........", "........."],
	"first_aid": [".........", "...###...", "...###...", ".#######.", ".#######.", ".#######.", "...###...", "...###...", "........."],
	"door": [".#######.", ".#.....#.", ".#.#.#.#.", ".#.#.#.#.", ".#.#.#.#.", ".#.#.#.#.", ".#.....#.", ".#.....#.", "###...###"],
	"extract": ["....#....", "...###...", "..#.#.#..", "....#....", "....#....", ".........", "#.......#", "#########", "........."],
}

var screen: Node
var hover: String = ""

var _tex: Dictionary = {}


func _init() -> void:
	name = "IsoHud"
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = Vector2(640, 360)


func _has_point(p: Vector2) -> bool:
	for r: Rect2 in [TOP, LOG, NEXT, END, ACTIONS, CARD, ROSTER]:
		if r.has_point(p):
			return true
	return false


# ------------------------------------------------------------------ state ----

func _battle() -> CqbBattle:
	return screen.battle if screen != null else null


func _sel() -> CqbUnit:
	return screen.selected() if screen != null and screen.battle != null else null


func crew() -> Array[CqbUnit]:
	var out: Array[CqbUnit] = []
	var b: CqbBattle = _battle()
	if b == null:
		return out
	for u: CqbUnit in b.units:
		if u.side != CqbUnit.Side.ENEMY:
			out.append(u)
	return out


func items() -> Array[Dictionary]:
	if screen == null or screen.battle == null:
		return []
	return screen.menu_items()


static func icon_id(item: Dictionary) -> String:
	var k: String = str(item.get("kind", ""))
	if k == "stance":
		return "stance_" + str(item.get("stance", "normal"))
	return k


## Portrait for a CQB unit: crew by captain / species / roster slot (ISO-4b looks), hostiles by
## type (Turgan boarders get their own palette, the bounty target the crest helmet).
static func portrait_for(u: CqbUnit, index: int) -> Image:
	if u.side == CqbUnit.Side.ENEMY:
		var look: String = "turgan" if CqbIsoBoard.variant_for(u) == "turgan" else "thug"
		var v: int = 2 if u.target else posmod(u.id.hash(), 2)
		return CrewPortraitPainter.portrait(look, true, v, u.dead)
	var m: Dictionary = {"captain": u.captain, "species": u.species}
	return CrewPortraitPainter.portrait(CrewPortraitPainter.look_for(m, index), false, index + 1, u.dead)


func status_key(u: CqbUnit) -> String:
	if u.dead:
		return "UI_CREW_DEAD"
	if u.downed or u.knocked_out:
		return "CQB_HUD_STATUS_DOWN"
	if not u.can_act():
		return "CQB_HUD_STATUS_DONE"
	return "CQB_HUD_STATUS_READY"


# ----------------------------------------------------------------- layout ----

func action_rect(i: int) -> Rect2:
	return Rect2(ACTIONS.position.x + 4.0, ACTIONS.position.y + 19.0 + float(i) * ROW_H, ACTIONS.size.x - 8.0, ROW_H - 1.0)


func roster_rect(i: int) -> Rect2:
	var n: int = maxi(1, crew().size())
	var cw: float = minf(78.0, floorf((ROSTER.size.x - 8.0 - float(n - 1) * 3.0) / float(n)))
	return Rect2(ROSTER.position.x + 4.0 + float(i) * (cw + 3.0), ROSTER.position.y + 19.0, cw, 63.0)


func stance_rect(i: int) -> Rect2:
	var x: float = CARD.position.x + 38.0
	for k: int in i:
		x += _chip_w(k) + 3.0
	return Rect2(x, CARD.position.y + 33.0, _chip_w(i), 13.0)


func _stance_ids() -> Array[String]:
	return ["stealth", "normal", "sprint"]


func _chip_w(i: int) -> float:
	var b: CqbBattle = _battle()
	var sid: String = _stance_ids()[i]
	var key: String = "CQB_STANCE_" + sid.to_upper()
	if b != null:
		key = str(b.stance_def(sid).get("name_key", key))
	return CqbHudStyle.text_width(self, tr(key)) + 8.0


## Shot tooltip rect for the cursor cell (screen space), or an empty rect when none shows.
func tooltip_rect() -> Rect2:
	if screen == null or screen.battle == null or str(screen.mode) == "menu":
		return Rect2()
	var shot: Dictionary = screen.shot_preview_at_cursor()
	if not bool(shot.get("ok", false)):
		return Rect2()
	var n: int = 0
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() >= 2 and int(row[1]) != 0:
			n += 1
	var h: float = 50.0 + 13.0 * float(n) + (14.0 if bool(shot.get("capture_warning", false)) else 0.0)
	var anchor: Vector2 = screen.cell_anchor(screen.cursor)
	var pos: Vector2 = anchor + Vector2(26, -48)
	var free: Rect2 = CqbIsoBoard.free_rect(Vector2(640, 360))
	if pos.x + TIP_W > free.end.x - 4.0:
		pos.x = anchor.x - 26.0 - TIP_W
	pos.x = clampf(pos.x, 6.0, free.end.x - TIP_W - 4.0)
	pos.y = clampf(pos.y, free.position.y + 2.0, free.end.y - h - 2.0)
	return Rect2(pos.round(), Vector2(TIP_W, h))


# ------------------------------------------------------------------ input ----

## Which control sits under `p`: "action:N", "unit:ID", "stance:ID", "next", "end", or "".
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
	if NEXT.has_point(p):
		return "next"
	if END.has_point(p):
		return "end"
	return ""


## Run the control under `p` (mouse clicks; tests). Returns true when something ran.
func click_at(p: Vector2) -> bool:
	var h: String = hit_at(p)
	if h == "" or screen == null:
		return false
	screen.hud_command(h)
	return true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h: String = hit_at((event as InputEventMouseMotion).position)
		if h != hover:
			hover = h
			queue_redraw()
		accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			click_at(mb.position)
		accept_event()


# ---------------------------------------------------------------- drawing ----

func _texture(img: Image) -> Texture2D:
	var key: int = img.get_instance_id()
	if not _tex.has(key):
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


## Battle seed, so the wanted target's face follows the contract (visual only).
func portrait_salt() -> int:
	if screen == null or screen.battle == null:
		return 0
	return int(screen.battle.setup.get("seed", 0))


## Draw `img` centred in `box` when it fits, or scaled (nearest, via the texture) when it is larger.
## Used so a 32x32 ASF bust can sit in the ISO-6 24px well and the thin HUD 32px well.
func blit_portrait(img: Image, box: Rect2) -> void:
	var tex: Texture2D = _texture(img)
	var s: Vector2 = Vector2(img.get_width(), img.get_height())
	if s.x <= box.size.x and s.y <= box.size.y:
		draw_texture(tex, (box.position + (box.size - s) * 0.5).floor())
	else:
		draw_texture_rect(tex, box, false)


func _frame(r: Rect2, accent: Color, opts: Dictionary = {}) -> void:
	var img: Image = IsoHudStyle.frame_image(Vector2i(int(r.size.x), int(r.size.y)), accent, opts)
	draw_texture(_texture(img), r.position)


func _text(p: Vector2, s: String, col: Color, width: float = -1.0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	CqbHudStyle.text(self, p, CqbHudStyle.elide(self, s, width), col, width, align)


func _tw(s: String) -> float:
	return CqbHudStyle.text_width(self, s)


func _tab(r: Rect2, title: String, accent: Color, opts: Dictionary = {}) -> void:
	var o: Dictionary = opts.duplicate()
	o["tab"] = int(_tw(title)) + 8
	_frame(r, accent, o)
	_text(r.position + Vector2(6, 1), title, CqbHudStyle.TEXT)


func draw_icon(at: Vector2, id: String, col: Color) -> void:
	var rows: Array = ICONS.get(id, [])
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in row.length():
			if row[x] == "#":
				draw_rect(Rect2(at + Vector2(x, y + 1), Vector2.ONE), IsoHudStyle.INK)
	for y2: int in rows.size():
		var row2: String = rows[y2]
		for x2: int in row2.length():
			if row2[x2] == "#":
				draw_rect(Rect2(at + Vector2(x2, y2), Vector2.ONE), col)


func _draw() -> void:
	var b: CqbBattle = _battle()
	if b == null:
		return
	_draw_top(b)
	_draw_log()
	_draw_button(NEXT, "CQB_NEXT_UNIT", "E", CqbHudStyle.CYAN, hover == "next")
	_draw_button(END, "CQB_END_TURN", "T", CqbHudStyle.AMBER, hover == "end")
	_draw_actions(b)
	_draw_card(b)
	_draw_roster(b)
	_draw_tooltip(b)


func _draw_top(b: CqbBattle) -> void:
	var player: bool = b.side_to_act == CqbUnit.Side.PLAYER and not b.over
	_frame(TOP, IsoHudStyle.OWN if player else IsoHudStyle.FOE)
	var x: float = TOP.position.x + 8.0
	var y: float = TOP.position.y + 2.0
	var t1: String = Localization.format(tr("CQB_TURN"), {"turn": b.turn})
	_text(Vector2(x, y), t1, CqbHudStyle.TEXT)
	x += _tw(t1) + 10.0
	var side: String
	if b.over:
		side = tr("CQB_OUTCOME_" + b.result.to_upper())
	elif bool(screen.paused):
		side = tr("CQB_PAUSED")
	else:
		side = tr("CQB_SIDE_PLAYER") if player else tr("CQB_SIDE_ENEMY")
	var sc: Color = CqbHudStyle.CYAN if player else CqbHudStyle.AMBER
	if player:
		draw_polyline(PackedVector2Array([Vector2(x, y + 5), Vector2(x + 3, y + 8), Vector2(x + 6, y + 5)]), sc, 1.0)
	else:
		draw_polyline(PackedVector2Array([Vector2(x + 3, y + 3), Vector2(x + 6, y + 6), Vector2(x + 3, y + 9), Vector2(x, y + 6), Vector2(x + 3, y + 3)]), sc, 1.0)
	x += 10.0
	_text(Vector2(x, y), side, sc)
	x += _tw(side) + 12.0
	var secs: int = int((b.turn - 1) * float(b.rules["time"]["ship_seconds_per_cqb_turn"]))
	var tm: String = Localization.format(tr("CQB_SHIP_TIME"), {"seconds": secs})
	_text(Vector2(x, y), tm, CqbHudStyle.CRT)
	x += _tw(tm) + 12.0
	var ck: String = "CQB_CONTRACT_" + str(b.contract).to_upper()
	draw_rect(Rect2(x, y + 3, 1, 8), IsoHudStyle.BEVEL_LO)
	_text(Vector2(x + 6, y), tr(ck), CqbHudStyle.HAZARD if b.contract == "capture_only" else CqbHudStyle.TEXT_DIM)
	var lab: String = tr("CQB_HUD_ALARM")
	var ax: float = TOP.end.x - 10.0 - 3.0 * 8.0
	_text(Vector2(ax - _tw(lab) - 6.0, y), lab, CqbHudStyle.TEXT_DIM)
	for i: int in 3:
		var r: Rect2 = Rect2(ax + float(i) * 8.0, y + 3, 6, 6)
		draw_rect(r, IsoHudStyle.INK)
		draw_rect(r.grow(-1.0), IsoHudStyle.BEVEL_LO)


func _draw_log() -> void:
	_tab(LOG, tr("CQB_HUD_LOG"), IsoHudStyle.NEUTRAL)
	if screen == null:
		return
	var lines: Array = screen.log_lines
	var kinds: Array = screen.log_kinds
	var f: Font = CqbHudStyle.font(self)
	var lh: float = f.get_height(CqbHudStyle.FONT_SIZE)
	var width: float = LOG.size.x - 22.0
	var width_of := func(s: String) -> float:
		return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, CqbHudStyle.FONT_SIZE).x
	var y: float = LOG.end.y - 5.0
	var age: int = 0
	for i: int in range(lines.size() - 1, -1, -1):
		var wrapped: PackedStringArray = Localization.wrap_text(str(lines[i]), width, width_of, TranslationServer.get_locale())
		var rows: int = maxi(1, wrapped.size())
		var h: float = float(rows) * lh
		if y - h < LOG.position.y + 18.0:
			break
		y -= h
		var fade: float = clampf(1.0 - float(age) * 0.14, 0.45, 1.0)
		var kind: String = str(kinds[i]) if i < kinds.size() else "info"
		_glyph(Vector2(LOG.position.x + 6.0, y + 3.0), kind, fade)
		var col: Color = CqbHudStyle.TEXT if age == 0 else CqbHudStyle.TEXT_DIM
		col.a = fade
		draw_multiline_string(f, Vector2(LOG.position.x + 15.0, y + f.get_ascent(CqbHudStyle.FONT_SIZE)), "\n".join(wrapped),
				HORIZONTAL_ALIGNMENT_LEFT, width, CqbHudStyle.FONT_SIZE, rows, col, TextServer.BREAK_MANDATORY)
		y -= 1.0
		age += 1


func _glyph(p: Vector2, kind: String, a: float) -> void:
	var c: Color
	match kind:
		"move":
			c = Color(CqbHudStyle.CYAN, a)
			for i: int in 3:
				draw_rect(Rect2(p + Vector2(1 + i, 1 + i), Vector2.ONE), c)
				draw_rect(Rect2(p + Vector2(1 + i, 5 - i), Vector2.ONE), c)
		"hit", "damage":
			c = Color(CqbHudStyle.AMBER, a)
			for i2: int in 5:
				draw_rect(Rect2(p + Vector2(i2, 1 + i2), Vector2.ONE), c)
				draw_rect(Rect2(p + Vector2(4 - i2, 1 + i2), Vector2.ONE), c)
		"miss":
			c = Color(CqbHudStyle.TEXT_DIM, a)
			draw_rect(Rect2(p + Vector2(0, 1), Vector2(5, 5)), c, false)
		"aid":
			c = Color(CqbHudStyle.CRT, a)
			draw_rect(Rect2(p + Vector2(2, 1), Vector2(1, 5)), c)
			draw_rect(Rect2(p + Vector2(0, 3), Vector2(5, 1)), c)
		"turn":
			c = Color(CqbHudStyle.HAZARD, a)
			draw_rect(Rect2(p + Vector2(0, 3), Vector2(6, 2)), c)
		_:
			c = Color(CqbHudStyle.TEXT_DIM, a)
			draw_rect(Rect2(p + Vector2(2, 3), Vector2(2, 2)), c)


func _draw_button(r: Rect2, key: String, glyph: String, accent: Color, hot: bool) -> void:
	_frame(r, accent if hot else IsoHudStyle.NEUTRAL)
	var gw: float = _tw(glyph) + 6.0
	var ty: float = r.position.y + floorf((r.size.y - 13.0) * 0.5)
	draw_rect(Rect2(r.position.x + 5, ty + 1, gw, 12), IsoHudStyle.INK)
	draw_rect(Rect2(r.position.x + 5, ty + 1, gw, 12), CqbHudStyle.HAZARD, false)
	_text(Vector2(r.position.x + 8, ty), glyph, CqbHudStyle.HAZARD)
	_text(Vector2(r.position.x + 10 + gw, ty), tr(key), accent if hot else CqbHudStyle.TEXT)


func _draw_actions(b: CqbBattle) -> void:
	_tab(ACTIONS, tr("CQB_ACTION_MENU"), IsoHudStyle.OWN)
	var list: Array[Dictionary] = items()
	var m: String = str(screen.mode)
	if m == "aim":
		var r0: Rect2 = action_rect(0)
		draw_rect(r0, CqbHudStyle.RED.darkened(0.7))
		draw_rect(r0, CqbHudStyle.RED, false)
		draw_icon(r0.position + Vector2(4, 4), "aim", CqbHudStyle.RED)
		_text(r0.position + Vector2(17, 2), tr("CQB_AIM"), CqbHudStyle.TEXT, r0.size.x - 20.0)
		return
	if list.is_empty():
		var u: CqbUnit = _sel()
		var k: String = status_key(u) if u != null else "CQB_HUD_STATUS_DONE"
		_text(action_rect(0).position + Vector2(4, 2), tr(k), CqbHudStyle.TEXT_DIM)
		return
	for i: int in list.size():
		var r: Rect2 = action_rect(i)
		if r.end.y > ACTIONS.end.y - 3.0:
			break
		var it: Dictionary = list[i]
		var lit: bool = m == "menu" and i == int(screen.menu_index)
		var hot: bool = hover == "action:%d" % i
		draw_rect(r, IsoHudStyle.TAB if (lit or hot) else IsoHudStyle.FILL_ROW)
		if lit:
			draw_rect(r, CqbHudStyle.CYAN, false)
			draw_rect(Rect2(r.position.x + 1, r.end.y - 2, r.size.x - 2, 1), CqbHudStyle.HAZARD)
		elif hot:
			draw_rect(r, IsoHudStyle.BEVEL_HI, false)
		var hk: String = str(i + 1)
		draw_rect(Rect2(r.position.x + 2, r.position.y + 3, 9, 12), IsoHudStyle.INK)
		_text(r.position + Vector2(4, 2), hk, CqbHudStyle.HAZARD)
		var col: Color = CqbHudStyle.CYAN if (lit or hot) else CqbHudStyle.TEXT
		draw_icon(r.position + Vector2(14, 4), icon_id(it), col)
		_text(r.position + Vector2(27, 2), tr(str(it.get("key", ""))), col, r.size.x - 44.0)
		var ap: int = int(it.get("ap", 1))
		for q: int in ap:
			var pr: Rect2 = Rect2(r.end.x - 6.0 - float(q) * 6.0, r.position.y + 7, 4, 4)
			draw_rect(pr.grow(1.0), IsoHudStyle.INK)
			draw_rect(pr, CqbHudStyle.CRT)


func _draw_card(b: CqbBattle) -> void:
	var u: CqbUnit = _sel()
	var cs: Array[CqbUnit] = crew()
	var idx: int = cs.find(u)
	var title: String = screen.unit_name(u) if u != null else ""
	_tab(CARD, "   " + title, IsoHudStyle.OWN)
	if u == null:
		return
	var o: Vector2 = CARD.position
	IsoHudStyle.draw_tag(self, o + Vector2(6, 4), idx + 1, IsoHudStyle.tag_color(idx), u.dead)
	# Portrait in an ink frame.
	draw_rect(Rect2(o + Vector2(5, 19), Vector2(26, 26)), RetroArt.WELL)
	var bust: Image = RetroCqb.bust_for(u, maxi(0, idx), 24)
	blit_portrait(bust if bust != null else AsfPortrait.for_unit(u, maxi(0, idx)), Rect2(o + Vector2(6, 20), Vector2(24, 24)))
	draw_rect(Rect2(o + Vector2(5, 19), Vector2(26, 26)), IsoHudStyle.BEVEL_HI, false)
	var w: Dictionary = b.weapon_def(u)
	_text(o + Vector2(38, 18), tr(str(w.get("name_key", ""))), CqbHudStyle.TEXT_DIM)
	# Stance chips (clickable).
	for k: int in 3:
		var sid: String = _stance_ids()[k]
		var r: Rect2 = stance_rect(k)
		var on: bool = u.stance == sid
		var hot: bool = hover == "stance:" + sid
		draw_rect(r, IsoHudStyle.INK)
		draw_rect(r.grow(-1.0), CqbHudStyle.CRT_DIM if on else (IsoHudStyle.TAB_HI if hot else IsoHudStyle.TAB))
		var key: String = str(b.stance_def(sid).get("name_key", "CQB_STANCE_" + sid.to_upper()))
		_text(r.position + Vector2(4, 0), tr(key), CqbHudStyle.CRT if on else CqbHudStyle.TEXT_DIM)
		if on and u.acted_this_turn:
			draw_rect(Rect2(r.end.x - 4, r.position.y + 2, 2, 2), CqbHudStyle.HAZARD)
	# AP pips (hatched = the current move preview would spend them).
	var max_ap: int = 3
	if b.rules.get("unit", {}) is Dictionary:
		max_ap = int((b.rules["unit"] as Dictionary).get("ap", 3))
	var prev_ap: int = 0
	var mv: Dictionary = screen.path_preview()
	if bool(mv.get("ok", false)):
		prev_ap = int(mv.get("ap_cost", 0))
	_text(o + Vector2(6, 47), "AP", CqbHudStyle.TEXT_DIM)
	CqbHudStyle.draw_pips(self, o + Vector2(28, 51), max_ap, u.ap, mini(prev_ap, u.ap))
	# HP: one segment per point, colour and length both carry it.
	_text(o + Vector2(6, 59), "HP", CqbHudStyle.TEXT_DIM)
	var hp_col: Color = CqbHudStyle.CRT
	if u.hp * 4 <= u.max_hp:
		hp_col = CqbHudStyle.RED
	elif u.hp * 2 <= u.max_hp:
		hp_col = CqbHudStyle.AMBER
	IsoHudStyle.draw_bar(self, Rect2(o + Vector2(28, 62), Vector2(120, 6)), float(u.hp) / float(maxi(1, u.max_hp)), hp_col, u.max_hp)
	_text(o + Vector2(152, 59), "%d/%d" % [u.hp, u.max_hp], CqbHudStyle.TEXT_DIM)
	# Ammo ticks.
	var mag: int = int(w.get("mag", 0))
	if mag > 0:
		_text(o + Vector2(6, 71), Localization.format(tr("CQB_AMMO"), {"ammo": u.ammo, "mag": mag}), CqbHudStyle.TEXT_DIM)
		var ax: float = o.x + 96.0
		var step: float = clampf(floorf(52.0 / float(mag)), 2.0, 5.0)
		for i: int in mag:
			draw_rect(Rect2(ax + float(i) * step, o.y + 75, maxf(1.0, step - 1.0), 6), CqbHudStyle.TEXT if i < u.ammo else CqbHudStyle.EMPTY)
	_draw_doll(u, o + Vector2(CARD.size.x - 28.0, 24.0))


func _draw_doll(u: CqbUnit, o: Vector2) -> void:
	for part: String in CqbUnitPanel.PARTS:
		var r: Rect2 = CqbUnitPanel.DOLL[part]
		r.position += o
		var st: Dictionary = CqbUnitPanel.part_state(u.injuries, part)
		var t: String = str(st["type"])
		draw_rect(r.grow(1.0), IsoHudStyle.INK)
		if t == "":
			draw_rect(r, CqbHudStyle.CRT_DIM)
			continue
		var col: Color = CqbHudStyle.RED if t == "bleed" else CqbHudStyle.AMBER
		draw_rect(r, col)
		if t == "bleed":
			draw_rect(Rect2(r.position + Vector2(r.size.x * 0.5, 1), Vector2(1, r.size.y - 2)), CqbHudStyle.INK)
		else:
			var n: int = int(minf(r.size.x, r.size.y))
			for i: int in n:
				draw_rect(Rect2(r.position + Vector2(i, i), Vector2.ONE), CqbHudStyle.INK)
		if bool(st["stabilized"]):
			draw_rect(Rect2(r.get_center().floor(), Vector2(2, 2)), CqbHudStyle.TEXT)


func _draw_roster(b: CqbBattle) -> void:
	_tab(ROSTER, tr("CQB_HUD_SQUAD"), IsoHudStyle.OWN)
	var cs: Array[CqbUnit] = crew()
	var max_ap: int = 3
	if b.rules.get("unit", {}) is Dictionary:
		max_ap = int((b.rules["unit"] as Dictionary).get("ap", 3))
	for i: int in cs.size():
		var u: CqbUnit = cs[i]
		var r: Rect2 = roster_rect(i)
		var sel: bool = u.id == str(screen.selected_id)
		var hot: bool = hover == "unit:" + u.id
		draw_rect(r, IsoHudStyle.INK)
		draw_rect(r.grow(-1.0), IsoHudStyle.TAB if (sel or hot) else IsoHudStyle.FILL_ROW)
		if sel:
			draw_rect(r, CqbHudStyle.CYAN, false)
			draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 3, r.position.y - 3, 7, 1), CqbHudStyle.CYAN)
			draw_rect(Rect2(r.position.x + r.size.x * 0.5 - 2, r.position.y - 2, 5, 1), CqbHudStyle.CYAN)
		elif hot:
			draw_rect(r, IsoHudStyle.BEVEL_HI, false)
		draw_rect(Rect2(r.position + Vector2(3, 3), Vector2(26, 26)), IsoHudStyle.INK)
		var bust: Image = RetroCqb.bust_for(u, i, 24)
		blit_portrait(bust if bust != null else AsfPortrait.for_unit(u, i), Rect2(r.position + Vector2(4, 4), Vector2(24, 24)))
		IsoHudStyle.draw_tag(self, r.position + Vector2(2, 2), i + 1, IsoHudStyle.tag_color(i), u.dead)
		var nm: String = screen.unit_name(u)
		_text(r.position + Vector2(32, 2), nm, IsoHudStyle.tag_color(i) if not u.dead else CqbHudStyle.TEXT_DIM, r.size.x - 34.0)
		var sk: String = status_key(u)
		var scol: Color = CqbHudStyle.CRT
		if sk == "CQB_HUD_STATUS_DONE":
			scol = CqbHudStyle.TEXT_DIM
		elif sk != "CQB_HUD_STATUS_READY":
			scol = CqbHudStyle.RED
		_text(r.position + Vector2(32, 15), tr(sk), scol, r.size.x - 34.0)
		var hp_col: Color = CqbHudStyle.CRT
		if u.hp * 4 <= u.max_hp:
			hp_col = CqbHudStyle.RED
		elif u.hp * 2 <= u.max_hp:
			hp_col = CqbHudStyle.AMBER
		IsoHudStyle.draw_bar(self, Rect2(r.position + Vector2(3, 33), Vector2(r.size.x - 6.0, 5)), float(u.hp) / float(maxi(1, u.max_hp)), hp_col)
		CqbHudStyle.draw_pips(self, r.position + Vector2(4, 42), max_ap, 0 if u.dead else u.ap)
		var w: Dictionary = b.weapon_def(u)
		var mag: int = int(w.get("mag", 0))
		if mag > 0:
			_text(r.position + Vector2(4, 48), "%d/%d" % [u.ammo, mag], CqbHudStyle.TEXT_DIM, r.size.x - 8.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_tooltip(b: CqbBattle) -> void:
	var tr_: Rect2 = tooltip_rect()
	if tr_.size.x <= 0.0:
		return
	var shot: Dictionary = screen.shot_preview_at_cursor()
	var pct: int = int(shot.get("pct", 0))
	var col: Color = CqbIsoBoard.fire_color(pct)
	_tab(tr_, tr("CQB_HUD_TARGET"), IsoHudStyle.FOE)
	var t: CqbUnit = screen._enemy_at(screen.cursor)
	var o: Vector2 = tr_.position
	if t != null:
		draw_rect(Rect2(o + Vector2(5, 19), Vector2(26, 26)), RetroArt.WELL)
		var foe: Image = RetroCqb.bust_for(t, 0, 24)
		blit_portrait(foe if foe != null else AsfPortrait.for_unit(t, 0, portrait_salt()), Rect2(o + Vector2(6, 20), Vector2(24, 24)))
		_text(o + Vector2(36, 17), screen.unit_name(t), CqbHudStyle.TEXT_DIM, tr_.size.x - 40.0)
	_text(o + Vector2(36, 31), Localization.format(tr("CQB_HIT_PCT"), {"pct": pct}), col)
	_text(o + Vector2(36, 31), Localization.format(tr("CQB_HUD_AP_COST"), {"ap": int(shot.get("ap_cost", 0))}), CqbHudStyle.TEXT_DIM, tr_.size.x - 42.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var y: float = o.y + 47.0
	draw_rect(Rect2(o.x + 5, y - 1, tr_.size.x - 10, 1), IsoHudStyle.BEVEL_LO)
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() < 2 or int(row[1]) == 0:
			continue
		var v: int = int(row[1])
		_text(Vector2(o.x + 6, y), tr(str(row[0])), CqbHudStyle.TEXT_DIM)
		_text(Vector2(o.x + 6, y), ("+%d" % v) if v >= 0 else ("%d" % v), CqbHudStyle.CRT if v >= 0 else CqbHudStyle.AMBER, tr_.size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 13.0
	if bool(shot.get("capture_warning", false)):
		for x: int in int(tr_.size.x - 10):
			draw_rect(Rect2(o.x + 5 + x, y + 1, 1, 12), CqbHudStyle.HAZARD.darkened(0.55) if (x / 3) % 2 == 0 else IsoHudStyle.INK)
		_text(Vector2(o.x + 8, y), tr("CQB_HUD_CAPTURE_RISK"), CqbHudStyle.HAZARD)
