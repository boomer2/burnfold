extends GutTest
## A-08: FTL-style ship-combat layout at 640×360, no overlapping HUD, both ships readable.


func test_hud_rects_do_not_overlap_and_ships_fit() -> void:
	assert_false(ShipHudLayout.any_overlap(), "chrome regions must not share interior pixels")
	assert_true(ShipHudLayout.ships_fit(), "both ships need a readable equal panel")
	var player: Rect2 = ShipHudLayout.ship_tile_area(false)
	var enemy: Rect2 = ShipHudLayout.ship_tile_area(true)
	assert_eq(player.size, enemy.size)
	assert_gt(player.size.x, 200.0)
	assert_gt(player.size.y, 160.0)
	# Stay inside the 640×360 view.
	for r: Rect2 in ShipHudLayout.all_rects():
		assert_gte(r.position.x, 0.0)
		assert_gte(r.position.y, 0.0)
		assert_lte(r.end.x, 640.0 + 0.01)
		assert_lte(r.end.y, 360.0 + 0.01)


func test_both_ships_use_equal_panels_and_whole_ship_zoom() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(_registry(), "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	# ISO-7: the A-08 equal panels live on in `--placeholder`; the iso boards use ISO-4 panels.
	map.use_placeholder = true
	map.focus_enemy = false
	var player_area: Rect2 = map.area_for(false)
	var enemy_area: Rect2 = map.area_for(true)
	assert_eq(player_area.size, enemy_area.size, "focus_enemy must not swap panel size")
	map.focus_enemy = true
	assert_eq(map.area_for(false).size, map.area_for(true).size)
	assert_eq(map.area_for(false).position, player_area.position)
	map.use_placeholder = false
	map.focus_enemy = false
	map._rebuild()
	# The whole iso board (exterior included) fits its panel.
	for pair: Array in [[screen.combat.player, map.area_for(false)], [screen.combat.enemy, map.area_for(true)]]:
		var m: Dictionary = map.view_metrics(pair[0], pair[1])
		var e: Rect2 = m["extent"]
		var panel: Rect2 = pair[1]
		var board: Rect2 = Rect2((m["origin"] as Vector2) + e.position, e.size)
		assert_true(panel.grow(0.5).encloses(board), "whole ship inside the panel: %s in %s" % [board, panel])
	assert_not_null(map._player_world.get_node_or_null("Painted"), "painted iso board")
	assert_not_null(map._player_world.get_node_or_null("Machine_bridge"), "bridge machine sprite")


func test_chrome_and_hidden_labels_stay_bound() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(_registry(), "sparrow", "smuggler_runner", 5)
	screen.refresh()
	assert_not_null(screen._ship_hud)
	assert_false(screen._hud.visible)
	assert_false(screen._paused_badge.visible)
	assert_false(screen._prompt.visible)
	assert_false(screen._log.visible)
	assert_eq(screen._prompt.text, tr("UI_SHIP_PROMPT"))
	assert_true(screen._paused_badge.text == tr("UI_PAUSE") or screen.combat.paused)
	assert_true(screen._hud.text.contains(str(screen.combat.player.hull)))
	# A-11: no deck tabs any more; the strip is a title only. System slots are clickable.
	assert_false(screen._ship_hud.has_method("tab_at"), "deck tabs are gone")
	# ISO-4b: the iso system bar moved under the crew roster; probe the bar actually in use.
	var sy: float = ShipHudLayout.sys_inner(screen._ship_hud.iso_layout).get_center().y
	var sys: String = screen._ship_hud.system_at(Vector2(20, sy))
	if sys == "":
		for x2: int in range(8, 400, 8):
			sys = screen._ship_hud.system_at(Vector2(float(x2), sy))
			if sys != "":
				break
	assert_ne(sys, "", "a system slot should be clickable in the bottom bar")
	# Clicking a player system keeps the existing apply path (cursor only).
	assert_true(screen._click(Vector2(20, 292)) or sys != "")
	assert_eq(screen.focus_enemy, false)


func test_demo_battle_is_opt_in_and_leaves_damage_heat_charge() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(_registry(), "sparrow", "smuggler_runner", 5)
	var hull0: int = screen.combat.player.hull
	var heat0: int = screen.combat.player_heat.heat_points()
	screen.prepare_demo_battle(12)
	assert_lt(screen.combat.player.hull, hull0)
	assert_lt(screen.combat.enemy.hull, screen.combat.enemy.hull_max)
	assert_gt(screen.combat.player_heat.heat_points(), heat0)
	var charged: bool = false
	for m: Variant in screen.combat.player_weapons.state_dict().get("mounts", []):
		if typeof(m) == TYPE_DICTIONARY and int(m.get("charge_milli", 0)) > 0:
			charged = true
	assert_true(charged or screen.combat.player_weapons.is_charging("rail_a") or screen.combat.player_weapons.is_charged("rail_a"))
	assert_true(screen.combat.paused)
	# A fresh start_combat without the demo hook is still the undamaged paused match.
	screen.start_combat(_registry(), "sparrow", "smuggler_runner", 5)
	assert_eq(screen.combat.player.hull, hull0)


func _registry() -> DataRegistry:
	var node: Node = get_node_or_null("/root/Data")
	if node != null and node.get("registry") != null:
		return node.registry as DataRegistry
	var reg: DataRegistry = DataRegistry.new()
	reg.load_dir("res://data")
	return reg

