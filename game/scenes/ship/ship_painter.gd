class_name ShipPainter
extends RefCounted
## A-10: hand-tuned pixel painter for the ship-combat panels. Paints, at screen
## resolution (one image pixel = one 640x360 pixel), the hull exterior (plating,
## seams, greebles, outline, drop shadow, engines, prow, ship-specific wings/pods)
## and the room floors (plating, grating, per-system accent trim,
## machinery footprints, inner shadow / corner occlusion, status lights).
## Key light is top-left. Walls, doors, machines and icons stay stacks.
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
static func paint(plan: Dictionary, tile: int, origin: Vector2i, size: Vector2i, is_enemy: bool) -> Image:
	var key: String = "%s:%d:%d,%d:%d,%d:%s" % [str(plan.get("id", "")), tile, origin.x, origin.y, size.x, size.y, is_enemy]
	if _cache.has(key):
		return _cache[key] as Image
	var p: _Canvas = _Canvas.new(size)
	var ctx: Dictionary = _context(plan)
	_paint_hull(p, plan, ctx, tile, origin, is_enemy)
	_paint_rooms(p, plan, ctx, tile, origin, is_enemy)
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


static func _paint_hull(p: _Canvas, plan: Dictionary, ctx: Dictionary, tile: int, o: Vector2i, is_enemy: bool) -> void:
	var prof: Dictionary = PROFILES.get(str(plan.get("id", "")), {"engines": 1, "prow": "blunt", "wings": false, "pods": false, "livery": Color8(150, 150, 150)})
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(p.w * p.h)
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
	for y3: int in p.h:
		for x3: int in p.w:
			var m: int = mask[y3 * p.w + x3]
			if m == 0:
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
			p.put(x3, y3, c3)
	# 5) Livery band along the forward hull row, two px.
	var livery: Color = prof.get("livery", Color8(150, 150, 150))
	for x4: int in p.w:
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
	# 7) Rim: lit top/left, dark bottom/right; ink outline so it reads on space.
	for y6: int in p.h:
		for x6: int in p.w:
			var m6: int = mask[y6 * p.w + x6]
			if m6 == 0:
				var touch: bool = _mget(p, mask, x6 + 1, y6) != 0 or _mget(p, mask, x6 - 1, y6) != 0 or _mget(p, mask, x6, y6 + 1) != 0 or _mget(p, mask, x6, y6 - 1) != 0
				if touch:
					p.put(x6, y6, OUTLINE)
				continue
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
			if _mget(p, mask, q.x, q.y) != 0:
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
