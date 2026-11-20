extends GutTest
## M1-03: CqbUnit, CqbAction and CqbBattle (stances, action points, moves, doors, turn order, solo focus,
## captain field command, action log and replay). Expected numbers are the confirmed values (v1.2.9);
## the stance test also reads them back from data so the two cannot drift apart silently.

const MAP: String = "m1_three_rooms"
const DOOR_A: Vector2i = Vector2i(9, 3)

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _squad2() -> Array:
	return [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true},
			{"id": "grut", "species": "turgan", "weapon": "carbine"}]


func _battle(squad: Array = _squad2(), seed_value: int = 7) -> CqbBattle:
	var b: CqbBattle = CqbBattle.create(reg, MAP, seed_value, squad)
	assert_not_null(b)
	return b


func _ok(b: CqbBattle, a: Dictionary) -> Dictionary:
	var r: Dictionary = b.apply(a)
	assert_true(r["ok"], "%s refused: %s" % [a, r["reason"]])
	return r


func _refused(b: CqbBattle, a: Dictionary, reason: String) -> void:
	var before: String = JSON.stringify(b.state_dict())
	var log_size: int = b.action_log.size()
	var r: Dictionary = b.apply(a)
	assert_false(r["ok"], "%s should be refused" % [a])
	assert_eq(r["reason"], reason)
	assert_eq(JSON.stringify(b.state_dict()), before, "refused action must not change state")
	assert_eq(b.action_log.size(), log_size, "refused action must not be logged")


func _end_round(b: CqbBattle) -> void:
	_ok(b, CqbAction.end_turn())
	_ok(b, CqbAction.end_turn())


func test_setup_places_crew_and_enemies() -> void:
	var b: CqbBattle = _battle()
	assert_eq(b.units.size(), 5)
	assert_eq(b.unit("cap").cell, Vector2i(2, 2))
	assert_eq(b.unit("grut").cell, Vector2i(2, 4))
	assert_true(b.unit("cap").captain)
	assert_eq(b.unit("cap").max_hp, int(reg.cqb_rules()["unit"]["base_hp"]))
	var ids: Array[String] = []
	for u: CqbUnit in b.units_of(CqbUnit.Side.ENEMY):
		ids.append(u.id)
	assert_eq(ids, ["syndicate_thug_0", "turgan_bruiser_0", "bounty_target_c_0"] as Array[String])
	assert_true(b.unit("bounty_target_c_0").target)
	assert_eq(b.unit("turgan_bruiser_0").max_hp, 12)
	assert_eq([b.turn, b.side_to_act], [1, CqbUnit.Side.PLAYER])
	assert_eq(b.unit("cap").stance, "normal")
	assert_eq(b.unit("cap").ap, 3)
	assert_eq(b.unit("syndicate_thug_0").ap, 0, "enemies have no AP during the player's side")
	assert_eq(b.grid.door_state(DOOR_A), CqbGrid.DoorState.CLOSED)


func test_bad_setup_is_refused() -> void:
	assert_null(CqbBattle.create(reg, MAP, 1, [{"id": "a", "species": "human", "weapon": "railgun"}]))
	assert_push_error("unknown weapon 'railgun'")
	assert_null(CqbBattle.create(reg, MAP, 1, []))
	assert_push_error("squad size 0 outside 1..4")
	assert_null(CqbBattle.create(reg, MAP, 1, [{"id": "a", "species": "human", "weapon": "pistol"},
			{"id": "a", "species": "human", "weapon": "pistol"}]))
	assert_push_error("used twice")


func test_stance_ap_and_cells_match_data_and_confirmed_table() -> void:
	var confirmed: Dictionary = {"stealth": [2, 1], "normal": [3, 2], "sprint": [4, 3]}
	var b: CqbBattle = _battle()
	var cap: CqbUnit = b.unit("cap")
	for s: Dictionary in reg.cqb_rules()["stances"]["items"]:
		var sid: String = s["id"]
		cap.stance = sid
		assert_eq([b.turn_ap(cap), b.cells_per_ap(cap)], [int(s["ap_per_turn"]), int(s["cells_per_ap"])], sid)
		assert_eq([b.turn_ap(cap), b.cells_per_ap(cap)], confirmed[sid] as Array, sid + " (confirmed v1.2.9)")


func test_turgan_moves_one_cell_less_except_stealth() -> void:
	var b: CqbBattle = _battle()
	var g: CqbUnit = b.unit("grut")
	assert_eq(g.move_cells_per_ap_delta, -1)
	assert_eq(g.injury_ignores_left, 1, "first limb injury ignored once per battle (used in M1-06)")
	assert_eq(g.max_hp, 10, "no HP bonus")
	var want: Dictionary = {"stealth": 1, "normal": 1, "sprint": 2}
	for sid: String in want:
		g.stance = sid
		assert_eq(b.cells_per_ap(g), want[sid], sid)
		assert_eq(b.turn_ap(g), int(b.stance_def(sid)["ap_per_turn"]), "Turgan AP is unchanged in " + sid)
	assert_eq(b.unit("cap").injury_ignores_left, 0)


func test_move_costs_and_leftover_cells() -> void:
	var b: CqbBattle = _battle()
	var r: Dictionary = _ok(b, CqbAction.move("cap", Vector2i(3, 2)))
	assert_eq(r["ap_spent"], 1)
	assert_eq([b.unit("cap").ap, b.unit("cap").move_left], [2, 1])
	r = _ok(b, CqbAction.move("cap", Vector2i(4, 2)))
	assert_eq(r["ap_spent"], 0, "the second cell of an already-paid AP is free")
	r = _ok(b, CqbAction.move("cap", Vector2i(6, 3)))
	assert_eq([r["ap_spent"], b.unit("cap").ap, b.unit("cap").cell], [1, 1, Vector2i(6, 3)])
	# Turgan in normal stance: one cell per AP.
	r = _ok(b, CqbAction.move("grut", Vector2i(5, 4)))
	assert_eq([r["ap_spent"], b.unit("grut").ap], [3, 0])
	_refused(b, CqbAction.move("grut", Vector2i(6, 4)), CqbAction.R_NOT_ENOUGH_AP)


func test_preview_move_is_read_only_and_explains() -> void:
	var b: CqbBattle = _battle()
	_ok(b, CqbAction.stance("cap", "stealth"))
	var before: String = JSON.stringify(b.state_dict())
	var p: Dictionary = b.preview_move("cap", Vector2i(6, 2))
	assert_eq([p["ok"], p["reason"], p["cells"], p["ap_cost"]], [false, CqbAction.R_NOT_ENOUGH_AP, 4, 4])
	assert_eq((p["path"] as Array).back(), Vector2i(6, 2))
	p = b.preview_move("cap", Vector2i(3, 1))
	assert_eq([p["ok"], p["cells"], p["ap_cost"]], [true, 1, 1])
	p = b.preview_move("cap", Vector2i(3, 3))
	assert_eq([p["ok"], p["reason"]], [false, CqbAction.R_NO_PATH], "cover blocks movement")
	p = b.preview_move("cap", Vector2i(2, 4))
	assert_eq([p["ok"], p["reason"]], [false, CqbAction.R_NO_PATH], "cell taken by another unit")
	p = b.preview_move("cap", Vector2i(12, 3))
	assert_eq([p["ok"], p["reason"]], [false, CqbAction.R_NO_PATH], "closed door")
	assert_eq(JSON.stringify(b.state_dict()), before)


func test_stance_changes_only_before_acting() -> void:
	var b: CqbBattle = _battle()
	_ok(b, CqbAction.stance("cap", "sprint"))
	assert_eq(b.unit("cap").ap, 4)
	_ok(b, CqbAction.stance("cap", "stealth"))
	assert_eq(b.unit("cap").ap, 2, "switching again before acting is still the turn start")
	_refused(b, CqbAction.stance("cap", "stealth"), CqbAction.R_SAME_STANCE)
	_refused(b, CqbAction.stance("cap", "hover"), CqbAction.R_UNKNOWN_STANCE)
	_ok(b, CqbAction.move("cap", Vector2i(3, 2)))
	_refused(b, CqbAction.stance("cap", "normal"), CqbAction.R_STANCE_LOCKED)
	_ok(b, CqbAction.wait("grut"))
	_refused(b, CqbAction.stance("grut", "sprint"), CqbAction.R_STANCE_LOCKED)
	_end_round(b)
	_ok(b, CqbAction.stance("cap", "normal"))
	assert_eq(b.unit("cap").ap, 3, "a new turn unlocks the stance")


func test_doors_need_adjacency_ap_and_an_interacting_stance() -> void:
	var b: CqbBattle = _battle()
	_refused(b, CqbAction.door("cap", DOOR_A, true), CqbAction.R_NOT_ADJACENT)
	_refused(b, CqbAction.door("cap", Vector2i(3, 2), true), CqbAction.R_NOT_A_DOOR)
	_ok(b, CqbAction.stance("cap", "sprint"))
	_ok(b, CqbAction.move("cap", Vector2i(8, 3)))
	_refused(b, CqbAction.door("cap", DOOR_A, true), CqbAction.R_STANCE_FORBIDS)
	_end_round(b)
	_ok(b, CqbAction.stance("cap", "normal"))
	var r: Dictionary = _ok(b, CqbAction.door("cap", DOOR_A, true))
	assert_eq([r["ap_spent"], b.unit("cap").ap], [1, 2])
	assert_eq(b.grid.door_state(DOOR_A), CqbGrid.DoorState.OPEN)
	_refused(b, CqbAction.door("cap", DOOR_A, true), CqbAction.R_DOOR_UNCHANGED)
	_ok(b, CqbAction.move("cap", DOOR_A))
	_refused(b, CqbAction.door("cap", DOOR_A, false), CqbAction.R_NOT_ADJACENT)
	_ok(b, CqbAction.move("cap", Vector2i(10, 3)))
	assert_eq(b.unit("cap").ap, 1)
	b.grid.set_door_stuck(DOOR_A, true)
	_refused(b, CqbAction.door("cap", DOOR_A, false), CqbAction.R_DOOR_STUCK)
	b.grid.set_door_stuck(DOOR_A, false)
	_end_round(b)
	_ok(b, CqbAction.stance("cap", "stealth"))
	r = _ok(b, CqbAction.door("cap", DOOR_A, false))
	assert_eq([r["ap_spent"], b.unit("cap").ap], [0, 2], "stealth interactions cost no AP")


func test_closing_a_door_on_a_unit_is_refused() -> void:
	var b: CqbBattle = _battle()
	_ok(b, CqbAction.stance("cap", "sprint"))
	_ok(b, CqbAction.move("cap", Vector2i(8, 3)))
	_ok(b, CqbAction.stance("grut", "sprint"))
	_ok(b, CqbAction.move("grut", Vector2i(8, 4)))
	_end_round(b)
	_ok(b, CqbAction.stance("cap", "normal"))
	_ok(b, CqbAction.door("cap", DOOR_A, true))
	_ok(b, CqbAction.move("cap", DOOR_A))
	_ok(b, CqbAction.stance("grut", "normal"))
	_refused(b, CqbAction.door("grut", DOOR_A, false), CqbAction.R_DOOR_OCCUPIED)
	_ok(b, CqbAction.move("cap", Vector2i(10, 3)))
	_ok(b, CqbAction.door("grut", DOOR_A, false))
	assert_eq(b.grid.door_state(DOOR_A), CqbGrid.DoorState.CLOSED)


func test_turn_order_signal_and_ship_time() -> void:
	var b: CqbBattle = _battle()
	watch_signals(b)
	_refused(b, CqbAction.wait("syndicate_thug_0"), CqbAction.R_NOT_YOUR_TURN)
	_refused(b, CqbAction.wait("nobody"), CqbAction.R_NO_UNIT)
	_refused(b, {"kind": "teleport"}, CqbAction.R_UNKNOWN_KIND)
	_ok(b, CqbAction.end_turn())
	assert_eq(b.side_to_act, CqbUnit.Side.ENEMY)
	assert_eq([b.unit("cap").ap, b.unit("syndicate_thug_0").ap, b.unit("turgan_bruiser_0").ap], [0, 3, 3])
	assert_signal_not_emitted(b, "turn_ended")
	_refused(b, CqbAction.wait("cap"), CqbAction.R_NOT_YOUR_TURN)
	_ok(b, CqbAction.move("syndicate_thug_0", Vector2i(13, 3)))
	var r: Dictionary = _ok(b, CqbAction.end_turn())
	assert_eq([r["turn_ended"], r["ship_seconds"]], [1, 2.0])
	assert_signal_emitted_with_parameters(b, "turn_ended", [1, 2.0])
	assert_eq([b.turn, b.side_to_act, b.time.ship_time_sec, b.time.cqb_turns], [2, CqbUnit.Side.PLAYER, 2.0, 1])
	assert_eq(b.unit("cap").ap, 3)
	_end_round(b)
	assert_eq(b.time.ship_time_sec, 2.0 * float(reg.cqb_rules()["time"]["ship_seconds_per_cqb_turn"]))


func test_solo_focus_every_third_turn() -> void:
	var b: CqbBattle = _battle([{"id": "solo", "species": "human", "weapon": "pistol", "captain": true}])
	assert_true(b.is_solo())
	var seen: Array[int] = []
	for i: int in 6:
		seen.append(b.unit("solo").ap)
		_end_round(b)
	assert_eq(seen, [3, 3, 4, 3, 3, 4] as Array[int])
	_refused(b, CqbAction.field_command("solo"), CqbAction.R_SQUAD_TOO_SMALL)
	var squad: CqbBattle = _battle()
	_end_round(squad)
	_end_round(squad)
	assert_eq(squad.unit("cap").ap, 3, "no solo focus with a squad")


func test_captain_field_command_once_per_battle() -> void:
	var b: CqbBattle = _battle()
	_refused(b, CqbAction.field_command("grut"), CqbAction.R_NOT_CAPTAIN)
	_ok(b, CqbAction.field_command("cap"))
	assert_eq([b.unit("cap").ap, b.unit("grut").ap, b.field_command_uses_left], [4, 4, 0])
	_ok(b, CqbAction.stance("grut", "sprint"))
	assert_eq(b.unit("grut").ap, 5, "the bonus survives a stance change in the same turn")
	_refused(b, CqbAction.field_command("cap"), CqbAction.R_NO_USES_LEFT)
	_end_round(b)
	assert_eq([b.unit("cap").ap, b.unit("grut").ap], [3, 4])
	_refused(b, CqbAction.field_command("cap"), CqbAction.R_NO_USES_LEFT)


func _script(b: CqbBattle) -> void:
	b.apply(CqbAction.field_command("cap"))
	b.apply(CqbAction.stance("cap", "sprint"))
	b.apply(CqbAction.move("cap", Vector2i(8, 3)))
	b.apply(CqbAction.door("cap", DOOR_A, true))          # refused: sprint
	b.apply(CqbAction.move("grut", Vector2i(3, 4)))
	b.apply(CqbAction.end_turn())
	b.apply(CqbAction.move("syndicate_thug_0", Vector2i(12, 2)))
	b.apply(CqbAction.end_turn())
	b.apply(CqbAction.stance("cap", "normal"))
	b.apply(CqbAction.door("cap", DOOR_A, true))
	b.apply(CqbAction.move("cap", Vector2i(10, 3)))
	b.apply(CqbAction.wait("grut"))
	b.apply(CqbAction.end_turn())
	b.apply(CqbAction.end_turn())


func test_replay_rebuilds_the_same_state() -> void:
	var b: CqbBattle = _battle()
	_script(b)
	assert_eq(b.action_log.size(), 13, "the refused door action is not logged")
	assert_eq(b.unit("cap").cell, Vector2i(10, 3))
	var round_trip: Array = JSON.parse_string(JSON.stringify(b.action_log))
	var again: CqbBattle = CqbBattle.replay(reg, b.setup, round_trip)
	assert_not_null(again)
	assert_eq(JSON.stringify(again.state_dict()), JSON.stringify(b.state_dict()))
	assert_eq(again.action_log.size(), b.action_log.size())
	var direct: CqbBattle = _battle()
	_script(direct)
	assert_eq(JSON.stringify(direct.state_dict()), JSON.stringify(b.state_dict()), "same inputs, same state")
	var other_seed: CqbBattle = CqbBattle.replay(reg, {"map": MAP, "seed": 8, "squad": _squad2()}, round_trip)
	assert_ne(JSON.stringify(other_seed.state_dict()["rng"]), JSON.stringify(b.state_dict()["rng"]))


func test_replay_rejects_a_bad_log() -> void:
	var b: CqbBattle = _battle()
	var bad: Array = [CqbAction.move("cap", Vector2i(20, 3))]
	assert_null(CqbBattle.replay(reg, b.setup, bad))
	assert_push_error("replay: action 0 refused: no_path")
