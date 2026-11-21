extends GutTest
## A-06/A-11: dedicated ship room stacks, 1-cell doors, hull, zoom-to-fit (one deck).

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	StackSprite.load_sheets()


func test_a06_sheets_exist_and_one_cell_door_is_32px() -> void:
	for id: String in [
			"door_closed_1", "door_open_1", "hatch_closed", "hatch_open",
			"hull_edge", "hull_corner", "hull_fill",
			"prop_bridge", "prop_railgun", "prop_pdc", "prop_reactor", "prop_drive",
			"prop_radiators", "prop_fold", "prop_pod", "prop_brig", "prop_life",
			"icon_bridge", "icon_railgun", "icon_reactor"]:
		var meta: Dictionary = StackSprite.sheet_meta(id)
		assert_gt(int(meta["slices"]), 0, id)
		assert_gt(int(meta["slice_w"]), 0, id)
	var door: Dictionary = StackSprite.sheet_meta("door_closed_1")
	assert_eq(int(door["slice_w"]), 32)
	assert_eq(int(StackSprite.sheet_meta("door_closed")["slice_w"]), 64)
	var hatch: Dictionary = StackSprite.sheet_meta("hatch_closed")
	assert_eq(int(hatch["slice_w"]), 32)
	assert_eq(int(hatch["slice_h"]), 32)


func test_system_and_room_lookup() -> void:
	assert_eq(InGameArt.prop_for_system("bridge"), "prop_bridge")
	assert_eq(InGameArt.prop_for_system("railgun_mount"), "prop_railgun")
	assert_eq(InGameArt.prop_for_system("life_support"), "prop_life")
	assert_eq(InGameArt.prop_for_system("unknown"), "")
	assert_eq(InGameArt.prop_for_cqb_room("bridge"), "prop_bridge")
	assert_eq(InGameArt.prop_for_cqb_room("crew_deck"), "prop_life")
	assert_eq(InGameArt.prop_for_cqb_room("airlock"), "")
	assert_eq(InGameArt.icon_for_system("fold_drive"), "icon_fold")
	assert_eq(InGameArt.door_sheet(false, true), "door_closed_1")
	assert_eq(InGameArt.door_sheet(true, true), "door_open_1")
	assert_eq(InGameArt.door_sheet(false, false), "door_closed")
	assert_eq(InGameArt.ship_cell_px(16, 8, Vector2(416, 234)), 26)
	assert_eq(InGameArt.ship_cell_px(12, 7, Vector2(416, 234)), 32)


func test_ship_view_uses_a06_pieces_and_zooms_to_fit() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map.focus_enemy = false
	map._rebuild()
	assert_not_null(map._world)
	assert_not_null(map._viewport)
	var metrics: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var tile: int = int(metrics["cell"])
	# A-12: the exterior (nacelles, fins, nose) is wider than the room box, so the shared cell is 16px.
	assert_gte(tile, 16, "the whole sparrow, exterior included, stays at a readable 16px+ cell")
	assert_lte(tile, 32)
	# One deck: machines, 1-cell doors and the painted hull. No hatches (A-11).
	var ids: Dictionary = {}
	_collect_sheets(map._player_world, ids)
	assert_false(ids.has("hatch_open") or ids.has("hatch_closed"), "A-11: a one-deck ship has no hatches")
	assert_false(ids.has("floor_hazard"), "no hazard-stand-in hatches")
	# FTL-1: machines, doors and system glyphs are painted into the panel (no stacks).
	assert_false(ids.has("prop_bridge"), "FTL-1: bridge machine is painted, not stacked")
	# A-10: the hull silhouette is the painted layer (hull_edge/hull_fill stacks retired on the ship).
	assert_not_null(map._player_world.get_node_or_null("Painted"), "hull silhouette")
	assert_false(ids.has("icon_bridge"), "FTL-1: system glyph is painted on the floor")
	var origin: Vector2 = metrics["origin"]
	var hit: Dictionary = map.room_at(origin + InGameArt.cell_center(Vector2i(11, 3), tile))
	assert_eq(str(hit.get("ship", "")), "player")
	assert_eq(str(hit.get("room", "")), "bridge")
	assert_false(ids.has("door_closed_1") or ids.has("door_open_1"), "FTL-1: door bars are painted")
	assert_false(ids.has("door_closed"), "2-cell doors should not be used on the ship")
	assert_false(ids.has("prop_life"), "FTL-1: no machine stacks on the ship view")


func test_cqb_uses_one_cell_doors_and_bridge_prop() -> void:
	var screen: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"contract": "dead_or_alive", "enemies": [
				{"enemy": "syndicate_thug", "cell": [5, 2]},
			]})
	var map: Control = screen.get_node("%MapView")
	assert_not_null(map._world)
	var ids: Dictionary = {}
	_collect_sheets(map._world, ids)
	assert_true(ids.has("door_closed_1") or ids.has("door_open_1"), "CQB 1-cell doors")
	assert_true(ids.has("prop_bridge"), "CQB bridge room gets a command console")


func _collect_sheets(node: Node, ids: Dictionary) -> void:
	if node is StackSprite:
		ids[(node as StackSprite).sheet_id] = true
	for c: Node in node.get_children():
		_collect_sheets(c, ids)
