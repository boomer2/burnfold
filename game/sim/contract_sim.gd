class_name ContractSim
extends RefCounted
## M0-13 dummy scenarios for the headless sim runner: generate contracts from data/contracts.json,
## resolve them, and run a small career economy. Integer math only (credits, percents) so the same
## seed gives byte-identical reports on every machine. Every number below is placeholder tuning
## (tuning: TBD) for exercising the pipeline, not balance. Confirmed values (contract multipliers,
## notoriety deltas) are read from data, never written here.

## Contract tier mix offered to the sim (percent weights, tuning: TBD).
const TIER_WEIGHTS: Dictionary = {"C": 40, "B": 30, "A": 20, "S": 10}
## Which outcome a crew aims for, per contract type (percent weights over capture/kill/destroy, tuning: TBD).
const OUTCOME_WEIGHTS: Dictionary = {
	"capture_only": {"capture": 75, "kill": 18, "destroy": 7},
	"dead_or_alive": {"capture": 45, "kill": 35, "destroy": 20},
	"kill_only": {"capture": 8, "kill": 67, "destroy": 25},
}
const OUTCOMES: Array[String] = ["capture", "kill", "destroy"]
## Chance the hunt fails outright: base + per tier step (C=0, B=1, A=2, S=3), tuning: TBD.
const FAIL_BASE_PCT: int = 12
const FAIL_PER_TIER_PCT: int = 6
## Economy scenario (tuning: TBD).
const START_CREDITS: int = 300
const UPKEEP_PER_DAY: int = 25
const CONTRACT_DAYS: Array[int] = [2, 5]
const LICENSE_STEPS: Array[Dictionary] = [
	{"license": "C", "successes": 0},
	{"license": "B", "successes": 5},
	{"license": "A", "successes": 15},
	{"license": "S", "successes": 30},
]
const TIER_ORDER: Array[String] = ["C", "B", "A", "S"]

var reg: DataRegistry
var rng: SeededRng
var _types: Array[String] = []
var _tiers: Dictionary = {}    # tier -> {"min": int, "max": int}
var _issuers: Array[Dictionary] = []


func _init(registry: DataRegistry, seeded_rng: SeededRng) -> void:
	reg = registry
	rng = seeded_rng
	for id: String in reg.ids("contracts"):
		if bool(reg.contract(id).get("mvp", false)):
			_types.append(id)
	var doc: Dictionary = reg.get_doc("contracts")
	for t: Dictionary in doc.get("tiers", []):
		var r: Array = t["base_reward_cr"]
		_tiers[str(t["tier"])] = {"min": int(r[0]), "max": int(r[1])}
	for i: Dictionary in doc.get("issuers", []):
		_issuers.append({"faction": str(i["faction"]), "tag": str(i["contract_tag"]),
			"notoriety_on_success": int(i.get("notoriety_change_on_success", 0))})


## One contract offer. max_tier limits the tier (license), "" = any.
func generate(max_tier: String = "") -> Dictionary:
	var tiers: Array[String] = []
	var weights: Array[int] = []
	for t: String in TIER_ORDER:
		if not _tiers.has(t):
			continue
		if max_tier != "" and TIER_ORDER.find(t) > TIER_ORDER.find(max_tier):
			continue
		tiers.append(t)
		weights.append(int(TIER_WEIGHTS[t]))
	var tier: String = tiers[_weighted("contracts", weights)]
	var type_id: String = _types[rng.int_range("contracts", 0, _types.size() - 1)]
	var issuer: Dictionary = _issuers[rng.int_range("contracts", 0, _issuers.size() - 1)]
	return {
		"type": type_id, "tier": tier, "issuer": issuer["faction"], "tag": issuer["tag"],
		"base_reward": rng.int_range("contracts", int(_tiers[tier]["min"]), int(_tiers[tier]["max"])),
		"notoriety_on_success": issuer["notoriety_on_success"],
	}


## Resolves a contract: outcome (capture/kill/destroy/failed), payout (credits), notoriety delta, breach.
func resolve(c: Dictionary) -> Dictionary:
	var fail_pct: int = FAIL_BASE_PCT + FAIL_PER_TIER_PCT * TIER_ORDER.find(str(c["tier"]))
	if rng.int_range("combat", 0, 99) < fail_pct:
		return {"outcome": "failed", "payout": 0, "notoriety": 0, "breach": false}
	var w: Dictionary = OUTCOME_WEIGHTS[c["type"]]
	var weights: Array[int] = []
	for o: String in OUTCOMES:
		weights.append(int(w[o]))
	var outcome: String = OUTCOMES[_weighted("combat", weights)]
	var def: Dictionary = reg.contract(str(c["type"]))
	var mult_pct: int = roundi(float(def["outcome_multipliers"][outcome]) * 100.0)
	var payout: int = int(c["base_reward"]) * mult_pct / 100
	var breach: bool = outcome != "capture" and str(def.get("on_kill", "ok")) == "contract_breach"
	var notoriety: int = 0
	if breach:
		notoriety = int(def.get("notoriety_on_breach", 0))
	elif payout > 0:
		notoriety = int(c["notoriety_on_success"])
	return {"outcome": outcome, "payout": payout, "notoriety": notoriety, "breach": breach}


## Scenario "contracts": `count` independent contracts -> reward distribution.
func run_contracts(count: int) -> Dictionary:
	var payouts: Array[int] = []
	var by_outcome: Dictionary = {"capture": 0, "kill": 0, "destroy": 0, "failed": 0}
	var by_type: Dictionary = {}
	var by_tier: Dictionary = {}
	var breaches: int = 0
	var notoriety_sum: int = 0
	for i: int in count:
		var c: Dictionary = generate()
		var r: Dictionary = resolve(c)
		payouts.append(int(r["payout"]))
		by_outcome[r["outcome"]] = int(by_outcome[r["outcome"]]) + 1
		_add_stat(by_type, str(c["type"]), int(r["payout"]))
		_add_stat(by_tier, str(c["tier"]), int(r["payout"]))
		breaches += 1 if bool(r["breach"]) else 0
		notoriety_sum += int(r["notoriety"])
	return {
		"count": count,
		"payout": _distribution(payouts),
		"by_outcome": by_outcome,
		"by_type": by_type,
		"by_tier": by_tier,
		"breaches": breaches,
		"notoriety_total": notoriety_sum,
	}


## Scenario "economy": a career for `days` days (start credits, daily upkeep, one contract at a time,
## license rises with successes, notoriety clamped to data range).
func run_economy(days: int) -> Dictionary:
	var noto_range: Array = reg.notoriety_rules().get("range", [0, 100])
	var credits: int = START_CREDITS
	var min_credits: int = credits
	var bankrupt_day: int = -1
	var notoriety: int = int(noto_range[0])
	var max_notoriety: int = notoriety
	var successes: int = 0
	var done: int = 0
	var license: String = "C"
	var active: Dictionary = {}
	var days_left: int = 0
	var curve: Array[int] = []
	var step: int = maxi(1, days / 10)
	for day: int in range(1, days + 1):
		if active.is_empty():
			active = generate(license)
			days_left = rng.int_range("events", CONTRACT_DAYS[0], CONTRACT_DAYS[1])
		credits -= UPKEEP_PER_DAY
		days_left -= 1
		if days_left <= 0:
			var r: Dictionary = resolve(active)
			credits += int(r["payout"])
			notoriety = clampi(notoriety + int(r["notoriety"]), int(noto_range[0]), int(noto_range[1]))
			max_notoriety = maxi(max_notoriety, notoriety)
			done += 1
			if int(r["payout"]) > 0:
				successes += 1
			for s: Dictionary in LICENSE_STEPS:
				if successes >= int(s["successes"]):
					license = str(s["license"])
			active = {}
		min_credits = mini(min_credits, credits)
		if credits < 0 and bankrupt_day < 0:
			bankrupt_day = day
		if day % step == 0:
			curve.append(credits)
	return {
		"days": days, "final_credits": credits, "min_credits": min_credits, "bankrupt_day": bankrupt_day,
		"contracts_done": done, "successes": successes, "license": license,
		"notoriety_final": notoriety, "notoriety_max": max_notoriety,
		"notoriety_stage": _stage(notoriety), "credits_curve": curve,
	}


func _stage(n: int) -> String:
	for s: Dictionary in reg.notoriety_rules().get("stages", []):
		if n >= int(s["min"]) and n <= int(s["max"]):
			return str(s["id"])
	return "unknown"


## Integer weighted pick (no floats, so identical on every CPU).
func _weighted(stream: String, weights: Array[int]) -> int:
	var total: int = 0
	for w: int in weights:
		total += maxi(0, w)
	var roll: int = rng.int_range(stream, 0, total - 1)
	for i: int in weights.size():
		roll -= maxi(0, weights[i])
		if roll < 0:
			return i
	return weights.size() - 1


static func _add_stat(d: Dictionary, key: String, payout: int) -> void:
	if not d.has(key):
		d[key] = {"count": 0, "paid": 0, "total": 0}
	d[key]["count"] = int(d[key]["count"]) + 1
	d[key]["paid"] = int(d[key]["paid"]) + (1 if payout > 0 else 0)
	d[key]["total"] = int(d[key]["total"]) + payout


## min/max/mean (floored)/p10/p50/p90/total over integer payouts.
static func _distribution(values: Array[int]) -> Dictionary:
	if values.is_empty():
		return {"min": 0, "max": 0, "mean": 0, "p10": 0, "p50": 0, "p90": 0, "total": 0}
	var v: Array[int] = values.duplicate()
	v.sort()
	var total: int = 0
	for x: int in v:
		total += x
	var n: int = v.size()
	return {
		"min": v[0], "max": v[n - 1], "mean": total / n, "total": total,
		"p10": v[(n - 1) * 10 / 100], "p50": v[(n - 1) * 50 / 100], "p90": v[(n - 1) * 90 / 100],
	}
