class_name ShipPainter
extends RefCounted
## A-10: hand-tuned pixel painter for the ship-combat panels. Paints, at screen
## resolution (one image pixel = one 640x360 pixel), the hull exterior (plating,
## seams, greebles, outline, drop shadow, engines, prow, ship-specific wings/pods)
## and the room floors (plating, grating, per-system accent trim,
## machinery footprints, inner shadow / corner occlusion, status lights).
## Key light is top-left. Walls, doors, machines and icons stay stacks.
## A-12: ships with an `exterior` block take their silhouette (outline polygon + modules) from data.
## Visual only: reads the floor plan, never the sim.

const BAYER4: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

## Per-system accent (status lights, trim, machinery glow). Grounded signal colours.
const ACCENT: Dictionary = {
	"bridge": Color8(64, 206, 224),
	"railgun_mount": Color8(240, 168, 48),
	"pdc": Color8(224, 132, 52),
	"reactor": Color8(110, 236, 240),
	"main_drive": Color8(255, 150, 70),
	"radiators": Color8(232, 96, 56),
	"fold_drive": Color8(150, 190, 255),
	"escape_pod": Color8(212, 168, 42),
	"brig": Color8(200, 70, 60),
	"life_support": Color8(96, 210, 140),
}

## Ship silhouettes. aft is detected from the main drive; these add the shape.
const PROFILES: Dictionary = {
	"sparrow": {"engines": 2, "prow": "wedge", "wings": true, "pods": false, "livery": Color8(176, 52, 46)},
	"smuggler_runner": {"engines": 1, "prow": "blunt", "wings": false, "pods": true, "livery": Color8(206, 150, 44)},
}

const SPACE_SHADOW: Color = Color(0.0, 0.0, 0.02, 0.62)
const OUTLINE: Color = Color8(6, 7, 10)

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## Paint one ship panel. `origin` is where cell (0,0) sits, in image pixels.
## `radiators_deployed` only changes ships that carry an `exterior` radiator module (A-12).
static func paint(plan: Dictionary, tile: int, origin: Vector2i, size: Vector2i, is_enemy: bool, radiators_deployed: bool = false) -> Image:
	var key: String = "%s:%d:%d,%d:%d,%d:%s:%s" % [str(plan.get("id", "")), tile, origin.x, origin.y, size.x, size.y, is_enemy, radiators_deployed]
	if _cache.has(key):
		return _cache[key] as Image
	var p: _Canvas = _Canvas.new(size)
	var ctx: Dictionary = _context(plan)
	_paint_hull(p, plan, ctx, tile, origin, is_enemy, radiators_deployed)
	if exterior_of(plan).is_empty():
		_paint_rooms(p, plan, ctx, tile, origin, is_enemy)
	else:
		_paint_rooms_flat(p, plan, ctx, tile, origin, is_enemy)
	var img: Image = p.to_image()
	_cache[key] = img
	return img


## Cell sets used by both passes.
static func _context(plan: Dictionary) -> Dictionary:
	var all_occ: Dictionary = {}
	var room_at: Dictionary = {}
	var drive_c: Vector2 = Vector2(-1, -1)
	var bridge_c: Vector2 = Vector2(-1, -1)
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var r: Rect2i = ShipLayout.rect(room)
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				all_occ[Vector2i(x, y)] = true
				room_at[Vector2i(x, y)] = room
		var sys: String = str(room.get("system", ""))
		if sys == "main_drive":
			drive_c = Vector2(r.position) + Vector2(r.size) * 0.5
		elif sys == "bridge":
			bridge_c = Vector2(r.position) + Vector2(r.size) * 0.5
	var lo: Vector2i = Vector2i(999, 999)
	var hi: Vector2i = Vector2i(-999, -999)
	for c: Variant in all_occ.keys():
		var cell: Vector2i = c
		lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
		hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
	var hull: Dictionary = {}
	for c2: Variant in all_occ.keys():
		var cell2: Vector2i = c2
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				hull[cell2 + Vector2i(dx, dy)] = true
	# Fill notches between hull runs on each row so the silhouette reads as one hull.
	var rows_x: Dictionary = {}
	for c3: Variant in hull.keys():
		var cell3: Vector2i = c3
		var span: Vector2i = rows_x.get(cell3.y, Vector2i(cell3.x, cell3.x))
		rows_x[cell3.y] = Vector2i(mini(span.x, cell3.x), maxi(span.y, cell3.x))
	for yv: Variant in rows_x.keys():
		var sp: Vector2i = rows_x[yv]
		for xf: int in range(sp.x, sp.y + 1):
			hull[Vector2i(xf, int(yv))] = true
	# Aft = bbox side nearest the main drive; default south.
	var aft: Vector2i = Vector2i(0, 1)
	if drive_c.x >= 0.0:
		var d_s: float = float(hi.y + 1) - drive_c.y
		var d_n: float = drive_c.y - float(lo.y)
		var d_e: float = float(hi.x + 1) - drive_c.x
		var d_w: float = drive_c.x - float(lo.x)
		var best: float = minf(minf(d_s, d_n), minf(d_e, d_w))
		if best == d_n:
			aft = Vector2i(0, -1)
		elif best == d_e:
			aft = Vector2i(1, 0)
		elif best == d_w:
			aft = Vector2i(-1, 0)
	return {"all": all_occ, "room_at": room_at, "hull": hull, "lo": lo, "hi": hi, "aft": aft, "drive_c": drive_c, "bridge_c": bridge_c}


# ---------------------------------------------------------------- hull ----

## Longest run (first, last along-cell) of hull cells that sit on the outermost flank row/column
## of one side (`side` -1 = low across-axis, +1 = high). Used to hang pods on the straight part.
static func _flank_run(hull: Dictionary, along_x: bool, side: int) -> Vector2i:
	var extreme: int = 100000 if side < 0 else -100000
	for c: Variant in hull.keys():
		var cell: Vector2i = c
		var a: int = cell.y if along_x else cell.x
		extreme = mini(extreme, a) if side < 0 else maxi(extreme, a)
	var alongs: Array[int] = []
	for c2: Variant in hull.keys():
		var cell2: Vector2i = c2
		if (cell2.y if along_x else cell2.x) == extreme:
			alongs.append(cell2.x if along_x else cell2.y)
	alongs.sort()
	var best: Vector2i = Vector2i(alongs[0], alongs[0]) if not alongs.is_empty() else Vector2i.ZERO
	var start: int = 0
	for i: int in range(1, alongs.size() + 1):
		if i == alongs.size() or alongs[i] != alongs[i - 1] + 1:
			if alongs[i - 1] - alongs[start] > best.y - best.x:
				best = Vector2i(alongs[start], alongs[i - 1])
			start = i
	return best


static func _paint_hull(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i, is_enemy: bool, radiators: bool = false) -> void:
	var prof: Dictionary = PROFILES.get(str(plan.get("id", "")), {"engines": 1, "prow": "blunt", "wings": false, "pods": false, "livery": Color8(150, 150, 150)})
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(p.w * p.h)
	var ext: Dictionary = exterior_of(plan)
	var has_ext: bool = not ext.is_empty()
	var lo: Vector2i = ctx["lo"]
	var hi: Vector2i = ctx["hi"]
	var aft: Vector2i = ctx["aft"]
	var bb0: Vector2i = Vector2i(o.x + (lo.x - 1) * tile, o.y + (lo.y - 1) * tile)
	var bb1: Vector2i = Vector2i(o.x + (hi.x + 2) * tile, o.y + (hi.y + 2) * tile)  # exclusive
	var along_x: bool = aft.y != 0
	var fwd: Vector2i = -aft
	var bell_len: int = maxi(6, tile * 3 / 4)
	var bell_w: int = maxi(8, tile)
	var bells: Array[Rect2i] = []
	if has_ext:
		# A-12: the silhouette comes from data (outline polygon + external modules).
		_ext_mask(p, mask, ext, tile, o, radiators)
	else:
		bells = _legacy_silhouette(p, mask, prof, ctx, tile, o)
	# 3) Drop shadow (key light top-left -> shadow bottom-right).
	var sh: int = maxi(3, tile / 5)
	for y: int in p.h:
		for x: int in p.w:
			if mask[y * p.w + x] != 0:
				continue
			var sx: int = x - sh
			var sy: int = y - sh
			if sx >= 0 and sy >= 0 and mask[sy * p.w + sx] != 0:
				p.put(x, y, SPACE_SHADOW)
	# 4) Plating. Player: cool navy steel. Enemy: darker, warmer, rust-stained.
	# Large plates (2x1 cells, staggered), soft seams, tonal panel groups, greebles, grime streaks.
	var base: Color = Color8(78, 88, 100) if not is_enemy else Color8(76, 72, 66)
	var plate_w: int = maxi(12, tile * 2)
	var plate_h: int = maxi(8, tile)
	var tints: Array[Dictionary] = _ext_tints(ext, tile, o) if has_ext else ([] as Array[Dictionary])
	var ext_livery: Color = Color.html(str(ext.get("livery", "#969696"))) if has_ext else Color8(150, 150, 150)
	if has_ext:
		_soft_plating(p, mask, tile, o, is_enemy, tints, ext_livery)
	for y3: int in p.h:
		for x3: int in p.w:
			var m: int = mask[y3 * p.w + x3]
			if m == 0 or has_ext:
				continue
			var lx3: int = x3 - o.x
			var ly3: int = y3 - o.y
			var row: int = int(floor(float(ly3) / float(plate_h)))
			var stagger: int = (plate_w / 2) if (row & 1) == 1 else 0
			var col: int = int(floor(float(lx3 + stagger) / float(plate_w)))
			var px: int = posmod(lx3 + stagger, plate_w)
			var py: int = posmod(ly3, plate_h)
			var hsh: int = _hash(col, row, 7 if is_enemy else 3)
			var group: int = _hash(col / 3, row / 2, 17)
			var shade: float = 0.86 + float(group % 9) / 60.0 + float(hsh % 7) / 100.0
			var c3: Color = base * shade
			c3.a = 1.0
			if m == 3:
				c3 = Color8(46, 50, 56)
			elif px == 0 or py == 0:
				c3 = c3.darkened(0.26)  # seam
			elif px == 1 or py == 1:
				c3 = c3.lightened(0.07)  # bevel lit from top-left
			else:
				var g: int = hsh % 11
				var gx: int = px - plate_w / 4
				var gy: int = py - plate_h / 4
				if g == 0 and gx >= 0 and gx < plate_w / 2 and gy >= 0 and gy < plate_h / 2 and (gy % 2) == 0:
					c3 = c3.darkened(0.42)  # vent grille
				elif g == 1 and gx >= 0 and gx < maxi(4, plate_w / 4) and gy >= 0 and gy < maxi(3, plate_h / 3):
					c3 = c3.darkened(0.22) if (gx == 0 or gy == 0) else c3.lightened(0.05)  # access hatch
				elif g == 2 and py == plate_h / 2:
					c3 = c3.lightened(0.16)  # conduit run
				elif g == 2 and py == plate_h / 2 + 1:
					c3 = c3.darkened(0.3)
				elif (px == 3 or px == plate_w - 3) and (py == 3 or py == plate_h - 3):
					c3 = c3.lightened(0.18)  # rivet
			# Grime streaks running aft, and specks (enemy dirtier).
			var streak_key: int = (x3 - o.x) if along_x else (y3 - o.y)
			if _hash(streak_key, 0, 23) % 9 == 0 and _hash(x3, y3, 29) % 3 != 0:
				c3 = c3.darkened(0.12)
			var speck: int = _hash(x3, y3, 11) % (45 if is_enemy else 120)
			if speck == 0:
				c3 = c3.darkened(0.25) if not is_enemy else Color8(96, 60, 44)
			if has_ext:
				c3 = _ext_tint(tints, ext_livery, c3, x3, y3, o, tile, is_enemy, px, py)
			p.put(x3, y3, c3)
	# 5) Livery band along the forward hull row, two px.
	var livery: Color = prof.get("livery", Color8(150, 150, 150))
	for x4: int in (0 if has_ext else p.w):
		for y4: int in p.h:
			if mask[y4 * p.w + x4] == 0:
				continue
			var ly4: int = y4 - o.y
			var lx4: int = x4 - o.x
			var band: bool
			if along_x:
				var edge_y: int = (lo.y - 1) * tile + tile / 2 if fwd.y < 0 else (hi.y + 1) * tile + tile / 2
				band = absi(ly4 - edge_y) <= 1
			else:
				var edge_x: int = (lo.x - 1) * tile + tile / 2 if fwd.x < 0 else (hi.x + 1) * tile + tile / 2
				band = absi(lx4 - edge_x) <= 1
			if band and mask[y4 * p.w + x4] == 1:
				var cc: Color = p.get_px(x4, y4)
				p.put(x4, y4, cc.lerp(livery, 0.75))
	# 6) Engine bells: lit lip, dark throat, hot dithered core (emissive).
	var hot: Color = Color8(150, 220, 255) if not is_enemy else Color8(255, 196, 120)
	for r2: Rect2i in bells:
		var cx: float = float(r2.position.x) + float(r2.size.x) * 0.5
		var cy: float = float(r2.position.y) + float(r2.size.y) * 0.5
		var grow: int = bell_len / 3 + 2
		for y5: int in range(r2.position.y - grow, r2.end.y + grow):
			for x5: int in range(r2.position.x - grow, r2.end.x + grow):
				if _mget(p, mask, x5, y5) != 3:
					continue
				var t2: float
				var half: float
				var d: float
				if along_x:
					t2 = float(y5 - r2.position.y) / float(r2.size.y) if aft.y > 0 else float(r2.end.y - 1 - y5) / float(r2.size.y)
					half = float(bell_w) * 0.5 + maxf(0.0, t2 * float(r2.size.y)) / 3.0
					d = absf(float(x5) + 0.5 - cx) / half
				else:
					t2 = float(x5 - r2.position.x) / float(r2.size.x) if aft.x > 0 else float(r2.end.x - 1 - x5) / float(r2.size.x)
					half = float(bell_w) * 0.5 + maxf(0.0, t2 * float(r2.size.x)) / 3.0
					d = absf(float(y5) + 0.5 - cy) / half
				var col5: Color
				if d > 0.86:
					col5 = Color8(132, 140, 150) if (x5 + y5) % 5 != 0 else Color8(96, 104, 112)
				elif d > 0.68:
					col5 = Color8(54, 60, 68)
				else:
					var heat: float = clampf((1.0 - d / 0.68) * (0.35 + 0.8 * t2), 0.0, 1.0)
					col5 = Color8(16, 20, 30).lerp(hot, heat * 0.5)
					if _dither(x5, y5, heat) > 0.0:
						col5 = col5.lerp(Color(1, 1, 1), 0.25).lerp(hot, 0.6)
				p.put(x5, y5, col5)
	if has_ext:
		_ext_paint(p, mask, ext, tile, o, is_enemy, radiators)
	# 7) Rim: lit top/left, dark bottom/right; ink outline so it reads on space.
	for y6: int in p.h:
		for x6: int in p.w:
			var m6: int = mask[y6 * p.w + x6]
			if m6 == 0:
				var touch: bool = _mget(p, mask, x6 + 1, y6) != 0 or _mget(p, mask, x6 - 1, y6) != 0 or _mget(p, mask, x6, y6 + 1) != 0 or _mget(p, mask, x6, y6 - 1) != 0
				if touch:
					p.put(x6, y6, OUTLINE)
				continue
			if has_ext:
				continue  # soft plating and modules carry their own rim / volume shading
			var up: bool = _mget(p, mask, x6, y6 - 1) == 0
			var left: bool = _mget(p, mask, x6 - 1, y6) == 0
			var down: bool = _mget(p, mask, x6, y6 + 1) == 0
			var right: bool = _mget(p, mask, x6 + 1, y6) == 0
			var c6: Color = p.get_px(x6, y6)
			if up or left:
				p.put(x6, y6, c6.lightened(0.42))
			elif down or right:
				p.put(x6, y6, c6.darkened(0.5))
	# 8) Nav lights on the outermost hull pixels of the middle row/column
	# (port red / starboard green; enemies show amber).
	var midv: int = (bb0.y + bb1.y) / 2 if along_x else (bb0.x + bb1.x) / 2
	for side3: int in [-1, 1]:
		var lc: Color = (Color8(232, 60, 48) if side3 < 0 else Color8(96, 230, 120)) if not is_enemy else Color8(255, 190, 60)
		var hit: Vector2i = Vector2i(-1, -1)
		var n: int = p.w if along_x else p.h
		for i: int in n:
			var j: int = i if side3 < 0 else n - 1 - i
			var q: Vector2i = Vector2i(j, midv) if along_x else Vector2i(midv, j)
			var mq: int = _mget(p, mask, q.x, q.y)
			if mq != 0 and (not has_ext or mq <= 2):
				hit = q
				break
		if hit.x < 0:
			continue
		var inward: Vector2i = (Vector2i(-side3, 0) if along_x else Vector2i(0, -side3)) * 3
		var lp: Vector2i = hit + inward
		p.put(lp.x, lp.y, lc.lightened(0.3))
		p.put(lp.x + 1, lp.y, lc)
		p.put(lp.x, lp.y + 1, lc.darkened(0.3))
		p.put(lp.x + 1, lp.y + 1, lc.darkened(0.45))


## Pre-A-12 silhouette built from room cells (used when a ship has no `exterior`).
## Marks 1 = hull, 2 = extras, 3 = engine bells; returns the bell rects.
static func _legacy_silhouette(p: _Canvas, mask: PackedByteArray, prof: Dictionary, ctx: Dictionary, tile: int, o: Vector2i) -> Array[Rect2i]:
	var hull: Dictionary = ctx["hull"]
	var chamfer: int = maxi(3, tile * 5 / 12)
	# 1) Hull cells with chamfered convex corners.
	for c: Variant in hull.keys():
		var cell: Vector2i = c
		var nn: bool = hull.has(cell + Vector2i(0, -1))
		var ss: bool = hull.has(cell + Vector2i(0, 1))
		var ww: bool = hull.has(cell + Vector2i(-1, 0))
		var ee: bool = hull.has(cell + Vector2i(1, 0))
		var px0: int = o.x + cell.x * tile
		var py0: int = o.y + cell.y * tile
		for ly: int in tile:
			for lx: int in tile:
				if not nn and not ww and lx + ly < chamfer:
					continue
				if not nn and not ee and (tile - 1 - lx) + ly < chamfer:
					continue
				if not ss and not ww and lx + (tile - 1 - ly) < chamfer:
					continue
				if not ss and not ee and (tile - 1 - lx) + (tile - 1 - ly) < chamfer:
					continue
				_mset(p, mask, px0 + lx, py0 + ly, 1)
	# 2) Ship-specific silhouette pieces (marked 2 = hull, 3 = engine bell).
	var lo: Vector2i = ctx["lo"]
	var hi: Vector2i = ctx["hi"]
	var aft: Vector2i = ctx["aft"]
	var bb0: Vector2i = Vector2i(o.x + (lo.x - 1) * tile, o.y + (lo.y - 1) * tile)
	var bb1: Vector2i = Vector2i(o.x + (hi.x + 2) * tile, o.y + (hi.y + 2) * tile)  # exclusive
	var along_x: bool = aft.y != 0
	var drive_c: Vector2 = ctx["drive_c"]
	var engines: int = int(prof.get("engines", 1))
	var bell_len: int = maxi(6, tile * 3 / 4)
	var bell_w: int = maxi(8, tile)
	var bells: Array[Rect2i] = []
	if drive_c.x >= 0.0:
		var centre: float = (drive_c.x if along_x else drive_c.y) * float(tile) + float(o.x if along_x else o.y)
		var gap: int = bell_w + maxi(2, tile / 4)
		for i: int in engines:
			var off: float = (float(i) - float(engines - 1) * 0.5) * float(gap)
			var c0: int = int(centre + off) - bell_w / 2
			var r: Rect2i
			if aft == Vector2i(0, 1):
				r = Rect2i(c0, bb1.y - 2, bell_w, bell_len + 2)
			elif aft == Vector2i(0, -1):
				r = Rect2i(c0, bb0.y - bell_len, bell_w, bell_len + 2)
			elif aft == Vector2i(1, 0):
				r = Rect2i(bb1.x - 2, c0, bell_len + 2, bell_w)
			else:
				r = Rect2i(bb0.x - bell_len, c0, bell_len + 2, bell_w)
			bells.append(r)
			# Flared bell: widens 1px every 3px away from the hull.
			for tt: int in bell_len + 2:
				var flare: int = tt / 3
				for s: int in range(-flare, bell_w + flare):
					var bx: int = c0 + s
					var by: int = bb1.y - 2 + tt
					if not along_x:
						by = c0 + s
						bx = (bb1.x - 2 + tt) if aft.x > 0 else (bb0.x + 1 - tt)
					elif aft.y < 0:
						by = bb0.y + 1 - tt
					if tt >= 2 or _mget(p, mask, bx, by) == 0:
						_mset(p, mask, bx, by, 3)
	# Prow on the side opposite the drive.
	var fwd: Vector2i = -aft
	var span0: int = bb0.x if along_x else bb0.y
	var span1: int = bb1.x if along_x else bb1.y
	var span: int = span1 - span0
	var prow_len: int = tile if str(prof.get("prow", "blunt")) == "wedge" else maxi(4, tile / 2)
	for t: int in prow_len:
		var inset: int = span / 5 + (t * span / (3 * prow_len) if str(prof.get("prow", "")) == "wedge" else t * 2)
		for s: int in range(span0 + inset, span1 - inset):
			var x: int
			var y: int
			if along_x:
				x = s
				y = (bb0.y - 1 - t) if fwd.y < 0 else (bb1.y + t)
			else:
				y = s
				x = (bb0.x - 1 - t) if fwd.x < 0 else (bb1.x + t)
			_mset(p, mask, x, y, 2)
	# Wings (sparrow): swept fins at the aft corners. Pods (smuggler): side cargo nacelles.
	# Wings / pods work on either axis: `a` = across the ship, `l` = along it.
	var ax_lo: int = bb0.x if along_x else bb0.y
	var ax_hi: int = bb1.x if along_x else bb1.y
	var len_lo: int = bb0.y if along_x else bb0.x
	var len_hi: int = bb1.y if along_x else bb1.x
	var dirn: int = aft.y if along_x else aft.x
	var stern: int = (len_hi - 1) if dirn > 0 else len_lo
	if bool(prof.get("wings", false)):
		var fl: int = maxi(5, tile * 4 / 5)
		var fw: int = maxi(6, tile)
		for side: int in [-1, 1]:
			var ex: int = (ax_lo + tile / 2) if side < 0 else (ax_hi - 1 - tile / 2)
			for tt2: int in fl:
				var wid: int = fw - tt2 * fw / fl
				for k: int in wid:
					var fa: int = ex - side * k + side * (tt2 / 2)
					var fl2: int = stern + dirn * tt2
					_mset(p, mask, fa if along_x else fl2, fl2 if along_x else fa, 2)
	if bool(prof.get("pods", false)):
		var pw: int = maxi(6, tile * 2 / 3)
		var ph_full: int = tile * 3 if (len_hi - len_lo) > tile * 8 else tile * 2
		for side2: int in [-1, 1]:
			# A pod hangs off the longest straight stretch of the hull flank, so it never floats
			# in front of a notch in a stepped hull.
			# (`along_x` here means the across axis is x, so the length axis is x when it is false.)
			var run: Vector2i = _flank_run(hull, not along_x, side2)
			var run_px0: int = (o.y if along_x else o.x) + run.x * tile
			var run_px1: int = (o.y if along_x else o.x) + (run.y + 1) * tile
			var ph: int = mini(ph_full, run_px1 - run_px0)
			var mid: int = (run_px0 + run_px1) / 2
			var a0: int = (ax_lo - pw) if side2 < 0 else ax_hi
			for ll: int in range(mid - ph / 2, mid - ph / 2 + ph):
				for aa: int in range(a0, a0 + pw):
					var near_end: bool = ll - (mid - ph / 2) < 2 or (mid - ph / 2 + ph) - ll <= 2
					var outer: bool = (side2 < 0 and aa - a0 < 2) or (side2 > 0 and a0 + pw - aa <= 2)
					if not (near_end and outer):
						_mset(p, mask, aa if along_x else ll, ll if along_x else aa, 2)
	return bells


# ------------------------------------------------------------ exterior ----
# A-12: a ship can carry an `exterior` block (see docs/data_schema.md): an outline polygon
# and external modules, all in cell units in plan coordinates. The outline replaces the
# room-cell hull, so the silhouette no longer depends on the room rectangles.
# Mask codes: 1 hull, 3 engine bell, 4 cargo pod, 5 nacelle, 6 truss/strut, 7 turret,
# 8 radiator panel, 9 antenna/crate.

const EXT_KINDS: PackedStringArray = ["nacelle", "truss", "engine", "turret", "radiator", "pod", "armor", "patch", "antenna", "crate", "livery"]
const M_BELL: int = 3
const M_POD: int = 4
const M_NACELLE: int = 5
const M_TRUSS: int = 6
const M_GUN: int = 7
const M_RAD: int = 8
const M_GEAR: int = 9
const POD_PAINT: Array[Color] = [Color8(150, 74, 44), Color8(58, 104, 112), Color8(176, 138, 58), Color8(92, 96, 100), Color8(74, 90, 62)]


## The ship's `exterior` block, or {} when it has none (old room-cell hull).
static func exterior_of(plan: Dictionary) -> Dictionary:
	var e: Variant = plan.get("exterior", null)
	if typeof(e) != TYPE_DICTIONARY:
		return {}
	var ed: Dictionary = e
	var ol: Variant = ed.get("outline", null)
	if typeof(ol) != TYPE_ARRAY or (ol as Array).size() < 3:
		return {}
	return ed


## Painted extent in cells. Radiators count at full deployment so the zoom never jumps.
static func exterior_bounds(plan: Dictionary) -> Rect2:
	var ext: Dictionary = exterior_of(plan)
	if ext.is_empty():
		return Rect2()
	var r: Rect2 = Rect2()
	var first: bool = true
	for pv: Variant in ext["outline"]:
		var pt: Vector2 = _ext_point(pv)
		r = Rect2(pt, Vector2.ZERO) if first else r.expand(pt)
		first = false
	for mv: Variant in ext.get("modules", []):
		# Armour / patch / livery only tint hull plating; they never add silhouette.
		if typeof(mv) == TYPE_DICTIONARY and not ["armor", "patch", "livery"].has(str((mv as Dictionary).get("kind", ""))):
			r = r.merge(_module_rect(mv, true))
	return r


static func _ext_point(pv: Variant) -> Vector2:
	var a: Array = pv
	return Vector2(float(a[0]), float(a[1]))


static func _f(m: Dictionary, k: String, d: float = 0.0) -> float:
	return float(m.get(k, d))


static func _dir_vec(d: String) -> Vector2:
	match d:
		"n":
			return Vector2(0, -1)
		"s":
			return Vector2(0, 1)
		"w":
			return Vector2(-1, 0)
	return Vector2(1, 0)


## Module extent in cells.
static func _module_rect(m: Dictionary, deployed: bool) -> Rect2:
	var kind: String = str(m.get("kind", ""))
	var x: float = _f(m, "x")
	var y: float = _f(m, "y")
	if kind == "turret":
		var rr: float = _f(m, "r", 0.5)
		var tip: Vector2 = Vector2(x, y) + _dir_vec(str(m.get("dir", "e"))) * _f(m, "len", 1.0)
		return Rect2(x - rr, y - rr, rr * 2.0, rr * 2.0).expand(tip)
	if kind == "antenna":
		return Rect2(x, y, 0, 0).expand(Vector2(_f(m, "x2", x), _f(m, "y2", y)))
	var r: Rect2 = Rect2(x, y, _f(m, "w"), _f(m, "h"))
	if kind == "radiator" and deployed:
		var reach: float = _f(m, "reach", 1.0)
		match str(m.get("dir", "n")):
			"n":
				r = Rect2(r.position.x, r.position.y - reach, r.size.x, r.size.y + reach)
			"s":
				r = Rect2(r.position.x, r.position.y, r.size.x, r.size.y + reach)
			"w":
				r = Rect2(r.position.x - reach, r.position.y, r.size.x + reach, r.size.y)
			_:
				r = Rect2(r.position.x, r.position.y, r.size.x + reach, r.size.y)
	return r


static func _cell_rect_px(r: Rect2, tile: int, o: Vector2i) -> Rect2i:
	var a: Vector2i = o + Vector2i(roundi(r.position.x * tile), roundi(r.position.y * tile))
	var b: Vector2i = o + Vector2i(roundi(r.end.x * tile), roundi(r.end.y * tile))
	return Rect2i(a, b - a)


static func _modules(ext: Dictionary, kinds: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mv: Variant in ext.get("modules", []):
		if typeof(mv) == TYPE_DICTIONARY and kinds.has(str((mv as Dictionary).get("kind", ""))):
			out.append(mv)
	return out


## Scanline fill of a pixel-space polygon.
static func _fill_poly(p: _Canvas, mask: PackedByteArray, poly: PackedVector2Array, code: int) -> void:
	var n: int = poly.size()
	var y0: float = INF
	var y1: float = -INF
	for v: Vector2 in poly:
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	for y: int in range(maxi(0, floori(y0)), mini(p.h, ceili(y1) + 1)):
		var yc: float = float(y) + 0.5
		var xs: Array[float] = []
		for i: int in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			if (a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc):
				xs.append(a.x + (yc - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k: int in range(0, xs.size() - 1, 2):
			for x: int in range(ceili(xs[k] - 0.5), ceili(xs[k + 1] - 0.5)):
				_mset(p, mask, x, y, code)


## Rect with its four corners clipped (reads as a rounded hull piece).
static func _fill_rounded(p: _Canvas, mask: PackedByteArray, r: Rect2i, cut: int, code: int) -> void:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var dx: int = mini(x - r.position.x, r.end.x - 1 - x)
			var dy: int = mini(y - r.position.y, r.end.y - 1 - y)
			if dx + dy < cut:
				continue
			_mset(p, mask, x, y, code)


static func _turret_geom(m: Dictionary, tile: int, o: Vector2i) -> Dictionary:
	var c: Vector2 = Vector2(o) + Vector2(_f(m, "x"), _f(m, "y")) * float(tile)
	return {
		"c": c,
		"r": maxf(2.5, _f(m, "r", 0.5) * float(tile)),
		"dir": _dir_vec(str(m.get("dir", "e"))),
		"len": _f(m, "len", 1.0) * float(tile),
		"n": maxi(1, int(m.get("barrels", 1))),
		"bt": maxi(2, int(float(tile) * 0.14)),
	}


static func _ext_mask(p: _Canvas, mask: PackedByteArray, ext: Dictionary, tile: int, o: Vector2i, radiators: bool) -> void:
	var poly: PackedVector2Array = PackedVector2Array()
	for pv: Variant in ext["outline"]:
		poly.append(Vector2(o) + _ext_point(pv) * float(tile))
	_fill_poly(p, mask, poly, 1)
	# Trusses: two rails and a zig-zag web, so space shows through.
	for m: Dictionary in _modules(ext, ["truss"]):
		var r: Rect2i = _cell_rect_px(_module_rect(m, false), tile, o)
		var horiz: bool = r.size.x >= r.size.y
		var ln: int = r.size.x if horiz else r.size.y
		var ac: int = maxi(2, r.size.y if horiz else r.size.x)
		var rail: int = maxi(1, tile / 12)
		for l: int in ln:
			var zig: int = absi(posmod(l, ac * 2) - ac)
			for a: int in ac:
				var on: bool = a < rail or a >= ac - rail or absi(a - zig) <= rail / 2 or absi(a - (ac - 1 - zig)) <= rail / 2
				if on:
					_mset(p, mask, r.position.x + (l if horiz else a), r.position.y + (a if horiz else l), M_TRUSS)
	# Radiator panels: a thin folded stack against the hull, or the full fin when deployed.
	for m2: Dictionary in _modules(ext, ["radiator"]):
		var r2: Rect2i = _cell_rect_px(_module_rect(m2, radiators), tile, o)
		for y2: int in range(r2.position.y, r2.end.y):
			for x2: int in range(r2.position.x, r2.end.x):
				_mset(p, mask, x2, y2, M_RAD)
	# Nacelles and cargo pods (pods hang on struts reaching back to the hull).
	for m3: Dictionary in _modules(ext, ["nacelle", "pod"]):
		var r3: Rect2i = _cell_rect_px(_module_rect(m3, false), tile, o)
		var is_pod: bool = str(m3["kind"]) == "pod"
		_fill_rounded(p, mask, r3, maxi(2, mini(r3.size.x, r3.size.y) / 4), M_POD if is_pod else M_NACELLE)
		if is_pod:
			_pod_struts(p, mask, r3, tile, int(m3.get("struts", 2)))
	# Engine bells.
	for m4: Dictionary in _modules(ext, ["engine"]):
		var r4: Rect2i = _cell_rect_px(_module_rect(m4, false), tile, o)
		var d4: Vector2 = _dir_vec(str(m4.get("dir", "w")))
		for y4: int in range(r4.position.y, r4.end.y):
			for x4: int in range(r4.position.x, r4.end.x):
				if _bell_at(r4, d4, x4, y4).x >= 0.0:
					_mset(p, mask, x4, y4, M_BELL)
	# Turrets: barrels, then the mount disc over them.
	for m5: Dictionary in _modules(ext, ["turret"]):
		var g: Dictionary = _turret_geom(m5, tile, o)
		var rr: Rect2i = _cell_rect_px(_module_rect(m5, false), tile, o).grow(3)
		for y5: int in range(rr.position.y, rr.end.y):
			for x5: int in range(rr.position.x, rr.end.x):
				if _turret_part(g, x5, y5) != 0:
					_mset(p, mask, x5, y5, M_GUN)
	# Antennas and strapped-on crates.
	for m6: Dictionary in _modules(ext, ["antenna", "crate"]):
		if str(m6["kind"]) == "crate":
			var r6: Rect2i = _cell_rect_px(_module_rect(m6, false), tile, o)
			for y6: int in range(r6.position.y, r6.end.y):
				for x6: int in range(r6.position.x, r6.end.x):
					_mset(p, mask, x6, y6, M_GEAR)
		else:
			var a6: Vector2 = Vector2(o) + Vector2(_f(m6, "x"), _f(m6, "y")) * float(tile)
			var b6: Vector2 = Vector2(o) + Vector2(_f(m6, "x2"), _f(m6, "y2")) * float(tile)
			var steps: int = maxi(1, int(a6.distance_to(b6)) * 2)
			for i6: int in steps + 1:
				var q: Vector2 = a6.lerp(b6, float(i6) / float(steps))
				_mset(p, mask, int(q.x), int(q.y), M_GEAR)
			for t6: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				_mset(p, mask, int(b6.x) + t6.x, int(b6.y) + t6.y, M_GEAR)


## Bell geometry: returns (t along the bell 0 at the hull..1 at the mouth, |across|/half) or (-1, -1).
static func _bell_at(r: Rect2i, d: Vector2, x: int, y: int) -> Vector2:
	var horiz: bool = d.x != 0.0
	var ln: float = float(r.size.x if horiz else r.size.y)
	var w: float = float(r.size.y if horiz else r.size.x)
	var along: float
	if horiz:
		along = (float(x) + 0.5 - float(r.position.x)) if d.x > 0.0 else (float(r.end.x) - float(x) - 0.5)
	else:
		along = (float(y) + 0.5 - float(r.position.y)) if d.y > 0.0 else (float(r.end.y) - float(y) - 0.5)
	var t: float = clampf(along / ln, 0.0, 1.0)
	var half: float = w * 0.5 * (0.6 + 0.4 * t)
	var c: float = (float(r.position.y) + w * 0.5) if horiz else (float(r.position.x) + w * 0.5)
	var dd: float = absf((float(y) + 0.5 if horiz else float(x) + 0.5) - c) / half
	return Vector2(t, dd) if dd <= 1.0 else Vector2(-1, -1)


## 0 = none, 1 = mount disc, 2 = barrel, 3 = muzzle brake.
static func _turret_part(g: Dictionary, x: int, y: int) -> int:
	var c: Vector2 = g["c"]
	var q: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5) - c
	if q.length() <= float(g["r"]):
		return 1
	var d: Vector2 = g["dir"]
	var along: float = q.dot(d)
	var across: float = q.dot(Vector2(-d.y, d.x))
	var ln: float = g["len"]
	if along < 0.0 or along > ln:
		return 0
	var n: int = g["n"]
	var bt: int = g["bt"]
	var brake: bool = along > ln - float(maxi(2, bt + 1))
	for b: int in n:
		var off: float = (float(b) - float(n - 1) * 0.5) * float(bt + 1)
		var half: float = float(bt) * 0.5 + (0.75 if brake else 0.0)
		if absf(across - off) <= half:
			return 3 if brake else 2
	return 0


## Struts from a pod back to the hull, across the pod's short axis.
static func _pod_struts(p: _Canvas, mask: PackedByteArray, r: Rect2i, tile: int, count: int) -> void:
	var horiz: bool = r.size.x >= r.size.y
	var mid: Vector2i = r.get_center()
	var reach: int = tile * 3
	var side: int = 0
	for k: int in reach:
		if horiz:
			if _mget(p, mask, mid.x, r.end.y + k) == 1:
				side = 1
				break
			if _mget(p, mask, mid.x, r.position.y - 1 - k) == 1:
				side = -1
				break
		else:
			if _mget(p, mask, r.end.x + k, mid.y) == 1:
				side = 1
				break
			if _mget(p, mask, r.position.x - 1 - k, mid.y) == 1:
				side = -1
				break
	if side == 0:
		return
	var ln: int = r.size.x if horiz else r.size.y
	var sw: int = maxi(2, tile / 6)
	var n: int = maxi(1, count)
	for i: int in n:
		var at: int = (r.position.x if horiz else r.position.y) + ln * (2 * i + 1) / (2 * n)
		for s: int in range(at - sw / 2, at - sw / 2 + sw):
			for k2: int in reach:
				var x: int
				var y: int
				if horiz:
					x = s
					y = (r.end.y + k2) if side > 0 else (r.position.y - 1 - k2)
				else:
					y = s
					x = (r.end.x + k2) if side > 0 else (r.position.x - 1 - k2)
				var mm: int = _mget(p, mask, x, y)
				if mm != 0:
					break
				_mset(p, mask, x, y, M_TRUSS)


## Cylindrical light falloff across a round body (t: 0 = lit edge, 1 = shadow edge).
static func _vol(t: float) -> float:
	var hl: float = exp(-pow((t - 0.28) / 0.16, 2.0)) * 0.42
	return lerpf(1.08, 0.5, t) + hl


## Hull plating tint zones (armour, patches, livery) as pixel rects.
static func _ext_tints(ext: Dictionary, tile: int, o: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in _modules(ext, ["armor", "patch", "livery"]):
		out.append({"r": _cell_rect_px(_module_rect(m, false), tile, o), "kind": str(m["kind"]), "tone": str(m.get("tone", m.get("style", "")))})
	return out


static func _ext_tint(tints: Array[Dictionary], livery: Color, c: Color, x: int, y: int, o: Vector2i, tile: int, is_enemy: bool, _px: int, _py: int) -> Color:
	var out: Color = c
	for t: Dictionary in tints:
		var r: Rect2i = t["r"]
		if not r.has_point(Vector2i(x, y)):
			continue
		var lx: int = x - o.x
		var ly: int = y - o.y
		match str(t["kind"]):
			"armor":
				# Heavy slab armour: darker, thick plates on a slanted seam.
				out = out.darkened(0.1)
				var sl: int = posmod(lx * 2 + ly, maxi(8, tile))
				if sl == 0:
					out = out.darkened(0.16)
				elif sl == 1:
					out = out.lightened(0.06)
			"patch":
				var tone: Color = Color8(112, 66, 44)
				match str(t["tone"]):
					"primer":
						tone = Color8(84, 96, 74)
					"bare":
						tone = Color8(132, 136, 140)
					"navy":
						tone = Color8(60, 74, 96)
				out = tone * (0.9 + float(_hash(x / 3, y / 3, 41) % 9) / 60.0)
				out.a = 1.0
				var edge: bool = x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
				if edge:
					out = out.darkened(0.35)
				elif (x - r.position.x) % 4 == 2 and (y == r.position.y + 1 or y == r.end.y - 2):
					out = out.lightened(0.25)  # rivets
			"livery":
				if str(t["tone"]) == "hazard":
					var band: int = posmod(lx + ly, maxi(4, tile / 3) * 2)
					out = Color8(212, 168, 42) if band < maxi(4, tile / 3) else Color8(30, 28, 26)
					out = out.darkened(0.12) if is_enemy else out
				else:
					out = out.lerp(livery, 0.8)
	return out


static func _ext_paint(p: _Canvas, mask: PackedByteArray, ext: Dictionary, tile: int, o: Vector2i, is_enemy: bool, radiators: bool) -> void:
	var steel: Color = Color8(84, 94, 106) if not is_enemy else Color8(80, 74, 66)
	var livery: Color = Color.html(str(ext.get("livery", "#969696")))
	var hot: Color = Color8(150, 220, 255) if not is_enemy else Color8(255, 196, 120)
	# Trusses / struts: dark lattice, lit on top.
	for y: int in p.h:
		for x: int in p.w:
			var m: int = mask[y * p.w + x]
			if m == M_TRUSS:
				var lit: bool = _mget(p, mask, x, y - 1) == 0 or _mget(p, mask, x - 1, y) == 0
				p.put(x, y, Color8(86, 92, 100) if lit else Color8(44, 48, 54))
			elif m == M_GEAR:
				p.put(x, y, Color8(150, 156, 162))
	# Radiators.
	for ri: int in _modules(ext, ["radiator"]).size():
		var mr: Dictionary = _modules(ext, ["radiator"])[ri]
		var r: Rect2i = _cell_rect_px(_module_rect(mr, radiators), tile, o)
		var d: Vector2 = _dir_vec(str(mr.get("dir", "n")))
		var vert: bool = d.y != 0.0
		var reach_px: float = float(r.size.y if vert else r.size.x)
		for y2: int in range(r.position.y, r.end.y):
			for x2: int in range(r.position.x, r.end.x):
				if _mget(p, mask, x2, y2) != M_RAD:
					continue
				# out: 0 at the hull, 1 at the fin tip.
				var out: float
				if vert:
					out = (float(r.end.y - 1 - y2) if d.y < 0.0 else float(y2 - r.position.y)) / maxf(1.0, reach_px - 1.0)
				else:
					out = (float(r.end.x - 1 - x2) if d.x < 0.0 else float(x2 - r.position.x)) / maxf(1.0, reach_px - 1.0)
				var along: int = (x2 - r.position.x) if vert else (y2 - r.position.y)
				var span: int = r.size.x if vert else r.size.y
				var col: Color
				if not radiators:
					# Folded stack: alternating panel edges parallel to the hull.
					var k: int = (y2 if vert else x2) % 2
					col = Color8(104, 110, 118) if k == 0 else Color8(62, 66, 72)
					if along == 0 or along == span - 1:
						col = Color8(46, 50, 56)
				else:
					var frame: bool = along <= 0 or along >= span - 1 or out >= 0.97
					var rib: bool = along % 3 == 0
					if frame:
						col = Color8(118, 124, 132) if along <= 0 else Color8(52, 56, 62)
					elif rib:
						col = Color8(70, 52, 48)
					else:
						var heat: float = clampf(1.0 - out * 0.85, 0.0, 1.0)
						col = Color8(64, 44, 42).lerp(Color8(214, 84, 46), heat * 0.75)
						if _dither(x2, y2, heat * 0.6) > 0.0:
							col = col.lerp(Color8(255, 150, 80), 0.35)
				p.put(x2, y2, col)
	# Nacelles and pods: cylinders lit from the top-left.
	var pods: Array[Dictionary] = _modules(ext, ["nacelle", "pod"])
	for pi: int in pods.size():
		var mp: Dictionary = pods[pi]
		var is_pod: bool = str(mp["kind"]) == "pod"
		var code: int = M_POD if is_pod else M_NACELLE
		var r3: Rect2i = _cell_rect_px(_module_rect(mp, false), tile, o)
		var horiz: bool = r3.size.x >= r3.size.y
		var ln: int = r3.size.x if horiz else r3.size.y
		var ac: int = r3.size.y if horiz else r3.size.x
		var seg: int = maxi(6, int(float(tile) * 1.1))
		for y3: int in range(r3.position.y, r3.end.y):
			for x3: int in range(r3.position.x, r3.end.x):
				if _mget(p, mask, x3, y3) != code:
					continue
				var l: int = (x3 - r3.position.x) if horiz else (y3 - r3.position.y)
				var a: int = (y3 - r3.position.y) if horiz else (x3 - r3.position.x)
				var t: float = (float(a) + 0.5) / float(ac)
				var col: Color
				if is_pod:
					var idx: int = l / seg
					col = POD_PAINT[_hash(idx, pi, 53) % POD_PAINT.size()]
					if is_enemy:
						col = col.darkened(0.08)
					if l < 2 or l >= ln - 2:
						col = Color8(70, 72, 76)  # end frames
					elif l % seg == 0:
						col = Color8(22, 22, 26)  # container joint
					elif l % 2 == 0:
						col = col.darkened(0.06)  # corrugation (soft, FTL-1)
					if (idx + pi) % 2 == 0 and absf(t - 0.66) < 0.07 and l >= 2 and l < ln - 2 and l % seg != 0:
						col = Color8(220, 214, 196) if (idx % 3) != 1 else Color8(212, 168, 42)  # stencil stripe
				else:
					col = steel
					if l % tile == 0:
						col = col.darkened(0.3)
					elif l < 2:
						col = Color8(40, 44, 50)  # intake ring
					if absf(t - 0.5) < 0.09 and l > 2 and l < ln - 2:
						col = col.lerp(livery, 0.7)
				col = col * _vol(t)
				col.a = 1.0
				p.put(x3, y3, col)
	# Engine bells: lit lip, dark throat, hot dithered core.
	for m4: Dictionary in _modules(ext, ["engine"]):
		var r4: Rect2i = _cell_rect_px(_module_rect(m4, false), tile, o)
		var d4: Vector2 = _dir_vec(str(m4.get("dir", "w")))
		for y4: int in range(r4.position.y, r4.end.y):
			for x4: int in range(r4.position.x, r4.end.x):
				if _mget(p, mask, x4, y4) != M_BELL:
					continue
				var b: Vector2 = _bell_at(r4, d4, x4, y4)
				if b.x < 0.0:
					continue
				var col4: Color
				if b.y > 0.84:
					col4 = Color8(140, 148, 158) if b.y < 0.93 else Color8(70, 76, 84)
				elif b.x < 0.18:
					col4 = Color8(58, 64, 72) if (x4 + y4) % 2 == 0 else Color8(44, 48, 56)  # collar
				else:
					var heat: float = clampf((1.0 - b.y / 0.84) * (0.3 + 0.9 * b.x), 0.0, 1.0)
					col4 = Color8(16, 20, 30).lerp(hot, heat * 0.5)
					if _dither(x4, y4, heat) > 0.0:
						col4 = col4.lerp(Color(1, 1, 1), 0.25).lerp(hot, 0.6)
				p.put(x4, y4, col4)
	# Turrets.
	for m5: Dictionary in _modules(ext, ["turret"]):
		var g: Dictionary = _turret_geom(m5, tile, o)
		var c5: Vector2 = g["c"]
		var rad: float = g["r"]
		var acc: Color = ACCENT.get(str(m5.get("system", "railgun_mount")), Color8(240, 168, 48))
		var rr: Rect2i = _cell_rect_px(_module_rect(m5, false), tile, o).grow(3)
		for y5: int in range(rr.position.y, rr.end.y):
			for x5: int in range(rr.position.x, rr.end.x):
				if _mget(p, mask, x5, y5) != M_GUN:
					continue
				var part: int = _turret_part(g, x5, y5)
				var col5: Color
				if part == 1:
					var q: Vector2 = (Vector2(float(x5) + 0.5, float(y5) + 0.5) - c5) / rad
					var lt: float = clampf(0.5 + (q.x + q.y) * 0.35, 0.0, 1.0)
					col5 = Color8(110, 118, 128).lerp(Color8(40, 44, 50), lt)
					if q.length() > 0.78:
						col5 = Color8(34, 36, 42)
					elif q.length() < 0.3:
						col5 = acc.darkened(0.25)
				elif part == 3:
					col5 = Color8(30, 32, 36)
				else:
					var up: bool = _mget(p, mask, x5, y5 - 1) == 0 or _turret_part(g, x5, y5 - 1) == 0
					var dn: bool = _mget(p, mask, x5, y5 + 1) == 0 or _turret_part(g, x5, y5 + 1) == 0
					col5 = Color8(118, 124, 132) if up else (Color8(30, 32, 38) if dn else Color8(62, 66, 74))
				p.put(x5, y5, col5)
	# Crates and antennas.
	for m6: Dictionary in _modules(ext, ["crate", "antenna"]):
		if str(m6["kind"]) == "antenna":
			var b6: Vector2 = Vector2(o) + Vector2(_f(m6, "x2"), _f(m6, "y2")) * float(tile)
			p.put(int(b6.x), int(b6.y), Color8(232, 60, 48) if not is_enemy else Color8(255, 190, 60))
			continue
		var r6: Rect2i = _cell_rect_px(_module_rect(m6, false), tile, o)
		var base6: Color = POD_PAINT[_hash(r6.position.x, r6.position.y, 61) % POD_PAINT.size()].darkened(0.1)
		for y6: int in range(r6.position.y, r6.end.y):
			for x6: int in range(r6.position.x, r6.end.x):
				var col6: Color = base6
				if y6 == r6.position.y or x6 == r6.position.x:
					col6 = base6.lightened(0.3)
				elif y6 == r6.end.y - 1 or x6 == r6.end.x - 1:
					col6 = base6.darkened(0.45)
				elif (x6 - r6.position.x) == r6.size.x / 2:
					col6 = Color8(40, 40, 44)  # strap
				p.put(x6, y6, col6)


# ------------------------------------------------------- FTL-1 flat look ----
# FTL-1 (2026-11-21): ships with an `exterior` get the softer painted hull and flat rooms:
# light deck paint, dark bulkheads, amber door bars, a wall console and a stencilled system
# glyph on the floor. Glyphs, colours and frames are Burnfold's own (9x9 stencil set).

const FLOOR_P: Color = Color8(188, 192, 192)
const FLOOR_E: Color = Color8(178, 172, 162)
const WALL_INK: Color = Color8(38, 41, 48)
const DOOR_BAR: Color = Color8(226, 136, 48)
const DOOR_EDGE: Color = Color8(104, 56, 22)
const STENCIL_P: Color = Color8(100, 108, 118)
const STENCIL_E: Color = Color8(116, 100, 84)
## Burnfold system glyphs, 9x9, '#' = paint. Stencil look: open shapes, no fills.
const GLYPHS: Dictionary = {
	"bridge": ["....#....", "...###...", "..##.##..", ".##...##.", "##..#..##", "...###...", "..#####..", ".........", "#########"],
	"railgun_mount": ["#########", ".........", ".####....", ".######..", ".#######.", ".######..", ".####....", ".........", "#########"],
	"pdc": ["...#.#...", "...#.#...", "...#.#...", "..#####..", ".#######.", ".##...##.", ".#######.", "#########", "........."],
	"reactor": ["..#####..", ".#.....#.", "#..###..#", "#.#####.#", "#.##.##.#", "#.#####.#", "#..###..#", ".#.....#.", "..#####.."],
	"main_drive": ["#...#....", ".#...#...", "..#...#..", "...#...#.", "....#...#", "...#...#.", "..#...#..", ".#...#...", "#...#...."],
	"radiators": ["#.#.#.#.#", "#.#.#.#.#", "#########", "#.#.#.#.#", "#.#.#.#.#", "#########", "#.#.#.#.#", "#.#.#.#.#", "........."],
	"fold_drive": ["....#....", "...#.#...", "..#...#..", ".#..#..#.", "#..###..#", ".#..#..#.", "..#...#..", "...#.#...", "....#...."],
	"escape_pod": ["...###...", "..#...#..", ".#.....#.", ".#.###.#.", ".#.###.#.", ".#.....#.", ".#######.", "..#...#..", ".##...##."],
	"brig": ["#########", "#.#.#.#.#", "#.#.#.#.#", "#.#.#.#.#", "#.#.#.#.#", "#.#.#.#.#", "#.#.#.#.#", "#.#.#.#.#", "#########"],
	"life_support": ["...##....", "....##...", "#...##...", "##.###..#", ".#######.", "#..###.##", "...##...#", "...##....", "....##..."],
}


## Glyph scale for a cell size: 1 at 16-27px cells, 2 from 28px.
static func glyph_scale(tile: int) -> int:
	return maxi(1, tile / 14)


## Stamp a system glyph centred on `c` (stencil + 1px lit emboss below-right).
static func _stamp_glyph(p: _Canvas, sys: String, c: Vector2i, s: int, ink: Color, lit: Color) -> void:
	var rows: Variant = GLYPHS.get(sys, null)
	if rows == null:
		return
	var g: Array = rows
	var x0: int = c.x - (9 * s) / 2
	var y0: int = c.y - (9 * s) / 2
	for pass_i: int in 2:
		for j: int in 9:
			var row: String = g[j]
			for i: int in 9:
				if row[i] != "#":
					continue
				for dy: int in s:
					for dx: int in s:
						var x: int = x0 + i * s + dx
						var y: int = y0 + j * s + dy
						if pass_i == 0:
							p.put(x + 1, y + 1, lit)
						else:
							p.put(x, y, ink)


## Soft painted plating for exterior hulls: one top-lit gradient over the whole hull,
## large staggered plates with soft seams, a few inset panels, soft lit/shaded rims.
static func _soft_plating(p: _Canvas, mask: PackedByteArray, tile: int, o: Vector2i, is_enemy: bool, tints: Array[Dictionary], livery: Color) -> void:
	var hi: Color = Color8(166, 174, 182) if not is_enemy else Color8(160, 148, 132)
	var lo: Color = Color8(66, 74, 86) if not is_enemy else Color8(72, 62, 54)
	var y0: int = p.h
	var y1: int = -1
	for y: int in p.h:
		for x: int in p.w:
			var m0: int = mask[y * p.w + x]
			if m0 == 1 or m0 == 2:
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	var plate_w: int = maxi(12, tile * 2)
	var plate_h: int = maxi(8, tile)
	for y2: int in range(maxi(0, y0), y1 + 1):
		var t: float = float(y2 - y0) / float(maxi(1, y1 - y0))
		var row_c: Color = hi.lerp(lo, t).lightened(0.16 * exp(-pow((t - 0.22) / 0.16, 2.0)))
		for x2: int in p.w:
			var m: int = mask[y2 * p.w + x2]
			if m != 1 and m != 2:
				continue
			var lx: int = x2 - o.x
			var ly: int = y2 - o.y
			var row: int = int(floor(float(ly) / float(plate_h)))
			var stagger: int = (plate_w / 2) if (row & 1) == 1 else 0
			var col: int = int(floor(float(lx + stagger) / float(plate_w)))
			var px: int = posmod(lx + stagger, plate_w)
			var py: int = posmod(ly, plate_h)
			var hsh: int = _hash(col, row, 7 if is_enemy else 3)
			var c: Color = row_c * (0.97 + float(hsh % 5) / 80.0)
			c.a = 1.0
			if px == 0 or py == 0:
				c = c.darkened(0.14)
			elif px == 1 or py == 1:
				c = c.lightened(0.05)
			elif hsh % 7 == 0 and px >= 3 and px < plate_w - 3 and py >= 3 and py < plate_h - 3:
				c = c.darkened(0.07)  # inset panel
			for k: int in range(1, 4):
				if _mget(p, mask, x2, y2 - k) == 0:
					c = c.lightened(0.24 * float(4 - k) / 3.0)
					break
			for k2: int in range(1, 5):
				if _mget(p, mask, x2, y2 + k2) == 0:
					c = c.darkened(0.34 * float(5 - k2) / 4.0)
					break
			if _mget(p, mask, x2 - 1, y2) == 0:
				c = c.lightened(0.1)
			elif _mget(p, mask, x2 + 1, y2) == 0:
				c = c.darkened(0.18)
			c = _ext_tint(tints, livery, c, x2, y2, o, tile, is_enemy, px, py)
			p.put(x2, y2, c)


static func _paint_rooms_flat(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i, is_enemy: bool) -> void:
	var floor_c: Color = FLOOR_E if is_enemy else FLOOR_P
	var ink: Color = STENCIL_E if is_enemy else STENCIL_P
	var s: int = glyph_scale(tile)
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var cr: Rect2i = ShipLayout.rect(room)
		var r: Rect2i = Rect2i(o + cr.position * tile, cr.size * tile)
		var sys: String = str(room.get("system", ""))
		var acc: Color = ACCENT.get(sys, Color8(160, 170, 180))
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				var c: Color = floor_c
				var lx: int = posmod(x - o.x, tile)
				var ly: int = posmod(y - o.y, tile)
				if lx == 0 or ly == 0:
					c = floor_c.darkened(0.09)  # deck plate seam
				var dy: int = y - r.position.y
				var dx: int = x - r.position.x
				if dy < 3:
					c = c.darkened(0.1 * float(3 - dy) / 3.0)  # bulkhead shadow
				if dx < 2:
					c = c.darkened(0.06 * float(2 - dx) / 2.0)
				p.put(x, y, c)
		# Wall console (top wall), with the system's signal colour on its screen strip.
		var th: int = maxi(2, tile / 8)
		var cw: int = mini(r.size.x - th * 2 - 4, tile + tile / 2)
		var ch: int = maxi(3, tile / 4)
		var cx0: int = r.position.x + (r.size.x - cw) / 2
		var cy0: int = r.position.y + th / 2 + 1
		for y2: int in range(cy0, cy0 + ch):
			for x2: int in range(cx0, cx0 + cw):
				var cc: Color = Color8(76, 82, 92)
				if y2 == cy0:
					cc = Color8(112, 120, 130)
				elif y2 == cy0 + ch - 1:
					cc = Color8(46, 50, 58)
				elif y2 == cy0 + 1 and x2 > cx0 and x2 < cx0 + cw - 1:
					cc = acc
				p.put(x2, y2, cc)
		var gc: Vector2i = r.get_center() + Vector2i(0, ch / 2 + 1)
		_stamp_glyph(p, sys, gc, s, ink, floor_c.lightened(0.28))
	_paint_walls_flat(p, plan, ctx, tile, o)


## Flat dark bulkheads centred on every room edge; door edges get an amber door bar.
static func _paint_walls_flat(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i) -> void:
	var room_at_cell: Dictionary = ctx["room_at"]
	var doors: Dictionary = door_edges(plan)
	var t_in: int = maxi(2, tile / 8)
	var t_out: int = maxi(3, tile / 6)
	var bars: Array[Rect2i] = []
	for c: Variant in room_at_cell.keys():
		var cell: Vector2i = c
		var rid0: String = str((room_at_cell[cell] as Dictionary).get("id", ""))
		for dir: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell + dir
			var nroom: Dictionary = room_at_cell.get(n, {})
			if not nroom.is_empty() and str(nroom.get("id", "")) == rid0:
				continue
			var outer: bool = nroom.is_empty()
			if not outer and (cell.x > n.x or cell.y > n.y):
				continue
			var th: int = t_out if outer else t_in
			var x0: int = o.x + cell.x * tile
			var y0: int = o.y + cell.y * tile
			var r: Rect2i
			if dir.y != 0:
				var ey: int = y0 + (tile if dir.y > 0 else 0)
				r = Rect2i(x0 - th / 2, ey - th / 2, tile + th, th)
			else:
				var ex: int = x0 + (tile if dir.x > 0 else 0)
				r = Rect2i(ex - th / 2, y0 - th / 2, th, tile + th)
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					p.put(x, y, WALL_INK)
			if doors.has("%d,%d:%d,%d" % [cell.x, cell.y, n.x, n.y]):
				var inset: int = maxi(3, tile / 5)
				var bt: int = th + 2
				if dir.y != 0:
					bars.append(Rect2i(x0 + inset, r.get_center().y - bt / 2, tile - inset * 2, bt))
				else:
					bars.append(Rect2i(r.get_center().x - bt / 2, y0 + inset, bt, tile - inset * 2))
	for b: Rect2i in bars:
		var horiz: bool = b.size.x > b.size.y
		for y2: int in range(b.position.y, b.end.y):
			for x2: int in range(b.position.x, b.end.x):
				var edge: bool = x2 == b.position.x or y2 == b.position.y or x2 == b.end.x - 1 or y2 == b.end.y - 1
				var mid: bool = (x2 == b.get_center().x) if horiz else (y2 == b.get_center().y)
				var cc: Color = DOOR_BAR
				if edge or mid:
					cc = DOOR_EDGE
				elif (y2 == b.position.y + 1) if horiz else (x2 == b.position.x + 1):
					cc = DOOR_BAR.lightened(0.25)
				p.put(x2, y2, cc)


## Linked-room door edges as "ax,ay:bx,by" keys (both directions).
static func door_edges(plan: Dictionary) -> Dictionary:
	var doors: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var rid: String = str((rv as Dictionary).get("id", ""))
		for other: Variant in (rv as Dictionary).get("links", []):
			var anchor: Dictionary = ShipLayout.link_anchor(plan, rid, str(other))
			if not anchor.is_empty():
				var a: Vector2i = anchor.get("a_cell", Vector2i.ZERO)
				var b: Vector2i = anchor.get("b_cell", Vector2i.ZERO)
				doors["%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]] = true
				doors["%d,%d:%d,%d" % [b.x, b.y, a.x, a.y]] = true
	return doors


# --------------------------------------------------------------- rooms ----

static func _paint_rooms(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i, is_enemy: bool) -> void:
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var cr: Rect2i = ShipLayout.rect(room)
		var r: Rect2i = Rect2i(o + cr.position * tile, cr.size * tile)
		var sys: String = str(room.get("system", ""))
		var acc: Color = ACCENT.get(sys, Color8(160, 170, 180))
		_paint_floor(p, r, tile, sys, is_enemy)
		_paint_machinery(p, r, tile, sys, acc)
		_paint_inner_shadow(p, r, tile)
		_paint_trim(p, r, tile, acc)
		_paint_glow(p, r, sys, acc)
	_paint_walls(p, plan, ctx, tile, o, is_enemy)


## Painted walls in the 3/4 look of the stacks: lit top face, a short dark front
## face on south-facing runs, thick outer hull wall, thin interior bulkheads.
## Door edges leave a gap (the 1-cell door stack sits there).
static func _paint_walls(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i, is_enemy: bool) -> void:
	var room_at_cell: Dictionary = ctx["room_at"]
	var doors: Dictionary = {}
	for rv: Variant in plan.get("rooms", []):
		if typeof(rv) != TYPE_DICTIONARY:
			continue
		var room: Dictionary = rv
		var rid: String = str(room.get("id", ""))
		for other: Variant in room.get("links", []):
			var anchor: Dictionary = ShipLayout.link_anchor(plan, rid, str(other))
			if not anchor.is_empty():
				var a: Vector2i = anchor.get("a_cell", Vector2i.ZERO)
				var b: Vector2i = anchor.get("b_cell", Vector2i.ZERO)
				doors["%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]] = true
				doors["%d,%d:%d,%d" % [b.x, b.y, a.x, a.y]] = true
	var top: Color = Color8(150, 160, 172) if not is_enemy else Color8(140, 132, 120)
	var face: Color = Color8(62, 70, 80) if not is_enemy else Color8(64, 58, 52)
	var t_in: int = maxi(2, tile / 7)
	var t_out: int = maxi(3, tile / 4)
	var face_h: int = maxi(2, tile / 7)
	var face_runs: Array[Rect2i] = []
	var tops: Array[Rect2i] = []
	for c: Variant in room_at_cell.keys():
		var cell: Vector2i = c
		var rid0: String = str((room_at_cell[cell] as Dictionary).get("id", ""))
		for dir: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell + dir
			var nroom: Dictionary = room_at_cell.get(n, {})
			if not nroom.is_empty() and str(nroom.get("id", "")) == rid0:
				continue
			var outer: bool = nroom.is_empty()
			if not outer and (cell.x > n.x or cell.y > n.y):
				continue  # interior edges drawn once
			var th: int = t_out if outer else t_in
			var x0: int = o.x + cell.x * tile
			var y0: int = o.y + cell.y * tile
			var r: Rect2i
			if dir.y != 0:
				var ey: int = y0 + (tile if dir.y > 0 else 0)
				var ry: int = (ey - th / 2) if not outer else (ey - th if dir.y > 0 else ey - th / 3)
				r = Rect2i(x0 - th / 2, ry, tile + th, th)
			else:
				var ex: int = x0 + (tile if dir.x > 0 else 0)
				var rx: int = (ex - th / 2) if not outer else (ex - th if dir.x > 0 else ex - th / 3)
				r = Rect2i(rx, y0 - th / 2, th, tile + th)
			var key: String = "%d,%d:%d,%d" % [cell.x, cell.y, n.x, n.y]
			if doors.has(key):
				# Door gap: keep the jambs, clear the middle.
				var gap: int = tile - maxi(4, tile / 3)
				if dir.y != 0:
					tops.append(Rect2i(r.position.x, r.position.y, (r.size.x - gap) / 2, r.size.y))
					tops.append(Rect2i(r.end.x - (r.size.x - gap) / 2, r.position.y, (r.size.x - gap) / 2, r.size.y))
				else:
					tops.append(Rect2i(r.position.x, r.position.y, r.size.x, (r.size.y - gap) / 2))
					tops.append(Rect2i(r.position.x, r.end.y - (r.size.y - gap) / 2, r.size.x, (r.size.y - gap) / 2))
				continue
			tops.append(r)
			if dir.y != 0:
				face_runs.append(Rect2i(r.position.x, r.end.y, r.size.x, face_h))
	# Front faces first (under the tops), then cast shadow, then tops.
	for f: Rect2i in face_runs:
		for y: int in range(f.position.y, f.end.y):
			for x: int in range(f.position.x, f.end.x):
				var k: float = float(y - f.position.y) / float(maxi(1, f.size.y))
				var fc: Color = face.darkened(0.25 * k)
				if (x % maxi(4, tile / 2)) == 0:
					fc = fc.darkened(0.2)  # rib
				p.put(x, y, fc)
	for s: Rect2i in tops:
		for y2: int in range(s.end.y + face_h, s.end.y + face_h + 2):
			for x2: int in range(s.position.x + 1, s.end.x + 1):
				var cc: Color = p.get_px(x2, y2)
				if cc.a > 0.0:
					p.put(x2, y2, cc.darkened(0.3 if y2 == s.end.y + face_h else 0.15))
	for s2: Rect2i in tops:
		for y3: int in range(s2.position.y, s2.end.y):
			for x3: int in range(s2.position.x, s2.end.x):
				var tc: Color = top
				var hz: int = _hash(x3 / maxi(4, tile / 2), y3 / maxi(4, tile / 2), 41) % 5
				tc = tc * (0.94 + float(hz) / 50.0)
				tc.a = 1.0
				p.put(x3, y3, tc)
		# Lit top-left lip, dark bottom-right lip.
		for x4: int in range(s2.position.x, s2.end.x):
			p.put(x4, s2.position.y, top.lightened(0.3))
			p.put(x4, s2.end.y - 1, top.darkened(0.35))
		for y4: int in range(s2.position.y, s2.end.y):
			p.put(s2.position.x, y4, top.lightened(0.22))
			p.put(s2.end.x - 1, y4, top.darkened(0.3))


## Baked emissive spill: the system's accent colour pooled around its machine.
static func _paint_glow(p: _Canvas, r: Rect2i, sys: String, acc: Color) -> void:
	var strength: float = 0.5 if sys == "reactor" else (0.34 if sys == "main_drive" or sys == "bridge" else 0.22)
	var c: Vector2 = Vector2(r.position) + Vector2(r.size) * Vector2(0.5, 0.6)
	var rad: float = float(mini(r.size.x, r.size.y)) * 0.75 + float(maxi(r.size.x, r.size.y)) * 0.15
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var d: float = Vector2(float(x), float(y)).distance_to(c) / rad
			if d >= 1.0:
				continue
			var k: float = (1.0 - d) * (1.0 - d) * strength
			var b: Color = p.get_px(x, y)
			var lit: Color = b.lerp(Color(acc.r, acc.g, acc.b, 1.0), k * 0.6)
			lit = lit.lerp(b.lightened(0.2), _dither(x, y, k) * 0.4)
			p.put(x, y, lit)


static func _paint_floor(p: _Canvas, r: Rect2i, tile: int, sys: String, is_enemy: bool) -> void:
	var base: Color = Color8(44, 50, 60) if not is_enemy else Color8(48, 46, 46)
	var pw: int = maxi(6, tile / 2)
	var grating_band: bool = r.size.y >= tile * 2
	var gy0: int = r.position.y + r.size.y / 2 - tile / 4
	var gy1: int = r.position.y + r.size.y / 2 + tile / 4
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var lx: int = x - r.position.x
			var ly: int = y - r.position.y
			var c: Color = base
			if grating_band and y >= gy0 and y < gy1 and sys != "reactor":
				# Deck grating: dark pit with a lit cross-hatch, framed.
				if y == gy0 or y == gy1 - 1:
					c = base.lightened(0.18)
				elif (x + y) % 3 == 0 or (x - y) % 3 == 0:
					c = base.lightened(0.06)
				else:
					c = Color8(16, 18, 22)
			else:
				var px: int = posmod(lx, pw)
				var py: int = posmod(ly, pw)
				var h: int = _hash(lx / pw + r.position.x, ly / pw + r.position.y, 5)
				c = base * (0.92 + float(h % 13) / 100.0)
				c.a = 1.0
				if px == 0 or py == 0:
					c = c.darkened(0.35)
				elif px == 1 or py == 1:
					c = c.lightened(0.12)
				# Tread: little diamond studs on alternate plates.
				if h % 3 == 0 and px > 1 and py > 1 and (px + py) % 4 == 0:
					c = c.lightened(0.1)
				# Scuffs.
				if _hash(x, y, 13) % 61 == 0:
					c = c.darkened(0.2)
			p.put(x, y, c)


static func _paint_inner_shadow(p: _Canvas, r: Rect2i, tile: int) -> void:
	# Walls cast toward bottom-right (key light top-left): wide band top/left, thin bottom/right.
	var wide: float = maxf(4.0, float(tile) * 0.32)
	var thin: float = maxf(2.0, float(tile) * 0.1)
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var dt: float = float(y - r.position.y)
			var dl: float = float(x - r.position.x)
			var db: float = float(r.end.y - 1 - y)
			var dr: float = float(r.end.x - 1 - x)
			var s: float = 0.0
			s = maxf(s, 1.0 - dt / wide)
			s = maxf(s, 1.0 - dl / wide)
			s = maxf(s, (1.0 - db / thin) * 0.7)
			s = maxf(s, (1.0 - dr / thin) * 0.7)
			# Corner occlusion boost.
			var corner: float = (1.0 - minf(dt, dl) / wide) * (1.0 - maxf(dt, dl) / (wide * 2.0))
			s = clampf(s + maxf(0.0, corner) * 0.5, 0.0, 1.0)
			if s <= 0.0:
				continue
			var amt: float = _dither(x, y, s * 0.7)
			if amt > 0.0:
				p.put(x, y, p.get_px(x, y).darkened(0.25 + 0.35 * s))


static func _paint_trim(p: _Canvas, r: Rect2i, tile: int, acc: Color) -> void:
	# 1px accent trim inset from the wall, broken into dashes; status lights in two corners.
	var inset: int = maxi(3, tile / 5)
	var x0: int = r.position.x + inset
	var y0: int = r.position.y + inset
	var x1: int = r.end.x - 1 - inset
	var y1: int = r.end.y - 1 - inset
	var dim: Color = Color(acc.r, acc.g, acc.b, 1.0).darkened(0.45)
	for x: int in range(x0, x1 + 1):
		if (x / 3) % 3 != 2:
			p.blend(x, y1, dim, 0.75)
	for y: int in range(y0, y1 + 1):
		if (y / 3) % 3 != 2:
			p.blend(x1, y, dim, 0.6)
	for q: Vector2i in [Vector2i(x0, y0), Vector2i(x1 - 1, y0)]:
		p.put(q.x, q.y, acc.lightened(0.35))
		p.put(q.x + 1, q.y, acc)
		p.put(q.x, q.y + 1, acc.darkened(0.3))


## 2D floor footprints under each system's machine stack (top-down detail).
static func _paint_machinery(p: _Canvas, r: Rect2i, tile: int, sys: String, acc: Color) -> void:
	var cx: int = r.position.x + r.size.x / 2
	var cy: int = r.position.y + r.size.y / 2
	var u: int = maxi(2, tile / 8)
	match sys:
		"reactor":
			# Containment well: concentric rings and a hot core glow.
			var rad: float = float(mini(r.size.x, r.size.y)) * 0.42
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					var d: float = Vector2(float(x - cx), float(y - cy)).length()
					if d > rad:
						continue
					var t: float = d / rad
					var c: Color = p.get_px(x, y)
					if absf(t - 0.92) < 0.06:
						c = Color8(150, 160, 170)
					elif absf(t - 0.82) < 0.05:
						c = Color8(30, 34, 40)
					elif t < 0.75:
						c = Color8(10, 30, 36).lerp(acc.lightened(0.4), _dither(x, y, pow(1.0 - t / 0.75, 1.6)))
					p.put(x, y, c)
		"main_drive":
			# Hot plenum strips + hazard chevrons toward aft.
			for i: int in 3:
				var yy: int = r.position.y + r.size.y * (i + 1) / 4
				for x: int in range(r.position.x + tile / 3, r.end.x - tile / 3):
					p.put(x, yy, Color8(40, 30, 26))
					if (x / u) % 2 == 0:
						p.blend(x, yy - 1, acc, 0.55)
			_chevrons(p, Rect2i(r.position.x + 2, r.end.y - u * 3, r.size.x - 4, u * 2), u)
		"radiators":
			# Fin grille: alternating hot/cool fins.
			for x: int in range(r.position.x + tile / 3, r.end.x - tile / 3):
				if x % (u * 2) < u:
					for y: int in range(r.position.y + tile / 3, r.end.y - tile / 3):
						var c2: Color = Color8(70, 76, 84) if (x % (u * 2)) == 0 else Color8(52, 56, 62)
						p.put(x, y, c2.lerp(acc, 0.18 if (y % 4) == 0 else 0.0))
		"railgun_mount":
			# Rail channel along the long axis, hazard-edged, with capacitor bank pips.
			var horiz: bool = r.size.x >= r.size.y
			var w2: int = maxi(3, tile / 5)
			if horiz:
				for x: int in range(r.position.x + 2, r.end.x - 2):
					for k: int in range(-w2, w2 + 1):
						var c3: Color = Color8(18, 20, 24)
						if absi(k) == w2:
							c3 = Color8(212, 168, 42) if ((x / u) % 2 == 0) else Color8(30, 30, 30)
						elif absi(k) == w2 - 1:
							c3 = Color8(110, 118, 126)
						p.put(x, cy + k, c3)
				for i2: int in range(r.position.x + tile / 2, r.end.x - tile / 2, maxi(4, tile / 3)):
					p.put(i2, r.position.y + tile / 3, acc)
					p.put(i2 + 1, r.position.y + tile / 3, acc.darkened(0.3))
			else:
				for y: int in range(r.position.y + 2, r.end.y - 2):
					for k2: int in range(-w2, w2 + 1):
						var c4: Color = Color8(18, 20, 24)
						if absi(k2) == w2:
							c4 = Color8(212, 168, 42) if ((y / u) % 2 == 0) else Color8(30, 30, 30)
						p.put(cx + k2, y, c4)
		"pdc":
			# Magazine racks along the top wall: rows of ammo cans with a lit tip.
			var can: int = maxi(3, tile / 5)
			for x: int in range(r.position.x + tile / 3, r.end.x - tile / 3, can + 1):
				for y: int in range(r.position.y + tile / 3, r.position.y + tile / 3 + can * 2):
					for k3: int in can:
						var c5: Color = Color8(84, 78, 52) if k3 > 0 else Color8(120, 112, 74)
						if y == r.position.y + tile / 3:
							c5 = Color8(150, 140, 90)
						p.put(x + k3, y, c5)
				p.put(x + can / 2, r.position.y + tile / 3 + can * 2, acc)
		"bridge":
			# Console row on the forward wall with lit screens; chart table glow.
			var cy0: int = r.position.y + tile / 4
			for x: int in range(r.position.x + tile / 3, r.end.x - tile / 3):
				var slot: int = (x - r.position.x) % maxi(6, tile / 2)
				for y: int in range(cy0, cy0 + maxi(3, tile / 5)):
					var c6: Color = Color8(30, 34, 40)
					if slot > 0 and slot < maxi(6, tile / 2) - 1 and y > cy0:
						c6 = acc.darkened(0.25) if (_hash(x / 4, y, 3) % 4) != 0 else acc.lightened(0.3)
					p.put(x, y, c6)
		"life_support":
			# Pipe runs along the bottom wall, green tagged valves.
			for k4: int in 2:
				var py: int = r.end.y - tile / 4 - k4 * (u + 1)
				for x: int in range(r.position.x + 2, r.end.x - 2):
					p.put(x, py, Color8(96, 104, 110))
					p.put(x, py + 1, Color8(48, 52, 56))
				for x2: int in range(r.position.x + tile / 2, r.end.x - 2, tile):
					p.put(x2, py, acc)
		"brig":
			# Cell bars across the right half.
			for x: int in range(cx, r.end.x - 2, maxi(3, u * 2)):
				for y: int in range(r.position.y + 3, r.end.y - 3):
					p.put(x, y, Color8(120, 126, 132))
		"escape_pod":
			var rad2: float = float(mini(r.size.x, r.size.y)) * 0.34
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					var d2: float = Vector2(float(x - cx), float(y - cy)).length()
					if absf(d2 - rad2) < 1.2:
						p.put(x, y, Color8(212, 168, 42) if (int(atan2(float(y - cy), float(x - cx)) * 4.0) % 2 == 0) else Color8(30, 30, 30))
		"fold_drive":
			# Field coil lattice with cold blue nodes.
			for y: int in range(r.position.y + tile / 3, r.end.y - tile / 3):
				for x: int in range(r.position.x + tile / 3, r.end.x - tile / 3):
					if (x - r.position.x) % (u * 3) == 0 or (y - r.position.y) % (u * 3) == 0:
						p.put(x, y, Color8(60, 70, 90))
					if (x - r.position.x) % (u * 3) == 0 and (y - r.position.y) % (u * 3) == 0:
						p.put(x, y, acc)


static func _chevrons(p: _Canvas, r: Rect2i, u: int) -> void:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var band: int = posmod(x + y, u * 4)
			p.put(x, y, Color8(212, 168, 42) if band < u * 2 else Color8(26, 26, 28))


# ------------------------------------------------------------- helpers ----

static func _hash(x: int, y: int, s: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (s * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16)) & 0x7fffffff


## Ordered dither: returns 1.0 when this pixel should take the effect at strength t.
static func _dither(x: int, y: int, t: float) -> float:
	var th: float = (float(BAYER4[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0
	return 1.0 if t > th else 0.0


static func _mset(p: _Canvas, mask: PackedByteArray, x: int, y: int, v: int) -> void:
	if x < 0 or y < 0 or x >= p.w or y >= p.h:
		return
	mask[y * p.w + x] = v


static func _mget(p: _Canvas, mask: PackedByteArray, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= p.w or y >= p.h:
		return 0
	return mask[y * p.w + x]


class _Canvas:
	var w: int
	var h: int
	var px: PackedColorArray

	func _init(size: Vector2i) -> void:
		w = size.x
		h = size.y
		px = PackedColorArray()
		px.resize(w * h)
		px.fill(Color(0, 0, 0, 0))

	func put(x: int, y: int, c: Color) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		px[y * w + x] = c

	func get_px(x: int, y: int) -> Color:
		if x < 0 or y < 0 or x >= w or y >= h:
			return Color(0, 0, 0, 0)
		return px[y * w + x]

	func blend(x: int, y: int, c: Color, a: float) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		var b: Color = px[y * w + x]
		var out: Color = b.lerp(Color(c.r, c.g, c.b, 1.0), a)
		out.a = maxf(b.a, a)
		px[y * w + x] = out

	func to_image() -> Image:
		var bytes: PackedByteArray = PackedByteArray()
		bytes.resize(w * h * 4)
		for i: int in w * h:
			var c: Color = px[i]
			bytes[i * 4] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
			bytes[i * 4 + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
			bytes[i * 4 + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
			bytes[i * 4 + 3] = clampi(int(c.a * 255.0 + 0.5), 0, 255)
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
