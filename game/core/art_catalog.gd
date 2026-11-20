class_name ArtCatalog
extends RefCounted
## Fixed filenames for placeholder (or later final) pixel tiles. Change DIR only when swapping packs.

const DIR: String = "res://art/placeholder"
const TILE_SIZE: int = 16

## id → file name under DIR. Keep these names when replacing the pictures.
const FILES: Dictionary = {
	"cqb_floor": "cqb_floor.png",
	"cqb_wall": "cqb_wall.png",
	"cqb_door_shut": "cqb_door_shut.png",
	"cqb_door_open": "cqb_door_open.png",
	"cqb_cover": "cqb_cover.png",
	"cqb_exit": "cqb_exit.png",
	"cqb_fog": "cqb_fog.png",
	"unit_crew": "unit_crew.png",
	"unit_enemy": "unit_enemy.png",
	"unit_target": "unit_target.png",
	"unit_down": "unit_down.png",
	"hazard_fire": "hazard_fire.png",
	"hazard_breach": "hazard_breach.png",
	"ship_room": "ship_room.png",
	"sys_bridge": "sys_bridge.png",
	"sys_reactor": "sys_reactor.png",
	"sys_drive": "sys_drive.png",
	"sys_radiators": "sys_radiators.png",
	"sys_pdc": "sys_pdc.png",
	"sys_armor": "sys_armor.png",
	"sys_ecm": "sys_ecm.png",
	"sys_railgun": "sys_railgun.png",
	"sys_torpedo": "sys_torpedo.png",
	"sys_sensors": "sys_sensors.png",
	"sys_life": "sys_life.png",
	"sys_medbay": "sys_medbay.png",
	"sys_tube": "sys_tube.png",
	"sys_harpoon": "sys_harpoon.png",
	"sys_fold": "sys_fold.png",
	"sys_brig": "sys_brig.png",
	"sys_pod": "sys_pod.png",
}

static var _cache: Dictionary = {}


static func path_for(id: String) -> String:
	assert(FILES.has(id), "unknown art id %s" % id)
	return DIR + "/" + str(FILES[id])


static func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var tex: Texture2D = load(path_for(id)) as Texture2D
	_cache[id] = tex
	return tex


static func ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var keys: Array = FILES.keys()
	keys.sort()
	for k: Variant in keys:
		out.append(str(k))
	return out


static func cell_id(kind: int, door_open: bool = false, seen: bool = true) -> String:
	if not seen:
		return "cqb_fog"
	match kind:
		CqbGrid.Kind.WALL:
			return "cqb_wall"
		CqbGrid.Kind.DOOR:
			return "cqb_door_open" if door_open else "cqb_door_shut"
		CqbGrid.Kind.COVER:
			return "cqb_cover"
		CqbGrid.Kind.EXIT:
			return "cqb_exit"
		_:
			return "cqb_floor"


static func unit_id(side_enemy: bool, is_target: bool, is_down: bool) -> String:
	if is_down:
		return "unit_down"
	if side_enemy:
		return "unit_target" if is_target else "unit_enemy"
	return "unit_crew"
