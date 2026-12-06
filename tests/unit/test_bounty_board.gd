extends GutTest
## Bounty board (proposed rules B1-B14): contract generation, acceptance, payout, the screen, and the CQB hooks.
## None of this touches the CQB/ship sim, so the golden summary_hash stays as it was.

var reg: DataRegistry
var doc: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	doc = BountyBoard.load_data()


func after_each() -> void:
	BountyCareer.current = null
	CqbPlay.bounty = {}
	CqbPlay.contract = "dead_or_alive"
	CqbPlay.seed_value = 5
	CqbPlay.last = {}
	AsfPortrait.clear_cache()
	TranslationServer.set_locale("en")


func _first_offer(seed_value: int = 5, terms: String = "") -> Dictionary:
	for stop: int in 40:
		for c: Dictionary in BountyBoard.generate(reg, seed_value, stop):
			if terms == "" or str(c["terms"]) == terms:
				return c
	return {}


# --- generation ---

func test_board_is_deterministic_for_seed_and_stop_and_varies_with_both() -> void:
	var a: Array[Dictionary] = BountyBoard.generate(reg, 5, 0)
	assert_eq(a, BountyBoard.generate(reg, 5, 0), "same seed + stop gives the same board")
	assert_ne(a, BountyBoard.generate(reg, 6, 0), "another career seed gives another board")
	assert_ne(a, BountyBoard.generate(reg, 5, 1), "the next stop gives another board")
	assert_eq(BountyBoard.stop_system(5, 0)["id"], BountyBoard.stop_system(5, 0)["id"])


func test_generation_does_not_use_the_shared_rng_streams() -> void:
	var rng: Node = get_node("/root/Rng")
	rng.new_career(123)
	var before: int = rng.rng.stream("contracts").state
	BountyBoard.generate(reg, 123, 0)
	BountyBoard.generate(reg, 123, 1)
	assert_eq(rng.rng.stream("contracts").state, before, "the shared contracts stream is untouched")


func test_boards_hold_two_to_four_distinct_valid_contracts() -> void:
	var counts: Dictionary = {}
	var terms_seen: Dictionary = {}
	var tiers_seen: Dictionary = {}
	var faces_seen: Dictionary = {}
	var tier_doc: Dictionary = {}
	for t: Dictionary in reg.get_doc("contracts")["tiers"]:
		tier_doc[str(t["tier"])] = t["base_reward_cr"]
	for seed_i: int in 60:
		var board: Array[Dictionary] = BountyBoard.generate(reg, seed_i, seed_i % 5)
		counts[board.size()] = true
		assert_between(board.size(), 2, 4)
		var systems: Dictionary = {}
		var names: Dictionary = {}
		var first_faces: Dictionary = {}
		for i: int in board.size():
			var c: Dictionary = board[i]
			systems[c["system"]] = true
			names[c["target_id"]] = true
			if i < 3:
				first_faces[c["face"]] = true
			terms_seen[c["terms"]] = true
			tiers_seen[c["tier"]] = true
			faces_seen[c["face"]] = true
			assert_true(reg.contract(str(c["terms"])).size() > 0, "terms are a contract type")
			assert_true(str(c["tier"]) in ["C", "B", "A", "S"], "tier letter")
			var span: Array = tier_doc[c["tier"]]
			assert_between(int(c["base_cr"]), int(span[0]) - 3, int(span[1]) + 3, "base reward stays in the tier span (rounded to 5)")
			assert_eq(int(c["base_cr"]) % 5, 0)
			assert_gt(int(c["encounter_seed"]), 0)
			assert_eq(int(c["reward_max"]), BountyBoard.reward_max(reg, c))
			assert_eq((c["crimes"] as Array).size(), 2)
		assert_eq(systems.size(), board.size(), "every contract names a different system")
		assert_eq(names.size(), board.size(), "no target twice on a board")
		assert_eq(first_faces.size(), mini(3, board.size()), "the first three share no face")
	assert_eq(counts.size(), 3, "boards of 2, 3 and 4 all occur")
	assert_eq(terms_seen.size(), 3, "all three terms occur")
	assert_eq(faces_seen.size(), 3, "all three wanted faces occur")
	assert_false(tiers_seen.has("A") or tiers_seen.has("S"), "a fresh license (C) is never offered A or S")


func test_license_widens_the_tiers_on_offer() -> void:
	assert_eq(BountyBoard.license_for(0), "C")
	assert_eq(BountyBoard.license_for(5), "B")
	assert_eq(BountyBoard.license_for(15), "A")
	assert_eq(BountyBoard.license_for(30), "S")
	assert_eq(BountyBoard.offered_tiers("C", doc), ["C", "B"] as Array[String])
	assert_eq(BountyBoard.offered_tiers("S", doc), ["C", "B", "A", "S"] as Array[String])
	var top: Dictionary = {}
	for seed_i: int in 40:
		for c: Dictionary in BountyBoard.generate(reg, seed_i, 0, "A"):
			top[c["tier"]] = true
	assert_true(top.has("S"), "an A license can be offered S")


# --- payout ---

func test_payout_follows_the_terms_multipliers() -> void:
	var c: Dictionary = {"base_cr": 200, "terms": "dead_or_alive", "notoriety_on_success": -3}
	assert_eq(BountyBoard.payout_for(reg, c, "captured")["payout"], 300, "capture x1.5")
	assert_eq(BountyBoard.payout_for(reg, c, "killed")["payout"], 200, "kill x1.0")
	assert_eq(BountyBoard.payout_for(reg, c, "captured")["notoriety"], -3)
	for lost: String in ["escaped", "wiped", "captain_dead", "extracted"]:
		assert_eq(BountyBoard.payout_for(reg, c, lost)["payout"], 0, lost)
	c["terms"] = "capture_only"
	var killed: Dictionary = BountyBoard.payout_for(reg, c, "killed")
	assert_eq(killed["payout"], 0, "killing a capture-only target pays nothing")
	assert_true(killed["breach"])
	assert_eq(killed["notoriety"], 3)
	c["terms"] = "kill_only"
	assert_eq(BountyBoard.payout_for(reg, c, "captured")["payout"], 0, "kill-only does not accept a capture")
	assert_eq(BountyBoard.payout_for(reg, c, "killed")["payout"], 240, "kill x1.2")


# --- career: accept, decline, settle ---

func test_accept_is_one_at_a_time_and_decline_removes_an_offer() -> void:
	var career: BountyCareer = BountyCareer.new(reg, 5)
	var board: Array[Dictionary] = career.board()
	var n: int = board.size()
	assert_false(career.accept("bc_9_9"), "an id that is not on the board")
	assert_true(career.accept(str(board[0]["id"])))
	assert_eq(career.accepted["id"], board[0]["id"])
	assert_false(career.accept(str(board[1]["id"])), "one contract at a time")
	career.decline(str(board[1]["id"]))
	assert_eq(career.board().size(), n - 1, "a declined offer leaves the board")
	assert_eq(BountyBoard.generate(reg, 5, 0).size(), n, "but the stop's generated board is unchanged")


func test_settling_pays_once_and_moves_to_the_next_stop() -> void:
	var career: BountyCareer = BountyCareer.new(reg, 5)
	var start: int = career.credits
	assert_eq(start, 300)
	var c: Dictionary = career.board()[0]
	career.accept(str(c["id"]))
	var expect: int = int(BountyBoard.payout_for(reg, c, "captured")["payout"])
	var res: Dictionary = career.settle("captured" if expect > 0 else "killed")
	var pay: int = int(res["payout"])
	assert_eq(career.credits, start + pay)
	assert_eq(career.stop, 1)
	assert_false(career.has_accepted())
	assert_eq(career.history.size(), 1)
	assert_eq(career.settle("captured")["payout"], 0, "nothing accepted, nothing paid")
	assert_eq(career.credits, start + pay)
	assert_ne(career.board()[0]["id"], c["id"], "a new board at the next stop")
	# A lost hunt pays nothing but still moves on.
	var c2: Dictionary = career.board()[0]
	career.accept(str(c2["id"]))
	var before: int = career.credits
	career.settle("escaped")
	assert_eq(career.credits, before)
	assert_eq(career.stop, 2)


func test_career_round_trips_through_a_save_dictionary() -> void:
	var career: BountyCareer = BountyCareer.new(reg, 77)
	career.successes = 6
	career.accept(str(career.board()[0]["id"]))
	var back: BountyCareer = BountyCareer.from_dict(reg, career.to_dict())
	assert_eq(back.career_seed, 77)
	assert_eq(back.accepted, career.accepted)
	assert_eq(back.successes, 6)
	assert_eq(back.license(), "B")
	assert_eq(JSON.parse_string(JSON.stringify(career.to_dict())).size(), career.to_dict().size(), "plain JSON data")


# --- CQB hooks ---

func test_an_accepted_contract_decides_the_wanted_face_and_name() -> void:
	var c: Dictionary = _first_offer(5)
	CqbPlay.begin_bounty(c)
	assert_eq(CqbPlay.contract, c["terms"])
	assert_eq(CqbPlay.seed_value, int(c["encounter_seed"]))
	var u: CqbUnit = CqbUnit.new()
	u.side = CqbUnit.Side.ENEMY
	u.target = true
	u.id = "bounty_target_c_0"
	for salt: int in 6:
		assert_eq(AsfPortrait.look_for(u, 0, salt), c["face"], "the seed no longer picks the face")
	CqbPlay.bounty = {}
	assert_true(AsfPortrait.look_for(u, 0, 1).begins_with("wanted_"), "without a contract the seed still does")
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	s.auto_transition = false
	add_child_autofree(s)
	s.start_battle(reg, "m1_three_rooms", 5, CqbPlay.default_squad(), {"contract": "dead_or_alive"})
	var target: CqbUnit = null
	for b: CqbUnit in s.battle.units:
		if b.target:
			target = b
	assert_not_null(target)
	CqbPlay.bounty = c
	assert_eq(s.unit_name(target), tr(str(c["name_key"])))


func test_result_screen_pays_the_accepted_contract_once() -> void:
	var career: BountyCareer = BountyCareer.ensure(reg, 5)
	var c: Dictionary = career.board()[0]
	career.accept(str(c["id"]))
	CqbPlay.begin_bounty(c)
	var start: int = career.credits
	var outcome: String = "captured" if str(c["terms"]) != "kill_only" else "killed"
	CqbPlay.last = {"outcome": outcome, "turns": 7, "ship_seconds": 10, "seed": 5, "flags": {}, "injuries": [], "contract": c["terms"], "captain_alive": true}
	var res: Control = load("res://game/scenes/cqb/cqb_result.tscn").instantiate()   # shows CqbPlay.last, as after a real match
	add_child_autofree(res)
	var pay: int = int(BountyBoard.payout_for(reg, c, outcome)["payout"])
	assert_gt(pay, 0)
	assert_eq(career.credits, start + pay)
	assert_true(CqbPlay.bounty.is_empty())
	res.show_result(res.report)   # a language switch redraws the same report
	assert_eq(career.credits, start + pay, "no double pay")
	assert_eq(career.stop, 1)
	assert_true(res.report.has("bounty"))


# --- screen ---

func _screen() -> BountyScreen:
	var s: BountyScreen = load("res://game/scenes/bounty/bounty_screen.tscn").instantiate() as BountyScreen
	s.reg = reg
	s.career = BountyCareer.new(reg, 5)
	add_child_autofree(s)
	return s


func test_board_screen_lists_the_offers_inside_640x360() -> void:
	var s: BountyScreen = _screen()
	var n: int = s.offers().size()
	assert_between(n, 2, 4)
	for i: int in n:
		assert_true(BountyScreen.SCREEN.encloses(s.row_rect(i)), "row %d on screen" % i)
		if i > 0:
			assert_gte(s.row_rect(i).position.y, s.row_rect(i - 1).end.y, "rows do not overlap")
	assert_lte(s.row_rect(3).end.y, BountyScreen.FOOT_R.position.y, "even four rows clear the footer")
	assert_true(BountyScreen.SCREEN.encloses(s.accept_rect()) and BountyScreen.SCREEN.encloses(s.decline_rect()))
	assert_true(BountyScreen.SCREEN.encloses(s.hunt_rect()) and BountyScreen.SCREEN.encloses(s.back_rect()))
	assert_false(s.hunt_rect().intersects(s.back_rect()))
	for i: int in n:
		var c: Dictionary = s.offers()[i]
		assert_not_null(AsfPortrait.load_look(str(c["face"])), "the wanted portrait exists")


func test_screen_detail_accept_and_decline_flow() -> void:
	var s: BountyScreen = _screen()
	var first: String = str(s.offers()[0]["id"])
	s.open_detail(0)
	assert_eq(s.view, BountyScreen.View.DETAIL)
	assert_true(s.accept_index(0))
	assert_true(s.career.has_accepted())
	assert_eq(str(s.career.accepted["id"]), first)
	assert_false(s.accept_index(1), "a second accept is refused")
	assert_eq(s.note_key, "UI_BOUNTY_BUSY")
	s.open_detail(1)
	s.decline_current()
	assert_eq(s.view, BountyScreen.View.LIST)
	assert_false(s.offers().any(func(c: Dictionary) -> bool: return str(c["id"]) == str(s.career.declined[0])))
	s.close_detail()
	assert_eq(s.view, BountyScreen.View.LIST)


func test_screen_keys_and_mouse_drive_the_board() -> void:
	var s: BountyScreen = _screen()
	var down: InputEventKey = InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	s._unhandled_key_input(down)
	assert_eq(s.selected, 1)
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	s._unhandled_key_input(enter)
	assert_eq(s.view, BountyScreen.View.DETAIL)
	var a: InputEventKey = InputEventKey.new()
	a.keycode = KEY_A
	a.pressed = true
	s._unhandled_key_input(a)
	assert_true(s.career.has_accepted())
	assert_eq(str(s.career.accepted["id"]), str(s.offers()[1]["id"]))
	var esc: InputEventKey = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	s._unhandled_key_input(esc)
	assert_eq(s.view, BountyScreen.View.LIST)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = s.row_rect(0).get_center()
	s._gui_input(click)
	assert_eq(s.view, BountyScreen.View.DETAIL)
	assert_eq(s.selected, 0)


# --- strings ---

func test_every_board_string_exists_in_all_four_languages() -> void:
	var keys: Array[String] = []
	for k: String in ["UI_DEBUG_BOUNTY", "UI_BOUNTY_TITLE", "UI_BOUNTY_STOP", "UI_BOUNTY_CREDITS", "UI_BOUNTY_AKA", "UI_BOUNTY_LAST_SEEN",
			"UI_BOUNTY_THREAT", "UI_BOUNTY_REWARD", "UI_BOUNTY_ACCEPTED", "UI_BOUNTY_EMPTY", "UI_BOUNTY_HINT_BOARD", "UI_BOUNTY_HINT_DETAIL",
			"UI_BOUNTY_ACCEPT", "UI_BOUNTY_DECLINE", "UI_BOUNTY_START_HUNT", "UI_BOUNTY_BACK", "UI_BOUNTY_BUSY", "UI_BOUNTY_CRIMES",
			"UI_BOUNTY_ISSUER", "UI_BOUNTY_PAY_CAPTURE", "UI_BOUNTY_PAY_KILL", "UI_BOUNTY_PAID", "UI_BOUNTY_UNPAID", "UI_BOUNTY_BREACH",
			"UI_BOUNTY_TARGET_LINE", "UI_BOUNTY_TO_BOARD"]:
		keys.append(k)
	for sys: Dictionary in doc["systems"]:
		keys.append(str(sys["name_key"]))
	for t: Dictionary in doc["targets"]:
		keys.append_array([str(t["name_key"]), str(t["alias_key"])] as Array[String])
		for ck: Variant in t["crimes"]:
			keys.append(str(ck))
	assert_eq(doc["systems"].size(), 8)
	assert_eq(doc["targets"].size(), 6)
	for lang: String in ["en", "ko", "ja", "zh_Hans"]:
		TranslationServer.set_locale(lang)
		for k: String in keys:
			assert_ne(tr(k), k, "%s has text in %s" % [k, lang])
