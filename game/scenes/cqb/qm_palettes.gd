class_name QmPalettes
extends RefCounted
## Art-QM-5: sector palettes for the top-down CQB board, read from res://data/cqb_palettes.json
## (art data, view only; the sim never reads it). pick() chooses one from data the battle already
## has: setup "sector" (when a mission sets it), the deck hull ("own" ship), the map id, the
## enemy types aboard (majority), else the file's default. Deterministic: same inputs, same palette.

const PATH: String = "res://data/cqb_palettes.json"
const COLOR_KEYS: Array[String] = ["floor", "floor2", "seam", "wall", "hull", "face", "edge", "accent",
	"ink", "crate", "crate2", "door", "screen", "locker", "pipe"]
const FALLBACK: String = "derelict"

static var _doc: Dictionary = {}


static func doc() -> Dictionary:
	if _doc.is_empty():
		var f: FileAccess = FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_doc = parsed
	return _doc


static func ids() -> Array[String]:
	var out: Array[String] = []
	for it: Variant in doc().get("items", []):
		if it is Dictionary:
			out.append(str((it as Dictionary).get("id", "")))
	return out


static func has(id: String) -> bool:
	return id in ids()


static func default_id() -> String:
	var d: String = str(doc().get("default", FALLBACK))
	return d if has(d) else FALLBACK


## The palette for a battle: setup "sector" > select.hull > select.maps > majority of
## select.enemies (ties: first seen) > default.
static func pick(setup: Dictionary, hull: String, enemy_types: Array) -> String:
	var sel: Dictionary = doc().get("select", {}) as Dictionary
	var s: String = str(setup.get("sector", ""))
	if has(s):
		return s
	var by_hull: Dictionary = sel.get("hull", {}) as Dictionary
	if has(str(by_hull.get(hull, ""))):
		return str(by_hull[hull])
	var by_map: Dictionary = sel.get("maps", {}) as Dictionary
	var m: String = str(by_map.get(str(setup.get("map", "")), ""))
	if has(m):
		return m
	var by_enemy: Dictionary = sel.get("enemies", {}) as Dictionary
	var votes: Dictionary = {}
	var order: Array[String] = []
	for t: Variant in enemy_types:
		var p: String = str(by_enemy.get(str(t), ""))
		if not has(p):
			continue
		if not votes.has(p):
			order.append(p)
		votes[p] = int(votes.get(p, 0)) + 1
	var best: String = ""
	for p2: String in order:
		if best == "" or int(votes[p2]) > int(votes[best]):
			best = p2
	return best if best != "" else default_id()


static func _item(id: String) -> Dictionary:
	for it: Variant in doc().get("items", []):
		if it is Dictionary and str((it as Dictionary).get("id", "")) == id:
			return it
	return {}


static func _col(v: Variant, fallback: Color) -> Color:
	if v is Array and ((v as Array).size() == 3 or (v as Array).size() == 4):
		var a: Array = v
		return Color8(int(a[0]), int(a[1]), int(a[2]), int(a[3]) if a.size() == 4 else 255)
	return fallback


## Painter colours for a palette (QmTilePainter.PAL keys; missing keys fall back to PAL).
static func colors(id: String) -> Dictionary:
	var it: Dictionary = _item(id)
	var src: Dictionary = it.get("colors", {}) as Dictionary
	var out: Dictionary = {}
	for k: String in COLOR_KEYS:
		out[k] = _col(src.get(k), QmTilePainter.PAL[k])
	return out


## Tint of the dark side of the light overlay (ambient).
static func shade(id: String) -> Color:
	return _col(_item(id).get("shade"), QmLight.SHADOW)


## Tint of remembered tiles.
static func memory(id: String) -> Color:
	return _col(_item(id).get("memory"), QmLight.REMEMBERED)
