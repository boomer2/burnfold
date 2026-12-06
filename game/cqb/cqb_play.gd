class_name CqbPlay
extends RefCounted
## Shared settings for the playable CQB match (M1-11). The boot screen, the CQB screen and the result
## screen read these when they load. No autoload: statics are enough for one local match.

const SCREEN: String = "res://game/scenes/cqb/cqb_screen.tscn"
const RESULT: String = "res://game/scenes/cqb/cqb_result.tscn"
const BOOT: String = "res://game/scenes/boot/boot.tscn"
const MAP_ID: String = "m1_three_rooms"
const CONTRACTS: Array[String] = ["dead_or_alive", "capture_only"]

static var seed_value: int = 5
static var contract: String = "dead_or_alive"
static var last: Dictionary = {}
## The accepted bounty contract (BountyBoard) this match belongs to, {} for a plain trial match.
## It decides which wanted face the target wears and what the target is called. Visual only.
static var bounty: Dictionary = {}


static func default_squad() -> Array:
	return [{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}]


## Starts the hunt for an accepted contract: its terms and encounter seed drive the next match.
static func begin_bounty(c: Dictionary) -> void:
	bounty = c.duplicate(true)
	contract = str(c["terms"])
	seed_value = int(c["encounter_seed"])
	last = {}


static func bounty_face() -> String:
	return str(bounty.get("face", ""))


static func cycle_contract() -> String:
	var i: int = CONTRACTS.find(contract)
	contract = CONTRACTS[(i + 1) % CONTRACTS.size()] if i >= 0 else CONTRACTS[0]
	return contract


static func contract_key(id: String = "") -> String:
	var c: String = id if id != "" else contract
	return "CQB_CONTRACT_CAPTURE_ONLY" if c == "capture_only" else "CQB_CONTRACT_DEAD_OR_ALIVE"


static func pack(battle: CqbBattle) -> Dictionary:
	var d: Dictionary = battle.result_dict()
	d["seed"] = int(battle.setup.get("seed", seed_value))
	var injuries: Array = []
	for u: CqbUnit in battle.units:
		if u.side != CqbUnit.Side.PLAYER or u.injuries.is_empty():
			continue
		for inj: Dictionary in u.injuries:
			injuries.append({
				"unit": "CQB_ROLE_CAPTAIN" if u.captain else "CQB_ROLE_CREW",
				"part": "CQB_PART_" + str(inj.get("part", "")).to_upper(),
				"kind": "CQB_INJURY_" + str(inj.get("kind", "")).to_upper(),
			})
	d["injuries"] = injuries
	last = d
	return d


static func start_match(reg: DataRegistry, seed: int, contract_id: String, squad: Array = []) -> CqbBattle:
	seed_value = seed
	contract = contract_id if contract_id != "" else "dead_or_alive"
	var used: Array = squad if not squad.is_empty() else default_squad()
	return CqbBattle.create(reg, MAP_ID, seed, used, {"contract": contract})
