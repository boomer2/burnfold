extends GutTest
## SR-10: dev-only screen-state dump and input-script commands (never active without --dump-state / --script).

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _ship() -> Control:
	var s: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(s)
	s.live = false
	s.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return s


func _cqb() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, "m1_three_rooms", 5, [{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}], {"contract": "dead_or_alive"})
	return s


func test_parse_skips_comments_and_blanks() -> void:
	var cmds: Array[Dictionary] = DevScript.parse("# hi\n\nClick 10 20  # note\nshot /tmp/a.png 2\n  dump\n")
	assert_eq(cmds.size(), 3)
	assert_eq(cmds[0]["cmd"], "click")
	assert_eq(cmds[0]["args"], PackedStringArray(["10", "20"]))
	assert_eq(cmds[0]["line"], 3)
	assert_eq(cmds[1]["args"], PackedStringArray(["/tmp/a.png", "2"]))
	assert_eq(cmds[2]["cmd"], "dump")


func test_dev_tools_are_off_without_flags() -> void:
	var s: Control = _ship()
	assert_false(DevScript.attach(s), "no --dump-state / --script= in a normal run")
	assert_false(s.has_meta("dev_script"))


func test_ship_dump_is_json_with_state_and_hud() -> void:
	var s: Control = _ship()
	var dev: DevScript = DevScript.new()
	dev.host = s
	var snap: Dictionary = dev.snapshot(false)
	assert_eq(snap["screen"], "ship")
	assert_eq(snap["seed"], 5)
	assert_eq(snap["tick"], 0)
	assert_true(snap.has("state") and snap.has("hud") and snap.has("log"))
	assert_false(dev.snapshot(true).has("state"), "brief leaves the sim state out")
	var parsed: Variant = JSON.parse_string(JSON.stringify(snap, "", true))
	assert_true(parsed is Dictionary, "dump is valid JSON")
	assert_gt(DevScript.text_lines(snap).size(), 1)


func test_ship_commands_move_cursor_and_tick_without_touching_the_rules() -> void:
	var s: Control = _ship()
	assert_eq(s.dev_command("select_room", PackedStringArray(["life"])), "")
	assert_eq(s.player_cursor, "life")
	assert_ne(s.dev_command("select_room", PackedStringArray(["nope"])), "")
	assert_eq(s.dev_command("tick", PackedStringArray(["3"])), "")
	assert_eq(s.combat.ticks, 3)
	assert_ne(s.dev_command("bogus", PackedStringArray()), "")


func test_cqb_dump_and_commands() -> void:
	var s: Control = _cqb()
	var dev: DevScript = DevScript.new()
	dev.host = s
	var snap: Dictionary = dev.snapshot(false)
	assert_eq(snap["screen"], "cqb")
	assert_eq(snap["seed"], 5)
	assert_eq(snap["selected_unit"], "cap")
	assert_true(snap["state"] is Dictionary and snap["units"] is Array)
	assert_eq(s.dev_command("cursor", PackedStringArray(["3", "2"])), "")
	assert_eq(s.cursor, Vector2i(3, 2))
	assert_ne(s.dev_command("cursor", PackedStringArray(["99", "99"])), "")
	assert_ne(s.dev_command("select_unit", PackedStringArray(["ghost"])), "")
	assert_true(JSON.parse_string(JSON.stringify(dev.snapshot(false), "", true)) is Dictionary)
