extends GutTest
## Art-04b CQB HUD second slice: wheel, mouse, buttons, log, kit, portrait, alarm, fixes.


func _scene() -> Node:
	var packed: PackedScene = load("res://game/scenes/art/a04.tscn")
	var scene: Node = packed.instantiate()
	add_child_autofree(scene)
	return scene


func _items(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in n:
		out.append({"id": "a%d" % i, "label_key": "CQB_ACTION_SHOOT", "ap": 1, "enabled": true, "hotkey": str(i + 1)})
	return out


func test_a04b_wheel_directions() -> void:
	var w: CqbActionWheel = CqbActionWheel.new()
	add_child_autofree(w)
	w.open(_items(5), Vector2(320, 180))
	assert_eq(w.pick_dir(Vector2(0, -1)), 0, "up = first item")
	assert_eq(w.pick_dir(Vector2(1, 0)), 1, "right = second")
	assert_eq(w.pick_dir(Vector2(-1, 0)), 4, "left = last")
	assert_eq(w.pick_dir(Vector2(0.1, 0.1)), 4, "inside the deadzone keeps the selection")
	assert_eq(w.seg_at(w.center + Vector2(0, -40)), 0)
	assert_eq(w.seg_at(w.center), -1, "the hub is not a segment")


func test_a04b_wheel_stays_above_bottom_hud() -> void:
	var w: CqbActionWheel = CqbActionWheel.new()
	add_child_autofree(w)
	w.open(_items(5), Vector2(20, 350))
	assert_lte(w.center.y + CqbActionWheel.LABEL_R + 26.0, 360.0 - CqbActionWheel.BOTTOM_HUD)
	assert_gte(w.center.x, 120.0)


func test_a04b_wheel_opens_and_picks() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var u: CqbUnit = s.selected_unit()
	s.open_wheel()
	assert_true(s.wheel.is_open)
	assert_false(s.tooltip.visible, "the wheel hides the shot tooltip")
	var before: int = s.log_panel.lines.size()
	s.close_wheel()
	assert_true(s.pick_action(1), "reload")
	assert_eq(u.ammo, 20)
	assert_true(u.acted_this_turn)
	assert_eq(s.log_panel.lines.size(), before + 1)


func test_a04b_buttons_by_mouse() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var t0: int = s.turn
	s.selected_unit().ap = 0
	var endc: Vector2 = s.end_button.position + s.end_button.size * 0.5
	assert_eq(s.click_at(endc), "end_turn")
	assert_eq(s.turn, t0 + 1)
	assert_eq(s.selected_unit().ap, 3, "AP refilled for the new turn")
	assert_eq(str(s.log_panel.lines[-1]["kind"]), "turn")
	var nextc: Vector2 = s.next_button.position + s.next_button.size * 0.5
	assert_eq(s.click_at(nextc), "next_unit")
	assert_eq(s.selected_i, 1)
	s.hover_at(endc)
	assert_true(s.end_button.hovered)
	assert_false(s.next_button.hovered)


func test_a04b_mouse_hover_and_click_cells() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var c: Vector2i = Vector2i(9, 5)
	s.hover_at(s.screen_of_cell(c))
	assert_eq(s.cursor_cell, c, "hover moves the cursor")
	assert_eq(s.cell_at_screen(Vector2(2, 100)), Vector2i(-1, -1))
	var u: CqbUnit = s.selected_unit()
	var step: Vector2i = u.cell + Vector2i(1, 0)
	assert_eq(s.click_at(s.screen_of_cell(step)), "cursor")
	assert_eq(s.click_at(s.screen_of_cell(step)), "confirm", "second click on the cursor cell confirms")
	assert_eq(u.cell, step)
	assert_eq(str(s.log_panel.lines[-1]["kind"]), "move")
	# clicking another crew member selects them
	var other: CqbUnit = s.crew[2]
	assert_eq(s.click_at(s.screen_of_cell(other.cell)), "select")
	assert_eq(s.selected_i, 2)


func test_a04b_stance_chip_click() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var p: Vector2 = s.unit_panel.position + Vector2(9, 26)
	assert_eq(s.unit_panel.stance_at(p - s.unit_panel.position), "stealth")
	assert_eq(s.click_at(p), "stance")
	assert_eq(s.selected_unit().stance, "stealth")


func test_a04b_slot_hover_and_click() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var r: Rect2 = s.action_bar.slot_rect(3)
	var p: Vector2 = s.action_bar.position + r.get_center()
	s.hover_at(p)
	assert_eq(s.action_bar.hover_i, 3)
	assert_eq(s.click_at(p), "slot")
	assert_eq(s.action_i, 3)


func test_a04b_cursor_is_a_floor_decal() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	assert_eq(s.cursor.z_index, 0, "cursor sorts with walls (y-sort), not over them")
	assert_eq(s.path.z_index, 0)
	assert_eq(s.cursor_ghost.z_index, 3)
	assert_lt(s.cursor_ghost.modulate.a, 0.5)
	var floors: int = 0
	for n: Node in s._world.get_children():
		if n is StackSprite and (n as StackSprite).sheet_id.begins_with("floor_"):
			floors += 1
			assert_eq((n as StackSprite).z_index, -1)
	assert_gt(floors, 50)


func test_a04b_tooltip_gap_at_half_zoom() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	s.cursor_cell = s.cell_of(s._firers[1].position)
	for z: float in [1.0, 0.5]:
		if z < 1.0:
			s._apply_zoom(z)
		s._refresh()
		var zs: float = s._world.get_global_transform().get_scale().x
		var half: float = 16.0 * zs
		var sc: Vector2 = s.screen_of_cell(s.cursor_cell)
		var cell: Rect2 = Rect2(sc - Vector2(half, half), Vector2(half, half) * 2.0)
		var tr_: Rect2 = Rect2(s.tooltip.position, s.tooltip.size)
		assert_false(tr_.intersects(cell), "tooltip covers the target at %sx" % z)
		var gap: float = minf(absf(tr_.position.x - cell.end.x), absf(cell.position.x - tr_.end.x))
		assert_lte(gap, 8.0, "tooltip gap at %sx is %s px" % [z, gap])


func test_a04b_alarm_overlay() -> void:
	var a: CqbAlarmOverlay = CqbAlarmOverlay.new()
	add_child_autofree(a)
	a.set_level(7)
	assert_eq(a.level, 3)
	for t: float in [0.0, 0.13, 0.25, 0.4]:
		a.set_time(t)
		assert_between(a.pulse(), 0.5, 1.0)
	a.reduce_motion = true
	assert_eq(a.pulse(), 1.0)
	a.reduce_motion = false
	a.set_level(1)
	assert_eq(a.pulse(), 1.0, "level 1 is static")


func test_a04b_log_wraps_and_trims() -> void:
	var lp: CqbLogPanel = CqbLogPanel.new()
	lp.size = Vector2(136, 130)
	add_child_autofree(lp)
	for i: int in CqbLogPanel.MAX_LINES + 5:
		lp.add_line("line %d" % i)
	assert_eq(lp.lines.size(), CqbLogPanel.MAX_LINES)
	assert_gt(lp.line_rows("Annabel Okonkwo hit Annabel Okonkwo (99)."), 1)


func test_a04b_portrait_status() -> void:
	var u: CqbUnit = CqbUnit.new()
	u.max_hp = 10
	u.hp = 10
	assert_eq(CqbPortrait.status_of(u), "ok")
	u.injuries = [{"part": "left_leg", "type": "fracture", "stabilized": true}]
	assert_eq(CqbPortrait.status_of(u), "injured")
	u.hp = 2
	assert_eq(CqbPortrait.status_of(u), "critical")


func test_a04b_layout_fits_every_language() -> void:
	var s: Node = _scene()
	await get_tree().process_frame
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n == null:
		pass_test("no L10n autoload")
		return
	for loc: String in ["en", "ko", "ja", "zh_Hans"]:
		l10n.set_locale(loc, false)
		s._refresh()
		var bar_end: float = s.action_bar.position.x + s.action_bar.size.x
		assert_lte(bar_end, s.next_button.position.x - 2.0, "%s: action bar runs into the buttons" % loc)
		for c: Control in [s.log_panel, s.inventory]:
			assert_gte(c.position.x, 497.0, "%s: right column over the room" % loc)
		for key: String in ["CQB_HUD_LOG", "CQB_HUD_INVENTORY", "CQB_ITEM_MAG", "CQB_HUD_WHEEL_HINT", "CQB_HUD_ALARM_BANNER"]:
			assert_ne(tr(key), key, "%s missing %s" % [loc, key])
	l10n.set_locale("en", false)
