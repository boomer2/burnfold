extends GutTest


func test_a02_soldier_sheet_has_distinct_se_and_e() -> void:
	CharacterSprite.load_sheets()
	var meta: Dictionary = CharacterSprite.sheet_meta("soldier")
	assert_eq(int(meta["frame_w"]), 48)
	assert_eq(int(meta["frame_h"]), 40)
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	assert_not_null(tex)
	var img: Image = tex.get_image()
	assert_not_null(img)
	# Idle row: SE is column 1, E is column 2. They must not be the same crop.
	var fw: int = 48
	var fh: int = 40
	var diff: int = 0
	var samples: int = 0
	for y: int in fh:
		for x: int in fw:
			var a: Color = img.get_pixel(fw + x, y)
			var b: Color = img.get_pixel(fw * 2 + x, y)
			samples += 1
			if a != b:
				diff += 1
	assert_gt(samples, 100)
	assert_gt(diff, 80, "SE and E idles should be distinct paintings, not a shared 3/4")


func test_a02_e_walk_differs_from_idle() -> void:
	var tex: Texture2D = load("res://art/units/soldier.png") as Texture2D
	var img: Image = tex.get_image()
	var fw: int = 48
	var fh: int = 40
	# E is column 2. Walk frame 0 is row 1. Idle is row 0.
	var diff: int = 0
	for y: int in fh:
		for x: int in fw:
			if img.get_pixel(fw * 2 + x, y) != img.get_pixel(fw * 2 + x, fh + y):
				diff += 1
	assert_gt(diff, 40, "E walk contact should not be a 1px shift of idle")


func test_wall_straight_reaches_helmet_height() -> void:
	var wall: StackSprite = StackSprite.new()
	add_child_autofree(wall)
	StackSprite.load_sheets()
	var meta: Dictionary = StackSprite.sheet_meta("wall_straight")
	assert_not_null(meta)
	assert_gte(int(meta["slices"]), 40)
	var squash: float = float(meta.get("squash", 0.85))
	wall.setup("wall_straight", true, false, squash)
	# stack_height should be at least a 38px soldier's helmet.
	assert_gte(wall.stack_height(), 37.0)


func test_tall_wall_covers_soldier_helmet() -> void:
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()
	var wall: StackSprite = StackSprite.new()
	var unit: CharacterSprite = CharacterSprite.new()
	add_child_autofree(wall)
	add_child_autofree(unit)
	var squash: float = float(StackSprite.sheet_meta("wall_straight").get("squash", 0.85))
	wall.setup("wall_straight", true, false, squash)
	unit.setup("soldier", false)
	unit.position = Vector2(80, 60)
	wall.position = Vector2(80, 70)
	assert_true(StackSprite.occludes_target(wall, unit.position, unit.visual_rect()))
	# The wall's visual top should reach the helmet (top of the character rect).
	var wr: Rect2 = wall.visual_rect()
	var ur: Rect2 = unit.visual_rect()
	assert_lte(wr.position.y, ur.position.y + 2.0, "wall visual top should reach the helmet")
	# In front of the wall, no fade.
	unit.position = Vector2(80, 120)
	assert_false(StackSprite.occludes_target(wall, unit.position, unit.visual_rect()))


func test_a02_scene_builds() -> void:
	var packed: PackedScene = load("res://game/scenes/art/a02.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_eq(scene.TILE, 32)


func test_a02_tileset_sheets_exist() -> void:
	StackSprite.load_sheets()
	for id: String in [
		"floor_base", "floor_wear", "floor_hazard",
		"wall_straight", "wall_end", "wall_corner", "wall_t",
		"door_closed", "door_open",
		"cover_crate", "cover_barrier", "cover_high",
	]:
		var meta: Dictionary = StackSprite.sheet_meta(id)
		assert_false(meta.is_empty(), "missing sheet %s" % id)
		assert_gte(int(meta["slices"]), 3, id)
		var tex: Texture2D = load("res://art/stack/%s.png" % id) as Texture2D
		assert_not_null(tex, id)


func test_door_open_is_not_the_closed_door() -> void:
	var closed: Image = (load("res://art/stack/door_closed.png") as Texture2D).get_image()
	var opened: Image = (load("res://art/stack/door_open.png") as Texture2D).get_image()
	assert_eq(closed.get_width(), opened.get_width())
	var diff: int = 0
	var h: int = mini(closed.get_height(), 16)
	var w: int = mini(closed.get_width(), 64 * 8)  # first few slices
	for y: int in h:
		for x: int in w:
			if closed.get_pixel(x, y) != opened.get_pixel(x, y):
				diff += 1
	assert_gt(diff, 50)


func test_a02_floors_stay_dark() -> void:
	for id: String in ["floor_base", "floor_wear"]:
		var img: Image = (load("res://art/stack/%s.png" % id) as Texture2D).get_image()
		var bright: int = 0
		var samples: int = 0
		for y: int in mini(img.get_height(), 32):
			for x: int in mini(img.get_width(), 96):
				var c: Color = img.get_pixel(x, y)
				if c.a < 0.5:
					continue
				samples += 1
				var luma: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				if luma > 0.45:
					bright += 1
		assert_gt(samples, 100)
		assert_eq(bright, 0, "%s has bright pixels" % id)
