extends GutTest
## M1-05: CqbCombat (hit chance parts, clamping, rolls, body-part pick) and shoot/reload actions in CqbBattle.

const MAP: String = "m1_three_rooms"
const DOOR_A: Vector2i = Vector2i(9, 3)

var reg: DataRegistry
var acc: Dictionary
var pistol: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	acc = reg.cqb_rules()["accuracy"]
	pistol = reg.cqb_weapon("pistol")


func _battle(member: Dictionary = {}) -> CqbBattle:
	var m: Dictionary = {"id": "cap", "species": "human", "weapon": "pistol", "captain": true}
	m.merge(member, true)
	var b: CqbBattle = CqbBattle.create(reg, MAP, 11, [m], {"part_hp": false})   # M1 rules; part HP has its own tests
	assert_not_null(b)
	return b


## Puts the thug in the airlock at `at`, 4 cells from the captain at (2, 2) when at = (6, 2).
func _thug_at(b: CqbBattle, at: Vector2i) -> CqbUnit:
	var t: CqbUnit = b.unit("syndicate_thug_0")
	t.cell = at
	return t


func _refused(b: CqbBattle, a: Dictionary, reason: String) -> void:
	var before: String = JSON.stringify(b.state_dict())
	var r: Dictionary = b.apply(a)
	assert_eq([r["ok"], r["reason"]], [false, reason])
	assert_eq(JSON.stringify(b.state_dict()), before, "refused shots change nothing, not even the RNG")


func test_base_and_range_modifiers() -> void:
	var hc: Dictionary = CqbCombat.hit_chance(pistol, 4, false, 0, 0, 0, acc)
	assert_eq(hc["pct"], 70)
	assert_eq(hc["parts"], [[CqbCombat.K_WEAPON, 70]])
	hc = CqbCombat.hit_chance(pistol, 7, false, 0, 0, 0, acc)
	assert_eq(hc["pct"], 55, "3 cells past optimal range 4, -5 each")
	assert_eq(hc["parts"], [[CqbCombat.K_WEAPON, 70], [CqbCombat.K_RANGE, -15]])
	assert_eq(CqbCombat.range_pct(pistol, 1, acc), 0, "no bonus inside optimal range")


func test_cover_stance_trait_and_injury_parts() -> void:
	var hc: Dictionary = CqbCombat.hit_chance(pistol, 2, true, -20, 10, -15, acc)
	assert_eq(hc["parts"], [[CqbCombat.K_WEAPON, 70], [CqbCombat.K_COVER, -25], [CqbCombat.K_STANCE, -20],
			[CqbCombat.K_TRAIT, 10], [CqbCombat.K_INJURY, -15]])
	assert_eq(hc["pct"], 20)


func test_clamped_to_min_and_max() -> void:
	var sure: Dictionary = CqbCombat.hit_chance({"accuracy_pct": 200, "optimal_range": 4}, 1, false, 0, 0, 0, acc)
	assert_eq([sure["pct"], sure["raw"]], [95, 200])
	var hopeless: Dictionary = CqbCombat.hit_chance(pistol, 14, true, -20, -10, -25, acc)
	assert_eq(hopeless["pct"], int(acc["min_pct"]))
	assert_lt(int(hopeless["raw"]), 5)


func test_low_cover_is_the_cell_next_to_the_target() -> void:
	var g: CqbGrid = CqbGrid.from_map(reg.cqb_map(MAP), reg.cqb_rules())
	assert_true(CqbCombat.in_low_cover(g, Vector2i(7, 3), Vector2i(2, 3)), "(3,3) is cover next to the target")
	assert_true(CqbCombat.in_low_cover(g, Vector2i(1, 3), Vector2i(5, 3)), "(4,3) is cover, same from the other side")
	assert_false(CqbCombat.in_low_cover(g, Vector2i(2, 3), Vector2i(7, 3)), "cover next to the shooter does not help the target")
	assert_false(CqbCombat.in_low_cover(g, Vector2i(4, 4), Vector2i(5, 3)), "point-blank ignores cover")
	assert_false(CqbCombat.in_low_cover(g, Vector2i(1, 2), Vector2i(6, 2)))


func test_battle_preview_applies_stance_and_traits() -> void:
	var b: CqbBattle = _battle({"traits": ["steady_hands"]})
	_thug_at(b, Vector2i(6, 2))
	var p: Dictionary = b.preview_shot("cap", "syndicate_thug_0")
	assert_eq([p["ok"], p["pct"], p["distance"]], [true, 80, 4])
	assert_true(b.apply(CqbAction.stance("cap", "sprint"))["ok"])
	p = b.preview_shot("cap", "syndicate_thug_0")
	assert_eq(p["pct"], 60, "70 + 10 trait - 20 sprint")
	var j: CqbBattle = _battle({"traits": ["jittery"]})
	_thug_at(j, Vector2i(6, 2))
	assert_eq(j.preview_shot("cap", "syndicate_thug_0")["pct"], 60)
	assert_null(CqbBattle.create(reg, MAP, 1, [{"id": "a", "species": "human", "weapon": "pistol", "traits": ["nope"]}]))
	assert_push_error("unknown trait 'nope'")


func test_ten_thousand_rolls_match_the_chance() -> void:
	var rng: SeededRng = SeededRng.new(20261119)
	for pct: int in [5, 37, 63, 95]:
		var hits: int = 0
		for i: int in 10000:
			if CqbCombat.roll_hit(rng, pct)["hit"]:
				hits += 1
		assert_between(hits, pct * 100 - 200, pct * 100 + 200, "pct %d" % pct)


func test_body_part_pick_follows_weights() -> void:
	var rng: SeededRng = SeededRng.new(5)
	var parts: Array = reg.cqb_rules()["body_parts"]
	var counts: Dictionary = {}
	for i: int in 10000:
		var p: String = CqbCombat.pick_part(rng, parts)
		counts[p] = int(counts.get(p, 0)) + 1
	assert_eq(counts.keys().size(), 6)
	for p: Dictionary in parts:
		assert_between(int(counts[p["id"]]), int(p["hit_weight"]) * 100 - 200, int(p["hit_weight"]) * 100 + 200, str(p["id"]))


func test_shoot_spends_ap_and_ammo_and_is_replayable() -> void:
	var b: CqbBattle = _battle()
	_thug_at(b, Vector2i(6, 2))
	var r: Dictionary = b.apply(CqbAction.shoot("cap", "syndicate_thug_0"))
	assert_true(r["ok"], str(r))
	assert_eq([r["ap_spent"], r["pct"], b.unit("cap").ap, b.unit("cap").ammo], [1, 70, 2, 7])
	assert_eq(r["hit"], int(r["roll"]) <= 70)
	assert_true(b.unit("syndicate_thug_0").alerted, "being shot at wakes the target")
	if r["hit"]:
		assert_eq(b.unit("syndicate_thug_0").hp, 8 - 3)
		assert_true(["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"].has(r["part"]))
	var other: CqbBattle = _battle()
	_thug_at(other, Vector2i(6, 2))
	var r2: Dictionary = other.apply(CqbAction.shoot("cap", "syndicate_thug_0"))
	assert_eq([r2["roll"], r2["hit"], r2["part"]], [r["roll"], r["hit"], r["part"]], "same seed, same shot")


func test_refusals() -> void:
	var b: CqbBattle = _battle()
	_refused(b, CqbAction.shoot("cap", "syndicate_thug_0"), CqbAction.R_OUT_OF_RANGE)
	_thug_at(b, Vector2i(11, 2))
	_refused(b, CqbAction.shoot("cap", "syndicate_thug_0"), CqbAction.R_NO_LOS)
	_refused(b, CqbAction.shoot("cap", "cap"), CqbAction.R_BAD_TARGET)
	_refused(b, CqbAction.shoot("cap", "ghost"), CqbAction.R_BAD_TARGET)
	b.grid.set_door_open(DOOR_A, true)
	b.unit("cap").cell = Vector2i(2, 3)
	_thug_at(b, Vector2i(14, 3))
	_refused(b, CqbAction.shoot("cap", "syndicate_thug_0"), CqbAction.R_OUT_OF_RANGE)
	_thug_at(b, Vector2i(6, 2))
	b.unit("cap").ammo = 0
	_refused(b, CqbAction.shoot("cap", "syndicate_thug_0"), CqbAction.R_NO_AMMO)
	assert_true(b.apply(CqbAction.reload_weapon("cap"))["ok"])
	assert_eq([b.unit("cap").ammo, b.unit("cap").ap], [8, 2])
	_refused(b, CqbAction.reload_weapon("cap"), CqbAction.R_FULL_AMMO)
	b.unit("cap").ap = 0
	_refused(b, CqbAction.shoot("cap", "syndicate_thug_0"), CqbAction.R_NOT_ENOUGH_AP)


func test_damage_until_dead() -> void:
	var b: CqbBattle = _battle()
	var t: CqbUnit = _thug_at(b, Vector2i(3, 2))
	b.unit("cap").cell = Vector2i(2, 2)
	var hits: int = 0
	var guard: int = 0
	while not t.dead and guard < 60:
		guard += 1
		if b.unit("cap").ap < 1:
			b.apply(CqbAction.end_turn())
			b.apply(CqbAction.end_turn())
			continue
		if b.unit("cap").ammo == 0:
			assert_true(b.apply(CqbAction.reload_weapon("cap"))["ok"])
			continue
		var before: int = t.hp
		var r: Dictionary = b.apply(CqbAction.shoot("cap", t.id))
		assert_true(r["ok"])
		if r["hit"]:
			hits += 1
			assert_eq(t.hp, maxi(0, before - 3), "3 damage per pistol hit")
			if t.hp == 0:
				assert_eq(r["dead_units"], [t.id] as Array[String], "enemies die at 0 HP, no downed state")
	assert_true(t.dead)
	assert_between(hits, 1, 3, "8 HP; bleeding (M1-06) may save a shot")
	_refused(b, CqbAction.shoot("cap", t.id), CqbAction.R_BAD_TARGET)


func test_stun_damage_does_not_touch_hp() -> void:
	var b: CqbBattle = _battle({"weapon": "stun_pistol"})
	var t: CqbUnit = _thug_at(b, Vector2i(3, 2))
	var guard: int = 0
	while t.stun == 0 and guard < 30:
		guard += 1
		if b.unit("cap").ap < 1:
			b.apply(CqbAction.end_turn())
			b.apply(CqbAction.end_turn())
			continue
		var r: Dictionary = b.apply(CqbAction.shoot("cap", t.id))
		assert_true(r["ok"])
		assert_true(r["nonlethal"])
	assert_eq([t.stun, t.hp], [3, 8])


func test_shots_make_noise() -> void:
	var b: CqbBattle = _battle()
	_thug_at(b, Vector2i(6, 2))
	var bruiser: CqbUnit = b.unit("turgan_bruiser_0")
	bruiser.cell = Vector2i(12, 2)
	var r: Dictionary = b.apply(CqbAction.shoot("cap", "syndicate_thug_0"))
	assert_eq(r["alerted"], [] as Array[String], "closed door A keeps the crew deck asleep; the thug is already alerted as the target")
	assert_false(bruiser.alerted)
	b.grid.set_door_open(DOOR_A, true)
	r = b.apply(CqbAction.shoot("cap", "syndicate_thug_0"))
	assert_eq(r["alerted"], ["turgan_bruiser_0"] as Array[String])


func test_hit_reason_keys_are_translated() -> void:
	var csv: String = FileAccess.get_file_as_string("res://localization/strings.csv")
	for k: String in CqbCombat.PART_KEYS:
		var line: String = ""
		for l: String in csv.split("\n"):
			if l.begins_with(k + ","):
				line = l
		assert_ne(line, "", k)
		assert_eq(line.split(",").size(), 5, k + " has 4 languages")
