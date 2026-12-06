extends GutTest
## T1-T7 (docs/rules/CQB_TURRETS.md): the sentry turret enemy: data and the off-by-default switch,
## stationary AI that turns then fires, hull-pool damage and death, and its sprite-stacked drawing.

const MAP := "m1_three_rooms"
const SQUAD: Array = [
	{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
	{"id": "gun", "species": "human", "weapon": "carbine"},
]

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _battle(enemies: Variant, extra: Dictionary = {}) -> CqbBattle:
	var opts: Dictionary = {"contract": "dead_or_alive"}
	if enemies != null:
		opts["enemies"] = enemies
	opts.merge(extra, true)
	var b: CqbBattle = CqbBattle.create(reg, MAP, 5, SQUAD, opts)
	assert_not_null(b)
	return b


func _enemy_turn(b: CqbBattle) -> Array[Dictionary]:
	b.apply(CqbAction.end_turn())
	return CqbAi.new(b).take_enemy_turn()


# ------------------------------------------------------------------ data ----

func test_data_defines_a_stationary_turret_outside_the_threat_pool() -> void:
	var d: Dictionary = reg.cqb_enemy("turret_sentry")
	assert_eq(str(d["kind"]), "turret")
	assert_eq(str(d["ai_profile"]), "turret")
	assert_false(bool(d["mvp"]), "never bought by the sim's threat budget")
	assert_gt(int(d["max_hp"]), 8, "tougher than a thug")
	assert_false(bool(reg.cqb_rules()["turrets"]["enabled"]), "off by default (T2)")
	for k: String in ["CQB_ENEMY_TURRET_NAME", "CQB_WPN_SENTRY_NAME"]:
		assert_ne(tr(k), k, k)


func test_the_map_turret_waits_for_the_switch() -> void:
	var off: CqbBattle = CqbBattle.create(reg, MAP, 5, SQUAD, {"contract": "dead_or_alive"})
	var on: CqbBattle = CqbBattle.create(reg, MAP, 5, SQUAD, {"contract": "dead_or_alive", "turrets": true})
	var n_off: int = off.units_of(CqbUnit.Side.ENEMY).size()
	assert_eq(on.units_of(CqbUnit.Side.ENEMY).size(), n_off + 1)
	for u: CqbUnit in off.units:
		assert_false(u.turret)
		assert_false(u.to_dict().has("turret"), "other units' snapshots are unchanged")
	var t: CqbUnit = on.unit("turret_sentry_0")
	assert_true(t.turret)
	assert_eq(t.cell, Vector2i(19, 1))
	assert_eq(t.facing, 8)
	assert_true(t.alerted, "always on watch")
	assert_eq(t.to_dict()["facing"], 8)


func test_the_sim_buys_a_turret_only_when_enabled_and_keeps_its_other_picks() -> void:
	var sim: CqbSim = CqbSim.new(reg)
	var base: Array = sim.enemies(3, 1, 7)
	for e: Dictionary in base:
		assert_ne(str(e["enemy"]), "turret_sentry")
	var rules: Dictionary = reg.cqb_rules()
	rules["turrets"]["enabled"] = true
	var with_t: Array = sim.enemies(3, 1, 7)
	rules["turrets"]["enabled"] = false
	assert_eq(with_t.size(), base.size() + 1)
	for i: int in base.size():
		assert_eq(with_t[i], base[i], "pick %d keeps its type, cell and patrol" % i)
	assert_eq(str(with_t[with_t.size() - 1]["enemy"]), "turret_sentry")
	assert_eq(sim.enemies(2, 1, 7).size(), CqbSim.new(reg).enemies(2, 1, 7).size(), "small squads get none")


# -------------------------------------------------------------------- AI ----

func test_a_turret_turns_toward_the_crew_then_fires_and_never_moves() -> void:
	var b: CqbBattle = _battle([{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}])
	var t: CqbUnit = b.unit("turret_sentry_0")
	var ai: CqbAi = CqbAi.new(b)
	assert_eq(ai.state_of(t), CqbAi.COMBAT)
	b.apply(CqbAction.end_turn())
	assert_eq(t.ap, 2, "T3: two AP a turn")
	var first: Dictionary = ai.next_action(t.id)
	assert_eq(first["kind"], CqbAction.FACE, "turn first (free), then shoot")
	var out: Array[Dictionary] = ai.take_enemy_turn()
	var shots: int = 0
	for e: Dictionary in out:
		assert_ne(str(e["action"]["kind"]), CqbAction.MOVE)
		if str(e["action"]["kind"]) == CqbAction.SHOOT:
			shots += 1
			assert_eq(t.facing, CqbTurret.facing_toward(t.cell, b.unit(str(e["action"]["target"])).cell))
	assert_eq(shots, 2, "two AP, two shots")
	assert_eq(t.cell, Vector2i(8, 2))
	assert_ne(t.facing, 0, "it now faces the squad (west-ish)")


func test_a_turret_with_nobody_in_sight_idles() -> void:
	# The crew deck turret cannot see the airlock through the closed door.
	var b: CqbBattle = _battle(null, {"turrets": true})
	var t: CqbUnit = b.unit("turret_sentry_0")
	var ai: CqbAi = CqbAi.new(b)
	assert_eq(ai.state_of(t), CqbAi.IDLE)
	var out: Array[Dictionary] = _enemy_turn(b)
	for e: Dictionary in out:
		assert_ne(str(e["action"].get("unit", "")), t.id, "the turret does nothing with nobody in sight")
	assert_eq(t.facing, 8)
	assert_eq(t.cell, Vector2i(19, 1))


func test_nothing_but_the_turret_itself_can_turn_it_and_it_cannot_walk() -> void:
	var b: CqbBattle = _battle([{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}])
	var t: CqbUnit = b.unit("turret_sentry_0")
	var bad: Dictionary = b.apply(CqbAction.face("cap", Vector2i(3, 3)))
	assert_false(bad["ok"])
	assert_eq(bad["reason"], CqbAction.R_NOT_A_TURRET)
	b.apply(CqbAction.end_turn())
	var mv: Dictionary = b.apply(CqbAction.move(t.id, Vector2i(7, 2)))
	assert_false(mv["ok"])
	assert_eq(mv["reason"], CqbAction.R_IMMOBILE)
	assert_false(b.apply(CqbAction.stance(t.id, "sprint"))["ok"])
	assert_true(b.apply(CqbAction.face(t.id, Vector2i(8, 6)))["ok"])
	assert_eq(t.facing, 4, "south")
	assert_eq(t.ap, 2, "turning is free")


func test_facing_covers_all_sixteen_headings() -> void:
	var c: Vector2i = Vector2i(10, 10)
	assert_eq(CqbTurret.facing_toward(c, Vector2i(14, 10)), 0, "east")
	assert_eq(CqbTurret.facing_toward(c, Vector2i(14, 14)), 2, "south-east")
	assert_eq(CqbTurret.facing_toward(c, Vector2i(10, 14)), 4, "south")
	assert_eq(CqbTurret.facing_toward(c, Vector2i(6, 10)), 8, "west")
	assert_eq(CqbTurret.facing_toward(c, Vector2i(10, 6)), 12, "north")
	assert_eq(CqbTurret.facing_toward(c, Vector2i(14, 6)), 14, "north-east")


# ---------------------------------------------------- damage and death ----

func test_stun_and_bullets_both_wreck_it_without_injuries_and_it_never_goes_down() -> void:
	var b: CqbBattle = _battle([{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}])
	var t: CqbUnit = b.unit("turret_sentry_0")
	var hp0: int = t.hp
	var res: Dictionary = {"damage": 3, "nonlethal": true, "part": "torso", "dead_units": [] as Array[String]}
	b._apply_hit(t, res)
	assert_eq(t.hp, hp0 - 3, "T5: stun rounds overload it for full damage")
	assert_eq(t.stun, 0)
	assert_true(t.injuries.is_empty())
	assert_eq(t.part_hp, t.part_max, "one hull pool: part HP is never touched")
	res = {"damage": 4, "nonlethal": false, "part": "head", "dead_units": [] as Array[String]}
	b._apply_hit(t, res)
	assert_eq(t.hp, hp0 - 7, "a head shot is just damage")
	assert_false(t.downed)
	res = {"damage": 50, "nonlethal": false, "part": "torso", "dead_units": [] as Array[String]}
	b._apply_hit(t, res)
	assert_true(t.dead, "T6: zero hull = destroyed")
	assert_false(t.downed)
	assert_eq(t.hp, 0)
	assert_eq((res["dead_units"] as Array).size(), 1)
	assert_false(b.over, "a turret is not the bounty: the battle goes on")


func test_the_crew_can_shoot_it_down_for_real() -> void:
	var b: CqbBattle = _battle([{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}])
	var t: CqbUnit = b.unit("turret_sentry_0")
	var gun: CqbUnit = b.unit("gun")
	gun.cell = Vector2i(6, 2)   # test setup: close and clear, carbine reaches
	var hp0: int = t.hp
	var tried: int = 0
	while not t.dead and tried < 40:
		tried += 1
		if b.side_to_act != CqbUnit.Side.PLAYER:
			_enemy_turn_via(b)
			continue
		if gun.ap < 2 or gun.ammo <= 0:
			b.apply(CqbAction.end_turn())
			continue
		b.apply(CqbAction.shoot("gun", t.id))
	assert_true(t.dead, "dead within %d shots" % tried)
	assert_lt(t.hp, hp0)
	var out: Array[Dictionary] = _enemy_turn(b) if b.side_to_act == CqbUnit.Side.PLAYER else []
	for e: Dictionary in out:
		if str(e["action"].get("unit", "")) == t.id:
			fail_test("a dead turret still acted")


func _enemy_turn_via(b: CqbBattle) -> void:
	CqbAi.new(b).take_enemy_turn()


func test_a_destroyed_turret_stops_shooting_and_is_not_a_target() -> void:
	var b: CqbBattle = _battle([{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}])
	var t: CqbUnit = b.unit("turret_sentry_0")
	b._kill(t, {})
	assert_false(b.preview_shot("cap", t.id)["ok"])
	b.apply(CqbAction.end_turn())
	assert_eq(CqbAi.new(b).next_action(t.id), {})


# ------------------------------------------------------ art and screen ----

func test_the_turret_has_a_bust_and_its_stacked_sprite_follows_its_facing() -> void:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, SQUAD, {"contract": "dead_or_alive", "turrets": true,
			"enemies": [{"enemy": "turret_sentry", "cell": [8, 2], "facing": 4}]})
	var t: CqbUnit = s.battle.unit("turret_sentry_0")
	assert_eq(AsfPortrait.look_for(t, 0), "foe_turret_0")
	assert_not_null(AsfPortrait.load_look("foe_turret_0"))
	assert_eq(AsfPortrait.for_unit(t, 0).get_size(), Vector2i(32, 32))
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	var spr: QmCrewSprite = board.unit_sprite(t.id)
	assert_not_null(spr)
	var gun: QmStackProp = spr.get_node("stack_turret") as QmStackProp
	assert_eq(gun.art_id, "turret")
	assert_eq(gun.frame, 4)
	assert_eq(spr.self_modulate.a, 0.0, "the crew sprite under it is not drawn")
	t.facing = 12
	board.sync(board.seen, board.visible_now, board.cursor, board.path, board.selected_id)
	assert_eq(gun.frame, 12, "the sheet frame follows the sim facing")


func test_bot_sim_battles_with_a_turret_finish() -> void:
	var rules: Dictionary = reg.cqb_rules()
	rules["turrets"]["enabled"] = true
	var sim: CqbSim = CqbSim.new(reg)
	for i: int in 6:
		var r: Dictionary = sim.play(3 + i % 2, i % 2, CqbSim.battle_seed(3, i))
		assert_true(CqbSim.OUTCOMES.has(str(r["outcome"])), "battle %d: %s" % [i, r["outcome"]])
	rules["turrets"]["enabled"] = false


func test_a_destroyed_turret_leaves_a_wreck_that_does_not_block() -> void:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, SQUAD, {"contract": "dead_or_alive", "turrets": true,
			"enemies": [{"enemy": "turret_sentry", "cell": [8, 2], "facing": 4}]})
	var t: CqbUnit = s.battle.unit("turret_sentry_0")
	var cap: CqbUnit = s.battle.unit("cap")
	assert_true(s.battle.occupied_cells().has(t.cell), "a live turret still occupies its cell")
	var los_before: bool = s.battle.has_los(cap.cell, Vector2i(11, 2))
	var res: Dictionary = {"dead_units": [] as Array[String]}
	s.battle._kill(t, res)
	assert_true(t.dead)
	assert_false(s.battle.occupied_cells().has(t.cell), "the wreck does not occupy the cell")
	assert_eq(s.battle.has_los(cap.cell, Vector2i(11, 2)), los_before, "sight is unchanged")
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	board.sync(board.seen, board.visible_now, board.cursor, board.path, board.selected_id)
	var spr: QmCrewSprite = board.unit_sprite(t.id)
	assert_not_null(spr, "the wreck stays on the board")
	var gun: QmStackProp = spr.get_node("stack_turret") as QmStackProp
	assert_eq(gun.art_id, "turret_wreck")
	assert_eq(gun.frame, 4, "it keeps the facing it died with")
	assert_false(StackArt.sheet("turret_wreck").is_empty())


func test_killing_a_turret_plays_a_short_puff() -> void:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, SQUAD, {"contract": "dead_or_alive", "turrets": true,
			"enemies": [{"enemy": "turret_sentry", "cell": [8, 2], "facing": 0}]})
	var t: CqbUnit = s.battle.unit("turret_sentry_0")
	var board: CqbTopBoard = (s.get_node("%MapView") as CqbMapView).top_board()
	var before: int = board.effects().size()
	var res: Dictionary = {"ok": true, "hit": true, "dead_units": [t.id] as Array[String]}
	s.battle._kill(t, res)
	board.play_action("cap", {"kind": CqbAction.SHOOT, "unit": "cap", "target": t.id}, res, [] as Array[Vector2i])
	var puffs: int = 0
	for e: Dictionary in board.effects():
		if str(e.get("kind", "")) == "puff":
			puffs += 1
	assert_eq(puffs, 1)
	assert_gt(board.effects().size(), before)
	assert_eq(AsfPortrait.look_for(t, 0), "foe_turret_0")
