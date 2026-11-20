extends SceneTree
## Command line entry for the M0-13 sim runner (no window, no main scene):
##   godot --headless --path . -s res://game/sim/sim_cli.gd -- --mode=short [--seed=1] [--seeds=5]
##         [--runs=50] [--days=10] [--matches=100] [--ship-matches=20] [--scenario=all|contracts|economy|cqb|ship] [--out=reports/sim/short.json]
##         [--data=res://data] [--max-seconds=30] [--check-determinism]
## Exit codes: 0 ok, 1 bad data / failed write / time budget exceeded / nondeterminism, 2 bad arguments.


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var parsed: Dictionary = SimRunner.parse_args(OS.get_cmdline_user_args())
	if not parsed["ok"]:
		printerr("[sim] " + str(parsed["error"]))
		quit(2)
		return
	var opts: Dictionary = parsed["options"]
	var started: int = Time.get_ticks_msec()
	var errors: Array[String] = []
	var report: Dictionary = SimRunner.run(opts, errors)
	if report.is_empty():
		for e: String in errors:
			printerr("[sim] data error: " + e)
		quit(1)
		return
	if opts["check_determinism"]:
		var again: Dictionary = SimRunner.run(opts)
		if SimRunner.to_json(again) != SimRunner.to_json(report):
			printerr("[sim] NONDETERMINISTIC: second run differs (%s vs %s)" % [report["summary_hash"], again["summary_hash"]])
			quit(1)
			return
		print("[sim] determinism check OK (second run byte-identical)")
	var err: Error = SimRunner.write_report(report, str(opts["out"]))
	if err != OK:
		printerr("[sim] could not write %s (error %d)" % [opts["out"], err])
		quit(1)
		return
	var elapsed: float = (Time.get_ticks_msec() - started) / 1000.0
	print(SimRunner.summary_line(report))
	print("[sim] wrote %s in %.2f s (budget %d s)" % [opts["out"], elapsed, opts["max_seconds"]])
	if elapsed > float(opts["max_seconds"]):
		printerr("[sim] too slow: %.2f s > budget %d s" % [elapsed, opts["max_seconds"]])
		quit(1)
		return
	quit(0)
