class_name CqbUnit
extends RefCounted
## One CQB combatant (M1-03). Plain state only: every change goes through CqbBattle.apply().
## Numbers (HP, AP, cells per AP, species modifiers) come from data via CqbBattle; nothing is hard-coded here.

enum Side { PLAYER, ENEMY }

var id: String = ""
var side: int = Side.PLAYER
var species: String = "human"
var weapon: String = ""
var enemy_type: String = ""      # cqb_enemies.id for enemies, "" for the player's crew
var max_hp: int = 0
var hp: int = 0
var stance: String = "normal"
var ap: int = 0
var cell: Vector2i = Vector2i.ZERO
var captain: bool = false
var target: bool = false        # the bounty target
var downed: bool = false
var restrained: bool = false
var dead: bool = false
var ammo: int = 0                # rounds in the magazine (M1-05)
var accuracy_trait_pct: int = 0  # sum of crew_traits effects.cqb_accuracy_pct (M1-05)
var traits: Array[String] = []
var injuries: Array[Dictionary] = []   # {"part", "type", "stabilized"} (M1-06)
var downed_turn: int = -1               # turn the unit went down (M1-06), -1 when not downed
var downed_turns_left: int = 0          # turn ends left before death while downed
var stun: int = 0                # nonlethal damage taken; M1-07 turns it into knock-outs and surrender
var knocked_out: bool = false   # nonlethal damage took HP - stun to the capture threshold (M1-07)
var surrendered: bool = false   # gave up (M1-07); waits to be restrained
var escorting: String = ""      # crew: id of the restrained unit this unit leads (M1-07)
var escorted_by: String = ""    # restrained unit: id of its escort, "" if nobody holds it
var alerted: bool = false       # enemies: woken by noise or by seeing the crew (M1-04); the AI uses it in M1-08
var alert_cell: Vector2i = Vector2i(-1, -1)   # enemies: where the last noise / sighting / shot came from (M1-08)
var ai_profile: String = ""     # enemies: cqb_enemies.ai_profile (M1-08), fixed at setup
var patrol: Array[Vector2i] = []   # enemies: patrol points from the spawn entry (M1-08), fixed at setup
var turret: bool = false         # enemies: a stationary gun emplacement (R21, cqb_enemies.kind "turret")
var facing: int = 0              # turrets: 16-way heading, 0 = east, clockwise 22.5 degrees (R24)

## Species: cells per AP change in non-stealth stances (Turgan -1, confirmed v1.2.9).
var move_cells_per_ap_delta: int = 0
## Species: limb injuries ignored per battle (Turgan 1). M1-06 spends these when injuries exist.
var injury_ignores_left: int = 0
## Part HP (R2-R14): filled only when part_hp is enabled; empty otherwise (to_dict leaves them out then).
var part_hp: Dictionary = {}     # part id -> HP left
var part_max: Dictionary = {}    # part id -> max HP (R2, implant bonus included)
## Implants (R15): slot -> implant id ("" = empty). Active only when part_hp is enabled.
var implants: Dictionary = {}
var implant_fx: Dictionary = {}  # CqbImplants.effects() of the active loadout (empty when off)

## Per-turn bookkeeping.
var acted_this_turn: bool = false   # any AP spent or action taken; stance is locked afterwards
var move_left: int = 0              # cells already paid for by the last move AP this turn


## True while the unit can take actions at all.
func can_act() -> bool:
	return not dead and not downed and not restrained and not knocked_out and not surrendered


## Snapshot used for replay comparison and saves. Keys are sorted by Godot's JSON writer when needed.
func to_dict() -> Dictionary:
	var d: Dictionary = {
		"id": id, "side": side, "species": species, "weapon": weapon, "enemy_type": enemy_type,
		"max_hp": max_hp, "hp": hp, "stance": stance, "ap": ap, "cell": [cell.x, cell.y],
		"captain": captain, "target": target, "downed": downed, "restrained": restrained, "dead": dead, "alerted": alerted,
		"alert_cell": [alert_cell.x, alert_cell.y],
		"ammo": ammo, "accuracy_trait_pct": accuracy_trait_pct, "traits": traits.duplicate(), "stun": stun, "knocked_out": knocked_out, "surrendered": surrendered,
		"escorting": escorting, "escorted_by": escorted_by,
		"injuries": injuries.duplicate(true), "downed_turn": downed_turn, "downed_turns_left": downed_turns_left,
		"move_cells_per_ap_delta": move_cells_per_ap_delta, "injury_ignores_left": injury_ignores_left,
		"acted_this_turn": acted_this_turn, "move_left": move_left,
	}
	if turret:
		d["turret"] = true
		d["facing"] = facing
	if not part_hp.is_empty():
		d["part_hp"] = part_hp.duplicate()
		d["part_max"] = part_max.duplicate()
		d["implants"] = implants.duplicate()
	return d
