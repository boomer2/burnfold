class_name CqbTopBar
extends Control
## A-04 top status strip: turn, whose side acts, ship seconds, alarm level 0-3 (filled
## hazard pips; level 3 adds a red frame), and an End-turn hint on the right.

var turn: int = 1
var player_side: bool = true
var ship_seconds: float = 0.0
var alarm: int = 0
var alarm_max: int = 3


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(t: int, player: bool, secs: float, alarm_level: int) -> void:
	turn = t
	player_side = player
	ship_seconds = secs
	alarm = alarm_level
	queue_redraw()


func _draw() -> void:
	CqbHudStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	var x: float = 22.0
	var t1: String = Localization.format(tr("CQB_TURN"), {"turn": turn})
	CqbHudStyle.text(self, Vector2(x, 2), t1, CqbHudStyle.TEXT)
	x += CqbHudStyle.text_width(self, t1) + 10.0
	var side: String = tr("CQB_SIDE_PLAYER") if player_side else tr("CQB_SIDE_ENEMY")
	# own side: cyan with a chevron; enemy: amber with a diamond
	var sc: Color = CqbHudStyle.CYAN if player_side else CqbHudStyle.AMBER
	if player_side:
		draw_polyline(PackedVector2Array([Vector2(x, 7), Vector2(x + 3, 10), Vector2(x + 6, 7)]), sc, 1.0)
	else:
		draw_polyline(PackedVector2Array([Vector2(x + 3, 5), Vector2(x + 6, 8), Vector2(x + 3, 11), Vector2(x, 8), Vector2(x + 3, 5)]), sc, 1.0)
	x += 10.0
	CqbHudStyle.text(self, Vector2(x, 2), side, sc)
	x += CqbHudStyle.text_width(self, side) + 10.0
	var tm: String = Localization.format(tr("CQB_SHIP_TIME"), {"seconds": int(ship_seconds)})
	CqbHudStyle.text(self, Vector2(x, 2), tm, CqbHudStyle.CRT)
	# alarm on the right
	var lab: String = tr("CQB_HUD_ALARM")
	var ax: float = size.x - 8.0 - float(alarm_max) * 8.0
	CqbHudStyle.text(self, Vector2(ax - CqbHudStyle.text_width(self, lab) - 6.0, 2), lab, CqbHudStyle.TEXT_DIM)
	for i: int in alarm_max:
		var r: Rect2 = Rect2(ax + float(i) * 8.0, 5, 6, 6)
		if i < alarm:
			draw_rect(r, CqbHudStyle.RED if alarm >= alarm_max else CqbHudStyle.HAZARD)
		else:
			draw_rect(r, CqbHudStyle.PANEL_EDGE, false)
	if alarm >= alarm_max:
		draw_rect(Rect2(Vector2.ZERO, size), CqbHudStyle.RED, false)
