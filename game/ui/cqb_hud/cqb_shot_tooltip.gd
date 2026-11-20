class_name CqbShotTooltip
extends Control
## A-04 shot preview next to the attack cursor: big hit %, AP cost, and the modifier lines
## the sim reports (CqbBattle.shot_preview: {"pct", "parts": [[label_key, value], ...]}).
## Zero-value parts are skipped. Positive modifiers CRT green with "+",
## negative amber with "-" so the sign, not only the colour, carries the meaning.

var pct: int = 0
var ap: int = 0
var lines: Array[Dictionary] = []   # {label_key, value}
var capture_warning: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_preview(shot: Dictionary, ap_cost: int, warn: bool = false) -> void:
	pct = int(shot.get("pct", 0))
	ap = ap_cost
	lines.clear()
	for part: Variant in shot.get("parts", []):
		var row: Array = part as Array
		if row.size() >= 2 and int(row[1]) != 0:
			lines.append({"label_key": str(row[0]), "value": int(row[1])})
	capture_warning = warn
	size = Vector2(124, 32 + 13 * lines.size() + (14 if warn else 0))
	queue_redraw()


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size), false)
	var col: Color = CqbHudStyle.CRT if pct >= 60 else (CqbHudStyle.AMBER if pct >= 30 else CqbHudStyle.RED)
	CqbHudStyle.text(self, Vector2(6, 4), Localization.format(tr("CQB_HIT_PCT"), {"pct": pct}), col)
	CqbHudStyle.text(self, Vector2(6, 4), Localization.format(tr("CQB_HUD_AP_COST"), {"ap": ap}), CqbHudStyle.TEXT_DIM, size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(6, 19, size.x - 12, 1), CqbHudStyle.PANEL_EDGE)
	var y: float = 22.0
	for ln: Dictionary in lines:
		var v: int = int(ln["value"])
		CqbHudStyle.text(self, Vector2(6, y), tr(str(ln["label_key"])), CqbHudStyle.TEXT_DIM)
		var s: String = ("+%d" % v) if v >= 0 else ("%d" % v)
		CqbHudStyle.text(self, Vector2(6, y), s, CqbHudStyle.CRT if v >= 0 else CqbHudStyle.AMBER, size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 13.0
	if capture_warning:
		draw_rect(Rect2(4, y + 1, size.x - 8, 12), CqbHudStyle.HAZARD.darkened(0.6))
		CqbHudStyle.text(self, Vector2(6, y), tr("CQB_HUD_CAPTURE_RISK"), CqbHudStyle.HAZARD)
