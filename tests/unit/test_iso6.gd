extends GutTest
## ISO-6: CQB art polish and the iso CQB HUD. Thin rails for low walls with door posts on the
## same line, room fixtures and room cover, the boarded hull's palette, dotted redraw of hidden
## overlays, hit / miss shot effects, kneel / bound / reload poses, eased camera, and the HUD in
## our ISO-4b panel style (unit card, squad strip, actions, log, top bar, framed tooltip).

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	# Art-QM-1: the top-down board is the default; these tests cover the old iso board.
	CqbMapView.force_iso = true
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen(squad: Array = [], enemies: Array = [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]) -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	if squad.is_empty():
		squad = [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"},
			{"id": "doc", "species": "human", "weapon": "pistol"}]
	s.start_battle(reg, MAP, 5, squad, {"contract": "dead_or_alive", "enemies": enemies})
	s._select("cap")
	return s


func _map(s: Control) -> Control:
	return s.get_node("%MapView")


func _grid() -> CqbGrid:
	return CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]).grid


func _opaque(img: Image) -> int:
	var n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


# ------------------------------------------------------------------- art ----

func test_deck_takes_the_boarded_hull_palette() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	var foe: Image = IsoCqbPainter.floor_image(g, tw)["image"]
	var own: Image = IsoCqbPainter.floor_image(g, tw, IsoCqbPainter.HULL_OWN)["image"]
	assert_ne(foe.get_data(), own.get_data(), "foe and own decks differ")
	assert_eq(IsoCqbPainter.palette(IsoCqbPainter.HULL_FOE), IsoShipPainter.PAL_ENEMY)
	assert_eq(IsoCqbPainter.palette(IsoCqbPainter.HULL_OWN), IsoShipPainter.PAL_PLAYER)
	var s: Control = _screen()
	var map: Control = _map(s)
	assert_eq(map.iso_board().hull, IsoCqbPainter.HULL_FOE, "bounty boardings happen on the other ship")
	var before: Image = (map.iso_board().get_node("Floor") as Sprite2D).texture.get_image()
	map.hull = IsoCqbPainter.HULL_OWN
	var after: Image = (map.iso_board().get_node("Floor") as Sprite2D).texture.get_image()
	assert_ne(before.get_data(), after.get_data())


func test_low_walls_are_thin_rails_joined_to_their_neighbours() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	assert_eq(IsoCqbPainter.wall_links(g, Vector2i(9, 2)), [Vector2i(0, -1), Vector2i(0, 1)] as Array[Vector2i], "partition runs along y")
	var corner: Array[Vector2i] = IsoCqbPainter.wall_links(g, Vector2i(29, 7))
	assert_true(corner.has(Vector2i(-1, 0)) and corner.has(Vector2i(0, -1)))
	for r: Rect2 in IsoCqbPainter.rail_rects([Vector2i(0, -1), Vector2i(0, 1)]):
		assert_gte(r.position.x, IsoCqbPainter.RAIL_T0 - 0.001)
		assert_lte(r.end.x, IsoCqbPainter.RAIL_T1 + 0.001, "a straight rail keeps its thickness")
	assert_lt(IsoCqbPainter.RAIL_T1 - IsoCqbPainter.RAIL_T0, 0.4, "rails are about a third of a cell")
	# The thin rail covers far less of the cell than a full-cell block of the same height would.
	var low: Image = IsoCqbPainter.wall_image(g, Vector2i(9, 2), tw)["image"]
	var hi: Image = IsoCqbPainter.wall_image(g, Vector2i(5, 0), tw)["image"]
	assert_lt(low.get_used_rect().size.y, hi.get_used_rect().size.y - 12)
	var h: Dictionary = IsoCqbPainter.heights(tw)
	assert_lt(int(h["wall_lo"]), IsoCrewPainter.body_h(tw) / 3, "low rails stay well under the crew")


func test_partition_door_is_a_low_gate_on_the_rail_line() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	var d: Vector2i = Vector2i(9, 3)
	assert_false(IsoCqbPainter.door_is_high(g, d), "the partition is low, so is its door")
	var art: Dictionary = IsoCqbPainter.door_image(g, d, tw, false)
	assert_false(bool(art["high"]))
	var h: Dictionary = IsoCqbPainter.heights(tw)
	assert_lt(int(h["door_lo"]), int(h["door"]))
	assert_gt(int(h["door_lo"]), int(h["wall_lo"]), "posts stand a little above the rail")
	assert_lte((art["image"] as Image).get_used_rect().size.y, tw / 2 + int(h["door_lo"]) + 6)
	assert_ne((art["image"] as Image).get_data(), (IsoCqbPainter.door_image(g, d, tw, true)["image"] as Image).get_data())


func test_back_walls_carry_room_fixtures_and_cover_follows_the_room() -> void:
	var g: CqbGrid = _grid()
	var tw: int = IsoCqbPainter.TW
	var found: Dictionary = {}
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			if g.kind_at(c) != CqbGrid.Kind.WALL:
				continue
			var fx: String = str(IsoCqbPainter.wall_image(g, c, tw).get("fixture", ""))
			if fx != "":
				assert_true(IsoCqbPainter.wall_is_high(g, c), "fixtures only on back walls: %s" % str(c))
				found[fx] = IsoCqbPainter.room_near(g, c)
	for want: String in ["screen_bank", "life_support", "lockers", "oxygen_tanks"]:
		assert_true(found.has(want), "fixture %s on the M1 deck" % want)
	assert_eq(str(found.get("screen_bank", "")), "bridge")
	assert_eq(str(found.get("life_support", "")), "crew_deck")
	assert_eq(str(found.get("oxygen_tanks", "")), "airlock")
	for x2: int in 30:
		var c2: Vector2i = Vector2i(x2, x2 % 7)
		assert_has([1, 3], IsoCqbPainter.cover_variant(c2, "bridge"))
		assert_has([4, 0], IsoCqbPainter.cover_variant(c2, "crew_deck"))
		assert_has([2, 0], IsoCqbPainter.cover_variant(c2, "airlock"))
	var locker: Dictionary = IsoCqbPainter.cover_image(Vector2i.ZERO, tw, "", IsoCqbPainter.HULL_FOE, true)
	var crate: Dictionary = IsoCqbPainter.cover_image(Vector2i.ZERO, tw, "airlock")
	assert_eq(int(locker["variant"]), IsoCqbPainter.COVER_LOCKER)
	assert_gt((locker["image"] as Image).get_used_rect().size.y, (crate["image"] as Image).get_used_rect().size.y + 8, "high cover is a tall locker")


func test_kneel_bound_and_reload_poses() -> void:
	for a: String in ["reload", "kneel", "bound"]:
		assert_true(IsoCrewPainter.ANIMS.has(a), a)
	var tw: int = IsoCqbPainter.TW
	var idle: Image = IsoCrewPainter.frame(true, tw, 1, "idle", 0)["image"]
	var kneel: Image = IsoCrewPainter.frame(true, tw, 1, "kneel", 0)["image"]
	var bound: Image = IsoCrewPainter.frame(true, tw, 1, "bound", 0)["image"]
	var r0: Image = IsoCrewPainter.frame(false, tw, 1, "reload", 0)["image"]
	var r1: Image = IsoCrewPainter.frame(false, tw, 1, "reload", 1)["image"]
	assert_gt(kneel.get_used_rect().position.y, idle.get_used_rect().position.y + 2, "kneeling is lower")
	assert_gt(bound.get_used_rect().position.y, idle.get_used_rect().position.y + 2)
	assert_ne(kneel.get_data(), bound.get_data(), "hands up vs hands behind")
	assert_ne(r0.get_data(), r1.get_data(), "the magazine moves")
	assert_ne(r0.get_data(), IsoCrewPainter.frame(false, tw, 1, "idle", 0)["image"].get_data())
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	assert_eq(board.pose_for(thug), "idle")
	thug.surrendered = true
	assert_eq(board.pose_for(thug), "kneel")
	thug.restrained = true
	assert_eq(board.pose_for(thug), "bound")
	thug.knocked_out = true
	assert_eq(board.pose_for(thug), "dead", "down beats kneeling")


func test_reload_plays_its_own_pose_then_stands() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var cap: CqbUnit = s.battle.unit("cap")
	cap.ammo = 0
	s.refresh()
	s._apply(CqbAction.reload_weapon("cap"))
	var spr: IsoCrewSprite = board.unit_sprite("cap")
	assert_eq(spr.anim, "reload")
	board._process(CqbIsoBoard.RELOAD_SEC + 0.05)
	assert_eq(spr.anim, "idle")


func test_hit_and_miss_shots_look_different() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	var a: Vector2i = Vector2i(2, 2)
	var t: Vector2i = Vector2i(5, 3)
	var hit: Dictionary = board.shot_fx(a, t, true)
	var miss: Dictionary = board.shot_fx(a, t, false, 0)
	var miss2: Dictionary = board.shot_fx(a, t, false, 1)
	assert_eq(hit["to"], board.chest(t), "a hit ends on the target")
	var from: Vector2 = hit["from"]
	assert_gt((miss["to"] as Vector2).distance_to(from), (hit["to"] as Vector2).distance_to(from) + 8.0, "a miss flies past")
	assert_ne(miss["to"], miss2["to"], "misses kick to either side")
	assert_true(bool(hit["hit"]))
	assert_false(bool(miss["hit"]))
	# One effect per shot; it expires after SHOT_FX_SEC.
	s.cursor = Vector2i(5, 3)
	s.refresh()
	s.handle_action("cqb_confirm")
	assert_eq(board.effects().size(), 1)
	board._process(CqbIsoBoard.SHOT_FX_SEC + 0.05)
	assert_eq(board.effects().size(), 0)
	board.preview_shot_fx(a, t, false)
	board._process(5.0)
	assert_eq(board.effects().size(), 1, "preview effects stay for screenshots")


func test_path_hidden_by_cover_is_redrawn_dotted_on_top() -> void:
	var s: Control = _screen()
	var board: CqbIsoBoard = _map(s).iso_board()
	board.settle()
	# The bridge cover in front of row y = 2 hides the captain's cell and the next one.
	var behind: Vector2 = Iso.cell_center(Vector2i(3, 2), board.tw)
	assert_true(board.occluded(behind, behind.y))
	assert_false(board.occluded(Iso.cell_center(Vector2i(2, 5), board.tw), Iso.cell_center(Vector2i(2, 5), board.tw).y))
	s.cursor = Vector2i(6, 2)
	s.refresh()
	assert_false(s.path_preview().is_empty())
	assert_gt(board.hidden_path_pixels(), 0, "the part behind the crates shows dotted")
	s.cursor = Vector2i(2, 4)
	s.refresh()
	assert_eq(board.hidden_path_pixels(), 0, "an open path needs no redraw")


func test_camera_eases_and_keeps_the_hud_column_clear() -> void:
	var s: Control = _screen()
	var map: Control = _map(s)
	var board: CqbIsoBoard = map.iso_board()
	var view: Vector2 = Vector2(640, 360)
	map.settle()
	assert_true(board.camera_settled(view))
	var start: Vector2 = board.position
	# Reveal the whole deck: the target moves; one short step only goes part of the way.
	for y: int in s.battle.grid.height:
		for x: int in s.battle.grid.width:
			s.seen_cells[Vector2i(x, y)] = true
	s.cursor = Vector2i(25, 4)
	s.refresh()
	var target: Vector2 = board.follow_target(view)
	assert_ne(target, start)
	var p1: Vector2 = board.update_camera(view, 0.016)
	assert_gt(p1.distance_to(start), 0.0)
	assert_lt(p1.distance_to(target), start.distance_to(target), "moving toward the target")
	assert_gt(p1.distance_to(target), 1.0, "not a jump")
	for i: int in 120:
		board.update_camera(view, 0.016)
	assert_true(board.camera_settled(view))
	var free: Rect2 = CqbIsoBoard.free_rect(view)
	assert_lte(free.end.x, CqbIsoHud.LOG.position.x, "the board area stops at the HUD column")
	assert_lte(free.end.y, CqbIsoHud.CARD.position.y + 2.0)


# ------------------------------------------------------------------- HUD ----

func test_iso_board_gets_the_iso_hud_and_other_views_keep_a04() -> void:
	var s: Control = _screen()
	var hud: CqbIsoHud = s.iso_hud()
	assert_not_null(hud)
	assert_true(s.uses_iso_hud())
	assert_true(hud.visible)
	assert_false(s._unit_panel.visible)
	assert_false(s._top_bar.visible)
	_map(s).use_placeholder = true
	s.refresh()
	assert_false(hud.visible, "--placeholder keeps the A-04 HUD")


func test_hud_panels_fit_the_screen_without_overlap() -> void:
	var rects: Array[Rect2] = [CqbIsoHud.TOP, CqbIsoHud.LOG, CqbIsoHud.NEXT, CqbIsoHud.END, CqbIsoHud.ACTIONS, CqbIsoHud.CARD, CqbIsoHud.ROSTER]
	var screen_r: Rect2 = Rect2(0, 0, 640, 360)
	for i: int in rects.size():
		assert_true(screen_r.encloses(rects[i]), str(rects[i]))
		for j: int in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]), "%s / %s" % [rects[i], rects[j]])
	var s: Control = _screen()
	var hud: CqbIsoHud = s.iso_hud()
	for k: int in 3:
		var r: Rect2 = hud.roster_rect(k)
		assert_true(CqbIsoHud.ROSTER.encloses(r), "card %d inside the strip" % k)
	assert_true(CqbIsoHud.CARD.encloses(hud.stance_rect(2)), "stance chips inside the card")
	var l10n: Node = get_node_or_null("/root/L10n")
	if l10n == null:
		return
	for loc: String in ["en", "ko", "ja", "zh_Hans"]:
		l10n.set_locale(loc, false)
		for key: String in ["CQB_HUD_SQUAD", "CQB_HUD_TARGET", "CQB_HUD_STATUS_READY", "CQB_HUD_STATUS_DONE", "CQB_HUD_STATUS_DOWN"]:
			assert_ne(tr(key), key, "%s missing %s" % [loc, key])
		for key2: String in ["CQB_ACTION_SHOOT", "CQB_ACTION_RELOAD", "CQB_ACTION_FIRST_AID", "CQB_ACTION_DOOR_CLOSE", "CQB_ACTION_RESTRAIN", "CQB_STANCE_STEALTH"]:
			assert_lte(CqbHudStyle.text_width(hud, tr(key2)), CqbIsoHud.ACTIONS.size.x - 44.0, "%s: %s fits its row" % [loc, key2])
		assert_lte(hud.stance_rect(2).end.x, CqbIsoHud.CARD.end.x - 30.0, "%s: chips clear of the body diagram" % loc)
	l10n.set_locale("en", false)


func test_hud_clicks_use_the_key_paths() -> void:
	var s: Control = _screen()
	var hud: CqbIsoHud = s.iso_hud()
	# Squad card 2 selects the gunner.
	assert_true(hud.click_at(hud.roster_rect(1).get_center()))
	assert_eq(s.selected_id, "gun")
	assert_true(hud.click_at(hud.roster_rect(0).get_center()))
	assert_eq(s.selected_id, "cap")
	# Stance chip.
	assert_true(hud.click_at(hud.stance_rect(0).get_center()))
	assert_eq(s.battle.unit("cap").stance, "stealth")
	# Action rows: the first item for the captain runs like pressing 1 in the menu.
	var items: Array[Dictionary] = s.menu_items()
	assert_gt(items.size(), 0)
	var aim_i: int = -1
	for i: int in items.size():
		if str(items[i]["kind"]) == "aim":
			aim_i = i
	assert_gte(aim_i, 0)
	assert_eq(hud.hit_at(hud.action_rect(aim_i).get_center()), "action:%d" % aim_i)
	hud.click_at(hud.action_rect(aim_i).get_center())
	assert_eq(s.mode, "aim")
	# Outside the panels the HUD lets the map take the click.
	assert_false(hud._has_point(Vector2(200, 140)))
	assert_true(hud._has_point(CqbIsoHud.CARD.get_center()))
	assert_eq(hud.hit_at(Vector2(200, 140)), "")
	var turn: int = s.battle.turn
	assert_true(hud.click_at(CqbIsoHud.END.get_center()))
	assert_gt(s.battle.turn, turn, "end turn")


func test_shot_tooltip_is_framed_next_to_the_target() -> void:
	var s: Control = _screen()
	var hud: CqbIsoHud = s.iso_hud()
	_map(s).settle()
	assert_eq(hud.tooltip_rect().size, Vector2.ZERO, "no target, no tooltip")
	s.cursor = Vector2i(5, 3)
	s.refresh()
	var r: Rect2 = hud.tooltip_rect()
	assert_gt(r.size.x, 0.0)
	var free: Rect2 = CqbIsoBoard.free_rect(Vector2(640, 360))
	assert_true(free.grow(1.0).encloses(r), "inside the board area")
	assert_false(r.has_point(s.cell_anchor(Vector2i(5, 3))), "does not cover the target's feet")


func test_portraits_for_squad_and_hostiles() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = s.battle.unit("cap")
	var gun: CqbUnit = s.battle.unit("gun")
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	var tg: CqbUnit = s.battle.unit("turgan_bruiser_0")
	assert_not_null(tg)
	var pc: Image = CqbIsoHud.portrait_for(cap, 0)
	var pg: Image = CqbIsoHud.portrait_for(gun, 1)
	assert_eq(pc.get_size(), Vector2i(24, 24))
	assert_ne(pc.get_data(), pg.get_data(), "every crew face differs")
	var pt: Image = CqbIsoHud.portrait_for(thug, 0)
	var pturg: Image = CqbIsoHud.portrait_for(tg, 0)
	assert_ne(pt.get_data(), pturg.get_data(), "Turgan boarders have their own portrait")
	# Grey-green suit pixels on the Turgan bust.
	var green: int = 0
	for y: int in 24:
		for x: int in 24:
			var c: Color = pturg.get_pixel(x, y)
			if c.g > c.r + 0.03 and c.g > c.b + 0.03:
				green += 1
	assert_gt(green, 40)


func test_log_lines_carry_kinds() -> void:
	var s: Control = _screen()
	s.cursor = Vector2i(6, 2)
	s.refresh()
	s.handle_action("cqb_confirm")
	assert_eq(s.battle.unit("cap").cell, Vector2i(6, 2))
	assert_eq(s.log_kinds.size(), s.log_lines.size())
	assert_eq(s.log_kinds[s.log_kinds.size() - 1], "move")
	s.handle_action("cqb_end_turn")
	assert_eq(s.log_kinds.size(), s.log_lines.size())
	assert_true(s.log_kinds.has("turn"))


func after_all() -> void:
	CqbMapView.force_iso = false
