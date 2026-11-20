extends GutTest
## M2-11: boot → ship screen → result. Keyboard, mouse and pad can each finish a forced match.

var reg: DataRegistry
var screen: Control


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	screen = null
	ShipPlay.seed_value = 5
	ShipPlay.last = {}


func _screen(seed_value: int = 5) -> Control:
	screen = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	screen.live = false
	screen.auto_transition = false
	add_child_autofree(screen)
	screen.start_combat(reg, "sparrow", "smuggler_runner", seed_value)
	return screen


func _key(action: String) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			ev.physical_keycode = (e as InputEventKey).physical_keycode
			return ev
	fail_test("no key for " + action)
	return ev


func _pad(action: String) -> InputEvent:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			var ev: InputEventJoypadButton = InputEventJoypadButton.new()
			ev.pressed = true
			ev.button_index = (e as InputEventJoypadButton).button_index
			return ev
	fail_test("no pad for " + action)
	return InputEventJoypadButton.new()


func test_boot_has_a_ship_trial_button() -> void:
	var boot: Control = load("res://game/scenes/boot/boot.tscn").instantiate()
	add_child_autofree(boot)
	var btn: Button = boot.get_node("%ShipTrialButton")
	assert_not_null(btn)
	assert_eq(btn.text, tr("UI_DEBUG_SHIP_TRIAL"))
	assert_true(btn.visible)


func test_disabled_outcome_opens_the_result() -> void:
	var s: Control = _screen(5)
	var report: Dictionary = s.force_resolve("disabled")
	assert_eq(str(report["outcome"]), "disabled")
	assert_eq(int(report["seed"]), 5)
	var result: Control = s.present_result()
	assert_not_null(result)
	assert_eq(result.get_node("%Title").text, tr("UI_SHIP_RESULT_TITLE"))
	assert_eq(result.get_node("%OutcomeLabel").text, tr("UI_SHIP_OUTCOME_DISABLED"))
	assert_string_contains(result.get_node("%TimeLabel").text, "5")
	assert_true(result.get_node("%ReplayButton").visible)
	assert_true(result.get_node("%NewSeedButton").visible)
	assert_true(result.get_node("%BackButton").visible)


func test_keyboard_finishes_a_match_and_replays() -> void:
	var s: Control = _screen(11)
	assert_true(s.handle_event(_key("ship_next_system")))
	s.player_cursor = "rail_a"
	assert_true(s.handle_event(_key("ship_power_up")))
	assert_true(s.handle_event(_key("ship_fire")))
	var report: Dictionary = s.force_resolve("disabled")
	assert_eq(str(report["outcome"]), "disabled")
	var result: Control = s.present_result()
	assert_eq(result.get_node("%OutcomeLabel").text, tr("UI_SHIP_OUTCOME_DISABLED"))
	assert_eq(ShipPlay.seed_value, 11)
	assert_true(result.get_node("%ReplayButton").visible)


func test_mouse_finishes_a_match_and_can_return() -> void:
	var s: Control = _screen(13)
	# Click the player bridge (left column, top room).
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.pressed = true
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = Vector2(40, 50)
	s.handle_event(ev)
	s.force_resolve("destroyed")
	var result: Control = s.present_result()
	assert_eq(result.get_node("%OutcomeLabel").text, tr("UI_SHIP_OUTCOME_DESTROYED"))
	assert_true(result.get_node("%BackButton").visible)
	assert_eq(str(result.get_node("%Title").text), tr("UI_SHIP_RESULT_TITLE"))


func test_pad_finishes_a_match() -> void:
	var s: Control = _screen(17)
	assert_true(s.handle_event(_pad("ship_pause")))
	assert_false(s.combat.paused)
	assert_true(s.handle_event(_pad("ship_pause")))
	s.player_cursor = "rail_a"
	assert_true(s.handle_event(_pad("ship_power_up")))
	var report: Dictionary = s.force_resolve("player_defeated")
	assert_eq(str(report["outcome"]), "player_defeated")
	var result: Control = s.present_result()
	assert_eq(result.get_node("%OutcomeLabel").text, tr("UI_SHIP_OUTCOME_DEFEATED"))
	assert_true(result.get_node("%NewSeedButton").visible)
	assert_eq(ShipPlay.seed_value, 17)
