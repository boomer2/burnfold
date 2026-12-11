extends GutTest
## Retro pixel pack: 78 nearest-neighbour sprites, orthogonal CQB facing, kinetic ships.


func test_pack_has_78_files_and_no_shield_art() -> void:
	var ids: PackedStringArray = RetroArt.all_ids()
	assert_eq(ids.size(), 78)
	var seen: Dictionary = {}
	for id: String in ids:
		assert_false(id.contains("shield"), id)
		assert_false(seen.has(id), "duplicate %s" % id)
		seen[id] = true
		assert_true(RetroArt.has(id), RetroArt.path_for(id))
		assert_eq(RetroArt.folder_of(id) != "", true)


func test_cells_actors_and_busts_keep_their_pixel_size() -> void:
	var floor_img: Image = RetroArt.image("floor_deck")
	assert_eq(floor_img.get_size(), Vector2i(RetroArt.CELL, RetroArt.CELL))
	var actor: Image = RetroArt.actor_image("captain", "idle", false)
	assert_eq(actor.get_height(), RetroArt.ACTOR_H)
	var flipped: Image = RetroArt.actor_image("captain", "idle", true)
	assert_eq(flipped.get_pixel(0, 8), actor.get_pixel(actor.get_width() - 1, 8))
	var bust: Image = RetroArt.bust("raider", false, 32)
	assert_eq(bust.get_size(), Vector2i(32, 32))
	var small: Image = RetroArt.bust("captain", true, 24)
	assert_eq(small.get_size(), Vector2i(24, 24))
	assert_ne(small.get_pixel(8, 8).get_luminance(), RetroArt.bust("captain", false, 24).get_pixel(8, 8).get_luminance())


func test_facing_and_wall_tiles_stay_orthogonal() -> void:
	assert_false(RetroArt.facing_left(0))
	assert_true(RetroArt.facing_left(4))
	assert_true(RetroArt.facing_left(3))
	assert_false(RetroArt.facing_left(2))
	assert_false(RetroArt.facing_left(6))
	assert_eq(RetroCqb.wall_tile(false, true, false, false, 1), "wall_north")
	assert_eq(RetroCqb.wall_tile(false, true, false, false, 0), "wall_pipes")
	assert_eq(RetroCqb.wall_tile(false, false, true, false, 1), "wall_side")
	assert_eq(RetroCqb.wall_tile(false, true, true, false, 1), "wall_corner")
	assert_false(RetroCqb.wall_flip(true, false))
	assert_true(RetroCqb.wall_flip(false, true))
	assert_false(RetroCqb.wall_flip(true, true))


func test_hulls_keep_authored_facing_and_mounts_are_kinetic() -> void:
	assert_eq(RetroArt.hull_id("sparrow", false), "ship_allied_escort")
	assert_eq(RetroArt.hull_id("smuggler_runner", true), "ship_pirate_transport")
	assert_true(RetroArt.RIGHT_HULLS.has(RetroArt.hull_id("sparrow", false)))
	assert_true(RetroArt.LEFT_HULLS.has(RetroArt.hull_id("smuggler_runner", true)))
	for id: String in RetroArt.RIGHT_HULLS:
		assert_gt(RetroArt.image(id).get_width(), 8, id)
	for id2: String in RetroArt.LEFT_HULLS:
		assert_gt(RetroArt.image(id2).get_width(), 8, id2)
	var player: PackedStringArray = RetroArt.mounts_for(false, PackedStringArray(["railgun_mount", "pdc"]))
	var enemy: PackedStringArray = RetroArt.mounts_for(true, PackedStringArray(["railgun_mount", "pdc"]))
	assert_true(player.has("turret_railgun"))
	assert_true(player.has("turret_pdc"))
	assert_true(player.has("turret_missile"))
	assert_false(player.has("turret_flak"))
	assert_true(enemy.has("turret_flak"))
	assert_false(enemy.has("turret_missile"))
	var backdrop: Image = RetroArt.image("bg_asteroid_belt")
	assert_eq(backdrop.get_size(), Vector2i(640, 360))
