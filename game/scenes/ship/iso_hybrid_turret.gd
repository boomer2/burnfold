class_name IsoHybridTurret
extends RefCounted
## ISO-9b hybrid PDC turret: the voxel body from IsoVoxelPainter (8 yaw frames from one model)
## with the three barrels drawn on top as hand-placed 1px pixel lines, one table row per
## direction. Barrel roots come from projecting the body's mount point with the voxel camera,
## so lines and body share pixels. No anti-aliasing: every barrel pixel is a palette colour.
##
## Not wired into the ship board (preview and tests only, like ISO-9).

const DIRS: int = 8
const INK: Color = Color8(14, 16, 22)
## Mount point (body space, model units): barrels leave the breech block at x = MOUNT_X and the
## visible tube ends at TIP_X, at the height of the voxel cluster centre (ISO-9 rule 5 cluster).
const MOUNT_X: float = 6.0
const TIP_X: float = 21.0
const MOUNT_Z: float = 6.0
## Pixels at the muzzle end drawn in the dark muzzle colour.
const MUZZLE_PX: int = 1
const BARRELS: int = 3

## Per direction (0 = +x, 45 degree steps toward +y): screen step of the line (2:1 stairs for
## the iso diagonals, straight for the four screen axes), the pixel offset between barrels, an
## optional 1px shade line under each tube (diagonals only: the 3px pitch leaves room for it and
## the stairs read thin without it) and hand-tuned extra length (the back view loses the first
## pixels of the tube behind the head, so it gets two more to match the painted back view).
## Straight runs sit 2px apart (one ink pixel between tubes). 2:1 stairs need 3px: at 2px the
## stairs of neighbouring tubes touch corner to corner and read as a checkerboard.
const TABLE: Array[Dictionary] = [
	{"step": Vector2i(2, 1), "across": Vector2i(0, 3), "shade": Vector2i(0, 1), "extra": 0},
	{"step": Vector2i(0, 1), "across": Vector2i(2, 0), "shade": Vector2i.ZERO, "extra": 0},
	{"step": Vector2i(-2, 1), "across": Vector2i(0, 3), "shade": Vector2i(0, 1), "extra": 0},
	{"step": Vector2i(-1, 0), "across": Vector2i(0, 2), "shade": Vector2i.ZERO, "extra": 0},
	{"step": Vector2i(-2, -1), "across": Vector2i(0, 3), "shade": Vector2i(0, 1), "extra": 0},
	{"step": Vector2i(0, -1), "across": Vector2i(2, 0), "shade": Vector2i.ZERO, "extra": 2},
	{"step": Vector2i(2, -1), "across": Vector2i(0, 3), "shade": Vector2i(0, 1), "extra": 0},
	{"step": Vector2i(1, 0), "across": Vector2i(0, 2), "shade": Vector2i.ZERO, "extra": 0},
]

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Barrels point away from the viewer (tip above the root on screen): body drawn over them.
static func barrels_behind(d: int) -> bool:
	return (TABLE[posmod(d, DIRS)]["step"] as Vector2i).y < 0


## Pixel of the barrel root (middle tube), relative to the body render's top-left corner.
static func mount_pixel(d: int, tw: int, is_enemy: bool = false) -> Vector2i:
	var body: Dictionary = IsoVoxelPainter.turret_body_image(d, tw, is_enemy)
	var an: Vector2 = body["anchor_f"]
	var s: Vector2 = an + IsoVoxelPainter.project(Vector3(MOUNT_X, 0.0, MOUNT_Z), d, tw)
	return Vector2i(floori(s.x), floori(s.y))


## Visible tube length in pixels along the line's major axis, from the projected mount and tip.
static func barrel_len(d: int, tw: int) -> int:
	var a: Vector2 = IsoVoxelPainter.project(Vector3(MOUNT_X, 0.0, MOUNT_Z), d, tw)
	var b: Vector2 = IsoVoxelPainter.project(Vector3(TIP_X, 0.0, MOUNT_Z), d, tw)
	var dv: Vector2 = b - a
	return maxi(3, roundi(maxf(absf(dv.x), absf(dv.y))))


## The three barrel lines for direction `d`, as pixel lists (root first), relative to the body
## render's top-left corner.
static func barrel_lines(d: int, tw: int, is_enemy: bool = false) -> Array[PackedVector2Array]:
	var row: Dictionary = TABLE[posmod(d, DIRS)]
	var step: Vector2i = row["step"]
	var across: Vector2i = row["across"]
	var m: Vector2i = mount_pixel(d, tw, is_enemy)
	var n: int = barrel_len(d, tw) + int(row["extra"])
	var out: Array[PackedVector2Array] = []
	for b: int in BARRELS:
		var off: Vector2i = across * (b - (BARRELS - 1) / 2)
		var line: PackedVector2Array = PackedVector2Array()
		for i: int in n:
			line.append(Vector2(m + off + _stair(step, i)))
		out.append(line)
	return out


## The 1px shade line under each tube (same length as the tube), or empty for straight runs.
static func shade_lines(d: int, tw: int, is_enemy: bool = false) -> Array[PackedVector2Array]:
	var sh: Vector2i = TABLE[posmod(d, DIRS)]["shade"]
	var out: Array[PackedVector2Array] = []
	if sh == Vector2i.ZERO:
		return out
	for line: PackedVector2Array in barrel_lines(d, tw, is_enemy):
		var l2: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in line:
			l2.append(p + Vector2(sh))
		out.append(l2)
	return out


## Hybrid frame: {"image", "anchor"} like IsoShipPainter.turret_image (anchor = deck centre).
static func turret_image(d: int, tw: int, is_enemy: bool) -> Dictionary:
	var key: String = "%d|%d|%s" % [posmod(d, DIRS), tw, is_enemy]
	if _cache.has(key):
		return _cache[key]
	var body: Dictionary = IsoVoxelPainter.turret_body_image(d, tw, is_enemy)
	var bimg: Image = body["image"]
	var pal: Dictionary = IsoVoxelPainter.PAL_ENEMY if is_enemy else IsoVoxelPainter.PAL_PLAYER
	var lines: Array[PackedVector2Array] = barrel_lines(d, tw, is_enemy)
	# Barrel pixels and their colours, then a one-pixel ink ring around them.
	var px: Dictionary = {}
	for sl: PackedVector2Array in shade_lines(d, tw, is_enemy):
		for i2: int in sl.size():
			px[Vector2i(sl[i2])] = pal["steel_lo"]
	for line: PackedVector2Array in lines:
		for i: int in line.size():
			var c: Color = pal["steel"] if i >= line.size() - MUZZLE_PX else pal["steel_hi"]
			px[Vector2i(line[i])] = c
	var ring: Dictionary = {}
	for kv: Variant in px.keys():
		var p: Vector2i = kv
		for nb: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not px.has(p + nb):
				ring[p + nb] = true
	# Canvas = body rect grown to hold the barrels and ring.
	var lo: Vector2i = Vector2i.ZERO
	var hi: Vector2i = bimg.get_size()
	for kv2: Variant in ring.keys():
		var q: Vector2i = kv2
		lo = Vector2i(mini(lo.x, q.x), mini(lo.y, q.y))
		hi = Vector2i(maxi(hi.x, q.x + 1), maxi(hi.y, q.y + 1))
	var shift: Vector2i = -lo
	var img: Image = Image.create(hi.x - lo.x, hi.y - lo.y, false, Image.FORMAT_RGBA8)
	var behind: bool = barrels_behind(d)
	if behind:
		_put_barrels(img, px, ring, shift)
		# Opaque body pixels (outline included) cover the roots; the soft shadow does not.
		for y: int in bimg.get_height():
			for x: int in bimg.get_width():
				var c2: Color = bimg.get_pixel(x, y)
				if c2.a > 0.5:
					img.set_pixel(x + shift.x, y + shift.y, c2)
				elif c2.a > 0.0 and img.get_pixel(x + shift.x, y + shift.y).a == 0.0:
					img.set_pixel(x + shift.x, y + shift.y, c2)
	else:
		img.blit_rect(bimg, Rect2i(Vector2i.ZERO, bimg.get_size()), shift)
		_put_barrels(img, px, ring, shift)
	var an: Vector2i = body["anchor"]
	var out: Dictionary = {"image": img, "anchor": an + shift}
	_cache[key] = out
	return out


static func turret_sheet(tw: int, is_enemy: bool) -> Image:
	var imgs: Array[Image] = []
	var cw: int = 0
	var ch: int = 0
	for d: int in DIRS:
		var im: Image = turret_image(d, tw, is_enemy)["image"]
		imgs.append(im)
		cw = maxi(cw, im.get_width())
		ch = maxi(ch, im.get_height())
	var sheet: Image = Image.create(cw * 4, ch * 2, false, Image.FORMAT_RGBA8)
	for i: int in imgs.size():
		var im2: Image = imgs[i]
		var cell: Vector2i = Vector2i((i % 4) * cw, (i / 4) * ch)
		sheet.blit_rect(im2, Rect2i(Vector2i.ZERO, im2.get_size()), cell + Vector2i((cw - im2.get_width()) / 2, (ch - im2.get_height()) / 2))
	return sheet


## i-th pixel of a crisp line: 2:1 stairs (two pixels per row) or a straight run.
static func _stair(step: Vector2i, i: int) -> Vector2i:
	if absi(step.x) == 2:
		return Vector2i(signi(step.x) * i, signi(step.y) * (i / 2))
	return step * i


static func _put_barrels(img: Image, px: Dictionary, ring: Dictionary, shift: Vector2i) -> void:
	for kv: Variant in ring.keys():
		var q: Vector2i = kv
		img.set_pixelv(q + shift, INK)
	for kv2: Variant in px.keys():
		var p: Vector2i = kv2
		img.set_pixelv(p + shift, px[p])
