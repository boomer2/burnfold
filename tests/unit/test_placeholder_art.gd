extends GutTest
## M2-01: placeholder tiles exist, are 16px multiples, filter nearest, and remain the cheap fallback.


func test_every_catalog_texture_is_a_16px_multiple() -> void:
	var ids: PackedStringArray = ArtCatalog.ids()
	assert_gt(ids.size(), 8, "expected a minimum tile set")
	assert_eq(ArtCatalog.DIR, "res://art/placeholder")
	assert_eq(ArtCatalog.TILE_SIZE, 16)
	for id: String in ids:
		var path: String = ArtCatalog.path_for(id)
		assert_true(ResourceLoader.exists(path), path)
		var tex: Texture2D = ArtCatalog.texture(id)
		assert_not_null(tex, path)
		assert_eq(tex.get_width() % 16, 0, path + " width")
		assert_eq(tex.get_height() % 16, 0, path + " height")
		assert_gt(tex.get_width(), 0, path)


func test_catalog_ids_and_preview_still_use_placeholder_tiles() -> void:
	var preview: Control = load("res://game/scenes/ship/art_preview.tscn").instantiate()
	add_child_autofree(preview)
	assert_eq(preview.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	var map_script: Script = load("res://game/scenes/cqb/cqb_map_view.gd")
	var src: String = map_script.source_code
	assert_true(src.contains("use_placeholder"), "CQB map keeps a cheap 16px fallback")
	assert_true(src.contains("ArtCatalog.texture"), "fallback still draws catalog textures")
	assert_false(src.contains("COL_WALL"), "CQB cells should not fall back to color-only fills")
	var map: Control = map_script.new()
	add_child_autofree(map)
	assert_eq(map.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	var floor_tex: Texture2D = ArtCatalog.texture("cqb_floor")
	var wall_tex: Texture2D = ArtCatalog.texture("cqb_wall")
	assert_ne(floor_tex.get_image().get_data(), wall_tex.get_image().get_data(), "tiles must differ")
	assert_eq(ArtCatalog.cell_id(CqbGrid.Kind.WALL, false, true), "cqb_wall")
	assert_eq(ArtCatalog.cell_id(CqbGrid.Kind.DOOR, true, true), "cqb_door_open")
	assert_eq(ArtCatalog.cell_id(CqbGrid.Kind.FLOOR, false, false), "cqb_fog")
	assert_eq(ArtCatalog.unit_id(true, true, false), "unit_target")
	assert_eq(ArtCatalog.unit_id(false, false, true), "unit_down")
