class_name CqbUnitPanel
extends Control
## A-04 selected-unit panel (screen space, bottom-left). Binds to a CqbUnit plus the data
## dictionaries it needs, so the same panel can drive the playable CQB screen at A-09.
##   name / role line
##   stance chips (stealth / normal / sprint), current one lit; a lock tick once the unit acted
##   AP pips (filled = left, hatched = the current preview would spend, hollow = spent)
##   HP bar in 1-HP segments, ammo ticks
##   6-part body diagram: clean = dim outline, bleed = red + drip, fracture = amber + crack,
##   stabilised = same shape with a white dot

const W: float = 196.0
const H: float = 92.0
const PARTS: Array[String] = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]
# Body diagram rects (x, y, w, h) relative to the doll origin. Screen-left is the unit's right.
const DOLL: Dictionary = {
	"head": Rect2(7, 0, 6, 6), "torso": Rect2(5, 7, 10, 12),
	"right_arm": Rect2(1, 7, 3, 11), "left_arm": Rect2(16, 7, 3, 11),
	"right_leg": Rect2(5, 20, 4, 13), "left_leg": Rect2(11, 20, 4, 13),
}

var unit: CqbUnit
var display_name: String = ""
var weapon: Dictionary = {}
var stance_ids: Array[String] = ["stealth", "normal", "sprint"]
var stance_name_keys: Dictionary = {}
var max_ap: int = 3
var preview_ap: int = 0


func _init() -> void:
	custom_minimum_size = Vector2(W, H)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(u: CqbUnit, name_text: String, weapon_def: Dictionary, stances: Array, turn_max_ap: int) -> void:
	unit = u
	display_name = name_text
	weapon = weapon_def
	stance_ids.clear()
	stance_name_keys.clear()
	for s: Dictionary in stances:
		stance_ids.append(str(s["id"]))
		stance_name_keys[str(s["id"])] = str(s.get("name_key", ""))
	max_ap = turn_max_ap
	queue_redraw()


## A-04b: local position -> stance id under it (the chips row), or "".
func stance_at(local: Vector2) -> String:
	var cx: float = 6.0
	for sid: String in stance_ids:
		var w: float = CqbHudStyle.text_width(self, tr(str(stance_name_keys.get(sid, sid)))) + 8.0
		if Rect2(cx, 20, w, 14).has_point(local):
			return sid
		cx += w + 3.0
	return ""


func set_preview_ap(ap: int) -> void:
	preview_ap = ap
	queue_redraw()


## Injury state of one part: "", "bleed", "fracture"; plus whether every injury there is stabilised.
static func part_state(injuries: Array, part: String) -> Dictionary:
	var kind: String = ""
	var stab: bool = true
	for inj: Dictionary in injuries:
		if str(inj["part"]) != part:
			continue
		var t: String = str(inj["type"])
		if kind == "" or t == "bleed":
			kind = t
		stab = stab and bool(inj["stabilized"])
	return {"type": kind, "stabilized": kind != "" and stab}


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	if unit == null:
		return
	var x: float = 6.0
	# Name line
	CqbHudStyle.text(self, Vector2(x, 4), display_name, CqbHudStyle.TEXT)
	var wname: String = tr(str(weapon.get("name_key", ""))) if weapon.has("name_key") else ""
	CqbHudStyle.text(self, Vector2(x, 4), wname, CqbHudStyle.TEXT_DIM, W - 40.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# Stance chips
	var cx: float = x
	for sid: String in stance_ids:
		var label: String = tr(str(stance_name_keys.get(sid, sid)))
		var w: float = CqbHudStyle.text_width(self, label) + 8.0
		var r: Rect2 = Rect2(cx, 20, w, 14)
		var on: bool = sid == unit.stance
		draw_rect(r, CqbHudStyle.CRT_DIM if on else CqbHudStyle.EMPTY)
		draw_rect(r, CqbHudStyle.CRT if on else CqbHudStyle.PANEL_EDGE, false)
		CqbHudStyle.text(self, Vector2(cx + 4, 21), label, CqbHudStyle.CRT if on else CqbHudStyle.TEXT_DIM)
		if on and unit.acted_this_turn:
			# lock tick: stance can only change at turn start
			draw_rect(Rect2(cx + w - 5, 22, 3, 3), CqbHudStyle.HAZARD)
		cx += w + 3.0
	# AP pips
	CqbHudStyle.text(self, Vector2(x, 38), "AP", CqbHudStyle.TEXT_DIM)
	CqbHudStyle.draw_pips(self, Vector2(x + 22, 42), max_ap, unit.ap, mini(preview_ap, unit.ap))
	# HP bar
	CqbHudStyle.text(self, Vector2(x, 54), "HP", CqbHudStyle.TEXT_DIM)
	var hx: float = x + 22.0
	var seg: float = clampf(floor(110.0 / float(maxi(1, unit.max_hp))), 3.0, 10.0)
	for i: int in unit.max_hp:
		var r: Rect2 = Rect2(hx + float(i) * seg, 58, seg - 1.0, 6)
		var col: Color = CqbHudStyle.CRT
		if unit.hp * 4 <= unit.max_hp:
			col = CqbHudStyle.RED
		elif unit.hp * 2 <= unit.max_hp:
			col = CqbHudStyle.AMBER
		draw_rect(r, col if i < unit.hp else CqbHudStyle.EMPTY)
	# Ammo ticks
	var mag: int = int(weapon.get("mag", 0))
	if mag > 0:
		CqbHudStyle.text(self, Vector2(x, 70), Localization.format(tr("CQB_AMMO"), {"ammo": unit.ammo, "mag": mag}), CqbHudStyle.TEXT_DIM)
		var ax: float = x + 92.0
		var step: float = clampf(floor(46.0 / float(mag)), 2.0, 4.0)
		for i: int in mag:
			draw_rect(Rect2(ax + float(i) * step, 75, maxf(1.0, step - 1.0), 5), CqbHudStyle.TEXT if i < unit.ammo else CqbHudStyle.EMPTY)
	# Body diagram (right side)
	_draw_doll(Vector2(W - 28.0, 22.0))


func _draw_doll(o: Vector2) -> void:
	for part: String in PARTS:
		var r: Rect2 = DOLL[part]
		r.position += o
		var st: Dictionary = part_state(unit.injuries, part)
		var t: String = str(st["type"])
		if t == "":
			draw_rect(r, CqbHudStyle.CRT_DIM)
			continue
		var col: Color = CqbHudStyle.RED if t == "bleed" else CqbHudStyle.AMBER
		draw_rect(r, col)
		if t == "bleed":
			# drip: two ink pixels under the part, plus an ink stripe inside
			draw_rect(Rect2(r.position + Vector2(1, r.size.y), Vector2(1, 2)), col)
			draw_rect(Rect2(r.position + Vector2(r.size.x * 0.5, 1), Vector2(1, r.size.y - 2)), CqbHudStyle.INK)
		else:
			# crack: a 1px ink diagonal
			var n: int = int(minf(r.size.x, r.size.y))
			for i: int in n:
				draw_rect(Rect2(r.position + Vector2(i, i), Vector2.ONE), CqbHudStyle.INK)
		if bool(st["stabilized"]):
			draw_rect(Rect2(r.get_center().floor(), Vector2(2, 2)), CqbHudStyle.TEXT)
