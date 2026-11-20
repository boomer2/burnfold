class_name SimRunner
extends RefCounted
## M0-13 headless seeded sim runner. Pure logic (no autoloads, no clock in the report), so the same
## arguments + same data give a byte-identical JSON report and the same summary_hash everywhere.
## Entry point for the command line: game/sim/sim_cli.gd. Wrapper: tools/sim.sh short|long.

const REPORT_VERSION: int = 1
## Presets (GDD M0-14): PR = 5 seeds x 50 contracts (+ 10-day economy), nightly = 20 seeds x 1000
## contracts + 100-day economy. M1-10 adds CQB bot battles (PR 100, nightly 10,000). M2-10 adds ship
## auto-battles (PR 20, nightly 100 — 100-battle / 15s target missed at 16s on the dev box; scenario "ship").
## Any value can be overridden on the command line.
const MODES: Dictionary = {
	"short": {"seeds": 5, "runs": 50, "days": 10, "matches": 100, "ship_matches": 20, "max_seconds": 30},
	"long": {"seeds": 20, "runs": 1000, "days": 100, "matches": 10000, "ship_matches": 100, "max_seconds": 600},
}
const SCENARIOS: Array[String] = ["all", "contracts", "economy", "cqb", "ship"]
const DATA_FILES: Array[String] = ["contracts", "cqb_enemies", "cqb_rules", "cqb_weapons", "crew_species", "crew_traits",
	"factions", "notoriety", "ship_rules", "ship_systems", "weapons"]


## Parses "--key=value" / "--key value" / "--flag" arguments (after Godot's "--") into run options.
## Returns {"ok": bool, "error": String, "options": Dictionary}.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw: Dictionary = {}
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if not a.begins_with("--"):
			return {"ok": false, "error": "unexpected argument '%s'" % a, "options": {}}
		var key: String = a.substr(2)
		var value: String = "true"
		if key.contains("="):
			value = key.get_slice("=", 1)
			key = key.get_slice("=", 0)
		elif i + 1 < args.size() and not args[i + 1].begins_with("--"):
			value = args[i + 1]
			i += 1
		raw[key] = value
		i += 1
	var mode: String = str(raw.get("mode", "short"))
	if not MODES.has(mode):
		return {"ok": false, "error": "unknown mode '%s' (known: short, long)" % mode, "options": {}}
	var preset: Dictionary = MODES[mode]
	var opts: Dictionary = {
		"mode": mode,
		"scenario": str(raw.get("scenario", "all")),
		"seed": 1, "seeds": int(preset["seeds"]), "runs": int(preset["runs"]), "days": int(preset["days"]),
		"matches": int(preset["matches"]),
		"ship_matches": int(preset["ship_matches"]),
		"max_seconds": int(preset["max_seconds"]),
		"data": str(raw.get("data", "res://data")),
		"out": str(raw.get("out", "res://reports/sim/%s.json" % mode)),
		"check_determinism": raw.has("check-determinism"),
	}
	if not SCENARIOS.has(opts["scenario"]):
		return {"ok": false, "error": "unknown scenario '%s' (known: %s)" % [opts["scenario"], ", ".join(SCENARIOS)], "options": {}}
	for k: String in ["seed", "seeds", "runs", "days", "matches", "ship-matches", "max-seconds"]:
		if raw.has(k):
			var v: String = str(raw[k])
			if not v.is_valid_int() or (k != "seed" and v.to_int() < 1) or v.to_int() < 0:
				return {"ok": false, "error": "--%s must be a whole number%s, got '%s'" % [k, " >= 1" if k != "seed" else " >= 0", v], "options": {}}
			opts[k.replace("-", "_")] = v.to_int()
	for k: String in raw.keys():
		if not ["mode", "scenario", "seed", "seeds", "runs", "days", "matches", "ship-matches", "max-seconds", "data", "out", "check-determinism"].has(k):
			return {"ok": false, "error": "unknown option '--%s'" % k, "options": {}}
	return {"ok": true, "error": "", "options": opts}


## Runs every seed and returns the full report (Dictionary). Deterministic: no time, no paths, no engine-
## specific values except the pinned engine version. Returns {} and fills `errors` on bad data.
static func run(opts: Dictionary, errors: Array[String] = []) -> Dictionary:
	var reg: DataRegistry = DataRegistry.new()
	if not reg.load_dir(str(opts["data"])):
		errors.append_array(reg.errors)
		return {}
	var results: Array = []
	var agg_payouts: Array[int] = []
	var agg_outcomes: Dictionary = {}
	var bankrupt: int = 0
	var scen: String = str(opts["scenario"])
	for n: int in (int(opts["seeds"]) if scen != "cqb" and scen != "ship" else 0):
		var seed_value: int = int(opts["seed"]) + n
		var entry: Dictionary = {"seed": seed_value}
		if scen == "all" or scen == "contracts":
			var sim: ContractSim = ContractSim.new(reg, SeededRng.new(seed_value))
			entry["contracts"] = sim.run_contracts(int(opts["runs"]))
			agg_payouts.append(int(entry["contracts"]["payout"]["mean"]))
			for o: String in entry["contracts"]["by_outcome"]:
				agg_outcomes[o] = int(agg_outcomes.get(o, 0)) + int(entry["contracts"]["by_outcome"][o])
		if scen == "all" or scen == "economy":
			# Separate RNG instance so the economy does not depend on how many contracts ran above.
			var econ: ContractSim = ContractSim.new(reg, SeededRng.new(seed_value))
			entry["economy"] = econ.run_economy(int(opts["days"]))
			bankrupt += 1 if int(entry["economy"]["bankrupt_day"]) >= 0 else 0
		results.append(entry)
	var report: Dictionary = {
		"report_version": REPORT_VERSION,
		"engine": "%d.%d.%d" % [Engine.get_version_info()["major"], Engine.get_version_info()["minor"], Engine.get_version_info()["patch"]],
		"data_sha256": data_hash(str(opts["data"])),
		"params": {"mode": opts["mode"], "scenario": opts["scenario"], "seed": int(opts["seed"]),
			"seeds": int(opts["seeds"]), "runs": int(opts["runs"]), "days": int(opts["days"]),
			"matches": int(opts["matches"])},
		"aggregate": {
			"seed_mean_payout": ContractSim._distribution(agg_payouts),
			"outcomes": agg_outcomes,
			"economy_bankrupt_seeds": bankrupt,
		},
		"results": results,
	}
	if scen == "all" or scen == "cqb":
		# M1-10: bot crew vs enemy AI; battle i uses seed `seed` * 1000003 + i (CqbSim.battle_seed).
		report["cqb"] = CqbSim.new(reg).run(int(opts["seed"]), int(opts["matches"]))
	if scen == "all" or scen == "ship":
		# M2-10: player bot vs ShipAI; battle i uses seed `seed` * 1000003 + i (ShipSim.battle_seed).
		var ship_n: int = int(opts.get("ship_matches", opts["matches"]))
		report["ship"] = ShipSim.new(reg).run(int(opts["seed"]), ship_n)
	report["summary_hash"] = summary_hash(report)
	return report


## Canonical text of a report: sorted keys, 2-space indent, trailing newline. Only ints and strings
## are stored, so the text is identical on every platform.
static func to_json(report: Dictionary) -> String:
	return JSON.stringify(report, "  ", true) + "\n"


## sha256 of the canonical JSON of the report without its own summary_hash field.
static func summary_hash(report: Dictionary) -> String:
	var copy: Dictionary = report.duplicate(true)
	copy.erase("summary_hash")
	return to_json(copy).sha256_text()


## sha256 over the data files, CQB maps and ship layouts (name + bytes), so a report says which data produced it.
static func data_hash(dir: String) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var stems: Array[String] = DATA_FILES.duplicate()
	for sub: String in [DataRegistry.MAP_DIR, DataRegistry.SHIP_DIR]:
		var sub_dir: String = dir.path_join(sub)
		if DirAccess.dir_exists_absolute(sub_dir):
			var extra: Array[String] = []
			for f: String in DirAccess.get_files_at(sub_dir):
				if f.ends_with(".json"):
					extra.append(sub.path_join(f.get_basename()))
			extra.sort()
			stems.append_array(extra)
	for stem: String in stems:
		var path: String = dir.path_join(stem + ".json")
		ctx.update((stem + "\n").to_utf8_buffer())
		if FileAccess.file_exists(path):
			ctx.update(FileAccess.get_file_as_bytes(path))
	return ctx.finish().hex_encode()


## Writes the report (creates folders). Returns OK or an error code.
static func write_report(report: Dictionary, path: String) -> Error:
	var abs_path: String = ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	if dir_err != OK and not DirAccess.dir_exists_absolute(abs_path.get_base_dir()):
		return dir_err
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json(report))
	f.close()
	return OK


## One-line human summary for logs (not part of the report).
static func summary_line(report: Dictionary) -> String:
	var p: Dictionary = report["params"]
	var a: Dictionary = report["aggregate"]
	var cqb: String = ""
	if report.has("cqb"):
		var parts: Array[String] = []
		for s: Dictionary in report["cqb"]["by_size"]:
			parts.append("%d:%d" % [s["size"], s["captain_survival_permille"]])
		cqb = " | cqb %d battles, captain survival per mille by size %s, gap %d" % [report["cqb"]["matches"],
			" ".join(parts), report["cqb"]["balance_check"]["overall_gap_permille"]]
	var ship: String = ""
	if report.has("ship"):
		var s: Dictionary = report["ship"]
		ship = " | ship %d battles, escaped/destroyed/disabled per mille %d/%d/%d, intercept %d, mean %d ms" % [
			s["matches"], s["escaped_permille"], s["destroyed_permille"], s["disabled_permille"],
			s["intercept_permille"], s["duration_ms_mean"]]
	return "[sim] mode=%s scenario=%s seeds=%d..%d runs=%d days=%d | mean payout per seed %s..%s | bankrupt seeds %d%s%s | hash %s" % [
		p["mode"], p["scenario"], p["seed"], int(p["seed"]) + int(p["seeds"]) - 1, p["runs"], p["days"],
		a["seed_mean_payout"]["min"], a["seed_mean_payout"]["max"], a["economy_bankrupt_seeds"], cqb, ship,
		str(report["summary_hash"]).substr(0, 16)]
