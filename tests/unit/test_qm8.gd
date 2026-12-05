extends GutTest
## Art-QM-8: the thin phosphor-green CQB HUD on the top-down board: corner plates only (the board
## gets the whole screen), every button / hotkey / click path unchanged, and a shot tooltip that
## stays off the target, the other figures and the line of fire. The `--cqb-iso` fallback keeps
## the ISO-6 HUD. Visual only.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	CqbMapView.force_iso = false
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen(enemies: Array = [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]) -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": enemies})
	s._select("cap")
	return s


func _hud(s: Control) -> CqbThinHud:
	return s.iso_hud() as CqbThinHud


# ----------------------------------------------------------------- layout ----

func test_top_down_uses_the_thin_hud_and_iso_keeps_the_old_one() -> void:
	var s: Control = _screen()
	assert_true(s.iso_hud() is CqbThinHud)
	assert_true(s.uses_iso_hud())
	assert_true(s.iso_hud().visible)
	CqbMapView.force_iso = true
	var s2: Control = _screen()
	CqbMapView.force_iso = false
	assert_false(s2.iso_hud() is CqbThinHud, "--cqb-iso keeps the ISO-6 HUD")
	assert_true(s2.iso_hud() is CqbIsoHud)


func test_board_area_is_the_whole_screen_and_plates_stay_in_the_corners() -> void:
	var view: Vector2 = Vector2(640, 360)
	var old_free: Rect2 = CqbIsoBoard.free_rect(view)
	var free: Rect2 = CqbTopBoard.free_rect(view)
	assert_gt(free.get_area(), old_free.get_area() * 1.8, "the board area is far larger than before")
	assert_gte(free.get_area(), view.x * view.y * 0.95, "almost the whole 640x360 screen")
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	var screen_r: Rect2 = Rect2(Vector2.ZERO, view)
	var panels: Array[Rect2] = hud.panels()
	for r: Rect2 in panels:
		assert_true(screen_r.encloses(r), "on screen: %s" % r)
	# The ISO-6 panels covered 43% of the screen (99k of 230k px); the thin plates under 60% of
	# that (Art-QM-8b adds the part readout plate, about 3%).
	assert_lt(hud.covered_fraction(), 0.25, "the plates cover a small part of the screen")
	# The middle of the screen belongs to the board, and the plates do not overlap each other.
	for r: Rect2 in panels:
		assert_false(r.has_point(view * 0.5), "centre stays free")
	for i: int in panels.size():
		for j: int in range(i + 1, panels.size()):
			assert_false(panels[i].intersects(panels[j]), "%s vs %s" % [panels[i], panels[j]])
	# Each corner has a plate.
	for corner: Vector2 in [Vector2(6, 6), Vector2(634, 6), Vector2(6, 354), Vector2(634, 354)]:
		var hit: bool = false
		for r: Rect2 in panels:
			hit = hit or r.has_point(corner)
		assert_true(hit, "corner %s" % corner)
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	var o: Vector2 = board.snap_camera(view)
	var sb: Rect2 = Rect2(o + board.seen_bounds().position * float(board.zoom), board.seen_bounds().size * float(board.zoom))
	assert_true(Rect2(Vector2.ZERO, view).encloses(sb), "the seen map sits on screen")


func test_mouse_passes_through_the_gaps_between_plates() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	assert_false(hud._has_point(Vector2(320, 180)), "board area is not eaten by the HUD")
	assert_true(hud._has_point(CqbThinHud.TL_R.get_center()))
	assert_true(hud._has_point(CqbThinHud.END_R.get_center()))
	assert_eq((s.get_node("%MapView") as Control).mouse_filter, Control.MOUSE_FILTER_STOP)


# ---------------------------------------------------------------- buttons ----

func test_button_hit_areas_run_the_same_commands_as_the_keys() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	assert_eq(hud.hit_at(CqbThinHud.NEXT_R.get_center()), "next")
	assert_eq(hud.hit_at(CqbThinHud.END_R.get_center()), "end")
	assert_eq(hud.hit_at(CqbThinHud.NEXT_R.position + Vector2(1, 1)), "next")
	assert_eq(hud.hit_at(CqbThinHud.END_R.end - Vector2(1, 1)), "end")
	assert_eq(hud.hit_at(Vector2(320, 180)), "")
	for i: int in hud.items().size():
		assert_eq(hud.hit_at(hud.action_rect(i).get_center()), "action:%d" % i)
	for k: int in 3:
		assert_eq(hud.hit_at(hud.stance_rect(k).get_center()), "stance:" + hud._stance_ids()[k])
	var cs: Array[CqbUnit] = hud.crew()
	for j: int in cs.size():
		assert_eq(hud.hit_at(hud.roster_rect(j).get_center()), "unit:" + cs[j].id)
	# Hit areas are inside their plates and big enough to click.
	for r: Rect2 in [CqbThinHud.NEXT_R, CqbThinHud.END_R, hud.roster_rect(0), hud.stance_rect(0), hud.action_rect(0)]:
		assert_gte(r.size.x, 24.0)
		assert_gte(r.size.y, 12.0)
	# Clicks: pick another crew member, change stance, next unit, end turn.
	assert_true(hud.click_at(hud.roster_rect(1).get_center()))
	assert_eq(s.selected_id, "gun")
	assert_true(hud.click_at(hud.stance_rect(0).get_center()))
	assert_eq(s.selected().stance, "stealth")
	assert_true(hud.click_at(CqbThinHud.NEXT_R.get_center()))
	assert_true(s.selected_id == "cap" or s.selected_id == "gun")
	var turn: int = s.battle.turn
	assert_true(hud.click_at(CqbThinHud.END_R.get_center()))
	assert_ne(s.battle.turn == turn and s.battle.side_to_act == CqbUnit.Side.PLAYER, true, "end turn ended the turn")


func test_real_mouse_events_reach_the_hud_buttons() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = hud.roster_rect(1).get_center()
	hud._gui_input(ev)
	assert_eq(s.selected_id, "gun")
	var mv: InputEventMouseMotion = InputEventMouseMotion.new()
	mv.position = CqbThinHud.END_R.get_center()
	hud._gui_input(mv)
	assert_eq(hud.hover, "end")


# ---------------------------------------------------------------- tooltip ----

func _tooltip_clear(s: Control) -> void:
	var hud: CqbThinHud = _hud(s)
	var r: Rect2 = hud.tooltip_rect()
	assert_gt(r.size.x, 0.0, "a shot preview shows a tooltip")
	assert_true(Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(r), "on screen: %s" % r)
	var map: CqbMapView = s.get_node("%MapView")
	var board: CqbTopBoard = map.top_board()
	for id: String in board.unit_ids():
		var spr: QmCrewSprite = board.unit_sprite(id)
		if not spr.visible:
			continue
		var br: Rect2 = board.rect_to_screen(spr.body_rect())  # through the camera (zoom + offset)
		br.position += map.position
		assert_false(r.intersects(br), "tooltip %s covers %s %s" % [r, id, br])
	var lof: Dictionary = board.line_of_fire()
	if not lof.is_empty():
		var a: Vector2 = board.to_screen(lof["from"] as Vector2) + map.position
		var z: Vector2 = board.to_screen(lof["to"] as Vector2) + map.position
		for i: int in 21:
			assert_false(r.has_point(a.lerp(z, float(i) / 20.0)), "line of fire crosses the tooltip")
	for p: Rect2 in hud.panels():
		assert_false(r.intersects(p), "tooltip over a HUD plate %s" % p)


func test_tooltip_stays_off_the_target_the_other_figures_and_the_line_of_fire() -> void:
	var s: Control = _screen()
	s.cursor = Vector2i(5, 3)
	s.refresh()
	(s.get_node("%MapView") as CqbMapView).settle()
	_tooltip_clear(s)
	var r1: Rect2 = _hud(s).tooltip_rect()
	var tgt: Vector2 = s.cell_anchor(Vector2i(5, 3))
	assert_false(r1.has_point(tgt), "not on the target")
	# The other hostile too, and the tooltip follows the cursor.
	s.cursor = Vector2i(7, 5)
	s.refresh()
	_tooltip_clear(s)
	assert_ne(_hud(s).tooltip_rect(), r1)


func test_tooltip_flips_away_from_the_screen_edge() -> void:
	var s: Control = _screen([{"enemy": "syndicate_thug", "cell": [1, 6]}])
	s.cursor = Vector2i(1, 6)
	s.refresh()
	(s.get_node("%MapView") as CqbMapView).settle()
	var hud: CqbThinHud = _hud(s)
	var r: Rect2 = hud.tooltip_rect()
	assert_gt(r.size.x, 0.0)
	assert_true(Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(r))
	assert_false(r.has_point(s.cell_anchor(Vector2i(1, 6))))


func test_no_tooltip_without_a_shot_preview() -> void:
	var s: Control = _screen()
	s.cursor = Vector2i(3, 2)
	s.refresh()
	assert_eq(_hud(s).tooltip_rect().size, Vector2.ZERO)


func test_thin_hud_never_changes_the_battle() -> void:
	var s: Control = _screen()
	var before: String = _state(s.battle)
	var hud: CqbThinHud = _hud(s)
	for i: int in 10:
		hud.hover = "action:0" if i % 2 == 0 else "end"
		hud.queue_redraw()
		hud.tooltip_rect()
		hud.covered_fraction()
	assert_eq(_state(s.battle), before)


func _state(b: CqbBattle) -> String:
	var out: Array = []
	for u: CqbUnit in b.units:
		out.append([u.id, u.cell, u.ap, u.move_left, u.ammo, u.dead, u.downed])
	return JSON.stringify(out)
