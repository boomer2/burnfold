extends GutTest


func test_soldier_sheet_is_eight_directions() -> void:
	CharacterSprite.load_sheets()
	var meta: Dictionary = CharacterSprite.sheet_meta("soldier")
	assert_eq(int(meta["frame_w"]), 48)
	assert_eq(int(meta["frame_h"]), 40)
	assert_gte(int(meta["frame_h"]), 32)
	assert_lte(int(meta["frame_h"]), 40)
	var dirs: Array = meta["dirs"] as Array
	assert_eq(dirs.size(), 8)
	assert_eq(str(dirs[0]), "S")
	var walk: Dictionary = (meta["animations"] as Dictionary)["walk"] as Dictionary
	assert_eq(int(walk["frames"]), 6)
	assert_true((meta["animations"] as Dictionary).has("idle"))
	assert_true((meta["animations"] as Dictionary).has("aim"))


func test_facing_snaps_to_nearest_of_eight() -> void:
	assert_eq(CharacterSprite.yaw_to_facing(0.0), 0)
	assert_eq(CharacterSprite.yaw_to_facing(44.0), 1)
	assert_eq(CharacterSprite.yaw_to_facing(45.0), 1)
	assert_eq(CharacterSprite.yaw_to_facing(90.0), 2)
	assert_eq(CharacterSprite.yaw_to_facing(180.0), 4)
	assert_eq(CharacterSprite.yaw_to_facing(359.0), 0)
	assert_eq(CharacterSprite.facing_to_yaw(2), 90.0)


func test_character_visual_rect_hangs_from_feet() -> void:
	var spr: CharacterSprite = CharacterSprite.new()
	add_child_autofree(spr)
	spr.setup("soldier")
	spr.position = Vector2(80, 100)
	var r: Rect2 = spr.visual_rect()
	assert_almost_eq(r.position.y + r.size.y, 100.0, 1.5)
	assert_gt(r.size.y, 30.0)


func test_wall_fades_when_it_covers_a_character() -> void:
	var wall: StackSprite = StackSprite.new()
	var unit: CharacterSprite = CharacterSprite.new()
	add_child_autofree(wall)
	add_child_autofree(unit)
	wall.setup("wall_c", true, false, 0.5)
	unit.setup("soldier", false)
	# Wall closer to the camera (greater Y) covering the unit behind it.
	unit.position = Vector2(80, 60)
	wall.position = Vector2(80, 80)
	assert_true(StackSprite.occludes_target(wall, unit.position, unit.visual_rect()))
	unit.position = Vector2(80, 120)
	assert_false(StackSprite.occludes_target(wall, unit.position, unit.visual_rect()))


func test_quality3_scene_builds() -> void:
	var packed: PackedScene = load("res://game/scenes/art/quality3.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_not_null(scene)
	assert_eq(scene.TILE, 32)
	assert_eq(scene.SQUASH, 0.5)


func test_floor_is_not_a_bright_checker() -> void:
	# The 32px deck plate must stay in the dark floor range so units pop.
	var tex: Texture2D = load("res://art/stack/floor_c.png") as Texture2D
	assert_not_null(tex)
	var img: Image = tex.get_image()
	assert_not_null(img)
	var bright: int = 0
	var samples: int = 0
	for y: int in mini(img.get_height(), 32):
		for x: int in mini(img.get_width(), 96):
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			samples += 1
			# ivory / beige would be well above 0.45 luma
			var luma: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			if luma > 0.35:
				bright += 1
	assert_gt(samples, 100)
	assert_eq(bright, 0, "floor_c still has bright ivory/beige pixels")
