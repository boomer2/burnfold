extends GutTest
## M2-09: ship-combat screen and input map — every ship_* action has a keyboard and
## a gamepad event; pad-only pause → power → aim → resume.

const ACTIONS: Array[String] = [
	"ship_cursor_up", "ship_cursor_down", "ship_cursor_left", "ship_cursor_right",
	"ship_power_up", "ship_power_down", "ship_next_system", "ship_prev_system",
	"ship_focus", "ship_fire", "ship_pause", "ship_radiators", "ship_crew", "ship_cancel",
]

var reg: DataRegistry
var screen: Control


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	screen = null


func _screen(seed_value: int = 5) -> Control:
	screen = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", seed_value)
	return screen


func _pad(action: String) -> InputEvent:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			var ev: InputEventJoypadButton = InputEventJoypadButton.new()
			ev.pressed = true
			ev.button_index = (e as InputEventJoypadButton).button_index
			return ev
		if e is InputEventJoypadMotion:
			var mv: InputEventJoypadMotion = InputEventJoypadMotion.new()
			mv.axis = (e as InputEventJoypadMotion).axis
			mv.axis_value = (e as InputEventJoypadMotion).axis_value
			return mv
	fail_test("no pad event for " + action)
	return InputEventJoypadButton.new()


func test_every_ship_action_has_keyboard_and_gamepad() -> void:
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


func test_pad_only_pause_power_aim_and_resume() -> void:
	var s: Control = _screen()
	assert_true(s.combat.paused)
	# Start paused; resume, then pause again with the pad, change power, aim, resume.
	assert_true(s.handle_event(_pad("ship_pause")))
	assert_false(s.combat.paused)
	assert_true(s.handle_event(_pad("ship_pause")))
	assert_true(s.combat.paused)
	# Cursor starts on the bridge (no power). Cycle to a rail mount and raise power.
	var guarded: int = 0
	while not s.combat.player_weapons.mount_ids().has(s.player_cursor) and guarded < 16:
		assert_true(s.handle_event(_pad("ship_next_system")))
		guarded += 1
	var mount: String = s.player_cursor
	assert_true(s.combat.player_weapons.mount_ids().has(mount), mount)
	var before: int = int(s.combat.player.rooms[mount]["power"])
	assert_true(s.handle_event(_pad("ship_power_up")))
	assert_eq(int(s.combat.player.rooms[mount]["power"]), before + 1)
	# Focus the enemy, snap onto the fold, and begin charging the aimed rail.
	assert_true(s.handle_event(_pad("ship_focus")))
	assert_true(s.focus_enemy)
	guarded = 0
	while s.aim_cursor != "fold" and guarded < 16:
		assert_true(s.handle_event(_pad("ship_next_system")))
		guarded += 1
	assert_eq(s.aim_cursor, "fold")
	s.focus_enemy = false
	s.player_cursor = mount
	assert_true(s.handle_event(_pad("ship_fire")))
	assert_true(s.combat.player_weapons.is_charging(mount) or s.combat.player_weapons.is_charged(mount))
	assert_true(s.handle_event(_pad("ship_pause")))
	assert_false(s.combat.paused)


func test_cursor_snaps_to_a_linked_room() -> void:
	var s: Control = _screen()
	s.player_cursor = "bridge"
	s.focus_enemy = false
	var start: String = s.player_cursor
	# ISO-1: arrows follow the screen. On the iso board the bridge's linked rail_a sits straight
	# above it, so Up prefers that linked room (A-11 "linked first" still holds).
	assert_true(s.handle_event(_pad("ship_cursor_up")))
	assert_ne(s.player_cursor, start)
	var links: Array = s.combat.player.rooms[start].get("links", [])
	assert_true(links.has(s.player_cursor), "bridge-up lands on a linked room")
	assert_true(s.combat.player.rooms.has(s.player_cursor))


func test_power_cannot_exceed_the_room_cap() -> void:
	var s: Control = _screen()
	s.player_cursor = "rail_a"
	s.focus_enemy = false
	var cap: int = int(s.combat.player.rooms["rail_a"]["power_cap"])
	for _i: int in cap + 3:
		s.handle_event(_pad("ship_power_up"))
	assert_eq(int(s.combat.player.rooms["rail_a"]["power"]), cap)


func test_aim_preview_lists_hit_chance() -> void:
	var s: Control = _screen()
	s.player_cursor = "rail_a"
	s.aim_cursor = "fold"
	s.focus_enemy = false
	s.handle_event(_pad("ship_power_up"))
	var prev: Dictionary = s.aim_preview()
	assert_true(bool(prev.get("ok", false)), str(prev))
	assert_gte(int(prev["hit_pct"]), 5)
	assert_lte(int(prev["hit_pct"]), 95)


func test_radiators_toggle_from_the_pad() -> void:
	var s: Control = _screen()
	assert_false(s.combat.player_heat.radiators_deployed)
	assert_true(s.handle_event(_pad("ship_radiators")))
	assert_true(s.combat.player_heat.radiators_deployed)
	assert_true(s.handle_event(_pad("ship_radiators")))
	assert_false(s.combat.player_heat.radiators_deployed)


func test_crew_assign_uses_apply() -> void:
	var s: Control = _screen()
	s.player_cursor = "drive"
	# Drive starts undamaged; assignment still goes through apply.
	var ok: bool = s.handle_event(_pad("ship_crew"))
	assert_true(ok)
	assert_true(bool(s.last_apply.get("ok", false)), str(s.last_apply))


func test_hud_strings_come_from_keys() -> void:
	var s: Control = _screen()
	s.refresh()
	var hud: String = s._hud.text
	assert_ne(hud, "")
	assert_false(hud.begins_with("UI_"), hud)
	assert_true(s._paused_badge.text == tr("UI_PAUSE") or s.combat.paused)
	assert_eq(s._prompt.text, tr("UI_SHIP_PROMPT"))
	for line: String in s.log_lines:
		assert_false(line.begins_with("UI_"), line)
