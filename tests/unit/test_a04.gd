extends GutTest
## Art-04 CQB HUD first slice.


func test_a04_line_cells_is_8_way() -> void:
	var cells: Array[Vector2i] = CqbPathPreview.line_cells(Vector2i(0, 0), Vector2i(3, 1))
	assert_eq(cells, [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)] as Array[Vector2i])
	assert_eq(CqbPathPreview.line_cells(Vector2i(2, 2), Vector2i(2, 2)).size(), 0)


func test_a04_path_cost_and_reach() -> void:
	var p: CqbPathPreview = CqbPathPreview.new()
	add_child_autofree(p)
	var cells: Array[Vector2i] = CqbPathPreview.line_cells(Vector2i(0, 0), Vector2i(7, 0))
	p.set_path(Vector2i(0, 0), cells, 2, 3)
	assert_eq(p.ap_cost(), 4, "7 cells at 2 per AP")
	assert_eq(p.reachable(), 6, "3 AP x 2 cells")
	p.set_path(Vector2i(0, 0), cells, 3, 4)
	assert_eq(p.ap_cost(), 3)
	assert_eq(p.reachable(), 7)


func test_a04_part_state() -> void:
	var inj: Array = [
		{"part": "left_arm", "type": "fracture", "stabilized": true},
		{"part": "left_arm", "type": "bleed", "stabilized": false},
		{"part": "head", "type": "fracture", "stabilized": true},
	]
	var arm: Dictionary = CqbUnitPanel.part_state(inj, "left_arm")
	assert_eq(str(arm["type"]), "bleed", "bleed wins over fracture on the same part")
	assert_false(bool(arm["stabilized"]))
	var head: Dictionary = CqbUnitPanel.part_state(inj, "head")
	assert_true(bool(head["stabilized"]))
	assert_eq(str(CqbUnitPanel.part_state(inj, "torso")["type"]), "")


func _scene() -> Node:
	var packed: PackedScene = load("res://game/scenes/art/a04.tscn")
	assert_not_null(packed)
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	return scene


func test_a04_scene_attack_preview() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	assert_gte((s.crew as Array).size(), 3)
	s.cursor_cell = s.cell_of(s._firers[1].position)
	s._refresh()
	assert_eq(s.cursor.mode, CqbCellCursor.Mode.ATTACK)
	assert_true(s.tooltip.visible)
	assert_between(s.tooltip.pct, 5, 95)
	assert_eq(s.unit_panel.preview_ap, 2, "carbine shot previews 2 AP")


func test_a04_scene_move_out_of_reach_is_invalid() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var u: CqbUnit = s.selected_unit()
	s.cursor_cell = Vector2i(13, 6)
	s._refresh()
	var need: int = CqbPathPreview.line_cells(u.cell, Vector2i(13, 6)).size()
	if need > u.ap * 2:
		assert_eq(s.cursor.mode, CqbCellCursor.Mode.INVALID)
	s.cursor_cell = u.cell + Vector2i(1, 0)
	s._refresh()
	assert_eq(s.cursor.mode, CqbCellCursor.Mode.MOVE)
	assert_false(s.tooltip.visible)


func test_a04_stance_locks_after_acting() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var u: CqbUnit = s.selected_unit()
	assert_true(s.change_stance(1), "normal -> sprint at turn start")
	assert_eq(u.stance, "sprint")
	assert_eq(u.ap, 4)
	u.acted_this_turn = true
	assert_false(s.change_stance(-1), "stance is locked once the unit acted")
	assert_eq(u.stance, "sprint")


func test_a04_action_items_follow_state() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var items: Array[Dictionary] = s.action_items()
	var by_id: Dictionary = {}
	for it: Dictionary in items:
		by_id[str(it["id"])] = it
	assert_true(bool(by_id["first_aid"]["enabled"]), "crew 1 has an untreated bleed")
	assert_false(bool(by_id["door"]["enabled"]))
	s.selected_unit().ap = 1
	items = s.action_items()
	assert_false(bool(items[0]["enabled"]), "shoot needs 2 AP")
