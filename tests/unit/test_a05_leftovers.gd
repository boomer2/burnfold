extends GutTest
## A-05 leftovers from Art-03f: the chest stays on the idle centre in every walk frame (S recoil
## drifted 1px), and swapped-leg frames have no knee seam gaps left.

const FW: int = 48
const FH: int = 40
const HIP: float = 0.58


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _opaque(img: Image, col: int, row: int, x: int, y: int) -> bool:
	if x < 0 or x >= FW or y < 0 or y >= FH:
		return false
	return img.get_pixel(col * FW + x, row * FH + y).a > 0.5


func _y_extent(img: Image, col: int, row: int) -> Vector2i:
	var y0: int = FH
	var y1: int = -1
	for y in FH:
		for x in FW:
			if _opaque(img, col, row, x, y):
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return Vector2i(y0, y1)


## Same chest-centre rule as tools/gen_eva_sprites.py torso_metrics (mid band of the upper 58%).
func _chest_cx(img: Image, col: int, row: int) -> float:
	var e: Vector2i = _y_extent(img, col, row)
	var hip: int = e.x + int(float(e.y - e.x + 1) * HIP)
	var h_reg: int = maxi(1, hip - e.x)
	var mid0: int = e.x + int(float(h_reg) * 0.35)
	var mid1: int = maxi(mid0 + 1, e.x + int(float(h_reg) * 0.85))
	var minx: int = FW
	var maxx: int = -1
	for y in range(mid0, mid1):
		for x in FW:
			if _opaque(img, col, row, x, y):
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
	return 0.5 * float(minx + maxx)


func _knee_orphans(img: Image, col: int, row: int) -> int:
	var e: Vector2i = _y_extent(img, col, row)
	var cut: int = e.x + int(float(e.y - e.x + 1) * 0.68)
	var n: int = 0
	for y in range(maxi(1, cut - 2), mini(FH, cut + 3)):
		for x in range(1, FW - 1):
			if _opaque(img, col, row, x, y) and not (_opaque(img, col, row, x - 1, y - 1) or _opaque(img, col, row, x, y - 1) or _opaque(img, col, row, x + 1, y - 1)):
				n += 1
	return n


func test_chest_centre_is_locked_in_every_walk_frame() -> void:
	var img: Image = _sheet()
	for col: int in 8:
		var idle: float = _chest_cx(img, col, 0)
		for row: int in range(1, 7):
			assert_almost_eq(_chest_cx(img, col, row), idle, 0.01, "col %d walk row %d chest cx" % [col, row])


func test_knee_seams_are_stitched() -> void:
	var img: Image = _sheet()
	var total: int = 0
	for col: int in 8:
		for row: int in range(1, 7):
			var n: int = _knee_orphans(img, col, row)
			assert_lte(n, 3, "col %d walk row %d has %d orphan knee pixels" % [col, row, n])
			total += n
	# Before the stitch the 48 walk frames had 88 orphan pixels at the knee cut (Python count, alpha>0: 18 now; GUT counts alpha>0.5: 23).
	assert_lte(total, 25, "orphan knee pixels over all walk frames")
