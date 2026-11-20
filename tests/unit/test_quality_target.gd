extends GutTest


func test_quality_sheets_are_in_the_manifest() -> void:
	StackSprite.load_sheets()
	for id: String in ["soldier", "crate", "wall", "door", "soldier_hero", "crate_hero", "wall_hero", "door_hero", "floor"]:
		var meta: Dictionary = StackSprite.sheet_meta(id)
		assert_gt(int(meta["slices"]), 0, id)
		assert_gt(int(meta["slice_w"]), 0, id)


func test_hero_soldier_is_32px() -> void:
	var meta: Dictionary = StackSprite.sheet_meta("soldier_hero")
	assert_eq(int(meta["slice_w"]), 32)
	assert_eq(int(meta["slice_h"]), 32)
	assert_gt(int(meta["slices"]), 16)


func test_crate_is_shorter_than_a_locker() -> void:
	# A cargo crate should not be a tall cabinet of 14+ slices.
	assert_lte(int(StackSprite.sheet_meta("crate")["slices"]), 10)
	assert_lte(int(StackSprite.sheet_meta("crate_hero")["slices"]), 14)


func test_quality_scene_builds() -> void:
	var packed: PackedScene = load("res://game/scenes/art/quality_target.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_not_null(scene)

func test_shadow_does_not_change_visual_rect() -> void:
	var spr: StackSprite = StackSprite.new()
	add_child_autofree(spr)
	spr.setup("crate", false, true)
	spr.position = Vector2(80, 80)
	var with_shadow: Rect2 = spr.visual_rect()
	spr.cast_shadow = false
	spr.queue_redraw()
	assert_eq(spr.visual_rect(), with_shadow)
