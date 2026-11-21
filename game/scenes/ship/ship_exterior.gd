class_name ShipExterior
extends RefCounted
## A-12 ship `exterior` block helpers (data only; ISO-7 split them out of the retired top-down
## ShipPainter). A ship can carry an outline polygon and external modules, all in cell units in
## plan coordinates (see docs/data_schema.md). IsoShipPainter paints them; DataRegistry checks
## module kinds (keep EXT_KINDS in sync with tools/data_rules.py).

const EXT_KINDS: PackedStringArray = ["nacelle", "truss", "engine", "turret", "radiator", "pod", "armor", "patch", "antenna", "crate", "livery"]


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
			r = r.merge(module_rect(mv, true))
	return r


static func _ext_point(pv: Variant) -> Vector2:
	var a: Array = pv
	return Vector2(float(a[0]), float(a[1]))


static func _f(m: Dictionary, k: String, d: float = 0.0) -> float:
	return float(m.get(k, d))


static func dir_vec(d: String) -> Vector2:
	match d:
		"n":
			return Vector2(0, -1)
		"s":
			return Vector2(0, 1)
		"w":
			return Vector2(-1, 0)
	return Vector2(1, 0)


## Module extent in cells.
static func module_rect(m: Dictionary, deployed: bool) -> Rect2:
	var kind: String = str(m.get("kind", ""))
	var x: float = _f(m, "x")
	var y: float = _f(m, "y")
	if kind == "turret":
		var rr: float = _f(m, "r", 0.5)
		var tip: Vector2 = Vector2(x, y) + dir_vec(str(m.get("dir", "e"))) * _f(m, "len", 1.0)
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
