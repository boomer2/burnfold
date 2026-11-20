extends GutTest


func test_concept_sheets_are_in_the_manifest() -> void:
	StackSprite.load_sheets()
	for id: String in ["soldier_c", "crate_c", "wall_c", "door_c", "floor_c"]:
		var meta: Dictionary = StackSprite.sheet_meta(id)
		assert_gt(int(meta["slices"]), 0, id)
		assert_gt(int(meta["slice_w"]), 0, id)


func test_concept_soldier_fits_32px_cell() -> void:
	var meta: Dictionary = StackSprite.sheet_meta("soldier_c")
	# Footprint stays inside a 32px cell; slice count is the 24–32 band.
	assert_lte(int(meta["slice_w"]), 32)
	assert_lte(int(meta["slice_h"]), 24)
	assert_gte(int(meta["slices"]), 24)
	assert_lte(int(meta["slices"]), 32)


func test_concept_crate_and_door_sizes() -> void:
	var crate: Dictionary = StackSprite.sheet_meta("crate_c")
	assert_eq(int(crate["slice_w"]), 32)
	assert_eq(int(crate["slice_h"]), 24)
	assert_lte(int(crate["slices"]), 20)
	var door: Dictionary = StackSprite.sheet_meta("door_c")
	assert_eq(int(door["slice_w"]), 48)
	assert_gte(int(door["slices"]), 16)


func test_squash_halves_stack_height() -> void:
	var a: StackSprite = StackSprite.new()
	var b: StackSprite = StackSprite.new()
	add_child_autofree(a)
	add_child_autofree(b)
	a.setup("soldier_c", false, true, 1.0)
	b.setup("soldier_c", false, true, 0.5)
	assert_almost_eq(b.stack_height(), a.stack_height() * 0.5, 0.01)
	assert_lt(b.visual_rect().size.y, a.visual_rect().size.y)


func test_quality2_scene_builds() -> void:
	var packed: PackedScene = load("res://game/scenes/art/quality2.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	await get_tree().process_frame
	assert_not_null(scene)
	assert_eq(scene.TILE, 32)
	assert_eq(scene.SQUASH, 0.5)
