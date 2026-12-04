class_name ShipWeaponIcons
extends RefCounted
## SH-UI2: our own 18x12 pixel icons for the weapon cards (railgun, torpedo, EMP torpedo, PDC,
## laser, generic). Code-drawn rects on a transparent canvas; nothing is traced from any game.

const W: int = 18
const H: int = 12

const STEEL: Color = Color8(150, 160, 170)
const STEEL_DK: Color = Color8(70, 78, 90)
const STEEL_LT: Color = Color8(206, 214, 222)
const COIL: Color = Color8(64, 206, 224)
const HOT: Color = Color8(255, 150, 60)
const WARM: Color = Color8(255, 214, 120)
const EMP: Color = Color8(150, 150, 255)
const LASER: Color = Color8(236, 70, 70)
const INK: Color = Color8(9, 11, 15)

static var _cache: Dictionary = {}


## Icon kind for a mounted weapon id / ship system.
static func kind_for(weapon_id: String, system: String) -> String:
	if weapon_id.contains("emp"):
		return "emp"
	if weapon_id.contains("torpedo") or system == "torpedo_bay":
		return "torpedo"
	if weapon_id.contains("rail") or system == "railgun_mount":
		return "railgun"
	if weapon_id.contains("laser"):
		return "laser"
	if system == "pdc":
		return "pdc"
	return "generic"


static func image(kind: String) -> Image:
	if _cache.has(kind):
		return _cache[kind]
	var img: Image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"railgun":
			_railgun(img)
		"torpedo":
			_torpedo(img, false)
		"emp":
			_torpedo(img, true)
		"pdc":
			_pdc(img)
		"laser":
			_laser(img)
		_:
			_generic(img)
	_cache[kind] = img
	return img


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy: int in h:
		for xx: int in w:
			var px: int = x + xx
			var py: int = y + yy
			if px >= 0 and py >= 0 and px < W and py < H:
				img.set_pixel(px, py, c)


## Long barrel with two cyan coil rings and a hot muzzle flash.
static func _railgun(img: Image) -> void:
	_r(img, 0, 6, 4, 4, STEEL_DK)
	_r(img, 1, 5, 3, 1, STEEL)
	_r(img, 4, 6, 11, 2, STEEL)
	_r(img, 4, 5, 11, 1, STEEL_LT)
	_r(img, 4, 8, 11, 1, STEEL_DK)
	for x: int in [6, 10]:
		_r(img, x, 4, 2, 6, COIL)
		_r(img, x, 4, 2, 1, STEEL_LT)
	_r(img, 15, 6, 3, 2, HOT)
	_r(img, 16, 5, 1, 4, WARM)


## Pointed body, nose cone, rear fins and a flame. The EMP variant swaps the nose for a violet
## core with a zig-zag arc above.
static func _torpedo(img: Image, emp: bool) -> void:
	_r(img, 3, 5, 9, 4, STEEL)
	_r(img, 3, 5, 9, 1, STEEL_LT)
	_r(img, 3, 8, 9, 1, STEEL_DK)
	_r(img, 12, 6, 2, 2, STEEL)
	_r(img, 14, 6, 1, 2, WARM if not emp else EMP)
	_r(img, 1, 3, 3, 2, STEEL_DK)
	_r(img, 1, 9, 3, 2, STEEL_DK)
	_r(img, 0, 6, 3, 2, HOT)
	if emp:
		_r(img, 6, 5, 3, 4, EMP)
		for p: Vector2i in [Vector2i(8, 0), Vector2i(9, 1), Vector2i(8, 2), Vector2i(9, 3), Vector2i(11, 1), Vector2i(12, 2), Vector2i(11, 3)]:
			_r(img, p.x, p.y, 1, 1, EMP)
	else:
		_r(img, 7, 5, 1, 4, HOT)


## Round turret with three short barrels and tracer dots.
static func _pdc(img: Image) -> void:
	_r(img, 1, 7, 8, 4, STEEL_DK)
	_r(img, 2, 6, 6, 1, STEEL)
	_r(img, 3, 3, 4, 3, STEEL)
	_r(img, 3, 3, 4, 1, STEEL_LT)
	for y: int in [3, 5, 7]:
		_r(img, 9, y, 5, 1, STEEL)
	for p: Vector2i in [Vector2i(15, 2), Vector2i(16, 5), Vector2i(15, 8), Vector2i(17, 3)]:
		_r(img, p.x, p.y, 1, 1, WARM)


## Emitter box with a red beam.
static func _laser(img: Image) -> void:
	_r(img, 0, 3, 6, 6, STEEL_DK)
	_r(img, 1, 2, 4, 1, STEEL)
	_r(img, 1, 4, 4, 4, STEEL)
	_r(img, 5, 5, 1, 2, LASER)
	_r(img, 6, 5, 12, 2, LASER)
	_r(img, 6, 5, 12, 1, Color8(255, 170, 160))


static func _generic(img: Image) -> void:
	_r(img, 2, 3, 14, 6, STEEL_DK)
	_r(img, 3, 4, 12, 4, STEEL)
	_r(img, 7, 5, 4, 2, COIL)
