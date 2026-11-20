class_name CqbActionWheel
extends Control
## A-04b gamepad action wheel. Opens around the selected trooper (Y / Tab); the left stick or
## d-pad points at a segment, A confirms, B closes. One segment per action-bar item, first at
## the top, clockwise, so the wheel and the bar share an order (and hotkeys 1-5).
## Selected = cyan wedge + cyan label frame; disabled = hatched wedge + dim label (shape, not
## only colour). The centre shows the selected action's AP cost; the hint line sits below.

const R_OUT: float = 46.0
const R_IN: float = 16.0
const LABEL_R: float = 66.0
const DEADZONE: float = 0.45
const BOTTOM_HUD: float = 100.0

var items: Array[Dictionary] = []
var selected: int = 0
var center: Vector2 = Vector2(320, 180)
var is_open: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(list: Array[Dictionary], at: Vector2, screen: Vector2 = Vector2(640, 360)) -> void:
	items = list
	selected = clampi(selected, 0, maxi(0, items.size() - 1))
	# Keep the wheel, labels and hint on screen and above the bottom HUD row (unit panel /
	# action bar, ~100 px): labels reach LABEL_R + ~50 px sideways, the hint LABEL_R + 26 down.
	center = Vector2(clampf(at.x, 120.0, screen.x - 150.0), clampf(at.y, 96.0, screen.y - BOTTOM_HUD - LABEL_R - 28.0)).floor()
	is_open = true
	visible = true
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false


func seg_angle(i: int) -> float:
	return -PI * 0.5 + TAU * float(i) / float(maxi(1, items.size()))


## Stick / d-pad direction -> segment index (or the current one inside the deadzone).
func pick_dir(v: Vector2) -> int:
	if v.length() < DEADZONE or items.is_empty():
		return selected
	var a: float = fposmod(v.angle() + PI * 0.5 + PI / float(items.size()), TAU)
	selected = int(floor(a / (TAU / float(items.size())))) % items.size()
	queue_redraw()
	return selected


## Screen point -> segment index, -1 outside the ring (for mouse hover on an open wheel).
func seg_at(p: Vector2) -> int:
	var d: Vector2 = p - center
	if d.length() < R_IN or d.length() > LABEL_R + 30.0 or items.is_empty():
		return -1
	var a: float = fposmod(d.angle() + PI * 0.5 + PI / float(items.size()), TAU)
	return int(floor(a / (TAU / float(items.size())))) % items.size()


func selected_item() -> Dictionary:
	return items[selected] if selected < items.size() else {}


func _draw() -> void:
	if not is_open or items.is_empty():
		return
	# dim the field behind the wheel
	draw_circle(center, LABEL_R + 26.0, Color(0, 0, 0, 0.45))
	var n: int = items.size()
	var half: float = PI / float(n)
	for i: int in n:
		var a0: float = seg_angle(i) - half + 0.05
		var a1: float = seg_angle(i) + half - 0.05
		var pts: PackedVector2Array = PackedVector2Array()
		for k: int in 9:
			var a: float = lerpf(a0, a1, float(k) / 8.0)
			pts.append(center + Vector2(cos(a), sin(a)) * R_OUT)
		for k: int in range(8, -1, -1):
			var a: float = lerpf(a0, a1, float(k) / 8.0)
			pts.append(center + Vector2(cos(a), sin(a)) * R_IN)
		var en: bool = bool(items[i].get("enabled", true))
		var fill: Color = CqbHudStyle.PANEL
		if i == selected:
			fill = Color(CqbHudStyle.CYAN, 0.55) if en else Color(CqbHudStyle.RED, 0.35)
		draw_colored_polygon(pts, fill)
		draw_polyline(pts + PackedVector2Array([pts[0]]), CqbHudStyle.CYAN if i == selected else CqbHudStyle.PANEL_EDGE, 1.0)
		if not en:
			# hatching across the wedge
			var mid: Vector2 = center + Vector2(cos(seg_angle(i)), sin(seg_angle(i))) * (R_IN + R_OUT) * 0.5
			for k: int in range(-3, 4):
				var o: Vector2 = Vector2(float(k) * 4.0, 0)
				draw_line(mid + o + Vector2(-5, 5), mid + o + Vector2(5, -5), CqbHudStyle.PANEL_EDGE, 1.0)
		# AP pips on the wedge
		var ap: int = int(items[i].get("ap", 0))
		var pc: Vector2 = center + Vector2(cos(seg_angle(i)), sin(seg_angle(i))) * (R_IN + R_OUT) * 0.5
		var px: float = pc.x - float(ap) * 3.5 + 1.0
		for p: int in ap:
			var r: Rect2 = Rect2(px + float(p) * 7.0, pc.y - 2.0, 5, 5)
			if en:
				draw_rect(r, CqbHudStyle.CRT)
			else:
				draw_rect(r, CqbHudStyle.TEXT_DIM, false)
		# label box outside the ring
		var lab: String = tr(str(items[i]["label_key"]))
		var tw: float = CqbHudStyle.text_width(self, lab) + 18.0
		var lp: Vector2 = center + Vector2(cos(seg_angle(i)), sin(seg_angle(i))) * LABEL_R
		var box: Rect2 = Rect2((lp - Vector2(tw * 0.5, 7)).floor(), Vector2(tw, 14))
		draw_rect(box, CqbHudStyle.PANEL)
		draw_rect(box, CqbHudStyle.CYAN if i == selected else CqbHudStyle.PANEL_EDGE_LO, false)
		var hk: String = str(items[i].get("hotkey", ""))
		CqbHudStyle.text(self, box.position + Vector2(3, 1), hk, CqbHudStyle.HAZARD if en else CqbHudStyle.TEXT_DIM)
		CqbHudStyle.text(self, box.position + Vector2(12, 1), lab,
				(CqbHudStyle.CYAN if i == selected else CqbHudStyle.TEXT) if en else CqbHudStyle.TEXT_DIM)
	# centre: selected AP cost
	draw_circle(center, R_IN - 2.0, CqbHudStyle.INK)
	var it: Dictionary = selected_item()
	var s: String = Localization.format(tr("CQB_HUD_AP_COST"), {"ap": int(it.get("ap", 0))})
	CqbHudStyle.text(self, center + Vector2(-CqbHudStyle.text_width(self, s) * 0.5, -7).floor(), s,
			CqbHudStyle.CRT if bool(it.get("enabled", true)) else CqbHudStyle.TEXT_DIM)
	# hint
	var hint: String = tr("CQB_HUD_WHEEL_HINT")
	var hw: float = CqbHudStyle.text_width(self, hint) + 10.0
	var hb: Rect2 = Rect2((center + Vector2(-hw * 0.5, LABEL_R + 12.0)).floor(), Vector2(hw, 14))
	draw_rect(hb, CqbHudStyle.PANEL)
	CqbHudStyle.text(self, hb.position + Vector2(5, 1), hint, CqbHudStyle.TEXT_DIM)
