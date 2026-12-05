class_name QmLight
extends RefCounted
## Art-QM-2/3/4: the light and fog model of the top-down CQB board. Pure view code: it reads the
## grid (walls and closed doors block light, the same cells that block sight) and the screen's
## seen / visible sets, and never writes either.
##
## Light is a brightness field sampled every SAMPLE px (shadow rays run tile to sample centre
## through the grid), upsampled bilinearly to every board pixel and stepped into the 7 LEVELS
## with a 4x4 ordered dither. Squad members carry a flashlight cone in their facing direction and
## a small lamp glow; every room has ceiling lamps (some rooms are dark).

const T: int = 16
const SAMPLE: int = 4
## The seven brightness steps (Art-QM-2).
const LEVELS: Array[float] = [0.10, 0.22, 0.36, 0.52, 0.68, 0.84, 1.0]
const AMBIENT: float = 0.10
## Art-QM-4: floors for figures. Squad never below 60%, visible enemies never below 30%.
const SQUAD_FLOOR: float = 0.6
const ENEMY_FLOOR: float = 0.3
## Flashlight cone (Art-QM-4): range in tiles, half-angle edge / core as cosines.
const FLASH_RANGE: float = 11.0
const FLASH_POWER: float = 0.95
const FLASH_EDGE: float = 0.78
const FLASH_CORE: float = 0.97
const GLOW_RANGE: float = 2.6
const GLOW_POWER: float = 0.5
## Ceiling lamps: spacing along a room's long axis (tiles) and reach.
const LAMP_SPACING: float = 9.0
const LAMP_REACH: float = 8.5
const ROOM_POWER: Array[float] = [0.46, 0.34, 0.0, 0.4]
## Art-QM-3 overlay colours: remembered tiles are grey-blue and dim (desaturated), unknown black.
const REMEMBERED: Color = Color8(43, 48, 58, 199)
const UNKNOWN: Color = Color8(6, 7, 10)
const SHADOW: Color = Color(0.02, 0.03, 0.05, 1.0)

const _BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

enum Fog { UNKNOWN, REMEMBERED, VISIBLE }


# ------------------------------------------------------------------ fog ----

## Art-QM-3, derived from the existing visibility data: visible now, seen before (remembered),
## or unknown.
static func fog_state(seen: Dictionary, visible_now: Dictionary, c: Vector2i) -> int:
	if bool(visible_now.get(c, false)):
		return Fog.VISIBLE
	if bool(seen.get(c, false)):
		return Fog.REMEMBERED
	return Fog.UNKNOWN


## Whether a unit is drawn. Crew are shown on any tile seen; hostiles only while their tile is
## visible now (a remembered tile shows the static deck, never a current enemy).
static func unit_shown(is_enemy: bool, seen: Dictionary, visible_now: Dictionary, c: Vector2i) -> bool:
	if is_enemy:
		return bool(visible_now.get(c, false))
	return bool(seen.get(c, false))


# ---------------------------------------------------------------- lights ----

static func opaque(g: CqbGrid, c: Vector2i) -> bool:
	return not g.in_bounds(c) or g.blocks_sight(c)


## True when light from `a` reaches `b` (tile-space points): no wall or closed door in a tile
## strictly between them. The tile holding `a` and the tile holding `b` never block, so a wall
## face is lit from the room side.
static func clear(g: CqbGrid, a: Vector2, b: Vector2) -> bool:
	var cx: int = floori(a.x)
	var cy: int = floori(a.y)
	var tx: int = floori(b.x)
	var ty: int = floori(b.y)
	if cx == tx and cy == ty:
		return true
	var dx: float = b.x - a.x
	var dy: float = b.y - a.y
	var sx: int = 1 if dx > 0.0 else -1
	var sy: int = 1 if dy > 0.0 else -1
	var tdx: float = INF if dx == 0.0 else absf(1.0 / dx)
	var tdy: float = INF if dy == 0.0 else absf(1.0 / dy)
	var tmx: float = INF if dx == 0.0 else ((float(cx + 1) - a.x) if dx > 0.0 else (a.x - float(cx))) * tdx
	var tmy: float = INF if dy == 0.0 else ((float(cy + 1) - a.y) if dy > 0.0 else (a.y - float(cy))) * tdy
	var n: int = absi(tx - cx) + absi(ty - cy)
	for i: int in n:
		if tmx < tmy:
			cx += sx
			tmx += tdx
		else:
			cy += sy
			tmy += tdy
		if cx == tx and cy == ty:
			return true
		if opaque(g, Vector2i(cx, cy)):
			return false
	return true


static func dir_vec(dir8: int) -> Vector2:
	var v: Vector2 = Vector2.RIGHT.rotated(float(posmod(dir8, 8)) * PI / 4.0)
	# Same 8 facings as QmCrewPainter.dir_of (0 = E, clockwise on screen): diagonals are exact.
	return Vector2(roundf(v.x * 1000.0) / 1000.0, roundf(v.y * 1000.0) / 1000.0).normalized()


static func flashlight(cell: Vector2i, dir8: int) -> Dictionary:
	return {"pos": cell_center_px(cell), "radius": FLASH_RANGE * T, "power": FLASH_POWER,
			"dir": dir_vec(dir8), "edge": FLASH_EDGE, "core": FLASH_CORE}


static func glow(cell: Vector2i) -> Dictionary:
	return {"pos": cell_center_px(cell), "radius": GLOW_RANGE * T, "power": GLOW_POWER, "dir": Vector2.ZERO}


static func cell_center_px(c: Vector2i) -> Vector2:
	return Vector2(c * T) + Vector2(T, T) * 0.5


## Ceiling lamps of every room: [{pos, radius, power, room}], deterministic from the map. Lamps
## sit on room cells spaced along the room's long axis; a room's power comes from a hash of its
## id (one room in four is dark).
static func room_lamps(g: CqbGrid) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: String in g.room_ids():
		var cells: Array[Vector2i] = []
		for y: int in g.height:
			for x: int in g.width:
				if g.room_of(Vector2i(x, y)) == room:
					cells.append(Vector2i(x, y))
		if cells.is_empty():
			continue
		var lo: Vector2 = Vector2(cells[0])
		var hi: Vector2 = Vector2(cells[0])
		for c: Vector2i in cells:
			lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
			hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
		var power: float = ROOM_POWER[absi(room.hash()) % ROOM_POWER.size()]
		if power <= 0.0:
			continue
		var span: Vector2 = hi - lo + Vector2.ONE
		var along_x: bool = span.x >= span.y
		var n: int = maxi(1, ceili((span.x if along_x else span.y) / LAMP_SPACING))
		var centre: Vector2 = (lo + hi) * 0.5
		for i: int in n:
			var f: float = (float(i) + 0.5) / float(n) - 0.5
			var want: Vector2 = centre + (Vector2(span.x * f, 0.0) if along_x else Vector2(0.0, span.y * f))
			var best: Vector2i = cells[0]
			var bd: float = INF
			for c: Vector2i in cells:
				var d: float = Vector2(c).distance_squared_to(want)
				if d < bd:
					bd = d
					best = c
			out.append({"pos": cell_center_px(best), "radius": LAMP_REACH * T, "power": power,
					"dir": Vector2.ZERO, "room": room})
	return out


@warning_ignore("integer_division")
static func field_size(g: CqbGrid) -> Vector2i:
	return Vector2i(g.width * T / SAMPLE, g.height * T / SAMPLE)


static func new_field(g: CqbGrid) -> PackedFloat32Array:
	var fs: Vector2i = field_size(g)
	var f: PackedFloat32Array = PackedFloat32Array()
	f.resize(fs.x * fs.y)
	f.fill(AMBIENT)
	return f


## One light's contribution as a patch {x, y, w, h, data} in sample space. With `mask` (a set of
## tiles) only samples inside those tiles are computed; wall / door shadows are cast per sample.
static func light_patch(g: CqbGrid, light: Dictionary, mask: Dictionary = {}) -> Dictionary:
	var fs: Vector2i = field_size(g)
	var pos: Vector2 = light["pos"]
	var r: float = float(light["radius"])
	var x0: int = maxi(0, floori((pos.x - r) / SAMPLE))
	var y0: int = maxi(0, floori((pos.y - r) / SAMPLE))
	var x1: int = mini(fs.x - 1, floori((pos.x + r) / SAMPLE))
	var y1: int = mini(fs.y - 1, floori((pos.y + r) / SAMPLE))
	var w: int = maxi(0, x1 - x0 + 1)
	var h: int = maxi(0, y1 - y0 + 1)
	var data: PackedFloat32Array = PackedFloat32Array()
	data.resize(w * h)
	var dir: Vector2 = light.get("dir", Vector2.ZERO)
	var edge: float = float(light.get("edge", -1.0))
	var core: float = float(light.get("core", 1.0))
	var power: float = float(light["power"])
	var a_tile: Vector2 = pos / float(T)
	var use_mask: bool = not mask.is_empty()
	for sy: int in h:
		for sx: int in w:
			var p: Vector2 = Vector2((x0 + sx) * SAMPLE + SAMPLE * 0.5, (y0 + sy) * SAMPLE + SAMPLE * 0.5)
			var d: Vector2 = p - pos
			var dist: float = d.length()
			if dist > r:
				continue
			if use_mask and not mask.has(Vector2i(floori(p.x / T), floori(p.y / T))):
				continue
			var cone: float = 1.0
			if dir != Vector2.ZERO and dist > 0.01:
				var cs: float = d.dot(dir) / dist
				# A short omni core keeps the holder's feet lit.
				cone = maxf(smoothstep(edge, core, cs), clampf(1.0 - dist / (1.5 * T), 0.0, 1.0))
				if cone <= 0.0:
					continue
			var f: float = 1.0 - dist / r
			f = f * f * (3.0 - 2.0 * f)
			if f <= 0.0:
				continue
			if not clear(g, a_tile, p / float(T)):
				continue
			data[sy * w + sx] = power * f * cone
	return {"x": x0, "y": y0, "w": w, "h": h, "data": data}


static func blit_add(g: CqbGrid, field: PackedFloat32Array, patch: Dictionary) -> void:
	var fs: Vector2i = field_size(g)
	var w: int = int(patch["w"])
	var data: PackedFloat32Array = patch["data"]
	for sy: int in int(patch["h"]):
		var row: int = (int(patch["y"]) + sy) * fs.x + int(patch["x"])
		for sx: int in w:
			var v: float = data[sy * w + sx]
			if v > 0.0:
				field[row + sx] += v


## Brightness (before stepping) at board pixel position `p`, bilinear between sample centres.
static func sample(g: CqbGrid, field: PackedFloat32Array, p: Vector2) -> float:
	var fs: Vector2i = field_size(g)
	var fx: float = p.x / SAMPLE - 0.5
	var fy: float = p.y / SAMPLE - 0.5
	var ix: int = floori(fx)
	var iy: int = floori(fy)
	var tx: float = fx - float(ix)
	var ty: float = fy - float(iy)
	var x0: int = clampi(ix, 0, fs.x - 1)
	var x1: int = clampi(ix + 1, 0, fs.x - 1)
	var y0: int = clampi(iy, 0, fs.y - 1)
	var y1: int = clampi(iy + 1, 0, fs.y - 1)
	var a: float = lerpf(field[y0 * fs.x + x0], field[y0 * fs.x + x1], tx)
	var b: float = lerpf(field[y1 * fs.x + x0], field[y1 * fs.x + x1], tx)
	return lerpf(a, b, ty)


static func bayer(x: int, y: int) -> float:
	return (float(_BAYER[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0


## Step a brightness into the 7 LEVELS; `dither` in [0, 1) picks between the two nearest levels.
static func quantize(b: float, dither: float = 0.5) -> float:
	if b <= LEVELS[0]:
		return LEVELS[0]
	if b >= LEVELS[6]:
		return LEVELS[6]
	var k: int = 0
	while k < 5 and b >= LEVELS[k + 1]:
		k += 1
	var f: float = (b - LEVELS[k]) / (LEVELS[k + 1] - LEVELS[k])
	return LEVELS[k + 1] if f > dither else LEVELS[k]


## Overlay for the whole board (board-pixel size): black with alpha 1 - level over visible tiles
## (dithered per pixel), a grey-blue dim over remembered tiles, black over unknown tiles.
## Art-QM-5: `shade` (ambient tint of the dark side) and `memory` (remembered tint) come from the
## sector palette.
static func overlay(g: CqbGrid, field: PackedFloat32Array, seen: Dictionary, visible_now: Dictionary, img: Image = null,
		shade: Color = SHADOW, memory: Color = REMEMBERED) -> Image:
	var w: int = g.width * T
	var h: int = g.height * T
	if img == null or img.get_width() != w or img.get_height() != h:
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for ty: int in g.height:
		for tx: int in g.width:
			var c: Vector2i = Vector2i(tx, ty)
			var r: Rect2i = Rect2i(tx * T, ty * T, T, T)
			match fog_state(seen, visible_now, c):
				Fog.UNKNOWN:
					img.fill_rect(r, UNKNOWN)
				Fog.REMEMBERED:
					img.fill_rect(r, memory)
				_:
					for py: int in range(r.position.y, r.end.y):
						for px: int in range(r.position.x, r.end.x):
							var b: float = sample(g, field, Vector2(px + 0.5, py + 0.5))
							var lv: float = quantize(b, bayer(px, py))
							img.set_pixel(px, py, Color(shade.r, shade.g, shade.b, 1.0 - lv))
	return img


## Level (stepped, no dither) at a cell centre: what a figure standing there is lit by.
static func level_at(g: CqbGrid, field: PackedFloat32Array, c: Vector2i) -> float:
	return quantize(sample(g, field, cell_center_px(c)), 0.5)


## Art-QM-4: brightness a figure is drawn with (never below its floor).
static func figure_level(level: float, is_enemy: bool) -> float:
	return maxf(level, ENEMY_FLOOR if is_enemy else SQUAD_FLOOR)
