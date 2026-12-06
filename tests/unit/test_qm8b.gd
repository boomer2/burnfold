extends GutTest
## Art-QM-8b: the thin HUD's per-part readout (state per body part, coloured green / amber /
## red from the unit's injuries; the battle has no per-part HP), the kit slots filled from data
## the unit already has (weapon, crew traits, then empty implant slots) with hover names, and
## log lines coloured by kind. Visual only.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	CqbMapView.force_iso = false
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _screen() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true, "traits": ["steady_hands", "jittery"]},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}]})
	s._select("cap")
	return s


func _hud(s: Control) -> CqbThinHud:
	return s.iso_hud() as CqbThinHud


func test_part_rows_follow_injuries() -> void:
	var s: Control = _screen()
	var u: CqbUnit = s.battle.unit("cap")
	u.part_hp = {}   # the state readout is the flag-off view; flag-on numbers are tested in test_cqb_part_hp.gd
	for part: String in CqbThinHud.PART_ORDER:
		var row: Dictionary = CqbThinHud.part_row(u, part)
		assert_eq(row["state_key"], "CQB_HUD_PART_OK", part)
		assert_eq(row["color"], CqbThinHud.GREEN)
	u.injuries.append({"part": "right_arm", "type": "bleed", "stabilized": false})
	u.injuries.append({"part": "left_leg", "type": "fracture", "stabilized": false})
	u.injuries.append({"part": "head", "type": "bleed", "stabilized": true})
	assert_eq(CqbThinHud.part_row(u, "right_arm")["state_key"], "CQB_INJURY_BLEED")
	assert_eq(CqbThinHud.part_row(u, "right_arm")["color"], CqbThinHud.T_RED)
	assert_eq(CqbThinHud.part_row(u, "left_leg")["state_key"], "CQB_INJURY_FRACTURE")
	assert_eq(CqbThinHud.part_row(u, "left_leg")["color"], CqbThinHud.T_AMBER)
	assert_eq(CqbThinHud.part_row(u, "head")["state_key"], "CQB_HUD_PART_STABLE")
	assert_eq(CqbThinHud.part_row(u, "head")["color"], CqbThinHud.T_AMBER)
	assert_eq(CqbThinHud.part_row(u, "torso")["state_key"], "CQB_HUD_PART_OK")


func test_readout_covers_every_rule_part() -> void:
	var parts: Array = []
	for p: Dictionary in reg.cqb_rules()["body_parts"]:
		parts.append(str(p["id"]))
	parts.sort()
	var ours: Array = CqbThinHud.PART_ORDER.duplicate()
	ours.sort()
	assert_eq(ours, parts, "one readout row per cqb_rules body part")


func test_part_plate_cells_fit_and_text_fits_in_every_language() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	assert_true(hud.panels().has(CqbThinHud.PART_R))
	var prev: String = TranslationServer.get_locale()
	for loc: String in ["en", "ko", "ja", "zh_Hans"]:
		TranslationServer.set_locale(loc)
		for i: int in CqbThinHud.PART_ORDER.size():
			var cell: Rect2 = hud.part_cell(i)
			assert_true(CqbThinHud.PART_R.encloses(cell), "cell %d inside the plate" % i)
			var label: String = tr(CqbThinHud.PART_KEYS[CqbThinHud.PART_ORDER[i]])
			assert_lte(hud._tw(label) + 14.0, cell.size.x, "%s %s fits beside its state mark" % [loc, label])
	TranslationServer.set_locale(prev)


func test_part_hover_names_the_part_and_state() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	s.battle.unit("cap").injuries.append({"part": "right_arm", "type": "bleed", "stabilized": false})
	var i: int = CqbThinHud.PART_ORDER.find("right_arm")
	assert_eq(hud.hit_at(hud.part_cell(i).get_center()), "part:right_arm")
	hud.hover = "part:right_arm"
	var txt: String = hud.hover_text()
	assert_string_contains(txt, tr("CQB_PART_RIGHT_ARM"))
	assert_string_contains(txt, tr("CQB_INJURY_BLEED"))
	assert_true(CqbThinHud.SCREEN.encloses(hud.slot_tip_rect(txt)))
	assert_eq(CqbThinHud.part_row(s.battle.unit("cap"), "right_arm")["mark"], "bleed")
	assert_eq(CqbThinHud.part_row(s.battle.unit("cap"), "head")["mark"], "ok")


func test_slots_come_from_weapon_and_traits_then_empty() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	var kit: Array[Dictionary] = hud.slots(s.battle.unit("cap"))
	assert_eq(kit.size(), CqbThinHud.SLOT_N)
	assert_eq(kit[0]["kind"], "weapon")
	assert_eq(kit[0]["name_key"], reg.cqb_weapon("stun_pistol")["name_key"])
	assert_eq(kit[1]["kind"], "trait")
	assert_eq(kit[1]["polarity"], "positive")
	assert_eq(kit[2]["kind"], "trait")
	assert_eq(kit[2]["polarity"], "negative")
	var kit2: Array[Dictionary] = hud.slots(s.battle.unit("gun"))
	assert_eq([kit2[0]["kind"], kit2[1]["kind"], kit2[2]["kind"]], ["weapon", "empty", "empty"])
	assert_string_contains(hud.slot_text(kit[0]), tr(str(kit[0]["name_key"])))
	assert_eq(hud.slot_text(kit2[2]), tr("CQB_HUD_SLOT_EMPTY"))


func test_slot_hover_hits_and_does_not_change_the_battle() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = _hud(s)
	var before: String = JSON.stringify(s.battle.unit("cap").cell) + str(s.battle.unit("cap").ap)
	for i: int in CqbThinHud.SLOT_N:
		var c: Vector2 = hud.slot_rect(i).get_center()
		assert_eq(hud.hit_at(c), "slot:%d" % i)
		hud.hover = "slot:%d" % i
		var tip: Rect2 = hud.slot_tip_rect(hud.slot_text(hud.slots(s.battle.unit("cap"))[i]))
		assert_true(CqbThinHud.SCREEN.encloses(tip), "tip on screen")
		assert_false(tip.intersects(CqbThinHud.UNIT_R), "tip sits above the unit plate")
		hud.click_at(c)
	assert_eq(JSON.stringify(s.battle.unit("cap").cell) + str(s.battle.unit("cap").ap), before)


func test_log_colours_by_kind() -> void:
	assert_eq(CqbThinHud.log_color("hit"), CqbThinHud.T_AMBER)
	assert_eq(CqbThinHud.log_color("damage"), CqbThinHud.T_RED)
	assert_eq(CqbThinHud.log_color("miss"), CqbThinHud.T_DIM)
	assert_eq(CqbThinHud.log_color("aid"), CqbThinHud.GREEN)
	assert_eq(CqbThinHud.log_color("info"), CqbThinHud.T_MAIN)
	assert_ne(CqbThinHud.log_color("hit"), CqbThinHud.log_color("miss"))


func test_hits_on_the_crew_log_as_damage() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = s.battle.unit("cap")
	var thug: CqbUnit = null
	for u: CqbUnit in s.battle.units:
		if u.side == CqbUnit.Side.ENEMY:
			thug = u
	s._log_result(thug.id, {"kind": CqbAction.SHOOT, "target": "cap"}, {"ok": true, "hit": true, "damage": 2})
	assert_eq(s.log_kinds[s.log_kinds.size() - 1], "damage")
	s._log_result(cap.id, {"kind": CqbAction.SHOOT, "target": thug.id}, {"ok": true, "hit": true, "damage": 2})
	assert_eq(s.log_kinds[s.log_kinds.size() - 1], "hit")
	assert_eq(s.log_kinds.size(), s.log_lines.size())
