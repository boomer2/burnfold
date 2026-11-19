extends GutTest
## M0-07 game time tests. Turn length must come from data/cqb_rules.json.

var t: GameTime


func before_each() -> void:
	t = GameTime.new()
	var reg: DataRegistry = DataRegistry.new()
	assert_true(reg.load_dir("res://data"))
	assert_true(t.configure(reg.cqb_rules()))


func test_turn_length_comes_from_data_file() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cqb_rules.json"))
	assert_eq(t.seconds_per_turn, float(raw["time"]["ship_seconds_per_cqb_turn"]))
	assert_eq(t.seconds_per_turn, 2.0, "confirmed GDD value")


func test_other_value_in_rules_changes_conversion() -> void:
	var other: GameTime = GameTime.new()
	assert_true(other.configure({"time": {"ship_seconds_per_cqb_turn": 3.0}}))
	assert_eq(other.turns_to_seconds(4), 12.0)
	assert_eq(other.whole_turns_in(10.0), 3)


func test_turns_to_seconds_and_back() -> void:
	assert_eq(t.turns_to_seconds(0), 0.0)
	assert_eq(t.turns_to_seconds(1), 2.0)
	assert_eq(t.turns_to_seconds(15), 30.0)
	assert_almost_eq(t.seconds_to_turns(7.0), 3.5, 0.0001)
	assert_eq(t.whole_turns_in(7.0), 3)
	assert_eq(t.whole_turns_in(6.0), 3)
	assert_eq(t.whole_turns_in(1.999), 0)


func test_pause_stops_realtime_but_not_cqb_turns() -> void:
	assert_eq(t.advance(0.5), 0.5)
	t.pause()
	assert_eq(t.advance(10.0), 0.0)
	assert_eq(t.ship_time_sec, 0.5)
	assert_eq(t.step_cqb_turn(), 2.0)
	assert_eq(t.cqb_turns, 1)
	assert_eq(t.ship_time_sec, 2.5)
	assert_false(t.toggle_pause())
	t.advance(1.0)
	assert_eq(t.ship_time_sec, 3.5)


func test_state_round_trip() -> void:
	t.advance(12.25)
	t.step_cqb_turn()
	t.pause()
	var copy: GameTime = GameTime.new()
	copy.set_state(JSON.parse_string(JSON.stringify(t.get_state())))
	assert_eq(copy.ship_time_sec, 14.25)
	assert_eq(copy.cqb_turns, 1)
	assert_true(copy.paused)


func test_missing_rules_reports_error() -> void:
	var bad: GameTime = GameTime.new()
	assert_false(bad.configure({}))
	assert_push_error("time.ship_seconds_per_cqb_turn missing")
	assert_eq(bad.seconds_to_turns(4.0), 0.0)
	assert_push_error("not configured")


func test_game_clock_autoload_is_configured_from_data() -> void:
	var node: Node = get_tree().root.get_node_or_null("GameClock")
	assert_not_null(node)
	if node != null:
		assert_true(node.clock.is_configured())
		assert_eq(node.clock.seconds_per_turn, 2.0)
