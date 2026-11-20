extends GutTest
## M0-13 headless sim runner: same seed => byte-identical report, presets, argument errors, contract
## payouts follow the confirmed multipliers in data, golden hash on frozen data (cross-machine check).

const GOLDEN: String = "res://tests/fixtures/sim_golden/expected.json"
const TMP_OUT: String = "user://test_sim_runner/report.json"

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	reg.load_dir("res://data")


func _opts(extra: Array = []) -> Dictionary:
	var parsed: Dictionary = SimRunner.parse_args(PackedStringArray(extra))
	assert_true(parsed["ok"], str(parsed["error"]))
	return parsed["options"]


func test_same_seed_gives_byte_identical_report() -> void:
	var a: Dictionary = SimRunner.run(_opts(["--mode=short"]))
	var b: Dictionary = SimRunner.run(_opts(["--mode=short"]))
	assert_false(a.is_empty())
	assert_eq(SimRunner.to_json(a), SimRunner.to_json(b))
	assert_eq(a["summary_hash"], b["summary_hash"])
	assert_eq(a["summary_hash"], SimRunner.summary_hash(a), "hash covers the report")
	assert_eq(str(a["summary_hash"]).length(), 64)


func test_different_seed_changes_report() -> void:
	var a: Dictionary = SimRunner.run(_opts(["--seed=1", "--seeds=1", "--matches=8"]))
	var b: Dictionary = SimRunner.run(_opts(["--seed=2", "--seeds=1", "--matches=8"]))
	assert_ne(a["summary_hash"], b["summary_hash"])


func test_seed_results_do_not_depend_on_neighbours() -> void:
	var all5: Dictionary = SimRunner.run(_opts(["--seed=1", "--seeds=5", "--scenario=contracts"]))
	var only3: Dictionary = SimRunner.run(_opts(["--seed=3", "--seeds=1", "--scenario=contracts"]))
	assert_eq(JSON.stringify(all5["results"][2], "", true), JSON.stringify(only3["results"][0], "", true))


func test_presets_match_the_spec() -> void:
	var s: Dictionary = _opts(["--mode=short"])
	assert_eq([s["seeds"], s["runs"], s["days"], s["matches"], s["ship_matches"]], [5, 50, 10, 100, 20], "PR: 5 seeds x 50 + 10-day economy + 100 CQB + 20 ship battles")
	var l: Dictionary = _opts(["--mode=long"])
	assert_eq([l["seeds"], l["runs"], l["days"], l["matches"], l["ship_matches"]], [20, 1000, 100, 10000, 100], "nightly: 20 seeds x 1000 + 100 days + 10k CQB + 100 ship battles")
	var o: Dictionary = _opts(["--mode=long", "--seeds", "3", "--runs=7", "--days=4", "--matches=9", "--scenario=contracts"])
	assert_eq([o["seeds"], o["runs"], o["days"], o["matches"], o["scenario"]], [3, 7, 4, 9, "contracts"], "overrides, both arg styles")


func test_bad_arguments_are_rejected_with_a_message() -> void:
	for bad: Array in [["--mode=huge"], ["--runs=0"], ["--seeds=x"], ["--matches=0"], ["--scenario=war"], ["--colour=red"], ["stray"]]:
		var parsed: Dictionary = SimRunner.parse_args(PackedStringArray(bad))
		assert_false(parsed["ok"], str(bad))
		assert_ne(str(parsed["error"]), "", str(bad))


func test_report_shape_and_counts() -> void:
	var r: Dictionary = SimRunner.run(_opts(["--seeds=2", "--runs=40", "--days=12", "--matches=20", "--ship-matches=20"]))
	assert_eq(r["report_version"], SimRunner.REPORT_VERSION)
	assert_eq(r["engine"], "4.7.2")
	assert_eq(r["results"].size(), 2)
	for e: Dictionary in r["results"]:
		var c: Dictionary = e["contracts"]
		var n: int = 0
		for o: String in c["by_outcome"]:
			n += int(c["by_outcome"][o])
		assert_eq(n, 40, "every contract has one outcome")
		assert_eq(e["economy"]["days"], 12)
		assert_eq(e["economy"]["credits_curve"].size(), 12)
	assert_eq(r["cqb"]["matches"], 20)
	var battles: int = 0
	for c: Dictionary in r["cqb"]["cells"]:
		battles += int(c["battles"])
	assert_eq(battles, 20, "every CQB battle lands in one size x tier cell")
	assert_eq(r["ship"]["matches"], 20)
	var ship_n: int = 0
	for o: String in r["ship"]["outcomes"]:
		ship_n += int(r["ship"]["outcomes"][o])
	assert_eq(ship_n, 20, "every ship battle has one outcome")
	assert_eq(str(r["ship"]["intercept_check"]["status"]), "display_only")
	assert_eq(_floats(r, "report"), [] as Array[String], "ints and strings only, so the text is the same on every CPU")


func test_only_requested_scenario_runs() -> void:
	var c: Dictionary = SimRunner.run(_opts(["--scenario=contracts", "--seeds=1"]))
	assert_true(c["results"][0].has("contracts"))
	assert_false(c["results"][0].has("economy"))
	assert_false(c.has("cqb"))
	var e: Dictionary = SimRunner.run(_opts(["--scenario=economy", "--seeds=1"]))
	assert_false(e["results"][0].has("contracts"))
	assert_true(e["results"][0].has("economy"))
	var q: Dictionary = SimRunner.run(_opts(["--scenario=cqb", "--matches=4"]))
	assert_true(q.has("cqb"))
	assert_false(q.has("ship"))
	assert_eq(q["results"], [], "cqb alone skips contracts and economy")
	var sh: Dictionary = SimRunner.run(_opts(["--scenario=ship", "--ship-matches=4"]))
	assert_true(sh.has("ship"))
	assert_false(sh.has("cqb"))
	assert_eq(sh["results"], [], "ship alone skips contracts and economy")
	assert_eq(int(sh["ship"]["matches"]), 4)


func test_payouts_follow_confirmed_multipliers() -> void:
	var sim: ContractSim = ContractSim.new(reg, SeededRng.new(9))
	for i: int in 400:
		var c: Dictionary = sim.generate()
		var r: Dictionary = sim.resolve(c)
		var mult: float = float(reg.contract(c["type"])["outcome_multipliers"].get(r["outcome"], 0.0))
		assert_eq(r["payout"], int(c["base_reward"]) * roundi(mult * 100.0) / 100, "%s %s" % [c["type"], r["outcome"]])
		if c["type"] == "capture_only" and r["outcome"] in ["kill", "destroy"]:
			assert_true(r["breach"])
			assert_eq(r["payout"], 0)
			assert_eq(r["notoriety"], int(reg.contract("capture_only")["notoriety_on_breach"]))
		if c["type"] == "kill_only" and r["outcome"] == "capture":
			assert_eq(r["payout"], 0, "kill-only does not pay for a capture")
		if r["outcome"] == "failed":
			assert_eq(r["payout"], 0)


func test_generated_rewards_stay_in_tier_range_and_license() -> void:
	var sim: ContractSim = ContractSim.new(reg, SeededRng.new(3))
	var ranges: Dictionary = {}
	for t: Dictionary in reg.get_doc("contracts")["tiers"]:
		ranges[t["tier"]] = t["base_reward_cr"]
	for i: int in 300:
		var c: Dictionary = sim.generate("B")
		assert_true(c["tier"] in ["C", "B"], "license B never offers A/S")
		assert_between(int(c["base_reward"]), int(ranges[c["tier"]][0]), int(ranges[c["tier"]][1]))


func test_bad_data_returns_errors_not_a_report() -> void:
	var errors: Array[String] = []
	var r: Dictionary = SimRunner.run(_opts(["--data=res://tests/fixtures/does_not_exist"]), errors)
	assert_true(r.is_empty())
	assert_gt(errors.size(), 0)


func test_report_file_is_written_canonically() -> void:
	var r: Dictionary = SimRunner.run(_opts(["--seeds=1", "--runs=5", "--days=3", "--matches=4", "--ship-matches=4"]))
	assert_eq(SimRunner.write_report(r, TMP_OUT), OK)
	assert_eq(FileAccess.get_file_as_string(TMP_OUT), SimRunner.to_json(r))
	DirAccess.remove_absolute(TMP_OUT)


## The long preset's 10,000 CQB + ship_matches battles are timed by tools/sim.sh long (nightly);
## here the long contracts + economy run with 100 CQB and the preset's ship_matches, and the full
## short preset (incl. 20 ship battles) must stay under 15 s (M2-10).
func test_short_and_long_presets_fit_their_time_budget() -> void:
	for mode: String in ["short", "long"]:
		var t0: int = Time.get_ticks_msec()
		SimRunner.run(_opts(["--mode=" + mode] + ([] if mode == "short" else ["--matches=100"])))
		var secs: float = (Time.get_ticks_msec() - t0) / 1000.0
		assert_lt(secs, float(SimRunner.MODES[mode]["max_seconds"]), mode)
		if mode == "short":
			assert_lt(secs, 15.0, "PR preset incl. 100 CQB + 20 ship battles <= 15 s")


## Cross-machine determinism: frozen data copy + short preset must hash to the recorded value.
func test_golden_hash_on_frozen_data() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN))
	var args: Array = []
	for k: String in golden["options"]:
		args.append("--%s=%s" % [k, golden["options"][k]])
	var r: Dictionary = SimRunner.run(_opts(args))
	assert_eq(r["data_sha256"], golden["data_sha256"], "frozen data files unchanged (LF line endings)")
	assert_eq(r["summary_hash"], golden["summary_hash"],
		"sim output changed; if intended, run tools/sim.sh golden and update tests/fixtures/sim_golden/expected.json")


func _floats(v: Variant, path: String) -> Array[String]:
	var out: Array[String] = []
	match typeof(v):
		TYPE_FLOAT:
			out.append(path)
		TYPE_DICTIONARY:
			for k: Variant in v:
				out.append_array(_floats(v[k], "%s.%s" % [path, k]))
		TYPE_ARRAY:
			for i: int in (v as Array).size():
				out.append_array(_floats(v[i], "%s[%d]" % [path, i]))
	return out
