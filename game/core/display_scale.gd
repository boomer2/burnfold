class_name DisplayScale
extends RefCounted
## Integer scaling of the 640x360 game viewport (M0-16). Matches project.godot:
## stretch mode "viewport", aspect "keep", scale_mode "integer".

const BASE: Vector2i = Vector2i(640, 360)


## Largest whole-number scale that fits the window (at least 1).
static func integer_scale(window: Vector2i, base: Vector2i = BASE) -> int:
	return maxi(1, mini(window.x / base.x, window.y / base.y))


## Unused border (letterbox) around the scaled image: (left/right each, top/bottom each).
static func letterbox(window: Vector2i, base: Vector2i = BASE) -> Vector2i:
	var s: int = integer_scale(window, base)
	return Vector2i(maxi(0, (window.x - base.x * s) / 2), maxi(0, (window.y - base.y * s) / 2))
