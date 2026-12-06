extends GutTest
## M1-11: boot → CQB → result. A bot plays the screen flow to the result screen; four outcomes
## replay from fixed seeds (killed uses a pistol and a close target — a stun-only 1v3 almost never kills).

const MAP: String = "m1_three_rooms"
const STUN_SQUAD: Array = [{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}]
const PISTOL_SQUAD: Array = [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}]

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	CqbPlay.contract = "dead_or_alive"
	CqbPlay.seed_value = 5
	CqbPlay.last = {}


func _screen(seed_value: int, contract: String = "dead_or_alive", squad: Array = STUN_SQUAD, enemies: Array = []) -> Control:
	var screen: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	screen.auto_transition = false
	add_child_autofree(screen)
	var opts: Dictionary = {"contract": contract}
	if not enemies.is_empty():
		opts["enemies"] = enemies
	screen.start_battle(reg, MAP, seed_value, squad, opts)
	return screen


func test_bot_plays_the_screen_flow_and_opens_the_result() -> void:
	var s: Control = _screen(89)
	var report: Dictionary = s.play_bot_match()
	assert_eq(report["outcome"], "captured")
	assert_eq(int(report["seed"]), 89)
	var result: Control = s.present_result()
	assert_not_null(result)
	assert_eq(result.get_node("%OutcomeLabel").text, tr("CQB_OUTCOME_CAPTURED"))
	assert_eq(result.get_node("%Title").text, tr("CQB_RESULT_TITLE"))
	assert_string_contains(result.get_node("%TurnsLabel").text, "89")
	assert_true(result.get_node("%ReplayButton").visible)
	assert_true(result.get_node("%NewSeedButton").visible)


func test_seed_1_is_captain_dead() -> void:   # was seed 6 before part HP became the default
	var s: Control = _screen(1)
	assert_eq(s.play_bot_match()["outcome"], "captain_dead")
	var result: Control = s.present_result()
	assert_string_contains(result.get_node("%OutcomeLabel").text, tr("CQB_GAME_OVER"))
	assert_string_contains(result.get_node("%OutcomeLabel").text, tr("CQB_OUTCOME_CAPTAIN_DEAD"))


func test_seed_18_is_target_escaped() -> void:   # was seed 162 before part HP became the default
	var s: Control = _screen(18)
	assert_eq(s.play_bot_match()["outcome"], "escaped")
	assert_eq(s.present_result().get_node("%OutcomeLabel").text, tr("CQB_OUTCOME_ESCAPED"))


func test_scripted_pistol_kills_the_target() -> void:
	var s: Control = _screen(1, "dead_or_alive", PISTOL_SQUAD, [
			{"enemy": "bounty_target_c", "cell": [5, 2]}])
	var cap: CqbUnit = s.battle.unit("cap")
	var target: CqbUnit = s.battle.unit("bounty_target_c_0")
	# Keep the target from walking out of the airlock — this test only needs a deterministic kill.
	target.knocked_out = true
	target.hp = 2
	var guard: int = 0
	while not s.battle.over and not target.dead and guard < 40:
		if cap.ammo <= 0:
			s.battle.apply(CqbAction.reload_weapon("cap"))
		var res: Dictionary = s.battle.apply(CqbAction.shoot("cap", "bounty_target_c_0"))
		assert_true(res["ok"], str(res))
		if cap.ap <= 0 and not s.battle.over:
			s.battle.apply(CqbAction.end_turn())
			if not s.battle.over and s.battle.side_to_act == CqbUnit.Side.ENEMY:
				CqbAi.new(s.battle).take_enemy_turn()
		guard += 1
	assert_true(s.battle.over)
	assert_eq(s.battle.result, "killed")
	assert_eq(s.present_result().get_node("%OutcomeLabel").text, tr("CQB_OUTCOME_KILLED"))


func test_boot_cqb_button_and_contract_toggle() -> void:
	var boot: Control = load("res://game/scenes/boot/boot.tscn").instantiate()
	add_child_autofree(boot)
	assert_eq(boot.get_node("%CqbTrialButton").text, tr("UI_DEBUG_CQB_TRIAL"))
	assert_eq(boot.get_node("%ContractButton").text, tr("CQB_CONTRACT_DEAD_OR_ALIVE"))
	boot._on_contract()
	assert_eq(CqbPlay.contract, "capture_only")
	assert_eq(boot.get_node("%ContractButton").text, tr("CQB_CONTRACT_CAPTURE_ONLY"))
	CqbPlay.seed_value = 42
	var battle: CqbBattle = CqbPlay.start_match(reg, 42, "capture_only")
	assert_eq(battle.contract, "capture_only")
	assert_eq(int(battle.setup["seed"]), 42)
	assert_eq(battle.units_of(CqbUnit.Side.PLAYER).size(), 1)
	assert_eq(battle.units_of(CqbUnit.Side.ENEMY).size(), 3)


func test_result_shows_injuries_and_direct_arrest() -> void:
	var result: Control = load("res://game/scenes/cqb/cqb_result.tscn").instantiate()
	add_child_autofree(result)
	result.show_result({
		"outcome": "captured", "turns": 8, "ship_seconds": 14, "seed": 89,
		"contract": "dead_or_alive", "captain_alive": true,
		"flags": {"direct_arrest": true},
		"injuries": [{"unit": "CQB_ROLE_CAPTAIN", "part": "CQB_PART_TORSO", "kind": "CQB_INJURY_BLEED"}],
	})
	assert_eq(result.get_node("%ArrestLabel").visible, true)
	assert_eq(result.get_node("%ArrestLabel").text, tr("CQB_RESULT_DIRECT_ARREST"))
	assert_string_contains(result.get_node("%InjuriesLabel").text, tr("CQB_INJURY_BLEED"))
	assert_string_contains(result.get_node("%InjuriesLabel").text, tr("CQB_PART_TORSO"))
