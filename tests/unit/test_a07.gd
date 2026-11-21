extends GutTest
## A-07: enemy character sheets are in the manifest, wired to cqb_enemies, and
## distinguishable from the cool-white trooper. Turgan uses a larger frame.


const ENEMIES: Array[String] = ["station_guard", "syndicate_thug", "bounty_target_c", "turgan_bruiser"]
const SOURCES: Dictionary = {
	"station_guard": [
		"art/source_ai/enemy_station_guard_S.jpg",
		"art/source_ai/enemy_station_guard_E.jpg",
		"art/source_ai/enemy_station_guard_N.jpg",
	],
	"syndicate_thug": [
		"art/source_ai/enemy_syndicate_thug_S.jpg",
		"art/source_ai/enemy_syndicate_thug_E.jpg",
		"art/source_ai/enemy_syndicate_thug_N.jpg",
	],
	"bounty_target_c": [
		"art/source_ai/enemy_bounty_target_S.jpg",
		"art/source_ai/enemy_bounty_target_E.jpg",
		"art/source_ai/enemy_bounty_target_N.jpg",
	],
	"turgan_bruiser": [
		"art/source_ai/turgan_option_A.jpg",
		"art/source_ai/turgan_option_B.jpg",
		"art/source_ai/turgan_option_C.jpg",
	],
}


func _sheet(id: String) -> Image:
	var tex: Texture2D = load("res://art/units/%s.png" % id) as Texture2D
	assert_not_null(tex, "%s sheet missing" % id)
	return tex.get_image()


func test_manifest_lists_four_enemy_sheets() -> void:
	CharacterSprite.load_sheets()
	for id: String in ENEMIES:
		assert_true(CharacterSprite.has_sheet(id), id)
		var meta: Dictionary = CharacterSprite.sheet_meta(id)
		assert_eq(str(meta["kind"]), "enemy")
		assert_eq(int(meta["animations"]["walk"]["frames"]), 6)
		assert_eq(int(meta["animations"]["idle"]["frames"]), 1)
		var srcs: Array = meta["sources"]
		for need: String in SOURCES[id]:
			assert_true(srcs.has(need), "%s missing source %s" % [id, need])
			assert_true(FileAccess.file_exists("res://" + need), need)


func test_frame_sizes() -> void:
	CharacterSprite.load_sheets()
	for id: String in ["station_guard", "syndicate_thug", "bounty_target_c"]:
		var m: Dictionary = CharacterSprite.sheet_meta(id)
		assert_eq(int(m["frame_w"]), 48, id)
		assert_eq(int(m["frame_h"]), 40, id)
	var t: Dictionary = CharacterSprite.sheet_meta("turgan_bruiser")
	assert_eq(int(t["frame_w"]), 56)
	assert_eq(int(t["frame_h"]), 48)
	# Turgan figure is taller than the 38px human (21% -> 46px plus 1px foot gap in 48).
	var img: Image = _sheet("turgan_bruiser")
	assert_gte(_opaque_h(img, 0, 0, 56, 48), 42, "turgan S idle should be clearly taller than a human")
	var human: int = _opaque_h(_sheet("station_guard"), 0, 0, 48, 40)
	assert_gte(_opaque_h(img, 0, 0, 56, 48), human + 6)


func test_walk_differs_from_idle() -> void:
	for id: String in ENEMIES:
		var meta: Dictionary = CharacterSprite.sheet_meta(id)
		var fw: int = int(meta["frame_w"])
		var fh: int = int(meta["frame_h"])
		var img: Image = _sheet(id)
		var moved: int = 0
		for row: int in range(1, 7):
			if _pixel_diff(img, 0, 0, 0, row * fh, fw, fh) > 8:
				moved += 1
		assert_gte(moved, 3, "%s walk barely differs from idle" % id)


func test_west_is_a_mirror_of_east() -> void:
	for id: String in ENEMIES:
		var meta: Dictionary = CharacterSprite.sheet_meta(id)
		var fw: int = int(meta["frame_w"])
		var fh: int = int(meta["frame_h"])
		var img: Image = _sheet(id)
		# Col 2 = E, col 6 = W, idle row.
		var diff: int = 0
		var opaque: int = 0
		for y: int in fh:
			for x: int in fw:
				var a: Color = img.get_pixel(2 * fw + x, y)
				var b: Color = img.get_pixel(6 * fw + (fw - 1 - x), y)
				if a.a > 0.5 or b.a > 0.5:
					opaque += 1
				if a != b:
					diff += 1
		assert_gt(opaque, 20, id)
		assert_lte(diff, 24, "%s W idle should be E mirrored (diff %d)" % [id, diff])


func test_enemies_are_darker_and_have_no_red_band() -> void:
	var soldier: Image = load("res://art/units/soldier.png").get_image()
	var s_lum: float = _mean_lum(soldier, 0, 0, 48, 40)
	for id: String in ENEMIES:
		var meta: Dictionary = CharacterSprite.sheet_meta(id)
		var fw: int = int(meta["frame_w"])
		var fh: int = int(meta["frame_h"])
		var img: Image = _sheet(id)
		var lum: float = _mean_lum(img, 0, 0, fw, fh)
		assert_lt(lum, s_lum - 0.02, "%s should read darker than the trooper (%.3f vs %.3f)" % [id, lum, s_lum])
		assert_lte(_red_band_pixels(img, fw, fh), 4, "%s has trooper-red band pixels" % id)


func test_sheet_ids_match_enemy_defs() -> void:
	var reg: DataRegistry = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	for id: String in ENEMIES:
		var def: Dictionary = reg.cqb_enemy(id)
		assert_eq(str(def.get("sheet", "")), id)
		assert_eq(CharacterSprite.sheet_id_for_enemy(id), id)
	assert_eq(CharacterSprite.sheet_id_for_enemy("no_such_enemy"), "soldier")


func test_a07_scene_places_the_four_enemies() -> void:
	var scene: Node = load("res://game/scenes/art/a07.tscn").instantiate()
	add_child_autoqfree(scene)
	# _ready builds the diorama.
	var found: Dictionary = {}
	_collect_sheets(scene, found)
	for id: String in ENEMIES:
		assert_true(found.has(id), "a07 is missing a %s sprite" % id)
	assert_true(found.has("soldier"), "a07 should still show troopers")


func test_a04_hostiles_use_enemy_sheets() -> void:
	var scene: Node = load("res://game/scenes/art/a04.tscn").instantiate()
	add_child_autoqfree(scene)
	assert_eq((scene._firers[1] as CharacterSprite).sheet_id, "station_guard")
	assert_eq((scene._walker as CharacterSprite).sheet_id, "bounty_target_c")


func _collect_sheets(n: Node, found: Dictionary) -> void:
	if n is CharacterSprite:
		found[(n as CharacterSprite).sheet_id] = true
	for c: Node in n.get_children():
		_collect_sheets(c, found)


func _opaque_h(img: Image, x0: int, y0: int, w: int, h: int) -> int:
	var y_min: int = h
	var y_max: int = -1
	for y: int in h:
		for x: int in w:
			if img.get_pixel(x0 + x, y0 + y).a > 0.5:
				y_min = mini(y_min, y)
				y_max = maxi(y_max, y)
	return 0 if y_max < y_min else y_max - y_min + 1


func _pixel_diff(img: Image, ax: int, ay: int, bx: int, by: int, w: int, h: int) -> int:
	var diff: int = 0
	for y: int in h:
		for x: int in w:
			if img.get_pixel(ax + x, ay + y) != img.get_pixel(bx + x, by + y):
				diff += 1
	return diff


func _mean_lum(img: Image, x0: int, y0: int, w: int, h: int) -> float:
	var s: float = 0.0
	var n: int = 0
	for y: int in h:
		for x: int in w:
			var c: Color = img.get_pixel(x0 + x, y0 + y)
			if c.a > 0.5:
				s += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				n += 1
	return 0.0 if n == 0 else s / float(n)


func _red_band_pixels(img: Image, w: int, h: int) -> int:
	# Trooper band: saturated red around (218, 40, 32) = (0.855, 0.157, 0.125).
	var n: int = 0
	for y: int in h:
		for x: int in w:
			var c: Color = img.get_pixel(x, y)
			if c.a <= 0.5:
				continue
			if c.r > 0.70 and c.r > c.g * 1.8 and c.r > c.b * 1.8 and c.g < 0.35:
				n += 1
	return n
