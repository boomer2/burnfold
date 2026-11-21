extends GutTest
## M1-09: CQB screen and input map — keyboard + gamepad events on every cqb_* action, pad-only
## move → shoot → end turn, path and hit previews, fog, the capture-only warning, the action menu.

const MAP: String = "m1_three_rooms"
const ACTIONS: Array[String] = [
	"cqb_cursor_up", "cqb_cursor_down", "cqb_cursor_left", "cqb_cursor_right",
	"cqb_confirm", "cqb_cancel", "cqb_action_menu", "cqb_next_unit", "cqb_prev_unit",
	"cqb_end_turn", "cqb_stance_stealth", "cqb_stance_normal", "cqb_stance_sprint", "pause",
]

var reg: DataRegistry
var screen: Control


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	screen = null


func _screen(seed_value: int = 5, contract: String = "dead_or_alive", enemies: Array = []) -> Control:
	screen = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	var opts: Dictionary = {"contract": contract}
	if not enemies.is_empty():
		opts["enemies"] = enemies
	screen.start_battle(reg, MAP, seed_value, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}], opts)
	return screen


## Instantiates and starts a default 1v1 airlock duel (thug in the same room).
func _duel(seed_value: int = 5, contract: String = "dead_or_alive") -> Control:
	screen = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, seed_value, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
			{"contract": contract, "enemies": [{"enemy": "syndicate_thug", "cell": [5, 2]}]})
	return screen


func _pad(action: String) -> InputEventJoypadButton:
	var ev: InputEventJoypadButton = InputEventJoypadButton.new()
	ev.pressed = true
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			ev.button_index = (e as InputEventJoypadButton).button_index
			return ev
	fail_test("no pad event for " + action)
	return ev


func test_every_cqb_action_has_keyboard_and_gamepad() -> void:
	for action: String in ACTIONS:
		assert_true(InputMap.has_action(action), action)
		var keys: int = 0
		var pads: int = 0
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventKey:
				keys += 1
			elif e is InputEventJoypadButton or e is InputEventJoypadMotion:
				pads += 1
		assert_gt(keys, 0, action + " keyboard")
		assert_gt(pads, 0, action + " gamepad")


func test_pad_only_move_shoot_and_end_turn() -> void:
	var s: Control = _duel()
	s.get_node("%MapView").use_placeholder = true  # plan-axis d-pad steps (iso steps: test_iso5)
	var cap: CqbUnit = s.battle.unit("cap")
	var start: Vector2i = cap.cell
	# Cursor starts on the captain; walk it two cells toward the thug at (5, 2), confirm to move.
	assert_true(s.handle_event(_pad("cqb_cursor_right")))
	assert_true(s.handle_event(_pad("cqb_cursor_right")))
	assert_eq(s.cursor, start + Vector2i(2, 0))
	assert_true(s.path_preview()["ok"])
	assert_true(s.handle_event(_pad("cqb_confirm")))
	assert_eq(cap.cell, start + Vector2i(2, 0), "moved with the d-pad")
	# Aim at the thug and shoot.
	assert_true(s.handle_event(_pad("cqb_cursor_right")))
	assert_eq(s.cursor, s.battle.unit("syndicate_thug_0").cell)
	assert_true(s.shot_preview_at_cursor()["ok"])
	var ammo: int = cap.ammo
	assert_true(s.handle_event(_pad("cqb_confirm")))
	assert_eq(cap.ammo, ammo - 1, "shot with the face button")
	var turn: int = s.battle.turn
	assert_true(s.handle_event(_pad("cqb_end_turn")))
	assert_gt(s.battle.turn, turn, "end turn with Start")
	assert_eq(s.battle.side_to_act, CqbUnit.Side.PLAYER)


func test_path_and_ap_preview_match_the_battle() -> void:
	var s: Control = _duel()
	s.cursor = Vector2i(6, 2)
	var p: Dictionary = s.path_preview()
	var raw: Dictionary = s.battle.preview_move("cap", Vector2i(6, 2))
	assert_eq(p["ok"], raw["ok"])
	assert_eq(p["ap_cost"], raw["ap_cost"])
	assert_eq(p["cells"], raw["cells"])
	assert_gt(int(p["cells"]), 0)


func test_hit_preview_lists_the_parts() -> void:
	var s: Control = _duel()
	s.cursor = s.battle.unit("syndicate_thug_0").cell
	s.refresh()
	var shot: Dictionary = s.shot_preview_at_cursor()
	assert_true(shot["ok"])
	assert_gt(int(shot["pct"]), 0)
	assert_gt((shot["parts"] as Array).size(), 0)
	assert_string_contains(s.get_node("%PreviewLabel").text, str(shot["pct"]))


func test_fog_hides_cells_the_crew_has_not_seen() -> void:
	var s: Control = _duel()
	var bridge: Vector2i = Vector2i(24, 3)
	assert_false(s.is_seen(bridge), "the far room starts unseen")
	assert_true(s.is_visible_now(s.battle.unit("cap").cell))
	assert_true(s.is_seen(s.battle.unit("cap").cell))
	assert_true(s.is_seen(s.battle.unit("syndicate_thug_0").cell), "the thug is in the airlock")


func test_capture_only_warning_shows_on_a_low_hp_target() -> void:
	screen = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}],
			{"contract": "capture_only", "enemies": [{"enemy": "bounty_target_c", "cell": [5, 2]}]})
	var s: Control = screen
	var t: CqbUnit = s.battle.unit("bounty_target_c_0")
	t.hp = 2
	s.cursor = t.cell
	s.refresh()
	assert_true(s.shot_preview_at_cursor()["capture_warning"])
	assert_eq(s.get_node("%WarningLabel").text, tr("CQB_CAPTURE_WARNING"))


func test_action_menu_lists_reload_when_the_magazine_is_short() -> void:
	var s: Control = _duel()
	s.battle.unit("cap").ammo = 0
	s.handle_action("cqb_action_menu")
	assert_eq(s.mode, "menu")
	var keys: Array[String] = []
	for item: Dictionary in s.menu_items():
		keys.append(str(item["key"]))
	assert_has(keys, "CQB_ACTION_RELOAD")
	assert_has(keys, "CQB_ACTION_SHOOT")
	# Confirm the first item that is reload, or walk the menu.
	var found: int = keys.find("CQB_ACTION_RELOAD")
	s.menu_index = found
	s.handle_action("cqb_confirm")
	assert_eq(s.battle.unit("cap").ammo, int(s.battle.weapon_def(s.battle.unit("cap"))["mag"]))


func test_stance_hotkey_is_locked_after_an_action() -> void:
	var s: Control = _duel()
	var cap: CqbUnit = s.battle.unit("cap")
	assert_eq(cap.stance, "normal")
	s.handle_action("cqb_stance_stealth")
	assert_eq(cap.stance, "stealth")
	s.cursor = cap.cell + Vector2i(1, 0)
	s.handle_action("cqb_confirm")
	assert_true(cap.acted_this_turn)
	s.handle_action("cqb_stance_sprint")
	assert_eq(cap.stance, "stealth", "stance is locked after acting")


func test_hud_strings_come_from_keys() -> void:
	var s: Control = _duel()
	assert_eq(s.get_node("%EndTurnButton").text, tr("CQB_END_TURN"))
	assert_eq(s.get_node("%HintLabel").text, tr("CQB_HINT"))
	assert_string_contains(s.get_node("%TurnLabel").text, "1")
	assert_string_contains(s.get_node("%Title").text, tr("CQB_MAP_M1_THREE_ROOMS_NAME"))
