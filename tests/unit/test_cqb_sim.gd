extends GutTest
## M1-10: CQB bot sim. CqbBot (crew) vs CqbAi (enemies), enemy budgets per squad size x threat tier, the
## report section (ints only, deterministic), balance_check, and bot behaviour on small fixed setups.

const MAP: String = "m1_three_rooms"
const EXIT: Vector2i = Vector2i(1, 1)

var reg: DataRegistry
var sim: CqbSim


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	sim = CqbSim.new(reg)


func test_budget_scales_with_squad_size() -> void:
	var std: int = 1   # "standard" tier, base 60
	assert_eq(str(sim.tiers()[std]["id"]), "standard")
	assert_eq(sim.budget(1, std), 30, "solo 50%")
	assert_eq(sim.budget(2, std), 48, "duo 80%")
	assert_eq(sim.budget(3, std), 60, "trio 100%")
	assert_eq(sim.budget(4, std), 72, "four 120%")


func test_squad_loadout() -> void:
	var sq: Array = sim.squad(4)
	assert_eq(sq.size(), 4)
	assert_true(sq[0]["captain"])
	assert_eq(sq[0]["weapon"], "stun_pistol")
	assert_eq([sq[1]["weapon"], sq[2]["weapon"], sq[3]["weapon"]], ["carbine", "pistol", "shotgun"])


func test_enemy_purchase_fits_budget_and_rooms() -> void:
	for size: int in range(1, 5):
		for ti: int in sim.tiers().size():
			var list: Array = sim.enemies(size, ti, 1234 + size * 10 + ti)
			assert_eq(list, sim.enemies(size, ti, 1234 + size * 10 + ti), "same seed, same enemies")
			var cost: int = 0
			var targets: int = 0
			var elites: int = 0
			var cells: Dictionary = {}
			for e: Dictionary in list:
				var def: Dictionary = reg.cqb_enemy(str(e["enemy"]))
				targets += 1 if bool(def["is_target"]) else 0
				cost += int(def["threat_cost"])
				elites += 1 if e["enemy"] == "turgan_bruiser" else 0
				var c: Vector2i = CqbAction.cell(e["cell"])
				assert_false(cells.has(c), "one enemy per cell")
				cells[c] = true
				assert_ne(c.x < 9, true, "never in the airlock (crew spawn room)")
			assert_eq(targets, 1, "exactly one bounty target")
			var extra: int = int(reg.cqb_enemy("turgan_bruiser")["threat_cost"]) if size == 4 else 0
			assert_lte(cost - extra, sim.budget(size, ti), "size %d tier %d within budget" % [size, ti])
			if size == 4:
				assert_gte(elites, 1, "elite extra at size 4")


func test_play_returns_a_known_outcome() -> void:
	for i: int in 8:
		var r: Dictionary = sim.play(i % 4 + 1, i % 4, CqbSim.battle_seed(7, i))
		assert_has(CqbSim.OUTCOMES, r["outcome"])
		assert_between(int(r["turns"]), 1, int(reg.cqb_rules()["bot_sim"]["max_turns"]))
		assert_true(int(r["captain_alive"]) in [0, 1])
		for k: String in r:
			assert_true(typeof(r[k]) in [TYPE_INT, TYPE_STRING], k)


func test_report_section_is_deterministic_and_complete() -> void:
	var a: Dictionary = sim.run(3, 32)
	var b: Dictionary = CqbSim.new(reg).run(3, 32)
	assert_eq(JSON.stringify(a, "", true), JSON.stringify(b, "", true))
	assert_ne(JSON.stringify(a, "", true), JSON.stringify(sim.run(4, 32), "", true), "another seed, another report")
	assert_eq(a["cells"].size(), 4 * sim.tiers().size())
	for c: Dictionary in a["cells"]:
		assert_eq(c["battles"], 2, "32 battles spread evenly over 16 cells")
		var n: int = 0
		for o: String in c["outcomes"]:
			n += int(c["outcomes"][o])
		assert_eq(n, 2)
		assert_between(int(c["captain_survival_permille"]), 0, 1000)
	assert_eq(a["by_size"].size(), 4)


func test_balance_check_is_display_only() -> void:
	var cells: Array = [
		{"size": 1, "tier": "low", "battles": 10, "captain_survival_permille": 900},
		{"size": 2, "tier": "low", "battles": 10, "captain_survival_permille": 700}]
	var by_size: Array = [
		{"size": 1, "battles": 10, "captain_survival_permille": 900},
		{"size": 2, "battles": 10, "captain_survival_permille": 850}]
	var bc: Dictionary = sim.balance_check(cells, by_size)
	assert_eq(bc["overall_gap_permille"], 50)
	assert_eq(bc["status"], "within")
	assert_eq(bc["per_tier"][0], {"tier": "low", "gap_permille": 200})
	assert_eq(bc["limit_permille"], 100)


func _battle(squad_size: int, enemies: Array, seed_value: int = 11) -> CqbBattle:
	var b: CqbBattle = CqbBattle.create(reg, MAP, seed_value, sim.squad(squad_size), {"enemies": enemies})
	assert_not_null(b)
	return b


func test_bot_restrains_and_escorts_the_target_out() -> void:
	var b: CqbBattle = _battle(2, [{"enemy": "bounty_target_c", "cell": [5, 2]}])
	var t: CqbUnit = b.unit("bounty_target_c_0")
	t.knocked_out = true
	var bot: CqbBot = CqbBot.new(b)
	var ai: CqbAi = CqbAi.new(b)
	for i: int in 8:
		if b.over:
			break
		bot.take_player_turn()
		ai.take_enemy_turn()
	assert_eq(b.result, "captured")
	var kinds: Array[String] = []
	for a: Dictionary in b.action_log:
		kinds.append(str(a["kind"]))
	assert_has(kinds, CqbAction.RESTRAIN)


func test_bot_gives_first_aid_to_a_downed_mate() -> void:
	var b: CqbBattle = _battle(2, [{"enemy": "bounty_target_c", "cell": [26, 2]}])
	var mate: CqbUnit = b.unit("crew1")
	mate.hp = 0
	mate.downed = true
	mate.downed_turn = 1
	mate.downed_turns_left = 2
	var bot: CqbBot = CqbBot.new(b)
	var a: Dictionary = bot.next_action("cap")
	assert_true(a["kind"] in [CqbAction.FIRST_AID, CqbAction.MOVE], str(a))
	bot.take_player_turn()
	assert_false(mate.downed, "revived")
	assert_eq(b.first_aid_kits, int(reg.cqb_rules()["downed"]["first_aid_kits_per_squad"]) - 1)


func test_whole_battle_replays_from_its_log() -> void:
	var s: int = CqbSim.battle_seed(5, 3)
	var b: CqbBattle = CqbBattle.create(reg, MAP, s, sim.squad(4), {"contract": "dead_or_alive", "enemies": sim.enemies(4, 1, s)})
	var bot: CqbBot = CqbBot.new(b)
	var ai: CqbAi = CqbAi.new(b)
	while not b.over and b.turn <= 30:
		bot.take_player_turn()
		ai.take_enemy_turn()
	var r: CqbBattle = CqbBattle.replay(reg, b.setup, b.action_log)
	assert_not_null(r, "bot and AI only use apply() (T2)")
	assert_eq(JSON.stringify(r.state_dict()), JSON.stringify(b.state_dict()))
