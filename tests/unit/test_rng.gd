extends GutTest
## M0-06 deterministic RNG tests.

const N: int = 1000


func _seq(r: SeededRng, stream: String, n: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in n:
		out.append(r.next_int(stream))
	return out


func test_same_seed_same_sequence_every_stream() -> void:
	var a: SeededRng = SeededRng.new(123456789)
	var b: SeededRng = SeededRng.new(123456789)
	for s: String in SeededRng.STREAMS:
		assert_eq(_seq(a, s, N), _seq(b, s, N), "stream " + s)


func test_different_seeds_differ() -> void:
	assert_ne(_seq(SeededRng.new(1), "galaxy", 20), _seq(SeededRng.new(2), "galaxy", 20))


func test_streams_are_distinct_from_each_other() -> void:
	var r: SeededRng = SeededRng.new(42)
	var first: Array[int] = _seq(r, "galaxy", 20)
	for s: String in SeededRng.STREAMS:
		if s != "galaxy":
			assert_ne(_seq(r, s, 20), first, "stream %s must not mirror galaxy" % s)


func test_using_one_stream_does_not_change_others() -> void:
	var quiet: SeededRng = SeededRng.new(777)
	var busy: SeededRng = SeededRng.new(777)
	_seq(busy, "combat", 5000)
	busy.float_range("loot", 0.0, 1.0)
	busy.shuffled("events", [1, 2, 3, 4])
	assert_eq(_seq(busy, "contracts", N), _seq(quiet, "contracts", N))
	assert_eq(_seq(busy, "galaxy", N), _seq(quiet, "galaxy", N))


func test_state_save_and_restore_continues_identically() -> void:
	var r: SeededRng = SeededRng.new(-987654321)
	for s: String in SeededRng.STREAMS:
		_seq(r, s, 37)
	var state: Dictionary = r.get_state()
	var json_round: Dictionary = JSON.parse_string(JSON.stringify(state))
	var expected: Dictionary = {}
	for s: String in SeededRng.STREAMS:
		expected[s] = _seq(r, s, N)
	var restored: SeededRng = SeededRng.new(0)
	assert_true(restored.set_state(json_round))
	assert_eq(restored.career_seed, -987654321)
	for s: String in SeededRng.STREAMS:
		assert_eq(_seq(restored, s, N), expected[s], "restored stream " + s)


func test_large_seed_survives_json() -> void:
	var big: int = 0x7FFFFFFFFFFFFFF0
	var r: SeededRng = SeededRng.new(big)
	var state: Dictionary = JSON.parse_string(JSON.stringify(r.get_state()))
	var r2: SeededRng = SeededRng.new(0)
	r2.set_state(state)
	assert_eq(r2.career_seed, big)
	assert_eq(_seq(r2, "loot", 50), _seq(SeededRng.new(big), "loot", 50))


func test_helpers_are_deterministic_and_in_range() -> void:
	var a: SeededRng = SeededRng.new(5)
	var b: SeededRng = SeededRng.new(5)
	for i: int in 200:
		var v: int = a.int_range("cqb", 1, 6)
		assert_between(v, 1, 6)
		assert_eq(v, b.int_range("cqb", 1, 6))
	assert_eq(a.shuffled("events", [1, 2, 3, 4, 5]), b.shuffled("events", [1, 2, 3, 4, 5]))
	assert_eq(a.pick("loot", ["x", "y", "z"]), b.pick("loot", ["x", "y", "z"]))
	assert_eq(a.weighted_index("contracts", [0, 0, 5]), 2)
	assert_eq(a.weighted_index("contracts", [0, 0]), -1)


func test_unknown_stream_reports_error() -> void:
	var r: SeededRng = SeededRng.new(1)
	assert_eq(r.next_int("nope"), 0)
	assert_push_error("unknown stream 'nope'")


func test_rng_autoload_new_career_is_reproducible() -> void:
	var node: Node = get_tree().root.get_node_or_null("Rng")
	assert_not_null(node)
	if node != null:
		node.new_career(2024)
		var first: int = node.rng.next_int("galaxy")
		node.new_career(2024)
		assert_eq(node.rng.next_int("galaxy"), first)


func test_no_global_random_calls_in_game_code() -> void:
	var re: RegEx = RegEx.create_from_string("(?<![\\.\\w])(randi|randf|randi_range|randf_range|randfn|randomize|seed)\\s*\\(")
	var offenders: Array[String] = []
	for path: String in _gd_files("res://game"):
		if path == "res://game/core/rng.gd":
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i: int in lines.size():
			var line: String = lines[i].strip_edges()
			if line.begins_with("#") or line.begins_with("func "):
				continue
			if re.search(line) != null:
				offenders.append("%s:%d: %s" % [path, i + 1, line])
	assert_eq(offenders, [] as Array[String], "use SeededRng streams instead")


func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out
