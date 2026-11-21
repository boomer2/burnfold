extends GutTest
## A-09: playable screens use stacked 32px tiles and character sheets, with a
## sheet-lookup fallback and a cheap --placeholder path.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	StackSprite.load_sheets()
	CharacterSprite.load_sheets()


func test_sheet_for_unit_and_fallback() -> void:
	assert_eq(InGameArt.sheet_for_enemy_type("station_guard"), "station_guard")
	assert_eq(InGameArt.sheet_for_enemy_type("syndicate_thug"), "syndicate_thug")
	assert_eq(InGameArt.sheet_for_enemy_type("bounty_target_c"), "bounty_target_c")
	assert_eq(InGameArt.sheet_for_enemy_type("turgan_bruiser"), "turgan_bruiser")
	assert_eq(InGameArt.sheet_for_enemy_type("no_such_enemy"), "soldier")
	assert_eq(InGameArt.sheet_for_enemy_type(""), "soldier")
	assert_eq(CharacterSprite.sheet_id_for_enemy("no_such_enemy"), "soldier")
	var crew: CqbUnit = CqbUnit.new()
	crew.side = CqbUnit.Side.PLAYER
	crew.enemy_type = "syndicate_thug"
	assert_eq(InGameArt.sheet_for_unit(crew), "soldier", "player crew always uses the trooper")
	var foe: CqbUnit = CqbUnit.new()
	foe.side = CqbUnit.Side.ENEMY
	foe.enemy_type = "bounty_target_c"
	assert_eq(InGameArt.sheet_for_unit(foe), "bounty_target_c")
	var unknown: CqbUnit = CqbUnit.new()
	unknown.side = CqbUnit.Side.ENEMY
	unknown.enemy_type = "missing_type"
	assert_eq(InGameArt.sheet_for_unit(unknown), "soldier")
	assert_eq(InGameArt.sheet_for_unit(null), "soldier")


func test_facing_from_delta() -> void:
	assert_eq(InGameArt.facing_from_delta(Vector2i(0, 0)), -1)
	assert_eq(InGameArt.facing_from_delta(Vector2i(0, 1)), 0, "south")
	assert_eq(InGameArt.facing_from_delta(Vector2i(1, 1)), 1, "south-east")
	assert_eq(InGameArt.facing_from_delta(Vector2i(1, 0)), 2, "east")
	assert_eq(InGameArt.facing_from_delta(Vector2i(1, -1)), 3, "north-east")
	assert_eq(InGameArt.facing_from_delta(Vector2i(0, -1)), 4, "north")
	assert_eq(InGameArt.facing_from_delta(Vector2i(-1, -1)), 5, "north-west")
	assert_eq(InGameArt.facing_from_delta(Vector2i(-1, 0)), 6, "west")
	assert_eq(InGameArt.facing_from_delta(Vector2i(-1, 1)), 7, "south-west")


func test_wall_autotile_straight_corner_and_end() -> void:
	# East-west run
	var ew: Dictionary = InGameArt.wall_piece(2 | 8)
	assert_eq(str(ew["id"]), "wall_straight")
	assert_eq(float(ew["yaw"]), 0.0)
	# North-south run
	var ns: Dictionary = InGameArt.wall_piece(1 | 4)
	assert_eq(str(ns["id"]), "wall_straight")
	assert_eq(float(ns["yaw"]), 90.0)
	# Outer north-west corner (neighbours E and S)
	var nw: Dictionary = InGameArt.wall_piece(2 | 4)
	assert_eq(str(nw["id"]), "wall_corner")
	assert_eq(float(nw["yaw"]), 90.0)
	# Cap at the west end of an east-going wall
	var cap: Dictionary = InGameArt.wall_piece(2)
	assert_eq(str(cap["id"]), "wall_end")
	assert_eq(float(cap["yaw"]), 0.0)
	# T opening south
	var tee: Dictionary = InGameArt.wall_piece(1 | 2 | 8)
	assert_eq(str(tee["id"]), "wall_t")
	assert_eq(float(tee["yaw"]), 0.0)


func test_floor_and_cover_ids_are_known_sheets() -> void:
	for y: int in 8:
		for x: int in 30:
			var c: Vector2i = Vector2i(x, y)
			assert_true(StackSprite.sheet_meta(InGameArt.floor_id(c, false)).has("texture"))
			assert_true(StackSprite.sheet_meta(InGameArt.cover_id(c)).has("texture"))
	assert_eq(InGameArt.floor_id(Vector2i(0, 0), true), "floor_hazard")


func test_camera_pans_in_x_only_on_the_m1_map() -> void:
	var map_px: Vector2 = Vector2(30 * InGameArt.TILE, 8 * InGameArt.TILE)
	var left: Vector2 = InGameArt.camera_origin(InGameArt.cell_center(Vector2i(2, 3)), map_px)
	var right: Vector2 = InGameArt.camera_origin(InGameArt.cell_center(Vector2i(27, 3)), map_px)
	assert_eq(left.y, 0.0, "8-cell map height fits the 244px band")
	assert_eq(right.y, 0.0)
	assert_eq(left.x, 0.0, "clamped at the airlock")
	assert_gt(right.x, left.x)
	assert_lte(right.x, map_px.x - 640.0)


func test_cqb_map_uses_32px_tiles_and_character_sheets() -> void:
	var screen: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"contract": "dead_or_alive", "enemies": [
				{"enemy": "syndicate_thug", "cell": [5, 2]},
				{"enemy": "turgan_bruiser", "cell": [6, 4]},
			]})
	var map: Control = screen.get_node("%MapView")
	assert_false(map.use_placeholder)
	map.iso = false  # ISO-5: checks the A-09 top-down look (kept behind --topdown)
	assert_eq(InGameArt.TILE, 32)
	# World exists and units are real character sprites with the right sheets.
	assert_not_null(map._world)
	var cap: CharacterSprite = map._units["cap"]
	assert_eq(cap.sheet_id, "soldier")
	var thug: CharacterSprite = map._units["syndicate_thug_0"]
	assert_eq(thug.sheet_id, "syndicate_thug")
	var turgan: CharacterSprite = map._units["turgan_bruiser_0"]
	assert_eq(turgan.sheet_id, "turgan_bruiser")
	# A wall stack sits on a wall cell; a floor stack does not leak into unseen? Airlock is seen.
	assert_gt(map._floors.size(), 8)
	assert_gt(map._walls.size(), 8)
	# Click mapping accounts for the camera (airlock cell).
	map._apply_camera()
	var world: Node2D = map._world
	var local: Vector2 = world.position + InGameArt.cell_center(Vector2i(2, 2))
	assert_eq(map.cell_at(local), Vector2i(2, 2))
	# A-04 HUD is on the playable screen.
	assert_not_null(screen.get_node_or_null("A04Hud"))
	# Hidden text HUD is still updated for the existing M1 tests.
	assert_string_contains(screen.get_node("%TurnLabel").text, "1")


func test_placeholder_flag_keeps_the_16px_path() -> void:
	var map_script: Script = load("res://game/scenes/cqb/cqb_map_view.gd")
	var map: Control = map_script.new()
	map.use_placeholder = true
	add_child_autofree(map)
	var battle: CqbBattle = CqbBattle.create(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"enemies": [{"enemy": "syndicate_thug", "cell": [5, 2]}]})
	map.battle = battle
	map.seen = {Vector2i(2, 2): true, Vector2i(5, 2): true}
	map.sync_size()
	assert_eq(map.custom_minimum_size, Vector2(battle.grid.width * 16, battle.grid.height * 16))
	assert_eq(map.cell_at(Vector2(16, 16)), Vector2i(1, 1))
	assert_null(map.get_node_or_null("World"))


func test_ship_map_builds_a_floor_plan_from_a05_data() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map.iso = false  # ISO-1: checks the A-09 top-down look (kept behind --topdown)
	assert_false(map.use_placeholder)
	map._rebuild()
	assert_not_null(map._world)
	assert_gt(map._player_world.get_child_count(), 8)
	# Click the player bridge (sparrow bridge is at (10,2) 4x3 on the single deck).
	var metrics: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var bridge_px: Vector2 = origin + InGameArt.cell_center(Vector2i(11, 3), tile)
	var hit: Dictionary = map.room_at(bridge_px)
	assert_eq(str(hit.get("ship", "")), "player")
	assert_eq(str(hit.get("room", "")), "bridge")
	# Crew sprites exist on the one deck.
	assert_gt(map._crew_nodes.size(), 0)
