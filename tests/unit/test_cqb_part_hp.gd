extends GutTest
## Rules R1-R22 phase 1 (docs/rules/CQB_PART_HP_IMPLANTS.md): per-part HP behind part_hp.enabled, damage
## mapping, disabled limbs, first aid, implants (slots, strain, effects, shop/loot hooks), save v2, the HUD
## numbers and a flag-on bot sim sanity run. Hits go through CqbBattle._apply_hit with fixed damage.

const MAP: String = "m1_three_rooms"
const THUG: String = "syndicate_thug_0"

var reg: DataRegistry
var rules: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	rules = reg.cqb_rules()


func _battle(on: bool = true, cap_implants: Dictionary = {}) -> CqbBattle:
	var cap: Dictionary = {"id": "cap", "species": "human", "weapon": "pistol", "captain": true}
	if not cap_implants.is_empty():
		cap["implants"] = cap_implants
	var b: CqbBattle = CqbBattle.create(reg, MAP, 9, [cap,
			{"id": "doc", "species": "human", "weapon": "carbine"}], {"part_hp": on})
	assert_not_null(b)
	b.unit("doc").cell = Vector2i(2, 3)   # next to the captain at (2, 2)
	return b


func _hit(b: CqbBattle, id: String, part: String, dmg: int) -> Dictionary:
	var res: Dictionary = {"damage": dmg, "nonlethal": false, "part": part, "dead_units": [] as Array[String]}
	b._apply_hit(b.unit(id), res)
	return res


func _has_fracture(u: CqbUnit, part: String) -> bool:
	for i: Dictionary in u.injuries:
		if str(i["part"]) == part and str(i["type"]) == "fracture":
			return true
	return false


# --- R1 flag -------------------------------------------------------------------------------------

func test_flag_is_on_in_data_and_off_override_keeps_m1_rules() -> void:
	assert_true(bool(rules["part_hp"]["enabled"]), "R1: on by default (Stefan chose B, 2026-12-06)")
	var dflt: CqbBattle = CqbBattle.create(reg, MAP, 9, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}])
	assert_true(dflt.part_hp_on, "no setup override: the data flag decides")
	assert_eq(dflt.unit("cap").part_max["right_arm"], 5)
	var b: CqbBattle = CqbBattle.create(reg, MAP, 9, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}],
			{"part_hp": false})
	assert_false(b.part_hp_on)
	assert_true(b.unit("cap").part_hp.is_empty())
	assert_false(b.unit("cap").to_dict().has("part_hp"), "state_dict unchanged with the flag off")
	_hit(b, "cap", "left_arm", 3)
	assert_eq(b.unit("cap").hp, 7, "M1 rule: full damage to the HP pool")


func test_frozen_golden_data_has_no_part_hp_block() -> void:
	# The sim golden runs on tests/fixtures/sim_golden/data, which predates part_hp: absent block = off,
	# so flipping the default in data/ keeps summary_hash a05b7729...
	var frozen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/sim_golden/data/cqb_rules.json"))
	assert_false(frozen.has("part_hp"))
	assert_false(CqbPartHp.enabled(frozen, {}))


# --- R2-R4 part HP --------------------------------------------------------------------------------

func test_part_max_from_share() -> void:
	var b: CqbBattle = _battle()
	var u: CqbUnit = b.unit("cap")
	assert_eq(u.part_max, {"head": 4, "torso": 10, "left_arm": 5, "right_arm": 5, "left_leg": 6, "right_leg": 6})
	assert_eq(u.part_hp, u.part_max)
	var t: CqbUnit = b.unit(THUG)   # max_hp 8: ceil(3.2)=4, 4, ceil(4.8)=5
	assert_eq([t.part_max["head"], t.part_max["torso"], t.part_max["left_arm"], t.part_max["left_leg"]], [4, 8, 4, 5])


func test_damage_hits_part_and_pool() -> void:
	var b: CqbBattle = _battle()
	var u: CqbUnit = b.unit("cap")
	_hit(b, "cap", "torso", 3)
	assert_eq([u.part_hp["torso"], u.hp], [7, 7], "torso: pool 100%")
	_hit(b, "cap", "right_arm", 3)
	assert_eq([u.part_hp["right_arm"], u.hp], [2, 5], "arm: pool ceil(3 x 50%) = 2")
	assert_eq(CqbPartHp.state(rules["part_hp"], 2, 5), "wounded")
	assert_eq(CqbPartHp.state(rules["part_hp"], 3, 5), "ok")
	assert_eq(CqbPartHp.state(rules["part_hp"], 0, 5), "disabled")


# --- R7-R11 disabled parts ------------------------------------------------------------------------

func test_disabled_arm_fractures_and_both_arms_block_shooting() -> void:
	var b: CqbBattle = _battle()
	var res: Dictionary = _hit(b, "doc", "left_arm", 6)
	var u: CqbUnit = b.unit("doc")
	assert_true(bool(res.get("disabled", false)))
	assert_true(_has_fracture(u, "left_arm"), "R7: disabled = fracture")
	assert_true(bool(b.injury_effects(u)["no_two_handed"]))
	assert_false(bool(b.injury_effects(u)["no_shoot"]))
	_hit(b, "doc", "right_arm", 6)
	assert_true(bool(b.injury_effects(u)["no_shoot"]), "R9: both arms")
	u.weapon = "pistol"
	b._weapons["pistol"] = reg.cqb_weapon("pistol")
	var p: Dictionary = b.preview_shot("doc", THUG)
	assert_eq(p["reason"], CqbAction.R_ARM_INJURED, "Q4: no one-hand pistol exception")


func test_both_legs_disabled_crawl() -> void:
	var b: CqbBattle = _battle()
	var u: CqbUnit = b.unit("doc")
	var normal: int = b.cells_per_ap(u)
	_hit(b, "doc", "left_leg", 6)
	assert_eq(b.cells_per_ap(u), normal - 1, "one leg: existing table")
	_hit(b, "doc", "right_leg", 6)
	assert_true(bool(b.injury_effects(u)["crawl"]))
	assert_eq(b.cells_per_ap(u), 1, "R10: crawl")
	assert_false(b.stance_allowed(u, "sprint"))


func test_vital_part_zero_goes_down_or_dies() -> void:
	var b: CqbBattle = _battle()
	var res: Dictionary = _hit(b, "cap", "head", 4)
	assert_true(b.unit("cap").downed, "R11: captain goes down")
	assert_eq(b.unit("cap").hp, 0)
	assert_true(res["downed_units"].has("cap"))
	_hit(b, THUG, "head", 4)
	assert_true(b.unit(THUG).dead, "enemies without a downed state die")


func test_limb_zero_alone_does_not_kill() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "cap", "left_leg", 9)
	var u: CqbUnit = b.unit("cap")
	assert_false(u.dead or u.downed, "R14")
	assert_eq(u.hp, 5, "pool ceil(9 x 50%) = 5")


# --- R12 first aid --------------------------------------------------------------------------------

func test_first_aid_heals_worst_part_not_disabled() -> void:
	var b: CqbBattle = _battle()
	var u: CqbUnit = b.unit("cap")
	_hit(b, "cap", "right_arm", 3)   # 2/5, hp 8
	_hit(b, "cap", "left_leg", 9)    # 0/6 disabled, hp 3
	u.injuries = u.injuries.filter(func(i: Dictionary) -> bool: return str(i["type"]) != "bleed")
	var res: Dictionary = b.apply(CqbAction.first_aid("doc", "cap"))
	assert_true(res["ok"], str(res))
	assert_eq(res["healed_part"], "right_arm")
	assert_eq(u.part_hp["right_arm"], 5)
	assert_eq(u.part_hp["left_leg"], 0, "disabled parts stay at 0")
	assert_eq(u.hp, 3 + 2, "pool follows: ceil(3 x 50%)")


func test_first_aid_revive_lifts_vital_parts() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "cap", "head", 4)
	assert_true(b.apply(CqbAction.first_aid("doc", "cap"))["ok"])
	var u: CqbUnit = b.unit("cap")
	assert_false(u.downed)
	assert_eq([u.hp, u.part_hp["head"]], [1, 1])


# --- R15-R20 implants -----------------------------------------------------------------------------

func test_implant_data_slots_and_strain() -> void:
	assert_eq(CqbImplants.slots(rules), ["head", "torso", "arms", "legs"])
	assert_eq(CqbImplants.defs(rules).size(), 7)
	assert_eq(CqbImplants.shop_ids(rules).size(), 6, "the candidate is not sold")
	for id: String in CqbImplants.defs(rules):
		var d: Dictionary = CqbImplants.implant_def(rules, id)
		assert_true(CqbImplants.slots(rules).has(str(d["slot"])), id)
		assert_between(int(d["strain"]), 1, 2, id)
	var lo: Dictionary = CqbImplants.empty_loadout(rules)
	lo["torso"] = "ceramic_rib_lattice"
	lo["arms"] = "servo_tendon_sleeve"
	assert_eq(CqbImplants.check_loadout(rules, "human", lo), "", "strain 4 = cap")
	assert_eq(CqbImplants.can_install(rules, "human", lo, "retinal_ir_overlay"), "over_strain")
	assert_eq(CqbImplants.can_install(rules, "turgan", lo, "retinal_ir_overlay"), "", "turgan cap 5")
	assert_eq(CqbImplants.strain_cap(rules, "silik"), 3)
	lo["legs"] = "hemostatic_mesh"
	assert_eq(CqbImplants.check_loadout(rules, "turgan", lo), "wrong_slot")


func test_shop_and_upkeep_hooks() -> void:
	assert_eq(CqbImplants.price_cr(rules, "servo_tendon_sleeve"), 400)
	assert_eq(CqbImplants.price_cr(rules, "hemostatic_mesh"), 200)
	assert_eq([CqbImplants.install_cost_cr(rules), CqbImplants.remove_cost_cr(rules)], [100, 100])
	var lo: Dictionary = {"head": "retinal_ir_overlay", "torso": "", "arms": "servo_tendon_sleeve", "legs": ""}
	assert_eq(CqbImplants.upkeep_cr(rules, lo), 75)
	var rng: SeededRng = SeededRng.new(3)
	var slot: String = CqbImplants.reject_slot(rng, lo)
	assert_true(slot in ["head", "arms"])
	assert_eq(CqbImplants.reject_slot(rng, CqbImplants.empty_loadout(rules)), "")
	var found: int = 0
	for i: int in 400:
		var id: String = CqbImplants.roll_crate(rng, rules)
		if id != "":
			found += 1
			assert_true(CqbImplants.shop_ids(rules).has(id))
	assert_between(found, 5, 40, "about 5% of 400 crates")


func test_implant_effects_in_battle() -> void:
	var b: CqbBattle = _battle(true, {"head": "cranial_ceramic_cap", "arms": "servo_tendon_sleeve"})
	var u: CqbUnit = b.unit("cap")
	assert_eq(u.part_max["head"], 6, "cap +2")
	assert_eq(int(b.injury_effects(u)["accuracy_pct"]), 5 - 3, "servo +5, headache -3 (human)")
	b = _battle(true, {"head": "retinal_ir_overlay"})
	u = b.unit("cap")
	assert_eq(b.vision_range(u), int(rules["vision"]["range_cells"]) + 1)
	assert_eq(int(b.injury_effects(u)["accuracy_pct"]), -5, "glare when lit")
	b.blackout = true
	assert_eq(int(b.injury_effects(u)["accuracy_pct"]), 0, "no glare in a blackout")


func test_implant_two_handed_and_leg_brace() -> void:
	var b: CqbBattle = _battle(true, {"arms": "servo_tendon_sleeve", "legs": "ankle_exo_brace"})
	var u: CqbUnit = b.unit("cap")
	var normal: int = b.cells_per_ap(u)
	_hit(b, "cap", "left_arm", 6)
	assert_false(bool(b.injury_effects(u)["no_two_handed"]), "servo: one arm out still two-handed")
	_hit(b, "cap", "left_leg", 6)
	assert_eq(b.cells_per_ap(u), normal, "brace ignores one leg")
	assert_true(b.stance_allowed(u, "sprint"))


func test_implants_inert_with_flag_off() -> void:
	var b: CqbBattle = _battle(false, {"head": "retinal_ir_overlay"})
	var u: CqbUnit = b.unit("cap")
	assert_eq(u.implants["head"], "retinal_ir_overlay", "data stays for the HUD")
	assert_eq(b.vision_range(u), int(rules["vision"]["range_cells"]), "R1: no effect when off")


func test_hemostatic_mesh_and_shunt() -> void:
	var b: CqbBattle = _battle(true, {"torso": "hemostatic_mesh"})
	var u: CqbUnit = b.unit("cap")
	u.injuries.append({"part": "torso", "type": "bleed", "stabilized": false})
	assert_eq(int(b.injury_effects(u)["bleed_per_turn"]), 0, "1 - 1")
	b = _battle(true, {"head": "pain_gate_shunt"})
	_hit(b, "cap", "torso", 10)
	assert_eq(b.unit("cap").downed_turns_left, int(rules["downed"]["turns_before_death"]) + 1)


# --- determinism, HUD, save, sim -------------------------------------------------------------------

func test_replay_with_flag_on() -> void:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 9, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}],
			{"part_hp": true})
	b.apply(CqbAction.end_turn())
	b.apply(CqbAction.end_turn())
	var again: CqbBattle = CqbBattle.replay(reg, b.setup, b.action_log)
	assert_eq(again.state_dict(), b.state_dict())
	assert_true(again.unit("cap").to_dict().has("part_hp"))


func test_hud_part_row_numbers() -> void:
	var b: CqbBattle = _battle()
	_hit(b, "cap", "right_arm", 3)
	var row: Dictionary = CqbThinHud.part_row(b.unit("cap"), "right_arm")
	assert_eq([row["hp"], row["max"], row["state_key"]], [2, 5, "CQB_HUD_PART_WOUNDED"])
	row = CqbThinHud.part_row(b.unit("cap"), "torso")
	assert_eq([row["hp"], row["max"], row["state_key"]], [10, 10, "CQB_HUD_PART_OK"])
	var off: CqbBattle = _battle(false)
	assert_false(CqbThinHud.part_row(off.unit("cap"), "torso").has("hp"), "flag off: state readout")


func test_save_v2_migrates_v1() -> void:
	assert_eq(SaveService.SAVE_VERSION, 2)
	var svc: SaveService = SaveService.new()
	var v1: Dictionary = {"save_version": 1, "payload": {"crew": [{"id": "cap"}, {"id": "doc", "implants": {"head": "retinal_ir_overlay"}}]}}
	var res: Dictionary = svc.migrate(v1)
	assert_true(res["ok"])
	var crew: Array = res["data"]["payload"]["crew"]
	assert_eq(crew[0]["implants"], {"head": "", "torso": "", "arms": "", "legs": ""})
	assert_eq(crew[1]["implants"]["head"], "retinal_ir_overlay")
	assert_eq(crew[0]["implants_off"], [])
	assert_eq(int(res["data"]["save_version"]), 2)


func test_flag_on_bot_sim_sanity() -> void:
	var sim: CqbSim = CqbSim.new(reg)
	sim.part_hp = true
	var a: Dictionary = sim.run(4242, 16)
	var again: Dictionary = sim.run(4242, 16)
	assert_eq(a, again, "deterministic with the flag on")
	assert_eq(int(a["matches"]), 16)
	var r: Dictionary = sim.play(2, 1, 99)
	assert_true(CqbSim.OUTCOMES.has(str(r["outcome"])), str(r))


func test_turgan_ignore_only_covers_the_bleed_roll() -> void:
	var b: CqbBattle = CqbBattle.create(reg, MAP, 9, [
			{"id": "cap", "species": "human", "weapon": "pistol", "captain": true},
			{"id": "grut", "species": "turgan", "weapon": "shotgun"}], {"part_hp": true})
	var res: Dictionary = _hit(b, "grut", "torso", 7)   # 7 x 15% = 100%: always rolls an injury
	assert_true(res["injury_ignored"], "first bleed ignored")
	assert_eq(b.unit("grut").injuries.size(), 0)
	b.unit("grut").hp = 10   # keep him up: a second big hit would down him through the pool
	res = _hit(b, "grut", "left_arm", 6)   # part HP 5 -> 0: fracture comes from part HP, not the roll (R7)
	assert_false(res["injury_ignored"])
	assert_true(_has_fracture(b.unit("grut"), "left_arm"))
