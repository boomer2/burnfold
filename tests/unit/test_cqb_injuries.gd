extends GutTest
## M1-06: CqbInjuries (bleed, fracture, part effects), Turgan's ignored first injury, the 2-turn downed state,
## first aid and captain death. Hits are applied through CqbBattle._apply_hit with fixed damage so the outcome
## does not depend on a lucky hit roll; 7+ damage always injures (15% per damage point).

const MAP: String = "m1_three_rooms"

var reg: DataRegistry
var parts: Array
var inj_rules: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	parts = reg.cqb_rules()["body_parts"]
	inj_rules = reg.cqb_rules()["injuries"]


func _battle() -> CqbBattle:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 9, [
			{"id": "cap", "species": "human", "weapon": "pistol", "captain": true},
			{"id": "doc", "species": "human", "weapon": "carbine"},
			{"id": "grut", "species": "turgan", "weapon": "shotgun"}], {"part_hp": false})   # M1 rules; part HP: test_cqb_part_hp.gd
	assert_not_null(b)
	b.unit("doc").cell = Vector2i(2, 3)   # next to the captain at (2, 2)
	return b


func _hit(b: CqbBattle, id: String, part: String, dmg: int) -> Dictionary:
	var res: Dictionary = {"damage": dmg, "nonlethal": false, "part": part, "dead_units": [] as Array[String]}
	b._apply_hit(b.unit(id), res)
	return res


func _inj(part: String, type: String, stab: bool = false) -> Dictionary:
	return {"part": part, "type": type, "stabilized": stab}


func _round(b: CqbBattle) -> Dictionary:
	b.apply(CqbAction.end_turn())
	return b.apply(CqbAction.end_turn())


func test_part_effects_from_data() -> void:
	var e: Dictionary = CqbInjuries.effects([_inj("head", "fracture")], parts, inj_rules)
	assert_eq([e["vision_cells"], e["accuracy_pct"], e["bleed_per_turn"]], [-1, -10, 0])
	e = CqbInjuries.effects([_inj("torso", "fracture")], parts, inj_rules)
	assert_eq([e["bleed_per_turn"], e["max_ap"]], [1, -1])
	e = CqbInjuries.effects([_inj("torso", "fracture", true)], parts, inj_rules)
	assert_eq([e["bleed_per_turn"], e["max_ap"]], [0, -1], "first aid stops the bleeding, not the fracture")
	e = CqbInjuries.effects([_inj("left_arm", "fracture"), _inj("right_arm", "fracture")], parts, inj_rules)
	assert_eq([e["accuracy_pct"], e["no_two_handed"]], [-30, true])
	e = CqbInjuries.effects([_inj("left_leg", "fracture"), _inj("left_leg", "fracture")], parts, inj_rules)
	assert_eq([e["cells_per_ap"], e["no_sprint"]], [-1, true], "same part twice counts once")
	e = CqbInjuries.effects([_inj("head", "bleed")], parts, inj_rules)
	assert_eq([e["bleed_per_turn"], e["accuracy_pct"], e["vision_cells"]], [1, 0, 0], "a bleed has no part effect")


func test_injury_chance_and_roll() -> void:
	assert_eq(CqbInjuries.chance_pct(inj_rules, 3), 45)
	assert_eq(CqbInjuries.chance_pct(inj_rules, 7), 100)
	var rng: SeededRng = SeededRng.new(1)
	var got: Dictionary = {}
	for i: int in 200:
		got[CqbInjuries.roll(rng, inj_rules, 7)] = true
	assert_eq(got.keys().size(), 2, "both types, never none at 100%")
	assert_true(got.has("bleed") and got.has("fracture"))


func test_effects_change_ap_moves_vision_and_accuracy() -> void:
	var b: CqbBattle = _battle()
	var cap: CqbUnit = b.unit("cap")
	cap.injuries.append(_inj("torso", "fracture", true))
	cap.injuries.append(_inj("left_leg", "fracture", true))
	cap.injuries.append(_inj("head", "fracture", true))
	_round(b)
	assert_eq(cap.ap, 2, "normal 3 - 1 (torso)")
	assert_eq(b.cells_per_ap(cap), 1, "normal 2 - 1 (leg)")
	assert_eq(b.vision_range(cap), 7)
	b.unit("syndicate_thug_0").cell = Vector2i(6, 2)
	assert_eq(b.preview_shot("cap", "syndicate_thug_0")["pct"], 60, "70 - 10 head")
	var r: Dictionary = b.apply(CqbAction.stance("cap", "sprint"))
	assert_eq([r["ok"], r["reason"]], [false, CqbAction.R_LEG_INJURED])


func test_arm_injury_blocks_two_handed_weapons() -> void:
	var b: CqbBattle = _battle()
	b.unit("syndicate_thug_0").cell = Vector2i(6, 3)
	assert_true(b.preview_shot("doc", "syndicate_thug_0")["ok"])
	b.unit("doc").injuries.append(_inj("right_arm", "fracture"))
	var p: Dictionary = b.preview_shot("doc", "syndicate_thug_0")
	assert_eq([p["ok"], p["reason"]], [false, CqbAction.R_ARM_INJURED], "carbine is two-handed")
	b.unit("cap").injuries.append(_inj("left_arm", "fracture"))
	p = b.preview_shot("cap", "syndicate_thug_0")
	assert_true(p["ok"], "pistol is one-handed")
	assert_true(p["parts"].has([CqbCombat.K_INJURY, -15]))


func test_sprinting_unit_drops_to_normal_after_a_leg_injury() -> void:
	var b: CqbBattle = _battle()
	assert_true(b.apply(CqbAction.stance("cap", "sprint"))["ok"])
	b.unit("cap").injuries.append(_inj("right_leg", "fracture"))
	_round(b)
	assert_eq(b.unit("cap").stance, "normal")
	assert_eq(b.unit("cap").ap, 3)


func test_bleeding_each_turn_until_first_aid() -> void:
	var b: CqbBattle = _battle()
	b.unit("cap").injuries.append(_inj("left_arm", "bleed"))
	var r: Dictionary = _round(b)
	assert_eq(b.unit("cap").hp, 9)
	assert_eq(r["bled"], {"cap": 1})
	r = b.apply(CqbAction.first_aid("doc", "cap"))
	assert_true(r["ok"], str(r))
	assert_eq([r["revived"], b.first_aid_kits, b.unit("doc").ap], [false, 2, 2])
	_round(b)
	assert_eq(b.unit("cap").hp, 9, "stabilised")
	r = b.apply(CqbAction.first_aid("doc", "cap"))
	assert_eq(r["reason"], CqbAction.R_NOTHING_TO_TREAT)


func test_turgan_ignores_only_the_first_injury() -> void:
	var b: CqbBattle = _battle()
	var res: Dictionary = _hit(b, "grut", "torso", 7)
	assert_true(res["injury_ignored"])
	assert_eq(b.unit("grut").injuries.size(), 0)
	assert_eq([b.unit("grut").hp, b.unit("grut").injury_ignores_left], [3, 0])
	b.unit("grut").hp = 10
	res = _hit(b, "grut", "torso", 7)
	assert_false(res["injury_ignored"])
	assert_eq(b.unit("grut").injuries.size(), 1)
	res = _hit(b, "doc", "head", 7)
	assert_false(res["injury_ignored"], "humans have no ignore")
	assert_eq(b.unit("doc").injuries.size(), 1)


func test_downed_two_turns_then_death() -> void:
	var b: CqbBattle = _battle()
	var res: Dictionary = _hit(b, "doc", "torso", 20)
	assert_eq(res["downed_units"], ["doc"] as Array[String])
	var doc: CqbUnit = b.unit("doc")
	assert_true(doc.downed and not doc.dead and doc.hp == 0)
	assert_false(doc.can_act())
	_round(b)    # end of turn 1 (the turn it went down) does not count
	assert_eq([doc.downed_turns_left, doc.dead], [2, false])
	_round(b)    # end of turn 2
	assert_eq([doc.downed_turns_left, doc.dead], [1, false])
	assert_eq(b.turn, 3)
	var r: Dictionary = _round(b)    # end of turn 3 = second full turn
	assert_true(doc.dead)
	assert_eq(r["dead_units"], ["doc"] as Array[String])
	assert_eq(b.result, "", "crew death is not the end")


func test_first_aid_on_the_last_turn_saves() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "doc", "torso", 20)
	_round(b)
	_round(b)
	var r: Dictionary = b.apply(CqbAction.first_aid("cap", "doc"))
	assert_true(r["ok"], str(r))
	assert_true(r["revived"])
	var doc: CqbUnit = b.unit("doc")
	assert_eq([doc.downed, doc.hp, doc.ap], [false, int(reg.cqb_rules()["downed"]["revive_hp"]), 0])
	_round(b)
	assert_false(doc.dead)
	assert_eq(doc.ap, 3)


func test_first_aid_refusals() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "grut", "torso", 20)
	var r: Dictionary = b.apply(CqbAction.first_aid("cap", "grut"))
	assert_eq(r["reason"], CqbAction.R_NOT_ADJACENT)
	r = b.apply(CqbAction.first_aid("cap", "doc"))
	assert_eq(r["reason"], CqbAction.R_NOTHING_TO_TREAT)
	r = b.apply(CqbAction.first_aid("cap", "syndicate_thug_0"))
	assert_eq(r["reason"], CqbAction.R_BAD_TARGET)
	b.unit("doc").injuries.append(_inj("head", "bleed"))
	assert_true(b.apply(CqbAction.stance("cap", "sprint"))["ok"])
	r = b.apply(CqbAction.first_aid("cap", "doc"))
	assert_eq(r["reason"], CqbAction.R_STANCE_FORBIDS)
	b.first_aid_kits = 0
	r = b.apply(CqbAction.first_aid("doc", "doc"))
	assert_eq(r["reason"], CqbAction.R_NO_KITS, "self-treatment is allowed but needs a kit")


func test_enemies_die_at_zero_and_downed_units_die_when_hit() -> void:
	var b: CqbBattle = _battle()
	var res: Dictionary = _hit(b, "syndicate_thug_0", "torso", 20)
	assert_eq([res["dead_units"], res["downed_units"]], [["syndicate_thug_0"] as Array[String], [] as Array[String]])
	_hit(b, "doc", "torso", 20)
	res = _hit(b, "doc", "head", 1)
	assert_eq(res["dead_units"], ["doc"] as Array[String])
	assert_true(b.unit("doc").dead)


func test_captain_death_ends_the_battle() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "cap", "torso", 20)
	assert_true(b.unit("cap").downed)
	assert_eq(b.result, "")
	_round(b)
	_round(b)
	_round(b)
	assert_true(b.unit("cap").dead)
	assert_eq([b.result, b.over], ["captain_dead", true])
	var r: Dictionary = b.apply(CqbAction.wait("doc"))
	assert_eq(r["reason"], CqbAction.R_BATTLE_OVER)


func test_injuries_replay_identically() -> void:
	var b: CqbBattle = _battle()
	var thug: CqbUnit = b.unit("syndicate_thug_0")
	thug.cell = Vector2i(5, 2)
	for i: int in 3:
		b.apply(CqbAction.shoot("cap", thug.id))
		b.apply(CqbAction.shoot("cap", thug.id))
		b.apply(CqbAction.shoot("cap", thug.id))
		_round(b)
	var again: CqbBattle = _battle()
	again.unit("syndicate_thug_0").cell = Vector2i(5, 2)
	for a: Dictionary in b.action_log:
		assert_true(again.apply(a)["ok"])
	assert_eq(JSON.stringify(again.state_dict()), JSON.stringify(b.state_dict()))


func test_part_and_injury_names_are_translated() -> void:
	var csv: String = FileAccess.get_file_as_string("res://localization/strings.csv")
	var keys: Array[String] = ["CQB_INJURY_BLEED", "CQB_INJURY_FRACTURE"]
	for p: Dictionary in parts:
		keys.append("CQB_PART_" + str(p["id"]).to_upper())
	for t: Variant in inj_rules["types"]:
		assert_true(keys.has("CQB_INJURY_" + str(t).to_upper()))
	for k: String in keys:
		assert_true(csv.contains("\n" + k + ","), k)
