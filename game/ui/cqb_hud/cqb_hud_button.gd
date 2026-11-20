class_name CqbHudButton
extends Control
## A-04b screen button (End turn, Next unit): gunmetal plate with a hotkey / pad glyph on the
## left. States carry a shape as well as a colour: hover = cyan frame, pressed = 1px inset,
## disabled = hatching. Hit-testing is done by the scene (hover_at / click_at) so mouse and
## gamepad share one code path; the button only draws and emits.

signal pressed

var label_key: String = ""
var glyph: String = ""          # e.g. "Space", "E"
var pad_glyph: String = ""      # e.g. "RB", "Back"
var accent: Color = CqbHudStyle.CYAN
var hovered: bool = false
var down: bool = false
var enabled: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(key: String, key_glyph: String, pad: String, col: Color, sz: Vector2) -> void:
	label_key = key
	glyph = key_glyph
	pad_glyph = pad
	accent = col
	size = sz
	custom_minimum_size = sz
	queue_redraw()


func set_hover(on: bool) -> void:
	if on != hovered:
		hovered = on
		queue_redraw()


func press() -> bool:
	if not enabled:
		return false
	pressed.emit()
	return true


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	CqbHudStyle.draw_panel(self, r, false)
	var inset: float = 1.0 if down else 0.0
	if not enabled:
		var k: float = 0.0
		while k < size.x + size.y:
			draw_line(Vector2(k, 0), Vector2(k - size.y, size.y), CqbHudStyle.PANEL_EDGE_LO, 1.0)
			k += 4.0
	if hovered and enabled:
		draw_rect(Rect2(1, 1, size.x - 2, size.y - 2), accent, false)
	# glyph chip
	var g: String = pad_glyph if pad_glyph != "" else glyph
	var gw: float = CqbHudStyle.text_width(self, g) + 6.0
	var ty: float = floorf((size.y - 13.0) * 0.5) + inset
	draw_rect(Rect2(4, ty + 1, gw, 12), CqbHudStyle.EMPTY)
	draw_rect(Rect2(4, ty + 1, gw, 12), CqbHudStyle.HAZARD if enabled else CqbHudStyle.TEXT_DIM, false)
	CqbHudStyle.text(self, Vector2(7, ty), g, CqbHudStyle.HAZARD if enabled else CqbHudStyle.TEXT_DIM)
	var col: Color = accent if (hovered and enabled) else (CqbHudStyle.TEXT if enabled else CqbHudStyle.TEXT_DIM)
	CqbHudStyle.text(self, Vector2(8 + gw, ty), tr(label_key), col)
