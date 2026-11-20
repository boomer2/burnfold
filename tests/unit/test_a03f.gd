extends GutTest
## Art-03f: torso-locked walk cycles and painted SE/NE walks.


const FW: int = 48
const FH: int = 40
const HIP: float = 0.58


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _torso(img: Image, col: int, row: int) -> Dictionary:
	var ox: int = col * FW
	var oy: int = row * FH
	var y0: int = FH
	var y1: int = -1
	for y in FH:
		for x in FW:
			if img.get_pixel(ox + x, oy + y).a > 0.5:
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	var out := {"width": 0, "cx": 0.0, "helmet_cx": 0.0, "y0": y0}
	if y1 < 0:
		return out
	var hip: int = y0 + int(float(y1 - y0 + 1) * HIP)
	var h_reg: int = maxi(1, hip - y0)
	var mid0: int = y0 + int(float(h_reg) * 0.35)
	var mid1: int = maxi(mid0 + 1, y0 + int(float(h_reg) * 0.85))
	var minx: int = FW
	var maxx: int = -1
	for y in range(mid0, mid1):
		for x in FW:
			if img.get_pixel(ox + x, oy + y).a > 0.5:
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
	if maxx >= 0:
		out["width"] = maxx - minx + 1
		out["cx"] = 0.5 * float(minx + maxx)
	var hy1: int = maxi(y0 + 1, y0 + int(float(h_reg) * 0.45))
	var hmin: int = FW
	var hmax: int = -1
	for y in range(y0, hy1):
		for x in FW:
			if img.get_pixel(ox + x, oy + y).a > 0.5:
				hmin = mini(hmin, x)
				hmax = maxi(hmax, x)
	if hmax >= 0:
		out["helmet_cx"] = 0.5 * float(hmin + hmax)
	return out


func test_a03f_diag_walk_sources() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/units/manifest.json"))
	var srcs: Array = data["sheets"]["soldier"]["sources"]
	for n: String in ["eva_walkSE_contact", "eva_walkSE_passing", "eva_walkNE_contact", "eva_walkNE_passing"]:
		assert_true(srcs.has("art/source_ai/%s.jpg" % n), "%s missing from sources" % n)
		assert_true(FileAccess.file_exists("res://art/source_ai/%s.jpg" % n), "%s.jpg missing" % n)


func test_a03f_diag_walk_is_a_painted_cycle() -> void:
	var img: Image = _sheet()
	for col: int in [1, 3]:  # SE, NE
		var moved: int = 0
		for row: int in range(1, 7):
			var diff: int = 0
			for y in FH:
				for x in FW:
					if img.get_pixel(col * FW + x, y) != img.get_pixel(col * FW + x, row * FH + y):
						diff += 1
			if diff > 20:
				moved += 1
		assert_gte(moved, 4, "col %d SE/NE walk barely differs from idle" % col)
		var d: int = 0
		for y in range(FH / 2, FH):
			for x in FW:
				if img.get_pixel(col * FW + x, 1 * FH + y) != img.get_pixel(col * FW + x, 4 * FH + y):
					d += 1
		assert_gt(d, 20, "col %d walk contact B should swap the legs" % col)


func test_a03f_torso_lock_across_walk_frames() -> void:
	var img: Image = _sheet()
	# S, SE, E, NE, N, W — the authored facings plus the E mirror.
	for col: int in [0, 1, 2, 3, 4, 6]:
		var idle: Dictionary = _torso(img, col, 0)
		var widths: Array[int] = []
		var hcx: Array[float] = []
		for i in 6:
			var row: int = 1 + i
			var t: Dictionary = _torso(img, col, row)
			widths.append(int(t["width"]))
			hcx.append(float(t["helmet_cx"]))
			if i == 1 or i == 4:
				assert_eq(int(t["y0"]), int(idle["y0"]) + 1,
						"col %d walk%d recoil should bob 1px (y0=%d idle=%d)" % [col, i, t["y0"], idle["y0"]])
			else:
				assert_eq(int(t["y0"]), int(idle["y0"]),
						"col %d walk%d planted y0 should match idle" % [col, i])
		var wlo: int = widths[0]
		var whi: int = widths[0]
		for w in widths:
			wlo = mini(wlo, w)
			whi = maxi(whi, w)
		assert_eq(whi - wlo, 0, "col %d torso width span %d (%s)" % [col, whi - wlo, str(widths)])
		assert_eq(widths[0], int(idle["width"]), "col %d walk width %d != idle %d" % [col, widths[0], idle["width"]])
		var hlo: float = float(hcx[0])
		var hhi: float = float(hcx[0])
		for h in hcx:
			hlo = minf(hlo, float(h))
			hhi = maxf(hhi, float(h))
		assert_lte(hhi - hlo, 0.51, "col %d helmet_cx span %.2f (%s)" % [col, hhi - hlo, str(hcx)])
