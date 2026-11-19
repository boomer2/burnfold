extends GutTest
## M1-08: CqbAi on fixed scenarios (tests/fixtures/cqb/ai_scenarios.json): patrol, idle, spotting, investigating a
## noise through a closed door, shooting, reloading, moving to cover, a fleeing target, surrender, determinism and
## the 50 ms per-unit budget.

const MAP: String = "m1_three_rooms"
const SCENARIOS: String = "res://tests/fixtures/cqb/ai_scenarios.json"
const DOOR_A: Vector2i = Vector2i(9, 3)

var reg: DataRegistry
var scenarios: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	scenarios = JSON.parse_string(FileAccess.get_file_as_string(SCENARIOS))


func _battle(scenario: String, seed_value: int = 5, solo: bool = true) -> CqbBattle:
	var squad: Array = [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]
	if not solo:
		squad.append({"id": "gun", "species": "human", "weapon": "pistol"})
	var opts: Dictionary = {}
	if scenario != "":
		opts["enemies"] = scenarios[scenario]
	var b: CqbBattle = CqbBattle.create(reg, MAP, seed_value, squad, opts)
	assert_not_null(b)
	return b


## Ends the player side and lets the AI play the enemy side; returns the AI's applied actions (without end_turn).
func _enemy_turn(b: CqbBattle, ai: CqbAi) -> Array[Dictionary]:
	if b.side_to_act == CqbUnit.Side.PLAYER:
		b.apply(CqbAction.end_turn())
	var out: Array[Dictionary] = []
	for e: Dictionary in ai.take_enemy_turn():
		if e["action"]["kind"] != CqbAction.END_TURN:
			out.append(e)
	return out


func _kinds(log: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in log:
		out.append(str(e["action"]["kind"]))
	return out


func test_enemies_override_replaces_map_spawns() -> void:
	var b: CqbBattle = _battle("duel")
	assert_eq(b.units_of(CqbUnit.Side.ENEMY).size(), 1)
	var e: CqbUnit = b.unit("syndicate_thug_0")
	assert_eq(e.cell, Vector2i(6, 2))
	assert_eq(e.ai_profile, "aggressive")
	assert_null(CqbBattle.create(reg, MAP, 1, [{"id": "cap", "weapon": "pistol"}],
			{"enemies": [{"enemy": "syndicate_thug", "cell": [0, 0]}]}), "a wall cell is refused")
	assert_push_error("not walkable")


func test_patrol_walks_the_points_in_order() -> void:
	var b: CqbBattle = _battle("patrol")
	var ai: CqbAi = CqbAi.new(b)
	var thug: CqbUnit = b.unit("syndicate_thug_0")
	assert_eq(ai.state_of(thug), CqbAi.PATROL)
	var before: int = CqbVision.distance(thug.cell, Vector2i(12, 1))
	var log: Array[Dictionary] = _enemy_turn(b, ai)
	assert_lt(CqbVision.distance(thug.cell, Vector2i(12, 1)), before, "first point first")
	var spent: int = 0
	for e: Dictionary in log:
		spent += int(e["result"]["ap_spent"])
	assert_lte(spent, int(reg.cqb_rules()["ai"]["patrol_ap_per_turn"]), "unhurried: patrol_ap_per_turn")
	for i: int in 8:
		_enemy_turn(b, ai)
	var seen: Dictionary = {}
	for e: Dictionary in b.action_log:
		if e["kind"] == CqbAction.MOVE:
			seen[CqbAction.cell(e["to"])] = true
	assert_true(seen.has(Vector2i(12, 1)) and seen.has(Vector2i(17, 6)), "both points visited")
	assert_false(thug.alerted)


func test_idle_enemy_without_patrol_stays_put() -> void:
	var b: CqbBattle = _battle("idle")
	var ai: CqbAi = CqbAi.new(b)
	for i: int in 3:
		assert_eq(_enemy_turn(b, ai), [] as Array[Dictionary])
	assert_eq(b.unit("turgan_bruiser_0").cell, Vector2i(23, 5))
	assert_eq(ai.state_of(b.unit("turgan_bruiser_0")), CqbAi.IDLE)


func test_noise_and_sight_set_the_alert_cell() -> void:
	var b: CqbBattle = _battle("investigate")
	var thug: CqbUnit = b.unit("syndicate_thug_0")
	b._emit_noise(Vector2i(12, 2), "shot")
	assert_true(thug.alerted)
	assert_eq(thug.alert_cell, Vector2i(12, 2))
	var d: CqbBattle = _battle("duel")
	d.apply(CqbAction.end_turn())
	assert_true(d.unit("syndicate_thug_0").alerted, "spotted the crew at the start of the enemy side")
	assert_eq(d.unit("syndicate_thug_0").alert_cell, Vector2i(2, 2))


func test_investigates_the_noise_through_a_closed_door() -> void:
	var b: CqbBattle = _battle("investigate")
	var ai: CqbAi = CqbAi.new(b)
	var thug: CqbUnit = b.unit("syndicate_thug_0")
	thug.alerted = true
	thug.alert_cell = Vector2i(6, 3)
	assert_eq(ai.state_of(thug), CqbAi.ALERT)
	var before: int = CqbVision.distance(thug.cell, thug.alert_cell)
	var log: Array[Dictionary] = _enemy_turn(b, ai)
	assert_lt(CqbVision.distance(thug.cell, thug.alert_cell), before, "walks toward the noise")
	var opened: bool = false
	for i: int in 3:
		log.append_array(_enemy_turn(b, ai))
	for e: Dictionary in log:
		if e["action"]["kind"] == CqbAction.DOOR and CqbAction.cell(e["action"]["cell"]) == DOOR_A:
			opened = e["result"]["ok"]
	assert_true(opened, "opens door A on the way")
	assert_eq(b.grid.door_state(DOOR_A), CqbGrid.DoorState.OPEN)


func test_shoots_when_the_hit_chance_is_good() -> void:
	var b: CqbBattle = _battle("duel", 5, false)
	var ai: CqbAi = CqbAi.new(b)
	var log: Array[Dictionary] = _enemy_turn(b, ai)
	assert_eq(log[0]["action"]["kind"], CqbAction.SHOOT)
	assert_eq(log[0]["action"]["target"], "cap", "nearest conscious crew member, setup order on ties")
	assert_gte(int(log[0]["result"]["pct"]), int(reg.cqb_rules()["ai"]["min_hit_pct"]["aggressive"]))
	assert_eq(ai.state_of(b.unit("syndicate_thug_0")), CqbAi.COMBAT)


func test_reloads_when_empty() -> void:
	var b: CqbBattle = _battle("duel")
	var ai: CqbAi = CqbAi.new(b)
	b.unit("syndicate_thug_0").ammo = 0
	var log: Array[Dictionary] = _enemy_turn(b, ai)
	assert_eq(_kinds(log)[0], CqbAction.RELOAD)
	assert_true(log[0]["result"]["ok"])
	assert_true(_kinds(log).has(CqbAction.SHOOT), "shoots with the AP left")


func test_moves_to_low_cover_when_the_shot_is_poor() -> void:
	var b: CqbBattle = _battle("cover")
	b.rules = b.rules.duplicate(true)
	b.rules["ai"]["min_hit_pct"]["cautious"] = 99
	var ai: CqbAi = CqbAi.new(b)
	b.apply(CqbAction.end_turn())
	var guard: CqbUnit = b.unit("station_guard_0")
	var a: Dictionary = ai.next_action(guard.id)
	assert_eq(a["kind"], CqbAction.MOVE)
	var to: Vector2i = CqbAction.cell(a["to"])
	assert_true(CqbCombat.in_low_cover(b.grid, b.unit("cap").cell, to), "cautious: the cover bonus wins")
	assert_true(b.apply(a)["ok"])
	assert_eq(ai.next_action(guard.id)["kind"], CqbAction.SHOOT, "no better cell left: shoots anyway")


func test_target_flees_to_the_exit() -> void:
	var b: CqbBattle = _battle("flee")
	var ai: CqbAi = CqbAi.new(b)
	b.unit("cap").cell = Vector2i(4, 6)
	var t: CqbUnit = b.unit("bounty_target_c_0")
	t.alerted = true
	assert_eq(ai.state_of(t), CqbAi.FLEE)
	var log: Array[Dictionary] = _enemy_turn(b, ai)
	assert_true(_kinds(log).has(CqbAction.DOOR), "opens door A")
	for i: int in 8:
		if b.over or t.surrendered:
			break
		_enemy_turn(b, ai)
	if t.surrendered:
		assert_eq(ai.state_of(t), CqbAi.SURRENDER)
	else:
		assert_eq(b.result, "escaped")


func test_surrendered_target_does_nothing() -> void:
	var b: CqbBattle = _battle("flee")
	var ai: CqbAi = CqbAi.new(b)
	var t: CqbUnit = b.unit("bounty_target_c_0")
	t.alerted = true
	t.surrendered = true
	assert_eq(ai.state_of(t), CqbAi.SURRENDER)
	assert_eq(ai.next_action(t.id), {})
	assert_eq(_enemy_turn(b, ai), [] as Array[Dictionary])


func _scripted_game(seed_value: int) -> CqbBattle:
	var b: CqbBattle = _battle("", seed_value, false)
	var ai: CqbAi = CqbAi.new(b)
	b.apply(CqbAction.move("gun", Vector2i(8, 4)))
	b.apply(CqbAction.door("gun", DOOR_A, true))
	for i: int in 8:
		if b.over:
			break
		_enemy_turn(b, ai)
		if not b.over and b.unit("gun").can_act():
			b.apply(CqbAction.shoot("gun", "syndicate_thug_0"))
	return b


func test_same_seed_same_action_log_and_replay() -> void:
	var a: CqbBattle = _scripted_game(21)
	var b: CqbBattle = _scripted_game(21)
	assert_eq(JSON.stringify(a.action_log), JSON.stringify(b.action_log))
	assert_gt(a.action_log.size(), 10)
	var r: CqbBattle = CqbBattle.replay(reg, a.setup, a.action_log)
	assert_not_null(r, "every AI action replays (T2)")
	assert_eq(JSON.stringify(r.state_dict()), JSON.stringify(a.state_dict()))


func test_time_budget_per_unit() -> void:
	var b: CqbBattle = _battle("", 9, false)
	var ai: CqbAi = CqbAi.new(b)
	b.apply(CqbAction.move("gun", Vector2i(8, 4)))
	b.apply(CqbAction.door("gun", DOOR_A, true))
	var budget_us: int = int(reg.cqb_rules()["ai"]["time_budget_ms_per_unit"]) * 1000
	for i: int in 6:
		if b.over:
			break
		b.apply(CqbAction.end_turn())
		for u: CqbUnit in b.units_of(CqbUnit.Side.ENEMY):
			var t0: int = Time.get_ticks_usec()
			var guard: int = 0
			while guard < 6 and not b.over:
				var a: Dictionary = ai.next_action(u.id)
				if a.is_empty() or not b.apply(a)["ok"]:
					break
				guard += 1
			assert_lt(Time.get_ticks_usec() - t0, budget_us, "%s turn %d" % [u.id, b.turn])
		if not b.over:
			b.apply(CqbAction.end_turn())
