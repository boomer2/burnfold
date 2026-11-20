extends GutTest
## Art-03b: EVA trooper sheet + warship tileset.

const FW: int = 48
const FH: int = 40


func _sheet() -> Image:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex, "soldier sheet missing")
	return tex.get_image()


func _frame_diff(img: Image, col_a: int, row_a: int, col_b: int, row_b: int) -> int:
	var diff: int = 0
	for y: int in FH:
		for x: int in FW:
			if img.get_pixel(col_a * FW + x, row_a * FH + y) != img.get_pixel(col_b * FW + x, row_b * FH + y):
				diff += 1
	return diff


func _upper_mean_x(img: Image, col: int, row: int) -> float:
	var sx: float = 0.0
	var n: int = 0
	for y: int in FH / 2:
		for x: int in FW:
			if img.get_pixel(col * FW + x, row * FH + y).a > 0.5:
				sx += float(x)
				n += 1
	return sx / maxf(1.0, float(n))


func test_a03b_manifest_names_eva_design() -> void:
	var file: FileAccess = FileAccess.open("res://art/units/manifest.json", FileAccess.READ)
	assert_not_null(file)
	var text: String = file.get_as_text()
	assert_true(text.contains("eva_assault_trooper"), "soldier design should be the EVA trooper")
	assert_true(text.contains("distress_lamp"))


func test_a03b_downed_rows_differ_per_direction() -> void:
	var img: Image = _sheet()
	# Row 21 downed0. S(0) / E(2) / N(4) must each be their own pose.
	assert_gt(_frame_diff(img, 0, 21, 2, 21), 40, "S and E downed are copies")
	assert_gt(_frame_diff(img, 2, 21, 4, 21), 40, "E and N downed are copies")


func test_a03b_downed_has_red_distress_lamp() -> void:
	var img: Image = _sheet()
	for col: int in 8:
		var red: int = 0
		for y: int in FH:
			for x: int in FW:
				var c: Color = img.get_pixel(col * FW + x, 21 * FH + y)
				if c.a > 0.5 and c.r > 0.9 and c.g < 0.3 and c.b < 0.3:
					red += 1
		assert_gt(red, 0, "downed col %d has no lit distress lamp" % col)


func test_a03b_fire_recoil_kicks_back() -> void:
	var img: Image = _sheet()
	# E faces +x: fire0 (row 8) upper body sits further left than aim (row 7).
	var aim_x: float = _upper_mean_x(img, 2, 7)
	var fire_x: float = _upper_mean_x(img, 2, 8)
	assert_lt(fire_x, aim_x - 1.0, "E fire0 should kick back at least 1px")


func test_a03b_console_crt_sheet_exists() -> void:
	StackSprite.load_sheets()
	assert_true(StackSprite.sheet_ids().has("console_crt"))


func test_a03b_wall_squash_reaches_scene() -> void:
	var meta: Dictionary = StackSprite.sheet_meta("wall_straight")
	assert_true(meta.has("squash"), "sheet_meta must expose squash")
	assert_almost_eq(float(meta["squash"]), 0.85, 0.001)


func test_a03b_wall_straight_has_no_end_posts() -> void:
	# A continuous wall run: the outer columns of the top slice must match the middle cap.
	var meta: Dictionary = StackSprite.sheet_meta("wall_straight")
	var img: Image = (meta["texture"] as Texture2D).get_image()
	var sw: int = int(meta["slice_w"])
	var top: int = int(meta["slices"]) - 1
	var mid_y: int = int(meta["slice_h"]) / 2
	var left: Color = img.get_pixel(top * sw + 0, mid_y)
	var mid: Color = img.get_pixel(top * sw + 1, mid_y)
	var right: Color = img.get_pixel(top * sw + sw - 1, mid_y)
	assert_true(left.a > 0.5 and right.a > 0.5, "cap should reach both ends")
	# A-02 had bright ivory posts at both ends; the A-03b cap only carries a dark seam groove.
	assert_lt(left.get_luminance(), mid.get_luminance() + 0.05, "end post on wall_straight (left)")
	assert_lt(right.get_luminance(), mid.get_luminance() + 0.05, "end post on wall_straight (right)")


func test_a03b_scene_has_distress_and_crt() -> void:
	var packed: PackedScene = load("res://game/scenes/art/a03.tscn")
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_not_null(scene._distress)
	assert_not_null(scene._walker)
	var crt: int = 0
	for n: Node in scene.find_children("*", "StackSprite", true, false):
		if (n as StackSprite).sheet_id == "console_crt":
			crt += 1
	assert_gte(crt, 1)
