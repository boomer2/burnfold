extends GutTest
## Art-QM zoom + camera on the top-down CQB board: whole-number zoom (1x-3x, default 2x) with
## screen <-> tile mapping that goes through the camera, a camera that centres and eases after the
## selected unit, hand panning, clamping to the map plus a margin, small maps centred. The iso
## fallback is untouched. Visual only: nothing here changes the battle.

const MAP: String = "m1_three_rooms"
const VIEW: Vector2 = Vector2(640, 360)

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func before_each() -> void:
	CqbMapView.force_iso = false
	CqbTopBoard.start_zoom = 2


func after_each() -> void:
	CqbMapView.force_iso = false
	CqbTopBoard.start_zoom = 2


func _screen() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]})
	s._select("cap")
	return s


func _map(s: Control) -> CqbMapView:
	return s.get_node("%MapView") as CqbMapView


## Screen position of a unit's body centre.
func _body_at(map: CqbMapView, board: CqbTopBoard, id: String) -> Vector2:
	return map.position + board.to_screen(board.unit_sprite(id).position - Vector2(0, CqbTopBoard.CHEST))


## Visual-only test setup: stand a unit on another cell (the figures follow on refresh).
func _place(s: Control, id: String, cell: Vector2i) -> void:
	s.battle.unit(id).cell = cell
	s.refresh()
	_map(s).settle()


func _wheel(map: CqbMapView, up: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	e.position = Vector2(320, 180)
	map._gui_input(e)


func _key(code: Key, shift: bool = false) -> InputEventKey:
	var k: InputEventKey = InputEventKey.new()
	k.keycode = code
	k.pressed = true
	k.shift_pressed = shift
	return k


# --------------------------------------------------------------------- zoom ----

func test_default_zoom_is_2x_whole_pixels_with_nearest_filtering() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	assert_eq(map.zoom_level(), 2)
	assert_eq(board.scale, Vector2(2, 2), "16px tiles are 32 screen px")
	assert_eq(board.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(map.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	for i: int in 40:
		map._process(0.03)
		assert_eq(board.position, board.position.round(), "camera sits on whole pixels")
	assert_eq(board.scale, board.scale.round(), "scale is a whole number")


func test_screen_and_tile_mapping_at_every_zoom() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	for z: int in [1, 2, 3]:
		map.set_zoom_level(z)
		assert_eq(map.zoom_level(), z)
		map.settle()
		assert_eq(board.position, board.position.round())
		for c: Vector2i in [Vector2i(2, 2), Vector2i(6, 1), Vector2i(1, 6), Vector2i(12, 5), Vector2i(20, 4)]:
			var centre: Vector2 = board.position + CqbTopBoard.cell_center(c) * float(z)
			assert_eq(map.cell_to_view(c), centre, "centre of %s at %dx" % [c, z])
			assert_eq(map.cell_at(centre), c, "%s at %dx" % [c, z])
			var tl: Vector2 = board.position + Vector2(c * 16) * float(z)
			assert_eq(map.cell_at(tl + Vector2(1, 1)), c, "top-left pixel of %s at %dx" % [c, z])
			assert_eq(map.cell_at(tl + Vector2(16 * z - 1, 16 * z - 1) - Vector2(0.01, 0.01)), c, "bottom-right of %s at %dx" % [c, z])
			assert_eq(map.cell_at(tl - Vector2(1, 0)).x, c.x - 1, "one px left is the next tile")
			assert_eq(board.to_board(board.to_screen(Vector2(37, 11))), Vector2(37, 11))
		assert_eq(s.cell_anchor(Vector2i(4, 3)), map.position + map.cell_to_view(Vector2i(4, 3)))


func test_figures_are_picked_through_the_zoom() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	for z: int in [1, 2, 3]:
		map.set_zoom_level(z)
		map.settle()
		var spr: QmCrewSprite = board.unit_sprite(thug.id)
		assert_true(spr.visible)
		var found: bool = false
		for y: int in range(int(spr.body_rect().position.y), int(spr.position.y)):
			for x: int in range(int(spr.body_rect().position.x), int(spr.body_rect().end.x)):
				var p: Vector2 = Vector2(x, y) + Vector2(0.5, 0.5)
				if not found and spr.covers(p) and QmTilePainter.cell_at(p) != thug.cell:
					found = true
					assert_eq(map.cell_at(board.to_screen(p)), thug.cell, "a head over the tile above picks the thug at %dx" % z)
		assert_true(found)


func test_wheel_and_plus_minus_keys_zoom_between_1x_and_3x_clamped() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	_wheel(map, true)
	assert_eq(map.zoom_level(), 3)
	_wheel(map, true)
	assert_eq(map.zoom_level(), 3, "clamped at 3x")
	_wheel(map, false)
	_wheel(map, false)
	assert_eq(map.zoom_level(), 1)
	_wheel(map, false)
	assert_eq(map.zoom_level(), 1, "clamped at 1x")
	assert_true(s.camera_event(_key(KEY_EQUAL)))
	assert_eq(map.zoom_level(), 2)
	assert_true(s.camera_event(_key(KEY_KP_ADD)))
	assert_eq(map.zoom_level(), 3)
	assert_true(s.camera_event(_key(KEY_MINUS)))
	assert_true(s.camera_event(_key(KEY_KP_SUBTRACT)))
	assert_true(s.camera_event(_key(KEY_MINUS)))
	assert_eq(map.zoom_level(), 1)
	assert_eq(map.top_board().scale, Vector2(1, 1))
	assert_false(s.camera_event(_key(KEY_Q)), "other keys are left to the game")


func test_zoom_keeps_the_selected_unit_centred_and_the_new_board_remembers_it() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	map.set_zoom_level(3)
	assert_eq(CqbTopBoard.start_zoom, 3)
	var s2: Control = _screen()
	assert_eq(_map(s2).zoom_level(), 3, "the next battle opens at the last zoom")
	# A unit in the middle of the map stays in the middle of the view across zooms.
	_place(s, "cap", Vector2i(14, 3))
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	for z: int in [2, 3, 2]:
		map.set_zoom_level(z)
		assert_almost_eq(_body_at(map, board, "cap").x, free.get_center().x, 1.0, "x centred at %dx" % z)
	map.set_zoom_level(1)  # the whole map fits at 1x: it is centred instead
	var bb: Rect2 = board.camera_bounds()
	assert_almost_eq(board.position.x + bb.get_center().x, free.get_center().x, 1.0)


# ------------------------------------------------------------------- follow ----

func test_camera_centres_the_selected_unit_and_jumps_when_selection_changes() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	# Put the two crew far apart so the camera has to move between them.
	_place(s, "cap", Vector2i(12, 3))
	_place(s, "gun", Vector2i(19, 3))
	s._select("cap")
	map.settle()
	assert_almost_eq(_body_at(map, board, "cap").x, free.get_center().x, 1.0)
	var before: Vector2 = board.position
	s._select("gun")
	assert_false(board.is_manual())
	# The first frames pan quickly toward the new unit; it ends centred.
	map._process(0.05)
	assert_ne(board.position, before, "pans on the first frame")
	var prev: float = absf(_body_at(map, board, "gun").x - free.get_center().x)
	for i: int in 30:
		map._process(0.05)
	assert_lt(absf(_body_at(map, board, "gun").x - free.get_center().x), prev)
	assert_almost_eq(_body_at(map, board, "gun").x, free.get_center().x, 1.0, "gun centred")
	assert_true(board.camera_settled(VIEW))
	# next unit via the hotkey path and the roster path also re-centre.
	s.handle_action("cqb_next_unit")
	for i: int in 40:
		map._process(0.05)
	assert_eq(s.selected_id, "cap")
	assert_almost_eq(_body_at(map, board, "cap").x, free.get_center().x, 1.0)
	s.hud_command("unit:gun")
	for i: int in 40:
		map._process(0.05)
	assert_almost_eq(_body_at(map, board, "gun").x, free.get_center().x, 1.0)


func test_camera_follows_a_unit_that_moves_smoothly() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	_place(s, "cap", Vector2i(12, 3))
	var spr: QmCrewSprite = board.unit_sprite("cap")
	var xs: Array[float] = []
	# Walk the figure to the right: the camera trails it (no jump), never overshoots, ends centred.
	spr.go_to(CqbTopBoard.cell_center(Vector2i(14, 3)))
	for i: int in 60:
		spr.step(0.05)
		map._process(0.05)
		xs.append(board.position.x)
	for i: int in range(1, xs.size()):
		assert_lte(xs[i], xs[i - 1] + 0.001, "camera only moves one way while the unit walks right")
	assert_almost_eq(_body_at(map, board, "cap").x, free.get_center().x, 1.0)
	for x: float in xs:
		assert_eq(x, roundf(x), "whole pixels every frame")


func test_enemy_turn_looks_at_a_visible_enemy_then_returns_to_the_squad() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	_place(s, "cap", Vector2i(4, 3))
	s.battle.unit("syndicate_thug_0").cell = Vector2i(22, 3)
	s.seen_cells[Vector2i(22, 3)] = true
	s.refresh()
	map.settle()
	board.unit_sprite("syndicate_thug_0").visible = true
	map.look_at_unit("syndicate_thug_0")
	for i: int in 8:
		map._process(0.05)
	assert_lt(absf(_body_at(map, board, "syndicate_thug_0").x - free.get_center().x), 120.0, "pans toward the enemy")
	for i: int in 60:
		map._process(0.05)
	var cap_focus: Vector2 = board.unit_sprite("cap").position - Vector2(0, CqbTopBoard.CHEST)
	assert_eq(board.focus_point(), cap_focus, "the focus is the selected unit again")
	assert_eq(board.position, board.camera_offset(cap_focus, VIEW), "camera is back on the squad")
	assert_false(board._look_left > 0.0)
	# An unknown id is ignored.
	map.look_at_unit("nobody")


# ---------------------------------------------------------- manual panning ----

func test_hand_panning_moves_the_camera_and_any_key_or_selection_recentres() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	_place(s, "cap", Vector2i(10, 3))
	var home: Vector2 = board.position
	# Shift + arrow / WASD (the plain keys still move the cursor).
	assert_true(s.camera_event(_key(KEY_RIGHT, true)))
	assert_true(board.is_manual())
	assert_lt(board.position.x, home.x, "panned right")
	assert_true(s.camera_event(_key(KEY_A, true)))
	assert_true(s.camera_event(_key(KEY_A, true)))
	assert_gt(board.position.x, home.x - s.PAN_STEP + 1.0, "panned back left past the start")
	assert_false(s.camera_event(_key(KEY_RIGHT, false)), "plain arrows are the cursor's")
	# A game key brings it back.
	assert_true(s.camera_event(_key(KEY_DOWN, true)))
	assert_true(board.is_manual())
	var ev: InputEventAction = InputEventAction.new()
	ev.action = "cqb_cancel"
	ev.pressed = true
	assert_true(s.handle_event(ev))
	assert_false(board.is_manual(), "any game key re-centres")
	for i: int in 40:
		map._process(0.05)
	assert_eq(board.position, home)
	# So does a selection change.
	map.pan_by(Vector2(-60, 0))
	assert_true(board.is_manual())
	s._select("gun")
	assert_false(board.is_manual())


func test_middle_drag_and_edge_pan() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	_place(s, "cap", Vector2i(14, 3))
	var home: Vector2 = board.position
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_MIDDLE
	down.pressed = true
	down.position = Vector2(300, 200)
	map._gui_input(down)
	var mv: InputEventMouseMotion = InputEventMouseMotion.new()
	mv.position = Vector2(260, 200)
	mv.relative = Vector2(-40, 0)
	map._gui_input(mv)
	assert_eq(board.position.x, home.x - 40.0, "the map follows the drag 1:1")
	assert_true(board.is_manual())
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_MIDDLE
	up.pressed = false
	map._gui_input(up)
	mv.relative = Vector2(-40, 0)
	map._gui_input(mv)
	assert_eq(board.position.x, home.x - 40.0, "released: motion no longer drags")
	# Edge-pan: the pointer on the screen edge slides the map toward that edge; the middle does not.
	assert_eq(map.edge_pan_dir(Vector2(320, 180)), Vector2.ZERO)
	assert_eq(map.edge_pan_dir(Vector2(1, 180)), Vector2(1, 0))
	assert_eq(map.edge_pan_dir(Vector2(639, 180)), Vector2(-1, 0))
	assert_eq(map.edge_pan_dir(Vector2(320, 0)), Vector2(0, 1))
	assert_eq(map.edge_pan_dir(Vector2(320, 359)), Vector2(0, -1))
	assert_eq(map.edge_pan_dir(Vector2(0, 0)), Vector2(1, 1))
	# It only runs after the pointer was seen moving over the map.
	var before: Vector2 = board.position
	map._pointer_in = false
	map._edge_pan(0.1)
	assert_eq(board.position, before)
	map._pointer_in = true
	map.pan_by(map.edge_pan_dir(Vector2(1, 180)) * CqbMapView.EDGE_SPEED * 0.1)
	assert_gt(board.position.x, before.x, "the map slides toward the left edge")


# ----------------------------------------------------------------- clamping ----

func test_camera_clamps_to_the_map_plus_a_margin() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var b: Rect2 = board.camera_bounds()
	assert_eq(b, board.ext.grow(CqbTopBoard.CAM_MARGIN))
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	map.set_zoom_level(3)
	assert_gt(b.size.x * 3.0, free.size.x, "the map is wider than the view at 3x")
	map.pan_by(Vector2(100000, 100000))
	assert_lte(board.position.x + b.position.x * 3.0, free.position.x + 0.5, "left edge of the map plus margin")
	map.pan_by(Vector2(-100000, 0))
	assert_gte(board.position.x + b.end.x * 3.0, free.end.x - 0.5, "right edge of the map plus margin")
	# Following a unit placed at the very edge stays inside the bounds too.
	_place(s, "cap", Vector2i(0, 0))
	assert_lte(board.position.x + b.position.x * 3.0, free.position.x + 0.5)
	assert_lte(board.position.y + b.position.y * 3.0, free.position.y + 0.5)
	var far: Vector2i = Vector2i(board.battle.grid.width - 1, board.battle.grid.height - 1)
	_place(s, "cap", far)
	assert_gte(board.position.x + b.end.x * 3.0, free.end.x - 0.5)
	assert_gte(board.position.y + b.end.y * 3.0, free.end.y - 0.5)


func test_small_maps_are_centred_not_stuck_in_a_corner() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var free: Rect2 = CqbTopBoard.free_rect(VIEW)
	map.set_zoom_level(1)
	var b: Rect2 = board.camera_bounds()
	assert_lt(b.size.x, free.size.x, "30 columns plus margin fit at 1x")
	# Wherever the unit is, a map that fits keeps its centre at the view centre.
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(14, 3), Vector2i(29, 7)]:
		_place(s, "cap", cell)
		var r: Rect2 = Rect2(board.position + b.position, b.size)
		assert_almost_eq(r.get_center().x, free.get_center().x, 1.0, "x centred (%s)" % cell)
		assert_almost_eq(r.get_center().y, free.get_center().y, 1.0, "y centred (%s)" % cell)
	# Panning cannot push a map that fits off centre either.
	map.pan_by(Vector2(80, 80))
	var r2: Rect2 = Rect2(board.position + b.position, b.size)
	assert_almost_eq(r2.get_center().x, free.get_center().x, 1.0)
	# A tiny map, at any zoom, is centred on both axes.
	board.ext = Rect2(0, 0, 96, 64)
	for z: int in [1, 2, 3]:
		map.set_zoom_level(z)
		map.settle()
		var bb: Rect2 = board.camera_bounds()
		var rr: Rect2 = Rect2(board.position + bb.position * float(z), bb.size * float(z))
		assert_almost_eq(rr.get_center().x, free.get_center().x, 1.0, "tiny map x at %dx" % z)
		assert_almost_eq(rr.get_center().y, free.get_center().y, 1.0, "tiny map y at %dx" % z)


# ------------------------------------------------- mouse after zoom and pan ----

func test_hover_click_and_tooltip_go_through_the_camera_after_zoom_and_pan() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var board: CqbTopBoard = map.top_board()
	var hovered: Array[Vector2i] = []
	var clicked: Array[Vector2i] = []
	map.cell_hovered.connect(func(c: Vector2i) -> void: hovered.append(c))
	map.cell_clicked.connect(func(c: Vector2i) -> void: clicked.append(c))
	for step: int in 3:
		if step == 1:
			map.pan_by(Vector2(-37, 11))
		elif step == 2:
			map.set_zoom_level(3)
			map.pan_by(Vector2(20, -9))
		hovered.clear()
		clicked.clear()
		var c: Vector2i = Vector2i(6, 4)
		var at: Vector2 = map.cell_to_view(c) + Vector2(3, -2)
		var mv: InputEventMouseMotion = InputEventMouseMotion.new()
		mv.position = at
		map._gui_input(mv)
		var bt: InputEventMouseButton = InputEventMouseButton.new()
		bt.button_index = MOUSE_BUTTON_LEFT
		bt.pressed = true
		bt.position = at
		map._gui_input(bt)
		assert_eq(hovered, [c] as Array[Vector2i], "hover at step %d" % step)
		assert_eq(clicked, [c] as Array[Vector2i], "click at step %d" % step)
	# Tooltip on a target stays on screen and off the target, at 3x after panning.
	s._select("gun")
	s.cursor = Vector2i(5, 3)
	s.refresh()
	var hud: CqbThinHud = s.iso_hud() as CqbThinHud
	var r: Rect2 = hud.tooltip_rect()
	if r.size.x > 0.0:
		assert_true(Rect2(Vector2.ZERO, VIEW).encloses(r), "on screen %s" % r)
		assert_false(r.has_point(s.cell_anchor(Vector2i(5, 3))), "off the target")


func test_hud_plates_stay_fixed_in_screen_space_while_the_camera_moves() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var hud: CqbThinHud = s.iso_hud() as CqbThinHud
	var before: Array[Rect2] = hud.panels()
	map.set_zoom_level(3)
	map.pan_by(Vector2(-200, 50))
	assert_eq(hud.panels(), before)
	var plate: Vector2 = before[0].get_center()
	assert_true(hud._has_point(plate), "plates still take the clicks")
	assert_false(hud._has_point(VIEW * 0.5), "the gaps pass them to the board")


# ------------------------------------------------------------- iso fallback ----

func test_iso_fallback_is_unscaled_and_ignores_zoom_input() -> void:
	CqbMapView.force_iso = true
	var s: Control = _screen()
	CqbMapView.force_iso = false
	var map: CqbMapView = _map(s)
	assert_true(map.is_iso())
	assert_eq(map.zoom_level(), 1)
	assert_eq(map.board().scale, Vector2(1, 1))
	_wheel(map, true)
	assert_eq(map.zoom_level(), 1)
	assert_false(s.camera_event(_key(KEY_EQUAL)))
	map.zoom_by(1)
	map.recentre()
	map.look_at_unit("cap")
	map.ensure_cursor_visible()
	map.pan_by(Vector2(10, 10))
	assert_eq(map.board().scale, Vector2(1, 1))
	assert_false(s.iso_hud() is CqbThinHud)


func test_camera_never_changes_the_battle() -> void:
	var s: Control = _screen()
	var map: CqbMapView = _map(s)
	var before: String = JSON.stringify(s.battle.state_dict())
	for z: int in [1, 3, 2]:
		map.set_zoom_level(z)
		map.pan_by(Vector2(-30, 12))
		map.recentre()
		map.look_at_unit("syndicate_thug_0")
		for i: int in 10:
			map._process(0.05)
	assert_eq(JSON.stringify(s.battle.state_dict()), before)
