class_name IsoFurniture
extends RefCounted
## SH-FURN: readable interior props per room type, painted into the ship board at 24px tiles.
## Original shapes (boxes + cylinders with the board's own palette): bunks, med beds, bridge
## consoles and chairs, acceleration couches, ammo racks, capacitor banks, coolant tanks, fold
## coils and engine pumps. Visual only and a pure function of (room, plan, tile width): no RNG,
## no sim state, so placement is stable between frames and the golden hash cannot move.
##
## Cells of a room are split three ways: the machine corner (2x2, left to IsoShipPainter), the
## cells along the two back walls ("back") and the interior ("mid"). Cells next to a door stay
## clear so crew can still walk (props are low and sit inside their tile).

const MED_SHEET: Color = Color8(226, 238, 240)
const MED_CROSS: Color = Color8(214, 60, 56)
const MED_MONITOR: Color = Color8(96, 224, 150)
const BRASS: Color = Color8(214, 168, 76)
const SHELL_TIP_A: Color = Color8(196, 62, 48)
const SHELL_TIP_B: Color = Color8(232, 200, 90)
const FOLD_RING: Color = Color8(196, 140, 255)
const BLANKETS: Array[Color] = [Color8(70, 110, 190), Color8(190, 84, 70), Color8(110, 160, 90), Color8(200, 160, 70)]


## Number of engines the ship data lists (exterior modules of kind "engine"), at least 1.
static func engine_count(plan: Dictionary) -> int:
	var n: int = 0
	for m: Dictionary in IsoShipPainter._modules(plan):
		if str(m.get("kind", "")) == "engine":
			n += 1
	return maxi(1, n)


## Direction letter ("n","s","e","w") of the ship's first engine (the way its pumps point).
static func engine_dir(plan: Dictionary) -> String:
	for m: Dictionary in IsoShipPainter._modules(plan):
		if str(m.get("kind", "")) == "engine":
			return str(m.get("dir", "w"))
	return "w"


## Props of one room as [{c: Vector2i, prop: String, along_x: bool, hs: int}], back to front.
## `prop` names: bunk, med_bed, console, desk, chair, couch, rack, cap_bank, crate, tank, cabinet,
## pump, fold_coil, manifold, locker, planter, stool.
static func layout(room: Dictionary, cells: Dictionary, doors: Dictionary, plan: Dictionary, is_enemy: bool) -> Array[Dictionary]:
	var rc: Rect2i = ShipLayout.rect(room)
	var sys: String = str(room.get("system", ""))
	var back: Array[Dictionary] = []
	var mid: Array[Dictionary] = []
	# Small rooms (one or two spare cells) may also use cells beside a door, so no room is bare.
	for strict: bool in [true, false]:
		back.clear()
		mid.clear()
		for y: int in range(rc.position.y, rc.end.y):
			for x: int in range(rc.position.x, rc.end.x):
				var c: Vector2i = Vector2i(x, y)
				var rel: Vector2i = c - rc.position
				if rel.x <= 1 and rel.y <= 1:
					continue
				if strict and IsoShipPainter._near_door(c, doors):
					continue
				var hs: int = IsoShipPainter._hash(x, y, 53 if is_enemy else 47)
				if rel.y == 0:
					back.append({"c": c, "along_x": true, "hs": hs})
				elif rel.x == 0:
					back.append({"c": c, "along_x": false, "hs": hs})
				else:
					mid.append({"c": c, "along_x": true, "hs": hs})
		if back.size() + mid.size() >= 2:
			break
	var order: Callable = func(a: Dictionary, b: Dictionary) -> bool: return Iso.depth(a["c"]) < Iso.depth(b["c"])
	back.sort_custom(order)
	mid.sort_custom(order)
	var out: Array[Dictionary] = []
	var bk: Array[String] = []
	var md: Array[String] = []
	match sys:
		"bridge":
			bk = ["console", "console", "console", "console"]
			md = ["chair", "desk", "desk"]
		"life_support":
			bk = ["bunk", "locker", "bunk", "locker"]
			md = ["med_bed", "med_bed", "stool"]
		"brig":
			bk = ["bunk", "bunk", "bunk"]
			md = ["stool"]
		"escape_pod":
			bk = ["couch", "couch", "couch"]
			md = ["couch", "couch"]
		"railgun_mount", "torpedo_bay":
			bk = ["rack", "cap_bank", "rack", "cap_bank"]
			md = ["crate", "crate"]
		"pdc":
			bk = ["rack", "rack", "cap_bank", "rack"]
			md = ["crate", "crate"]
		"reactor":
			bk = ["cabinet", "tank", "cabinet", "tank"]
			md = ["tank", "tank"]
		"main_drive":
			bk = ["pump", "cabinet", "pump", "cabinet"]
			md = ["pump", "pump"]
		"fold_drive":
			bk = ["cabinet", "fold_coil", "cabinet"]
			md = ["fold_coil", "fold_coil"]
		"radiators":
			bk = ["manifold", "manifold", "cabinet", "manifold"]
			md = ["tank", "tank"]
		_:
			bk = ["locker", "bunk", "planter"]
			md = ["planter"]
	var pumps_left: int = clampi(engine_count(plan), 1, 3) if sys == "main_drive" else 0
	for i: int in back.size():
		var e: Dictionary = back[i]
		var p: String = bk[i % bk.size()]
		if sys == "main_drive":
			if pumps_left > 0:
				p = "pump"
				pumps_left -= 1
			else:
				p = "cabinet"
		e["prop"] = p
		out.append(e)
	for j: int in mid.size():
		var e2: Dictionary = mid[j]
		var p2: String = md[j % md.size()]
		if sys == "main_drive":
			if pumps_left > 0:
				p2 = "pump"
				pumps_left -= 1
			else:
				continue
		e2["prop"] = p2
		out.append(e2)
	out.sort_custom(order)
	return out


static func furnish(cv: IsoShipPainter._Canvas, room: Dictionary, cells: Dictionary, doors: Dictionary, plan: Dictionary, tw: int, o: Vector2i, pal: Dictionary, is_enemy: bool) -> void:
	if tw < 14:
		return
	var edir: String = engine_dir(plan)
	for e: Dictionary in layout(room, cells, doors, plan, is_enemy):
		draw_prop(cv, str(e["prop"]), e["c"], bool(e["along_x"]), int(e["hs"]), tw, o, pal, is_enemy, edir)


static func _strip(c: Vector2i, along_x: bool) -> Rect2:
	var p: Vector2 = Vector2(c)
	return Rect2(p + Vector2(0.12, 0.08), Vector2(0.76, 0.34)) if along_x else Rect2(p + Vector2(0.08, 0.12), Vector2(0.34, 0.76))


## Whole-pixel dot on top of a prop (plan point + height).
static func _px(cv: IsoShipPainter._Canvas, p: Vector2, z: float, tw: int, o: Vector2i, col: Color) -> void:
	IsoShipPainter._dot(cv, p, z, tw, o, col)


static func draw_prop(cv: IsoShipPainter._Canvas, prop: String, c: Vector2i, along_x: bool, hs: int, tw: int, o: Vector2i, pal: Dictionary, is_enemy: bool, edir: String = "w") -> void:
	var p: Vector2 = Vector2(c)
	var mh: float = IsoShipPainter.machine_h(tw) * 1.2
	var steel: Color = pal["steel"]
	var dark: Color = steel.darkened(0.4)
	var scr: Color = pal["screen"]
	var fp: Rect2 = _strip(c, along_x)
	var mid: Vector2 = p + Vector2(0.5, 0.5)
	match prop:
		"console":
			IsoShipPainter._box(cv, fp, 0.0, mh * 0.45, tw, o, steel.lightened(0.1), steel, dark)
			var sr: Rect2 = Rect2(fp.position, Vector2(fp.size.x, 0.1)) if along_x else Rect2(fp.position, Vector2(0.1, fp.size.y))
			IsoShipPainter._box(cv, sr, mh * 0.45, mh * 0.95, tw, o, dark, scr.darkened(0.15), scr.darkened(0.35))
			_px(cv, fp.get_center(), mh * 0.47, tw, o, scr.lightened(0.4))
		"desk":
			var d: Rect2 = Rect2(mid - Vector2(0.34, 0.2), Vector2(0.68, 0.4))
			IsoShipPainter._box(cv, d, 0.0, mh * 0.4, tw, o, steel.lightened(0.18), steel, dark)
			var s2: Rect2 = Rect2(d.position + Vector2(0.06, 0.06), Vector2(0.14, d.size.y - 0.12))
			IsoShipPainter._box(cv, s2, mh * 0.4, mh * 0.78, tw, o, dark, scr.darkened(0.1), scr.darkened(0.3))
			_px(cv, d.get_center() + Vector2(0.12, 0.0), mh * 0.42, tw, o, scr.lightened(0.45))
		"chair":
			var seat: Rect2 = Rect2(mid - Vector2(0.17, 0.17), Vector2(0.34, 0.34))
			IsoShipPainter._box(cv, seat, 0.0, mh * 0.28, tw, o, Color8(212, 98, 70), Color8(160, 66, 50), Color8(116, 48, 40))
			var back_r: Rect2 = Rect2(seat.position + Vector2(0.0, 0.0), Vector2(0.08, seat.size.y))
			IsoShipPainter._box(cv, back_r, mh * 0.28, mh * 0.7, tw, o, Color8(224, 118, 84), Color8(160, 66, 50), Color8(116, 48, 40))
		"bunk":
			var bc: Color = BLANKETS[hs % BLANKETS.size()]
			var bed: Rect2 = Rect2(fp.position, Vector2(fp.size.x, minf(0.5, 1.0 - (fp.position.y - p.y)))) if along_x else Rect2(fp.position, Vector2(minf(0.5, 1.0 - (fp.position.x - p.x)), fp.size.y))
			IsoShipPainter._box(cv, bed, 0.0, mh * 0.3, tw, o, steel, steel.darkened(0.2), dark)
			IsoShipPainter._box(cv, bed.grow(-0.04), mh * 0.3, mh * 0.42, tw, o, bc, bc.darkened(0.25), bc.darkened(0.45))
			var pil: Rect2 = Rect2(bed.position + Vector2(0.04, 0.04), Vector2(0.18, bed.size.y - 0.08)) if along_x else Rect2(bed.position + Vector2(0.04, 0.04), Vector2(bed.size.x - 0.08, 0.18))
			IsoShipPainter._box(cv, pil, mh * 0.42, mh * 0.5, tw, o, Color8(226, 236, 244), Color8(170, 186, 204), Color8(116, 132, 156))
		"med_bed":
			var bd: Rect2 = Rect2(mid - Vector2(0.4, 0.2), Vector2(0.8, 0.4))
			IsoShipPainter._box(cv, bd, 0.0, mh * 0.34, tw, o, steel.lightened(0.1), steel, dark)
			var mat: Rect2 = bd.grow(-0.04)
			IsoShipPainter._box(cv, mat, mh * 0.34, mh * 0.46, tw, o, MED_SHEET, MED_SHEET.darkened(0.18), MED_SHEET.darkened(0.36))
			# Red cross on the sheet (plus shape, one pixel arms).
			var cc: Vector2 = IsoShipPainter._p(mat.get_center() + Vector2(0.08, 0.0), mh * 0.46, tw, o)
			var cx: int = floori(cc.x)
			var cy: int = floori(cc.y)
			for q: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(2, 0), Vector2i(-2, 0)]:
				cv.put(cx + q.x, cy + q.y, MED_CROSS)
			# Vitals monitor at the head end.
			var mon: Rect2 = Rect2(bd.position + Vector2(-0.02, 0.1), Vector2(0.1, 0.2))
			IsoShipPainter._box(cv, mon, 0.0, mh * 0.78, tw, o, dark, steel.darkened(0.2), dark.darkened(0.2))
			_px(cv, mon.get_center(), mh * 0.78, tw, o, MED_MONITOR)
		"couch":
			var cs: Rect2 = Rect2(mid - Vector2(0.3, 0.22), Vector2(0.6, 0.44))
			IsoShipPainter._box(cv, cs, 0.0, mh * 0.26, tw, o, Color8(88, 100, 128), Color8(62, 72, 96), Color8(44, 52, 72))
			var bk: Rect2 = Rect2(cs.position, Vector2(0.12, cs.size.y))
			IsoShipPainter._box(cv, bk, mh * 0.26, mh * 0.74, tw, o, Color8(102, 116, 148), Color8(62, 72, 96), Color8(44, 52, 72))
			_px(cv, cs.get_center(), mh * 0.27, tw, o, IsoShipPainter.DOOR_LAMP)
		"rack":
			IsoShipPainter._box(cv, fp, 0.0, mh * 0.62, tw, o, steel.lightened(0.05), steel.darkened(0.1), dark)
			for k: int in 3:
				var t: float = 0.22 + 0.28 * float(k)
				var q2: Vector2 = Vector2(fp.position.x + fp.size.x * t, fp.get_center().y) if along_x else Vector2(fp.get_center().x, fp.position.y + fp.size.y * t)
				IsoShipPainter._vcyl(cv, q2, 0.08, mh * 0.62, mh * 0.98, tw, o, BRASS, SHELL_TIP_A if (k + hs) % 2 == 0 else SHELL_TIP_B)
		"cap_bank":
			IsoShipPainter._box(cv, fp, 0.0, mh * 0.8, tw, o, steel.lightened(0.12), steel.darkened(0.05), dark)
			for k2: int in 3:
				var t2: float = 0.2 + 0.3 * float(k2)
				var q3: Vector2 = Vector2(fp.position.x + fp.size.x * t2, fp.end.y) if along_x else Vector2(fp.end.x, fp.position.y + fp.size.y * t2)
				_px(cv, q3, mh * 0.55, tw, o, IsoShipPainter.DOOR_LAMP if k2 != 1 else Color8(120, 230, 140))
			IsoShipPainter._box(cv, fp.grow(-0.1), mh * 0.8, mh * 0.9, tw, o, Color8(255, 190, 70), Color8(200, 130, 50), Color8(150, 96, 40))
		"crate":
			var a: Rect2 = Rect2(mid - Vector2(0.3, 0.26), Vector2(0.6, 0.52))
			var hi: Color = Color8(212, 154, 90)
			IsoShipPainter._box(cv, a, 0.0, mh * 0.4, tw, o, hi, Color8(162, 108, 62), Color8(108, 70, 46))
			IsoShipPainter._box(cv, Rect2(a.position + Vector2(0.1, 0.08), a.size * 0.5), mh * 0.4, mh * 0.72, tw, o, hi.lightened(0.05), Color8(162, 108, 62), Color8(108, 70, 46))
		"tank":
			var tank_c: Color = Color8(46, 104, 116) if not is_enemy else Color8(104, 70, 84)
			IsoShipPainter._vcyl(cv, mid if prop == "tank" and not along_x else fp.get_center(), 0.2, 0.0, mh * 0.95, tw, o, tank_c, tank_c.lightened(0.3))
			IsoShipPainter._vcyl(cv, mid if not along_x else fp.get_center(), 0.205, mh * 0.5, mh * 0.6, tw, o, Color8(255, 170, 60), Color8(255, 170, 60))
		"cabinet":
			IsoShipPainter._box(cv, fp, 0.0, mh * 0.85, tw, o, steel, steel.darkened(0.15), dark)
			for k3: int in 3:
				var t3: float = 0.25 + 0.25 * float(k3)
				var q4: Vector2 = Vector2(fp.position.x + fp.size.x * t3, fp.end.y) if along_x else Vector2(fp.end.x, fp.position.y + fp.size.y * t3)
				_px(cv, q4, mh * 0.6, tw, o, Color8(120, 230, 140) if k3 != 1 else IsoShipPainter.DOOR_LAMP)
		"pump":
			# Engine turbopump: a housing, a narrower upper stage, a feed line toward the engine's
			# side of the ship and a glowing nozzle ring (same colour as the exhaust rings).
			var ring: Color = IsoShipPainter.ENGINE_RING_ENEMY if is_enemy else IsoShipPainter.ENGINE_RING
			var base_c: Color = steel.lightened(0.05)
			var at: Vector2 = mid if not along_x else fp.get_center() + Vector2(0.0, 0.1)
			var dv: Vector2 = {"w": Vector2(-1, 0), "e": Vector2(1, 0), "n": Vector2(0, -1), "s": Vector2(0, 1)}.get(edir, Vector2(-1, 0))
			var line_r: Rect2 = Rect2(at - Vector2(0.06, 0.06) + dv * 0.2, Vector2(0.12, 0.12) + Vector2(absf(dv.x), absf(dv.y)) * 0.34)
			IsoShipPainter._tube(cv, line_r, mh * 0.18, mh * 0.34, tw, o, steel.darkened(0.1))
			IsoShipPainter._vcyl(cv, at, 0.22, 0.0, mh * 0.5, tw, o, base_c, base_c.lightened(0.2))
			IsoShipPainter._vcyl(cv, at, 0.14, mh * 0.5, mh * 0.88, tw, o, steel.darkened(0.12), ring)
			_px(cv, at, mh * 0.9, tw, o, IsoShipPainter.ENGINE_CORE)
		"fold_coil":
			var at2: Vector2 = mid
			IsoShipPainter._vcyl(cv, at2, 0.22, 0.0, mh * 0.55, tw, o, Color8(70, 56, 104), Color8(110, 90, 160))
			IsoShipPainter._vcyl(cv, at2, 0.225, mh * 0.28, mh * 0.36, tw, o, FOLD_RING, FOLD_RING)
			_px(cv, at2, mh * 0.58, tw, o, Color8(236, 220, 255))
		"manifold":
			var tube: Rect2 = Rect2(fp.position + (Vector2(0.0, 0.1) if along_x else Vector2(0.1, 0.0)), fp.size - (Vector2(0.0, 0.2) if along_x else Vector2(0.2, 0.0)))
			IsoShipPainter._tube(cv, tube, mh * 0.3, mh * 0.62, tw, o, Color8(70, 116, 130) if not is_enemy else Color8(122, 82, 96))
			for k4: int in 2:
				var t4: float = 0.3 + 0.4 * float(k4)
				var q5: Vector2 = Vector2(tube.position.x + tube.size.x * t4, tube.position.y) if along_x else Vector2(tube.position.x, tube.position.y + tube.size.y * t4)
				_px(cv, q5, mh * 0.68, tw, o, IsoShipPainter.DOOR_LAMP)
		"locker":
			var lk: Rect2 = Rect2(fp.position, Vector2(0.34, fp.size.y)) if along_x else Rect2(fp.position, Vector2(fp.size.x, 0.34))
			IsoShipPainter._box(cv, lk, 0.0, mh * 1.05, tw, o, steel.lightened(0.15), steel, dark)
			_px(cv, lk.end, mh * 0.8, tw, o, scr)
		"stool":
			IsoShipPainter._vcyl(cv, mid, 0.14, 0.0, mh * 0.3, tw, o, steel, steel.lightened(0.2))
		"planter":
			IsoShipPainter._box(cv, fp.grow(-0.08), 0.0, mh * 0.3, tw, o, Color8(162, 108, 62), Color8(122, 80, 48), Color8(90, 58, 38))
			IsoShipPainter._vcyl(cv, fp.get_center(), 0.16, mh * 0.3, mh * 0.6, tw, o, Color8(66, 140, 84), Color8(120, 200, 120))
