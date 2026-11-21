extends GutTest
## A-09 (ISO-7 trim): the playable screens' cheap `--placeholder` path and the ship floor plan
## built from A-05 data. The 32px stack / character-sheet look was retired with `--topdown`.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func test_cqb_screen_keeps_the_a04_hud_nodes_and_text_hud() -> void:
	var screen: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 2]}]})
	var map: Control = screen.get_node("%MapView")
	assert_false(map.use_placeholder)
	assert_true(map.is_iso())
	assert_not_null(map.iso_board())
	# A-04 HUD nodes stay in the tree for `--placeholder`; the hidden text HUD is still updated.
	assert_not_null(screen.get_node_or_null("A04Hud"))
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
	assert_false(map.use_placeholder)
	map._rebuild()
	assert_not_null(map._world)
	assert_gt(map._player_world.get_child_count(), 8)
	# Click the player bridge (sparrow bridge is at (10,2) 4x3 on the single deck).
	var metrics: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	var origin: Vector2 = metrics["origin"]
	var tile: int = int(metrics["cell"])
	var hit: Dictionary = map.room_at(origin + Iso.cell_center(Vector2i(12, 3), tile))
	assert_eq(str(hit.get("ship", "")), "player")
	assert_eq(str(hit.get("room", "")), "bridge")
	assert_gt(map._crew_nodes.size(), 0)
