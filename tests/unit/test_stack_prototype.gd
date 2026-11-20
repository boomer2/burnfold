extends GutTest
## Art-00 sprite-stack prototype: sheets, object yaw, occlusion fade. Camera is fixed.


func test_manifest_sheets_have_slices() -> void:
	StackSprite.load_sheets()
	var ids: PackedStringArray = StackSprite.sheet_ids()
	assert_gt(ids.size(), 8, "prototype sheets")
	for need: String in ["soldier", "wall", "crate", "railgun", "crew", "ship_wall"]:
		assert_has(ids, need)
		var meta: Dictionary = StackSprite.sheet_meta(need)
		assert_gt(int(meta["slices"]), 1, need)
		assert_not_null(meta["texture"], need)


func test_occludes_only_when_in_front_and_overlapping() -> void:
	var wall: StackSprite = StackSprite.new()
	wall.setup("wall", true)
	wall.position = Vector2(64, 80)
	var unit: StackSprite = StackSprite.new()
	unit.setup("soldier", false)
	unit.position = Vector2(64, 48)
	assert_true(StackSprite.occludes(wall, unit), "south wall covers a unit to the north")
	assert_false(StackSprite.occludes(unit, wall), "unit is behind the wall")
	unit.position = Vector2(200, 48)
	assert_false(StackSprite.occludes(wall, unit), "no overlap")
	wall.free()
	unit.free()


func test_set_faded_changes_alpha() -> void:
	var wall: StackSprite = StackSprite.new()
	wall.setup("wall", true)
	assert_eq(wall.fade_alpha, 1.0)
	wall.set_faded(true)
	assert_almost_eq(wall.fade_alpha, StackSprite.FADE_ALPHA, 0.001)
	wall.set_faded(false)
	assert_eq(wall.fade_alpha, 1.0)
	wall.free()


func test_prototype_scene_builds_and_fades_a_wall() -> void:
	var scene: PackedScene = load("res://game/scenes/art/stack_prototype.tscn")
	assert_not_null(scene)
	var proto: Control = scene.instantiate()
	add_child_autofree(proto)
	# One process so occlusion has run after _ready.
	await get_tree().process_frame
	var counts: Dictionary = {"faded": 0, "walls": 0, "units": 0}
	_tally(proto, counts)
	assert_gt(int(counts["walls"]), 10)
	assert_gt(int(counts["units"]), 1)
	assert_gt(int(counts["faded"]), 0, "the mid bulkhead should fade over the hidden soldier")


func _tally(n: Node, counts: Dictionary) -> void:
	if n is StackSprite:
		var s: StackSprite = n as StackSprite
		if s.occluder:
			counts["walls"] = int(counts["walls"]) + 1
			if s.faded:
				counts["faded"] = int(counts["faded"]) + 1
		elif s.sheet_id == "soldier" or s.sheet_id == "crew":
			counts["units"] = int(counts["units"]) + 1
	for c: Node in n.get_children():
		_tally(c, counts)

