extends GutTest
## ISO-7: the top-down renderers are gone; the iso boards and `--placeholder` remain.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func test_retired_classes_are_gone() -> void:
	var names: Dictionary = {}
	for c: Dictionary in ProjectSettings.get_global_class_list():
		names[str(c["class"])] = true
	for gone: String in ["ShipPainter", "StackSprite", "CharacterSprite", "InGameArt", "MuzzleFlash", "CqbCellCursor", "CqbPathPreview", "CqbUnitMarker"]:
		assert_false(names.has(gone), "%s was removed in ISO-7" % gone)
	for kept: String in ["ShipExterior", "IsoShipPainter", "CqbIsoBoard", "ArtCatalog", "ShipMapView"]:
		assert_true(names.has(kept), kept)
	assert_false(ResourceLoader.exists("res://game/scenes/art/a04.tscn"))


func test_map_views_have_no_topdown_switch() -> void:
	var ship: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(ship)
	ship.live = false
	ship.start_combat(reg, "sparrow", "smuggler_runner", 5)
	assert_false("iso" in ship._map, "ShipMapView.iso removed")
	assert_true(ship._map.iso_layout())
	var cqb: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(cqb)
	cqb.start_battle(reg, "m1_three_rooms", 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}], {})
	var map: Control = cqb.get_node("%MapView")
	assert_false("iso" in map, "CqbMapView.iso removed")
	assert_true(map.has_board())
	assert_true(map.is_top(), "Art-QM-1: top-down board by default")
	assert_false(map.is_iso())
	map.use_placeholder = true
	assert_false(map.has_board())
	assert_false(map.is_iso())
	assert_eq(map.cell_to_view(Vector2i(2, 3)), Vector2(40, 56), "placeholder cell centres are 16px cells")


func test_ship_exterior_helpers_match_the_data() -> void:
	var plan: Dictionary = reg.ship("sparrow")
	var ext: Dictionary = ShipExterior.exterior_of(plan)
	assert_false(ext.is_empty())
	var b: Rect2 = ShipExterior.exterior_bounds(plan)
	for mv: Variant in ext["modules"]:
		var m: Dictionary = mv
		if not ["armor", "patch", "livery"].has(str(m["kind"])):
			assert_true(b.grow(0.001).encloses(ShipExterior.module_rect(m, true)), str(m["kind"]))
		assert_has(ShipExterior.EXT_KINDS, str(m["kind"]))
	assert_eq(ShipExterior.dir_vec("n"), Vector2(0, -1))
	assert_eq(ShipExterior.dir_vec("e"), Vector2(1, 0))
	assert_true(ShipExterior.exterior_of({}).is_empty())
