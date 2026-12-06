class_name BountyCareer
extends RefCounted
## Minimal career state for the bounty board (rules B7-B12, tuning: TBD): credits, stop counter, the one
## accepted contract, declined offers. No wallet existed before this; it serialises to a plain dictionary
## so a save slot payload can carry it (`Saves.save_slot(slot, {"bounty": career.to_dict()})`).

static var current: BountyCareer = null

var career_seed: int = 0
var stop: int = 0
var credits: int = 300
var successes: int = 0
var notoriety: int = 0
var accepted: Dictionary = {}
var declined: Array[String] = []
var history: Array[Dictionary] = []
var _reg: DataRegistry


func _init(registry: DataRegistry, seed_value: int, start_credits: int = -1) -> void:
	_reg = registry
	career_seed = seed_value
	credits = start_credits if start_credits >= 0 else int(BountyBoard.load_data()["board"]["start_credits"])


## The career the screens share (created on first use; a new seed starts a new career).
static func ensure(registry: DataRegistry, seed_value: int) -> BountyCareer:
	if current == null or current.career_seed != seed_value:
		current = BountyCareer.new(registry, seed_value)
	return current


func license() -> String:
	return BountyBoard.license_for(successes)


## B1: this stop's offers minus the ones already declined here.
func board() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in BountyBoard.generate(_reg, career_seed, stop, license()):
		if not (str(c["id"]) in declined):
			out.append(c)
	return out


func stop_system() -> Dictionary:
	return BountyBoard.stop_system(career_seed, stop)


func has_accepted() -> bool:
	return not accepted.is_empty()


## B8: one contract at a time. Returns false when one is already accepted or the id is not on the board.
func accept(contract_id: String) -> bool:
	if has_accepted():
		return false
	for c: Dictionary in board():
		if str(c["id"]) == contract_id:
			accepted = c
			return true
	return false


func decline(contract_id: String) -> void:
	if not has_accepted() or str(accepted["id"]) != contract_id:
		if not (contract_id in declined):
			declined.append(contract_id)


## B9-B11: settle the accepted contract with the CQB outcome. Pays once, clears the contract, moves to
## the next stop. Returns {"paid": bool, "payout": int, "breach": bool, "contract": Dictionary}.
func settle(outcome: String) -> Dictionary:
	if not has_accepted():
		return {"paid": false, "payout": 0, "breach": false, "contract": {}}
	var c: Dictionary = accepted
	var res: Dictionary = BountyBoard.payout_for(_reg, c, outcome)
	var pay: int = int(res["payout"])
	credits += pay
	notoriety = clampi(notoriety + int(res["notoriety"]), 0, 100)
	if bool(res["success"]):
		successes += 1
	history.append({"id": str(c["id"]), "outcome": outcome, "payout": pay})
	accepted = {}
	stop += 1
	declined.clear()
	return {"paid": bool(res["success"]), "payout": pay, "breach": bool(res["breach"]), "contract": c}


func to_dict() -> Dictionary:
	return {"version": 1, "career_seed": career_seed, "stop": stop, "credits": credits, "successes": successes,
		"notoriety": notoriety, "accepted_id": str(accepted.get("id", "")), "declined": declined.duplicate(),
		"history": history.duplicate(true)}


static func from_dict(registry: DataRegistry, d: Dictionary) -> BountyCareer:
	var c: BountyCareer = BountyCareer.new(registry, int(d.get("career_seed", 0)), int(d.get("credits", 0)))
	c.stop = int(d.get("stop", 0))
	c.successes = int(d.get("successes", 0))
	c.notoriety = int(d.get("notoriety", 0))
	for id: Variant in d.get("declined", []):
		c.declined.append(str(id))
	for h: Variant in d.get("history", []):
		c.history.append(h as Dictionary)
	var aid: String = str(d.get("accepted_id", ""))
	if aid != "":
		for o: Dictionary in BountyBoard.generate(registry, c.career_seed, c.stop, c.license()):
			if str(o["id"]) == aid:
				c.accepted = o
	return c
