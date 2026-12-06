extends SceneTree
## Bot-vs-bot CQB with turrets off vs on. Visual rules unchanged; this only prints a comparison.
##   godot --headless --path . -s res://tools/turret_balance.gd -- --matches=800 --seed=7 --out=reports/sim/turret_balance.json


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var args: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	var matches: int = int(args.get("matches", "800"))
	var seed_value: int = int(args.get("seed", "7"))
	var out: String = str(args.get("out", "reports/sim/turret_balance.json"))
	var reg: DataRegistry = DataRegistry.new()
	if not reg.load_dir("res://data"):
		printerr("[turret-balance] bad data: ", reg.errors)
		quit(1)
		return
	var started: int = Time.get_ticks_msec()
	var off_r: Dictionary = _run(reg, false, matches, seed_value)
	var on_r: Dictionary = _run(reg, true, matches, seed_value)
	var report: Dictionary = {
		"seed": seed_value, "matches_each": matches,
		"off": off_r, "on": on_r, "delta": _delta(off_r, on_r),
		"values": {
			"max_hp": int(reg.cqb_enemy("turret_sentry")["max_hp"]),
			"ap_per_turn": int(reg.cqb_rules()["turrets"]["ap_per_turn"]),
			"damage": int(reg.cqb_weapon("sentry_gun")["damage"]),
			"accuracy_pct": int(reg.cqb_weapon("sentry_gun")["accuracy_pct"]),
			"min_squad_size": int(reg.cqb_rules()["turrets"]["min_squad_size"]),
		},
	}
	DirAccess.make_dir_recursive_absolute(out.get_base_dir() if out.begins_with("/") else ProjectSettings.globalize_path("res://").path_join(out.get_base_dir()))
	var path: String = out if out.begins_with("/") else ProjectSettings.globalize_path("res://").path_join(out)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("[turret-balance] could not write ", path)
		quit(1)
		return
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	var elapsed: float = (Time.get_ticks_msec() - started) / 1000.0
	print("[turret-balance] wrote %s in %.2f s" % [path, elapsed])
	_print_table(report)
	quit(0)


func _run(reg: DataRegistry, turrets_on: bool, matches: int, seed_value: int) -> Dictionary:
	var rules: Dictionary = reg.cqb_rules()
	var prev: bool = bool(rules.get("turrets", {}).get("enabled", false))
	rules["turrets"]["enabled"] = turrets_on
	var sim: CqbSim = CqbSim.new(reg)
	var rows: Array = []
	var with_turret: Array = []
	for i: int in matches:
		var size: int = i % 4 + 1
		var ti: int = (i / 4) % sim.tiers().size()
		var r: Dictionary = sim.play(size, ti, CqbSim.battle_seed(seed_value, i))
		rows.append(r)
		if int(r["turret_spawned"]) > 0:
			with_turret.append(r)
	rules["turrets"]["enabled"] = prev
	var out: Dictionary = _stats(rows)
	out["with_turret"] = _stats(with_turret)
	return out


func _stats(rows: Array) -> Dictionary:
	var n: int = rows.size()
	var win: int = 0
	var turns: int = 0
	var crew_dead: int = 0
	var cap: int = 0
	var spawned: int = 0
	var killed: int = 0
	var outcomes: Dictionary = {}
	for r: Dictionary in rows:
		var o: String = str(r["outcome"])
		outcomes[o] = int(outcomes.get(o, 0)) + 1
		if o == "captured" or o == "killed" or o == "extracted":
			win += 1
		turns += int(r["turns"])
		crew_dead += int(r["crew_dead"])
		cap += int(r["captain_alive"])
		spawned += int(r.get("turret_spawned", 0))
		killed += int(r.get("turret_killed", 0))
	return {
		"battles": n,
		"win_permille": win * 1000 / n if n > 0 else 0,
		"captain_survival_permille": cap * 1000 / n if n > 0 else 0,
		"turns_mean_x10": turns * 10 / n if n > 0 else 0,
		"crew_dead": crew_dead,
		"crew_dead_per_100": crew_dead * 100 / n if n > 0 else 0,
		"turret_spawned": spawned,
		"turret_killed": killed,
		"turret_kill_permille": killed * 1000 / spawned if spawned > 0 else 0,
		"outcomes": outcomes,
	}


func _delta(off_r: Dictionary, on_r: Dictionary) -> Dictionary:
	var d: Dictionary = {}
	for k: String in ["win_permille", "captain_survival_permille", "turns_mean_x10", "crew_dead", "crew_dead_per_100"]:
		d[k] = int(on_r[k]) - int(off_r[k])
	d["turret_kill_permille"] = int(on_r["turret_kill_permille"])
	return d


func _print_table(report: Dictionary) -> void:
	var off_r: Dictionary = report["off"]
	var on_r: Dictionary = report["on"]
	var d: Dictionary = report["delta"]
	print("turret balance  seed=%d  matches=%d each" % [int(report["seed"]), int(report["matches_each"])])
	print("metric                    off        on     delta")
	for k: String in ["win_permille", "captain_survival_permille", "turns_mean_x10", "crew_dead", "crew_dead_per_100"]:
		print("%-26s %6d   %6d   %+6d" % [k, int(off_r[k]), int(on_r[k]), int(d[k])])
	print("%-26s %6s   %6d   kill %d/%d (%d‰)" % ["turrets", "—", int(on_r["turret_spawned"]),
			int(on_r["turret_killed"]), int(on_r["turret_spawned"]), int(on_r["turret_kill_permille"])])
	var wt: Dictionary = on_r["with_turret"]
	print("size 3–4 (turret present): battles=%d win=%d‰ cap=%d‰ crew_dead/100=%d kill=%d‰" % [
		int(wt["battles"]), int(wt["win_permille"]), int(wt["captain_survival_permille"]),
		int(wt["crew_dead_per_100"]), int(wt["turret_kill_permille"])])
