class_name InGameArt
extends RefCounted
## A-09 helpers: 32px CQB cells, unit sheet lookup, wall autotile, facing from a step.
## Visual only — battle numbers stay in CqbBattle.

const TILE: int = 32
const VIEW: Vector2i = Vector2i(640, 360)
const HUD_TOP: int = 20
const HUD_BOTTOM: int = 96
## Visible map band at 1x: 640×244, so a 30×8 map pans in X only.
const MAP_BAND_H: int = 244
const UNIT_LIGHT_LAYER: int = 2
const RED_ON_UNITS: float = 0.3
## Ship overview uses half-size cells so one Sparrow deck (16×8) fits a 256px panel.
const SHIP_TILE: int = 16


## Player crew always uses the EVA trooper. Enemies use their data `sheet` / type id,
## falling back to the trooper when no sheet exists (Turgan option A is `turgan_bruiser`).
static func sheet_for_unit(unit: CqbUnit) -> String:
	if unit == null:
		return "soldier"
	if unit.side != CqbUnit.Side.ENEMY:
		return "soldier"
	var typ: String = unit.enemy_type
	if typ.is_empty():
		return "soldier"
	return CharacterSprite.sheet_id_for_enemy(typ)


static func sheet_for_enemy_type(enemy_type: String) -> String:
	if enemy_type.is_empty():
		return "soldier"
	return CharacterSprite.sheet_id_for_enemy(enemy_type)


## 8-dir index (S, SE, E, NE, N, NW, W, SW) from a grid step. Y grows south (down).
## (0, 0) returns -1 so the caller can keep the current facing.
static func facing_from_delta(d: Vector2i) -> int:
	if d.x == 0 and d.y == 0:
		return -1
	# atan2(x, y): 0 is south, 90 is east, matching CharacterSprite yaw.
	var deg: float = rad_to_deg(atan2(float(d.x), float(d.y)))
	return CharacterSprite.yaw_to_facing(deg)


static func yaw_from_delta(d: Vector2i) -> float:
	var f: int = facing_from_delta(d)
	if f < 0:
		return 0.0
	return CharacterSprite.facing_to_yaw(f)


static func cell_center(c: Vector2i, tile: int = TILE) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * float(tile)


static func cell_at(local: Vector2, origin: Vector2 = Vector2.ZERO, tile: int = TILE) -> Vector2i:
	var p: Vector2 = local - origin
	if p.x < 0.0 or p.y < 0.0:
		return Vector2i(-1, -1)
	return Vector2i(int(p.x) / tile, int(p.y) / tile)


## Hashed floor variant, same recipe as the A-03c diorama (base / wear / plate / hazard).
static func floor_id(c: Vector2i, is_exit: bool = false) -> String:
	if is_exit:
		return "floor_hazard"
	var h: int = _cell_hash(c.x, c.y)
	if h % 5 == 0:
		return "floor_wear"
	if h % 5 == 1 or h % 5 == 2:
		return "floor_plate"
	return "floor_base"


static func floor_yaw(c: Vector2i) -> float:
	return float((_cell_hash(c.x, c.y) / 5) % 4) * 90.0


static func cover_id(c: Vector2i) -> String:
	var h: int = _cell_hash(c.x, c.y)
	if h % 3 == 0:
		return "cover_barrier"
	if h % 3 == 1:
		return "cover_high"
	return "cover_crate"


static func _cell_hash(x: int, y: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


## Neighbour bits: N=1, E=2, S=4, W=8. A neighbour counts if it is a wall or a door.
## Returns {id, yaw} for a wall cell. Doors are handled separately.
static func wall_piece(bits: int) -> Dictionary:
	var n: bool = (bits & 1) != 0
	var e: bool = (bits & 2) != 0
	var s: bool = (bits & 4) != 0
	var w: bool = (bits & 8) != 0
	var count: int = int(n) + int(e) + int(s) + int(w)
	if count <= 1:
		# wall_end: yaw 0 caps a run that continues east (A-02 NW post).
		if e:
			return {"id": "wall_end", "yaw": 0.0}
		if w:
			return {"id": "wall_end", "yaw": 180.0}
		if s:
			return {"id": "wall_end", "yaw": 90.0}
		if n:
			return {"id": "wall_end", "yaw": 270.0}
		return {"id": "wall_straight", "yaw": 0.0}
	if count == 2:
		if e and w:
			return {"id": "wall_straight", "yaw": 0.0}
		if n and s:
			return {"id": "wall_straight", "yaw": 90.0}
		if n and e:
			return {"id": "wall_corner", "yaw": 0.0}
		if e and s:
			return {"id": "wall_corner", "yaw": 90.0}
		if s and w:
			return {"id": "wall_corner", "yaw": 180.0}
		return {"id": "wall_corner", "yaw": 270.0}
	if count == 3:
		# The missing neighbour is the opening of the T.
		if not s:
			return {"id": "wall_t", "yaw": 0.0}
		if not w:
			return {"id": "wall_t", "yaw": 90.0}
		if not n:
			return {"id": "wall_t", "yaw": 180.0}
		return {"id": "wall_t", "yaw": 270.0}
	return {"id": "wall_t", "yaw": 0.0}


static func wall_bits(grid: CqbGrid, c: Vector2i) -> int:
	var bits: int = 0
	if _solid(grid, c + Vector2i(0, -1)):
		bits |= 1
	if _solid(grid, c + Vector2i(1, 0)):
		bits |= 2
	if _solid(grid, c + Vector2i(0, 1)):
		bits |= 4
	if _solid(grid, c + Vector2i(-1, 0)):
		bits |= 8
	return bits


static func _solid(grid: CqbGrid, c: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(c):
		return false
	var k: int = grid.kind_at(c)
	return k == CqbGrid.Kind.WALL or k == CqbGrid.Kind.DOOR


## Door yaw: 0 = east-west wall (opens north-south), 90 = north-south wall.
static func door_yaw(grid: CqbGrid, c: Vector2i) -> float:
	var ew: bool = _solid(grid, c + Vector2i(1, 0)) or _solid(grid, c + Vector2i(-1, 0))
	var ns: bool = _solid(grid, c + Vector2i(0, 1)) or _solid(grid, c + Vector2i(0, -1))
	if ns and not ew:
		return 90.0
	return 0.0


## Camera top-left in world pixels so `focus` stays in the visible map band.
static func camera_origin(focus: Vector2, map_px: Vector2, view: Vector2 = Vector2(VIEW)) -> Vector2:
	var vis: Vector2 = Vector2(view.x, float(MAP_BAND_H))
	var cam: Vector2 = focus - vis * 0.5
	cam.x = clampf(cam.x, 0.0, maxf(0.0, map_px.x - vis.x))
	cam.y = clampf(cam.y, 0.0, maxf(0.0, map_px.y - vis.y))
	return cam


static func world_offset(cam: Vector2) -> Vector2:
	return Vector2(-cam.x, float(HUD_TOP) - cam.y)
