extends GutTest
## ISO-8e: declutter the 20px enemy board (badges, power pips, crew stagger). Visual only.

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen() -> Control:
	var s: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(s)
	s.live = false
	s.start_combat(reg, "sparrow", "smuggler_runner", 5)
	s._map._process(0.016)
	return s


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func test_enemy_board_keeps_only_the_aimed_badge() -> void:
	var s: Control = _screen()
	var map: ShipMapView = s._map
	var area: Rect2 = map.area_for(true)
	var full: Image = map.badge_panel(s.combat.enemy, area, true, "")
	var aimed: Image = map.badge_panel(s.combat.enemy, area, true, map.aim_cursor)
	var none: Image = map.badge_panel(s.combat.enemy, area, true, "no_such_room")
	assert_gt(_opaque(full), _opaque(aimed), "one badge is smaller than all of them")
	assert_gt(_opaque(aimed), 0, "the aimed room still has a badge")
	assert_eq(_opaque(none), 0)
	# The sprite on the board follows the cursor.
	s._map.aim_cursor = "drive"
	s._map._sync_enemy_badges()
	assert_eq(s._map._enemy_badge_room, "drive")
	var player_area: Rect2 = map.area_for(false)
	assert_gt(_opaque(map.badge_panel(s.combat.player, player_area, false)), 0, "player badges stay")


func test_enemy_board_has_no_power_pips() -> void:
	var s: Control = _screen()
	var map: ShipMapView = s._map
	assert_eq(map.pip_rooms(s.combat.enemy, true).size(), 0)
	var player_pips: Array[String] = map.pip_rooms(s.combat.player, false)
	assert_gt(player_pips.size(), 0)
	assert_true(player_pips.has("rail_a") or player_pips.has("bridge") or player_pips.size() >= 1)


func test_enemy_crew_in_one_room_are_staggered_and_sim_is_untouched() -> void:
	var s: Control = _screen()
	var map: ShipMapView = s._map
	var before: String = JSON.stringify(s.combat.state_dict())
	var in_bridge: Array[Vector2] = []
	for k: Variant in map._crew_nodes.keys():
		if not str(k).begins_with("enemy:"):
			continue
		var spr: IsoCrewSprite = map._crew_nodes[k] as IsoCrewSprite
		if spr != null and str(spr.get_meta("room", "")) == "bridge":
			in_bridge.append(spr.position)
	assert_gt(in_bridge.size(), 1, "several enemy crew start in the bridge")
	for i: int in in_bridge.size():
		for j: int in range(i + 1, in_bridge.size()):
			assert_gt(in_bridge[i].distance_to(in_bridge[j]), 2.5, "staggered, not stacked")
	assert_eq(int(map.view_metrics(s.combat.enemy, map.area_for(true))["cell"]), 16)
	assert_eq(int(map.view_metrics(s.combat.player, map.area_for(false))["cell"]), 32)
	assert_eq(map.area_for(true).size, ShipHudLayout.ISO_ENEMY.size)
	map._process(0.016)
	assert_eq(JSON.stringify(s.combat.state_dict()), before, "visual only")
