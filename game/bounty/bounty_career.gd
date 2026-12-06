class_name BountyCareer
extends RefCounted
## Minimal career state for the bounty board (rules B7-B12, tuning: TBD): credits, stop counter, the one
## accepted contract, declined offers. No wallet existed before this; it serialises to a plain dictionary
## so a save slot payload can carry it (`Saves.save_career(slot)`, save v3: payload.bounty).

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
var _board: Array[Dictionary] = []   # the generated board of the current stop (saved, so a later generator tweak cannot change a saved stop)
var _board_stop: int = -1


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
	if _board_stop != stop:
		_board = BountyBoard.generate(_reg, career_seed, stop, license())
		_board_stop = stop
	var out: Array[Dictionary] = []
	for c: Dictionary in _board:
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
	history.append({"id": str(c["id"]), "target_id": str(c["target_id"]), "terms": str(c["terms"]), "tier": str(c["tier"]),
		"stop": int(c["stop"]), "outcome": outcome, "payout": pay})
	accepted = {}
	next_stop()
	return {"paid": bool(res["success"]), "payout": pay, "breach": bool(res["breach"]), "contract": c}


## Moves on to the next stop's board (after a settled contract, or Depart with nothing accepted).
func next_stop() -> void:
	stop += 1
	declined.clear()
	_board_stop = -1


func to_dict() -> Dictionary:
	return {"version": 2, "career_seed": str(career_seed), "stop": stop, "credits": credits, "successes": successes,
		"notoriety": notoriety, "accepted_id": str(accepted.get("id", "")), "accepted": accepted.duplicate(true),
		"declined": declined.duplicate(), "board": board_all().duplicate(true), "history": history.duplicate(true)}


## The whole generated board of the current stop, declined offers included (what the save stores).
func board_all() -> Array[Dictionary]:
	board()
	return _board


## JSON turns every number into a float, so contracts read back from a save get their integers back.
static func normalize_contract(c: Dictionary) -> Dictionary:
	var out: Dictionary = c.duplicate(true)
	for k: String in ["stop", "base_cr", "reward_max", "encounter_seed", "notoriety_on_success"]:
		if out.has(k):
			out[k] = int(out[k])
	return out


## Reads a v1 (id only) or v2 (full contract + board) bounty dictionary. career_seed may be a string or an int.
static func from_dict(registry: DataRegistry, d: Dictionary) -> BountyCareer:
	var c: BountyCareer = BountyCareer.new(registry, int(str(d.get("career_seed", "0"))), int(d.get("credits", 0)))
	c.stop = int(d.get("stop", 0))
	c.successes = int(d.get("successes", 0))
	c.notoriety = int(d.get("notoriety", 0))
	for id: Variant in d.get("declined", []):
		c.declined.append(str(id))
	for h: Variant in d.get("history", []):
		var row: Dictionary = (h as Dictionary).duplicate()
		for k: String in ["stop", "payout"]:
			if row.has(k):
				row[k] = int(row[k])
		c.history.append(row)
	var stored: Array = d.get("board", [])
	if not stored.is_empty():
		for o: Variant in stored:
			c._board.append(normalize_contract(o as Dictionary))
		c._board_stop = c.stop
	if d.get("accepted") is Dictionary and not (d["accepted"] as Dictionary).is_empty():
		c.accepted = normalize_contract(d["accepted"] as Dictionary)
	elif str(d.get("accepted_id", "")) != "":
		for o: Dictionary in c.board_all():
			if str(o["id"]) == str(d["accepted_id"]):
				c.accepted = o
	return c
