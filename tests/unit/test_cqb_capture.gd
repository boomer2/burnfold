extends GutTest
## M1-07: CqbCapture maths and capture flow in CqbBattle: knock-out at 25% HP with nonlethal damage, surrender,
## restraints (2 AP), escort, escape checks, the capture-only warning and the battle outcomes.

const MAP: String = "m1_three_rooms"
const TARGET: String = "bounty_target_c_0"
const EXIT: Vector2i = Vector2i(1, 1)

var reg: DataRegistry
var cap_rules: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	cap_rules = reg.cqb_rules()["capture"]


func _battle(seed_value: int = 4, contract: String = "dead_or_alive") -> CqbBattle:
	var b: CqbBattle = CqbBattle.create(reg, MAP, seed_value, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "doc", "species": "human", "weapon": "pistol"}], {"contract": contract})
	assert_not_null(b)
	return b


func _hit(b: CqbBattle, id: String, dmg: int, nonlethal: bool) -> Dictionary:
	var res: Dictionary = {"damage": dmg, "nonlethal": nonlethal, "part": "torso", "dead_units": [] as Array[String]}
	b._apply_hit(b.unit(id), res)
	return res


func _round(b: CqbBattle) -> Dictionary:
	b.apply(CqbAction.end_turn())
	return b.apply(CqbAction.end_turn())


## Target next to the captain in the airlock, knocked out.
func _subdued_target(b: CqbBattle) -> CqbUnit:
	var t: CqbUnit = b.unit(TARGET)
	t.cell = Vector2i(3, 2)
	t.knocked_out = true
	return t


func test_threshold_is_25_percent_of_max_hp() -> void:
	assert_eq(CqbCapture.threshold_hp(9, cap_rules), 2)
	assert_eq(CqbCapture.threshold_hp(12, cap_rules), 3)
	assert_true(CqbCapture.knocked_out(12, 9, 12, cap_rules), "3 left = threshold")
	assert_false(CqbCapture.knocked_out(12, 8, 12, cap_rules), "4 left")
	assert_true(CqbCapture.knocked_out(3, 0, 12, cap_rules), "already at 25% HP: any stun knocks out")


func test_nonlethal_damage_knocks_out_at_the_threshold() -> void:
	var b: CqbBattle = _battle()
	var t: CqbUnit = b.unit(TARGET)
	assert_false(_hit(b, TARGET, 3, true)["knocked_out"])
	assert_false(_hit(b, TARGET, 3, true)["knocked_out"], "9 - 6 = 3 > 2")
	assert_true(_hit(b, TARGET, 3, true)["knocked_out"])
	assert_eq([t.hp, t.stun, t.knocked_out, t.can_act()], [9, 9, true, false])
	var b2: CqbBattle = _battle()
	_hit(b2, TARGET, 4, false)
	assert_false(b2.unit(TARGET).knocked_out, "lethal damage alone never knocks out")
	assert_true(_hit(b2, TARGET, 3, true)["knocked_out"], "5 HP - 3 stun = 2")


func test_restrain_needs_adjacency_a_subdued_target_and_2_ap() -> void:
	var b: CqbBattle = _battle()
	var t: CqbUnit = b.unit(TARGET)
	t.cell = Vector2i(3, 2)
	assert_eq(b.apply(CqbAction.restrain("cap", TARGET))["reason"], CqbAction.R_NOT_SUBDUED)
	t.knocked_out = true
	assert_eq(b.apply(CqbAction.restrain("doc", TARGET))["reason"], CqbAction.R_NOT_ADJACENT)
	b.unit("cap").ap = 1
	assert_eq(b.apply(CqbAction.restrain("cap", TARGET))["reason"], CqbAction.R_NOT_ENOUGH_AP)
	b.unit("cap").ap = 3
	var r: Dictionary = b.apply(CqbAction.restrain("cap", TARGET))
	assert_true(r["ok"], str(r))
	assert_eq([r["ap_spent"], b.unit("cap").ap], [int(cap_rules["restrain_ap"]), 1])
	assert_eq([t.restrained, t.escorted_by, b.unit("cap").escorting], [true, "cap", TARGET])
	assert_true(b.flags["direct_arrest"], "the captain restrained the target")
	assert_eq(b.apply(CqbAction.restrain("doc", "syndicate_thug_0"))["reason"], CqbAction.R_NOT_ADJACENT)


func test_crew_restraint_is_not_a_direct_arrest() -> void:
	var b: CqbBattle = _battle()
	var t: CqbUnit = _subdued_target(b)
	t.cell = Vector2i(3, 4)
	assert_true(b.apply(CqbAction.restrain("doc", TARGET))["ok"])
	assert_false(b.flags["direct_arrest"])


func test_escort_follows_and_capture_at_the_exit() -> void:
	var b: CqbBattle = _battle()
	var t: CqbUnit = _subdued_target(b)
	assert_true(b.apply(CqbAction.restrain("cap", TARGET))["ok"])
	_round(b)
	assert_true(b.apply(CqbAction.move("cap", Vector2i(2, 1)))["ok"])
	assert_eq(t.cell, Vector2i(2, 2), "takes the escort's old cell")
	assert_false(b.over)
	assert_true(b.apply(CqbAction.move("cap", EXIT))["ok"])
	assert_eq(t.cell, Vector2i(2, 1))
	assert_eq([b.over, b.result], [true, "captured"])
	var rd: Dictionary = b.result_dict()
	assert_eq([rd["outcome"], rd["turns"], rd["ship_seconds"], rd["flags"]["direct_arrest"], rd["captain_alive"]],
			["captured", 2, 2, true, true])
	assert_eq(b.apply(CqbAction.wait("doc"))["reason"], CqbAction.R_BATTLE_OVER)


func test_escape_check_depends_on_an_adjacent_escort() -> void:
	var guarded: CqbBattle = _battle(21)
	_subdued_target(guarded)
	assert_true(guarded.apply(CqbAction.restrain("cap", TARGET))["ok"])
	guarded.unit(TARGET).knocked_out = false   # came to; restrained but awake
	for i: int in 20:
		_round(guarded)
	assert_true(guarded.unit(TARGET).restrained, "never slips free next to its escort")
	var alone: CqbBattle = _battle(21)
	_subdued_target(alone)
	assert_true(alone.apply(CqbAction.restrain("cap", TARGET))["ok"])
	alone.unit(TARGET).knocked_out = false
	alone.unit("cap").cell = Vector2i(6, 5)   # walked away (test setup)
	alone.unit(TARGET).cell = Vector2i(3, 2)
	var freed_on: int = -1
	for i: int in 20:
		alone.apply(CqbAction.end_turn())
		if not alone.unit(TARGET).restrained:
			freed_on = i
			break
		alone.apply(CqbAction.end_turn())
	assert_gt(freed_on, -1, "30% a turn: slips free within 20 turns")
	assert_eq([alone.unit("cap").escorting, alone.unit(TARGET).escorted_by], ["", ""])
	assert_true(alone.unit(TARGET).alerted)


func test_knocked_out_units_never_slip_free() -> void:
	var b: CqbBattle = _battle(21)
	_subdued_target(b)
	assert_true(b.apply(CqbAction.restrain("cap", TARGET))["ok"])
	b.unit("cap").cell = Vector2i(6, 5)
	for i: int in 15:
		_round(b)
	assert_true(b.unit(TARGET).restrained)


func test_surrender_chance_parts() -> void:
	assert_eq(CqbCapture.surrender_chance(9, 9, 0, cap_rules)["pct"], 20)
	var ch: Dictionary = CqbCapture.surrender_chance(2, 9, 2, cap_rules)
	assert_eq(ch["parts"], [["base", 20], ["low_hp", 30], ["surrounded", 30]])
	assert_eq(ch["pct"], 80)
	assert_eq(CqbCapture.surrender_chance(1, 9, 9, cap_rules)["pct"], 100, "clamped")


func test_targets_surrender_only_when_alerted_and_seen() -> void:
	var calm: CqbBattle = _battle(8)
	var t: CqbUnit = calm.unit(TARGET)
	t.cell = Vector2i(5, 2)
	for i: int in 30:
		calm._capture_checks({})   # the roll alone, without the M1-08 spot check that would alert it
	assert_false(t.surrendered, "not alerted")
	var hidden: CqbBattle = _battle(8)
	hidden.unit(TARGET).alerted = true
	for i: int in 15:
		_round(hidden)
	assert_false(hidden.unit(TARGET).surrendered, "no crew member sees it (behind two doors)")
	var seen: CqbBattle = _battle(8)
	var st: CqbUnit = seen.unit(TARGET)
	st.cell = Vector2i(5, 2)
	st.alerted = true
	var gave_up: bool = false
	for i: int in 15:
		var r: Dictionary = seen.apply(CqbAction.end_turn())
		if st.surrendered:
			gave_up = true
			assert_eq(r["surrendered"], [TARGET])
			break
		seen.apply(CqbAction.end_turn())
	assert_true(gave_up)
	assert_false(st.can_act())
	assert_true(seen.apply(CqbAction.end_turn())["ok"])
	assert_eq(seen.apply(CqbAction.restrain("cap", TARGET))["reason"], CqbAction.R_NOT_ADJACENT)
	seen.unit("cap").cell = Vector2i(4, 2)
	assert_true(seen.apply(CqbAction.restrain("cap", TARGET))["ok"], "surrendered targets can be restrained")


func test_capture_only_warning() -> void:
	var b: CqbBattle = _battle(4, "capture_only")
	var t: CqbUnit = b.unit(TARGET)
	t.cell = Vector2i(5, 2)
	assert_false(b.preview_shot("doc", TARGET)["capture_warning"], "9/9 HP")
	t.hp = 3
	assert_true(b.preview_shot("doc", TARGET)["capture_warning"], "33% <= 40%")
	assert_false(b.preview_shot("cap", TARGET)["capture_warning"], "stun pistol is nonlethal")
	var doa: CqbBattle = _battle(4, "dead_or_alive")
	doa.unit(TARGET).cell = Vector2i(5, 2)
	doa.unit(TARGET).hp = 3
	assert_false(doa.preview_shot("doc", TARGET)["capture_warning"])
	assert_null(CqbBattle.create(reg, MAP, 1, [{"id": "a", "species": "human", "weapon": "pistol"}], {"contract": "nope"}))
	assert_push_error("unknown contract 'nope'")


func test_outcomes_killed_escaped_extracted_wiped() -> void:
	var k: CqbBattle = _battle()
	_hit(k, TARGET, 20, false)
	assert_eq(k.result, "killed")
	var e: CqbBattle = _battle()
	e.unit(TARGET).cell = Vector2i(2, 1)
	e.apply(CqbAction.end_turn())
	assert_true(e.apply(CqbAction.move(TARGET, EXIT))["ok"])
	assert_eq(e.result, "escaped")
	var x: CqbBattle = _battle()
	assert_eq(x.apply(CqbAction.extract("cap"))["reason"], CqbAction.R_NOT_AT_EXIT)
	assert_true(x.apply(CqbAction.move("cap", EXIT))["ok"])
	x.unit("doc").cell = Vector2i(6, 5)
	var r: Dictionary = x.apply(CqbAction.extract("cap"))
	assert_eq([r["ok"], r["left_behind"], x.result], [true, ["doc"], "extracted"])
	assert_eq(x.result_dict()["left_behind"], ["doc"])
	var w: CqbBattle = _battle()
	_hit(w, "cap", 20, false)
	_hit(w, "doc", 20, false)
	assert_eq(w.result, "", "decided at the end of the turn")
	_round(w)
	assert_eq(w.result, "wiped")
	assert_true(w.result_dict()["captain_alive"], "the captain is down, not dead")


func test_escort_drops_when_the_escort_goes_down_and_can_be_taken_over() -> void:
	var b: CqbBattle = _battle()
	_subdued_target(b)
	assert_true(b.apply(CqbAction.restrain("cap", TARGET))["ok"])
	_hit(b, "cap", 20, false)
	assert_eq([b.unit(TARGET).escorted_by, b.unit(TARGET).restrained], ["", true])
	b.unit("doc").cell = Vector2i(4, 3)
	var r: Dictionary = b.apply(CqbAction.restrain("doc", TARGET))
	assert_true(r["ok"])
	assert_eq(r["ap_spent"], int(reg.cqb_rules()["action_costs"]["interact"]), "taking over costs one interact")
	assert_eq(b.unit("doc").escorting, TARGET)
