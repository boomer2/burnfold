class_name ShipDisplay
extends RefCounted
## Art-ITB-23: presentation-only "diorama" layout for the ITB style. The sim plan keeps its fine
## floor plan (data/ships/*.json, 14 x 7 cells for the Sparrow); the ITB view shows the same rooms
## on a coarse board of about 12 big tiles. Coordinates are compressed per axis: the distinct room
## edges become grid lines, then the thinnest strips are collapsed while every room keeps at least
## one tile and every pair of linked rooms still shares a wall. Rooms, ids, links and systems are
## unchanged, so clicks, selection, crew rooms and targeting all work on the display rects through
## the normal transform. Exterior modules (nacelles, pods, turrets, ...) are not shown: the room's
## own machine is the prop. Nothing here feeds the simulation.

const TARGET_TILES: int = 12

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


## The display plan for a sim plan (same keys the painter and map read; id gets a "~d" suffix).
static func build(plan: Dictionary) -> Dictionary:
	if plan.is_empty():
		return plan
	var key: String = str(plan.get("id", ""))
	if _cache.has(key):
		return _cache[key]
	var rooms: Array = plan.get("rooms", [])
	var xs: Array[int] = _edges(rooms, true)
	var ys: Array[int] = _edges(rooms, false)
	var cx: Array[bool] = []
	var cy: Array[bool] = []
	cx.resize(maxi(0, xs.size() - 1))
	cy.resize(maxi(0, ys.size() - 1))
	cx.fill(false)
	cy.fill(false)
	var guard: int = 64
	while guard > 0 and _count(cx) * _count(cy) > TARGET_TILES:
		guard -= 1
		var cands: Array[Vector3i] = []  # (sim length, axis 0|1, interval)
		for i: int in cx.size():
			if not cx[i]:
				cands.append(Vector3i(xs[i + 1] - xs[i], 0, i))
		for j: int in cy.size():
			if not cy[j]:
				cands.append(Vector3i(ys[j + 1] - ys[j], 1, j))
		cands.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
			if a.x != b.x:
				return a.x < b.x
			return a.y < b.y if a.y != b.y else a.z < b.z)
		var done: bool = false
		for cd: Vector3i in cands:
			var tx: Array[bool] = cx.duplicate()
			var ty: Array[bool] = cy.duplicate()
			if cd.y == 0:
				tx[cd.z] = true
			else:
				ty[cd.z] = true
			if _valid(rooms, xs, ys, tx, ty):
				cx = tx
				cy = ty
				done = true
				break
		if not done:
			break
	var fx: Array[int] = _coords(cx)
	var fy: Array[int] = _coords(cy)
	var out_rooms: Array = []
	for rv: Variant in rooms:
		var r: Dictionary = (rv as Dictionary).duplicate(true)
		var rc: Rect2i = _map_rect(ShipLayout.rect(r), xs, ys, fx, fy)
		r["x"] = rc.position.x
		r["y"] = rc.position.y
		r["w"] = rc.size.x
		r["h"] = rc.size.y
		out_rooms.append(r)
	var nx: int = fx[fx.size() - 1] if not fx.is_empty() else 1
	var ny: int = fy[fy.size() - 1] if not fy.is_empty() else 1
	var ext: Dictionary = plan.get("exterior", {}) if typeof(plan.get("exterior", null)) == TYPE_DICTIONARY else {}
	var out: Dictionary = plan.duplicate(false)
	out["id"] = key + "~d"
	out["rooms"] = out_rooms
	out["grid"] = {"w": nx, "h": ny}
	out["exterior"] = {
		"livery": ext.get("livery", "#b0342e"),
		"outline": [[0.0, 0.0], [float(nx), 0.0], [float(nx), float(ny)], [0.0, float(ny)]],
		"modules": [],
	}
	_cache[key] = out
	return out


static func _edges(rooms: Array, horizontal: bool) -> Array[int]:
	var seen: Dictionary = {}
	for rv: Variant in rooms:
		var rc: Rect2i = ShipLayout.rect(rv as Dictionary)
		if horizontal:
			seen[rc.position.x] = true
			seen[rc.end.x] = true
		else:
			seen[rc.position.y] = true
			seen[rc.end.y] = true
	var out: Array[int] = []
	for k: Variant in seen.keys():
		out.append(int(k))
	out.sort()
	return out


static func _count(collapsed: Array[bool]) -> int:
	var n: int = 0
	for c: bool in collapsed:
		if not c:
			n += 1
	return maxi(1, n)


## Display coordinate of each edge (one more entry than intervals).
static func _coords(collapsed: Array[bool]) -> Array[int]:
	var out: Array[int] = [0]
	for c: bool in collapsed:
		out.append(out[out.size() - 1] + (0 if c else 1))
	return out


static func _map_rect(rc: Rect2i, xs: Array[int], ys: Array[int], fx: Array[int], fy: Array[int]) -> Rect2i:
	var x0: int = fx[xs.find(rc.position.x)]
	var x1: int = fx[xs.find(rc.end.x)]
	var y0: int = fy[ys.find(rc.position.y)]
	var y1: int = fy[ys.find(rc.end.y)]
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


## Every room keeps >= 1 tile each way and linked rooms that touch in the sim still touch.
static func _valid(rooms: Array, xs: Array[int], ys: Array[int], cx: Array[bool], cy: Array[bool]) -> bool:
	var fx: Array[int] = _coords(cx)
	var fy: Array[int] = _coords(cy)
	var sim: Dictionary = {}
	var disp: Dictionary = {}
	for rv: Variant in rooms:
		var r: Dictionary = rv
		var src: Rect2i = ShipLayout.rect(r)
		var d: Rect2i = _map_rect(src, xs, ys, fx, fy)
		if d.size.x < 1 or d.size.y < 1:
			return false
		sim[str(r.get("id", ""))] = src
		disp[str(r.get("id", ""))] = d
	for rv2: Variant in rooms:
		var r2: Dictionary = rv2
		var a: String = str(r2.get("id", ""))
		for b: Variant in r2.get("links", []):
			var bs: String = str(b)
			if not sim.has(bs):
				continue
			if ShipLayout.touches(sim[a], sim[bs]) and not ShipLayout.touches(disp[a], disp[bs]):
				return false
	return true
