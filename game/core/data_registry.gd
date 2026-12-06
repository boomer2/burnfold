class_name DataRegistry
extends RefCounted
## Loads and validates every data/*.json file and offers id lookups (M0-04).
## Pure logic: no Node or scene dependencies, so tests and headless sims can use it directly.
## Rules mirror docs/data_schema.md and tools/validate_data.py. Each error reads "file: key: reason".
## M0-05: Python and Godot must report the SAME errors for every fixture; the shared golden list is
## tests/fixtures/expected_errors.json (checked by test_data_registry.gd and tools/tests/).

const SCHEMA_VERSION: int = 1
## Files whose schema moved past 1 (M1-01: cqb_rules v2).
const SCHEMA_VERSIONS: Dictionary = {"cqb_rules": 2}

## Files that hold an `items` array, and the fields every item must have.
const ITEM_FILES: Dictionary = {
	"ship_systems": ["id", "name_key", "category", "max_level", "power_per_level", "mvp"],
	"weapons": ["id", "name_key", "type", "system", "power", "charge_sec", "damage", "pdc_interceptable", "mvp"],
	"crew_species": ["id", "name_key", "recruitable", "mvp", "spawn_weight", "speech", "interjection_ids"],
	"crew_traits": ["id", "name_key", "desc_key", "polarity", "effects", "species_allowed", "mvp"],
	"contracts": ["id", "name_key", "outcome_multipliers", "mvp"],
	"factions": ["id", "name_key", "kind", "mvp"],
	"cqb_weapons": ["id", "name_key", "class", "accuracy_pct", "optimal_range", "max_range", "damage", "ap_cost", "mag", "nonlethal", "two_handed", "mvp"],
	"cqb_enemies": ["id", "name_key", "species", "weapon", "max_hp", "threat_cost", "ai_profile", "is_target", "mvp"],
}
## Files that are a single rules object (no `items`), and their required top-level blocks.
const RULE_FILES: Dictionary = {
	"notoriety": ["range", "stages", "increases", "decreases", "inspection"],
	"cqb_rules": ["time", "squad", "grid", "movement", "unit", "stances", "action_costs", "vision", "noise", "accuracy",
		"body_parts", "injuries", "capture", "downed", "recall_beacon", "breach", "decompression"],
	"ship_rules": ["tick_hz", "heat", "gee", "range", "fire", "breach", "depressurize", "auto_pause", "outcomes"],
}
## One CQB map per file in data/cqb_maps/ (M1-01).
const MAP_DIR: String = "cqb_maps"
const MAP_FIELDS: Array[String] = ["id", "name_key", "rows", "rooms", "spawns"]
## One ship layout per file in data/ships/ (M2-02).
const SHIP_DIR: String = "ships"
const SHIP_FIELDS: Array[String] = ["id", "name_key", "hull", "reactor_power", "crew_capacity", "weapon_slots", "grid", "rooms", "systems", "loadout"]
const ROOM_FIELDS: Array[String] = ["id", "name_key", "x", "y", "w", "h", "links"]
## A-05/A-11 floor plan: a ship is one deck, a top-down grid of 32px ship cells, at most 20x10 so it fits a
## 640x360 screen at 1x. Rooms are x,y,w,h in cells.
const SHIP_GRID_MAX_W: int = 20
const SHIP_GRID_MAX_H: int = 10
## A-12 optional `exterior` (keep in sync with tools/data_rules.py and ShipExterior.EXT_KINDS).
const EXT_MARGIN: int = 6
const EXT_DIRS: Array[String] = ["n", "s", "e", "w"]
const EXT_RECT_KINDS: Array[String] = ["nacelle", "truss", "engine", "radiator", "pod", "armor", "patch", "crate", "livery"]
const EXT_TONES: Array[String] = ["rust", "primer", "bare", "navy"]
const EXT_STYLES: Array[String] = ["band", "hazard"]
## Confirmed in GDD v1.2.15 (Stefan, M2 Q1/Q6/Q7/Q8) and GDD ch.14 sparrow starting stats.
const CONFIRMED_TICK_HZ: int = 10
const CONFIRMED_AUTO_PAUSE_FLAGS: Array[String] = ["default_on", "weapon_charged", "fire_started", "torpedo_incoming"]
const CONFIRMED_OUTCOMES: Array[String] = ["escaped", "destroyed", "disabled"]
const CONFIRMED_SPARROW: Dictionary = {
	"hull": 20, "reactor_power": 6, "crew_capacity": 3, "weapon_slots": 2, "brig_berths": 1,
}
## Expected `_meta.schema` per file.
const SCHEMA_NAMES: Dictionary = {
	"ship_systems": "ship_system", "weapons": "weapon", "crew_species": "crew_species",
	"crew_traits": "crew_trait", "contracts": "contract_type", "factions": "faction",
	"notoriety": "notoriety_rules", "cqb_rules": "cqb_rules",
	"cqb_weapons": "cqb_weapon", "cqb_enemies": "cqb_enemy",
	"ship_rules": "ship_rules",
}
## Allowed values for enum fields (file -> field -> values). Keep in sync with docs/data_schema.md.
const ENUMS: Dictionary = {
	"ship_systems": {"category": ["hull", "subsystem", "system"]},
	"weapons": {"type": ["emp_torpedo", "railgun", "torpedo"]},
	"crew_species": {"speech": ["common", "common_no_humor", "common_with_interjections", "interjection_only", "pictograph_only"]},
	"crew_traits": {"polarity": ["flavor", "mixed", "negative", "positive"]},
	"factions": {"kind": ["government", "guild", "syndicate"]},
	"cqb_weapons": {"class": ["carbine", "pistol", "shotgun", "stun", "turret"]},
	"cqb_enemies": {"ai_profile": ["aggressive", "cautious", "target", "turret"]},
}
const KEY_FIELDS: Array[String] = ["name_key", "desc_key"]
const MAX_ALIEN_SPAWN_PCT: int = 25  # GDD v0.8: aliens at most 20-25% of characters
## Values confirmed in the GDD. Changing them needs a GDD change first.
const CONFIRMED_MULTIPLIERS: Dictionary = {
	"capture_only": {"capture": 1.5},
	"dead_or_alive": {"capture": 1.5, "kill": 1.0, "destroy": 0.6},
	"kill_only": {"kill": 1.2},
}
const RECRUITABLE_SPECIES: Array[String] = ["human", "karmak", "silik", "turgan"]
## Confirmed in GDD v1.2.9 (Stefan, M1 Q1/Q2/Q4). Stance -> [ap_per_turn, cells_per_ap].
const CONFIRMED_STANCES: Dictionary = {"stealth": [2, 1], "normal": [3, 2], "sprint": [4, 3]}
const CONFIRMED_TURGAN: Dictionary = {"first_part_injury_ignored_per_battle": 1, "move_cells_per_ap_delta": -1, "max_hp": 0}
const BODY_PARTS: Array[String] = ["head", "left_arm", "left_leg", "right_arm", "right_leg", "torso"]

static var _ID_RE: RegEx = RegEx.create_from_string("^[a-z][a-z0-9_]*$")
static var _KEY_RE: RegEx = RegEx.create_from_string("^[A-Z][A-Z0-9_]*$")

var errors: Array[String] = []
var source_dir: String = ""

var _docs: Dictionary = {}   # file stem -> full parsed Dictionary
var _items: Dictionary = {}  # file stem -> { id -> item Dictionary }
var _maps: Dictionary = {}   # map file stem -> parsed map Dictionary (data/cqb_maps/)
var _ships: Dictionary = {}  # ship file stem -> parsed ship Dictionary (data/ships/)


## Loads every required file from `dir_path` and validates it. Returns true when there are no errors.
func load_dir(dir_path: String) -> bool:
	errors.clear()
	_docs.clear()
	_items.clear()
	_maps.clear()
	_ships.clear()
	source_dir = dir_path
	for stem: String in ITEM_FILES.keys() + RULE_FILES.keys():
		_load_file(stem)
	_check_items()
	_check_rules()
	_check_references()
	_check_confirmed_values()
	_check_maps()
	_check_ship_rules()
	_check_ships()
	return errors.is_empty()


func is_valid() -> bool:
	return errors.is_empty() and not _docs.is_empty()


## Number of data files that parsed (top-level files + map files).
func file_count() -> int:
	return _docs.size() + _maps.size() + _ships.size()


## Total items across all item categories.
func item_count() -> int:
	var n: int = 0
	for stem: String in _items.keys():
		n += (_items[stem] as Dictionary).size()
	return n


func categories() -> Array[String]:
	var out: Array[String] = []
	for stem: String in _items.keys():
		out.append(stem)
	out.sort()
	return out


func has_item(category: String, id: String) -> bool:
	return _items.has(category) and (_items[category] as Dictionary).has(id)


## Returns the item, or an empty Dictionary plus push_error when the category or id is unknown.
func get_item(category: String, id: String) -> Dictionary:
	if not _items.has(category):
		push_error("DataRegistry: unknown category '%s' (known: %s)" % [category, ", ".join(categories())])
		return {}
	var table: Dictionary = _items[category]
	if not table.has(id):
		push_error("DataRegistry: %s.json: id '%s' not found" % [category, id])
		return {}
	return table[id]


func ids(category: String) -> Array[String]:
	var out: Array[String] = []
	if _items.has(category):
		for id: String in (_items[category] as Dictionary).keys():
			out.append(id)
	out.sort()
	return out


## Whole parsed file (useful for rule files and extra sections such as contracts.tiers).
func get_doc(stem: String) -> Dictionary:
	if not _docs.has(stem):
		push_error("DataRegistry: %s.json not loaded" % stem)
		return {}
	return _docs[stem]


# Typed per-category lookups.
func ship_system(id: String) -> Dictionary:
	return get_item("ship_systems", id)


func weapon(id: String) -> Dictionary:
	return get_item("weapons", id)


func species(id: String) -> Dictionary:
	return get_item("crew_species", id)


func crew_trait(id: String) -> Dictionary:
	return get_item("crew_traits", id)


func contract(id: String) -> Dictionary:
	return get_item("contracts", id)


func faction(id: String) -> Dictionary:
	return get_item("factions", id)


func notoriety_rules() -> Dictionary:
	return get_doc("notoriety")


func cqb_rules() -> Dictionary:
	return get_doc("cqb_rules")


func cqb_weapon(id: String) -> Dictionary:
	return get_item("cqb_weapons", id)


func cqb_enemy(id: String) -> Dictionary:
	return get_item("cqb_enemies", id)


func cqb_map_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in _maps.keys():
		out.append(k)
	out.sort()
	return out


## Returns the map, or {} plus push_error when unknown.
func cqb_map(id: String) -> Dictionary:
	if not _maps.has(id):
		push_error("DataRegistry: %s/%s.json not loaded" % [MAP_DIR, id])
		return {}
	return _maps[id]


func ship_rules() -> Dictionary:
	return get_doc("ship_rules")


func ship_ids() -> Array[String]:
	var out: Array[String] = []
	for k: String in _ships.keys():
		out.append(k)
	out.sort()
	return out


## Returns the ship, or {} plus push_error when unknown.
func ship(id: String) -> Dictionary:
	if not _ships.has(id):
		push_error("DataRegistry: %s/%s.json not loaded" % [SHIP_DIR, id])
		return {}
	return _ships[id]


# --- loading and validation -------------------------------------------------------------

func _err(stem: String, key: String, reason: String) -> void:
	errors.append("%s.json: %s: %s" % [stem, key, reason])


func _load_file(stem: String) -> void:
	var path: String = source_dir.path_join(stem + ".json")
	if not FileAccess.file_exists(path):
		_err(stem, "(file)", "missing file")
		return
	var text: String = FileAccess.get_file_as_string(path)
	var json: JSON = JSON.new()
	var code: Error = json.parse(text)
	if code != OK:
		_err(stem, "(file)", "invalid JSON at line %d" % json.get_error_line())
		return
	if typeof(json.data) != TYPE_DICTIONARY:
		_err(stem, "(file)", "top level must be an object")
		return
	var doc: Dictionary = json.data
	_docs[stem] = doc
	if not doc.has("_meta") or typeof(doc["_meta"]) != TYPE_DICTIONARY:
		_err(stem, "_meta", "missing _meta object")
	else:
		var want: int = int(SCHEMA_VERSIONS.get(stem, SCHEMA_VERSION))
		if typeof(doc["_meta"].get("schema_version")) != TYPE_FLOAT and typeof(doc["_meta"].get("schema_version")) != TYPE_INT \
				or int(doc["_meta"]["schema_version"]) != want:
			_err(stem, "_meta.schema_version", "expected %d, got %s" % [want, _fmt(doc["_meta"].get("schema_version"))])
		if str(doc["_meta"].get("schema", "")) != SCHEMA_NAMES[stem]:
			_err(stem, "_meta.schema", "expected '%s', got '%s'" % [SCHEMA_NAMES[stem], str(doc["_meta"].get("schema", ""))])


func _check_items() -> void:
	for stem: String in ITEM_FILES.keys():
		if not _docs.has(stem):
			continue
		var doc: Dictionary = _docs[stem]
		var table: Dictionary = {}
		_items[stem] = table
		if typeof(doc.get("items")) != TYPE_ARRAY:
			_err(stem, "items", "missing items array")
			continue
		var required: Array = ITEM_FILES[stem]
		var index: int = 0
		for raw: Variant in doc["items"]:
			if typeof(raw) != TYPE_DICTIONARY:
				_err(stem, "items[%d]" % index, "item must be an object")
				index += 1
				continue
			var item: Dictionary = raw
			var label: String = "items[%d]" % index
			if item.has("id"):
				label = str(item["id"])
			for field: String in required:
				if not item.has(field):
					_err(stem, label, "missing field '%s'" % field)
			if item.has("id"):
				var id: String = str(item["id"])
				if not _ID_RE.search(id):
					_err(stem, id, "id must be lower_snake_case")
				if table.has(id):
					_err(stem, id, "duplicate id")
				else:
					table[id] = item
			_check_fields(stem, label, item)
			index += 1


## Per-item rules beyond required fields: enums, key format, power_per_level length.
func _check_fields(stem: String, label: String, item: Dictionary) -> void:
	var enums: Dictionary = ENUMS.get(stem, {})
	for field: String in enums.keys():
		if item.has(field) and not (str(item[field]) in enums[field]):
			_err(stem, "%s.%s" % [label, field], "'%s' not one of %s" % [str(item[field]), ", ".join(enums[field])])
	for field: String in KEY_FIELDS:
		if item.has(field) and not _KEY_RE.search(str(item[field])):
			_err(stem, "%s.%s" % [label, field], "'%s' must be UPPER_SNAKE_CASE" % str(item[field]))
	if stem == "ship_systems" and item.has("max_level") and typeof(item.get("power_per_level")) == TYPE_ARRAY:
		var n: int = (item["power_per_level"] as Array).size()
		if n != int(item["max_level"]):
			_err(stem, label + ".power_per_level", "length %d != max_level %d" % [n, int(item["max_level"])])


## Formats JSON numbers like Python does for ints (99.0 -> "99") so both validators print the same text.
static func _fmt(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT and is_equal_approx(v, round(v)):
		return str(int(v))
	if v == null:
		return "None"
	return str(v)


func _check_rules() -> void:
	for stem: String in RULE_FILES.keys():
		if not _docs.has(stem):
			continue
		for block: String in RULE_FILES[stem]:
			if not (_docs[stem] as Dictionary).has(block):
				_err(stem, block, "missing block")


func _check_references() -> void:
	var systems: Dictionary = _items.get("ship_systems", {})
	var factions: Dictionary = _items.get("factions", {})
	var species_table: Dictionary = _items.get("crew_species", {})
	for id: String in (_items.get("weapons", {}) as Dictionary).keys():
		var sys_id: String = str(_items["weapons"][id].get("system", ""))
		if not systems.has(sys_id):
			_err("weapons", id + ".system", "unknown ship_systems id '%s'" % sys_id)
	if _docs.has("contracts"):
		var issuers: Variant = _docs["contracts"].get("issuers", [])
		if typeof(issuers) == TYPE_ARRAY:
			for issuer: Variant in issuers:
				var fid: String = str((issuer as Dictionary).get("faction", ""))
				if not factions.has(fid):
					_err("contracts", "issuers." + fid, "unknown factions id '%s'" % fid)
	for id: String in (_items.get("crew_traits", {}) as Dictionary).keys():
		for sp: Variant in _items["crew_traits"][id].get("species_allowed", []):
			if str(sp) != "*" and not species_table.has(str(sp)):
				_err("crew_traits", id + ".species_allowed", "unknown crew_species id '%s'" % str(sp))
	var cqb_weapons: Dictionary = _items.get("cqb_weapons", {})
	for id: String in (_items.get("cqb_enemies", {}) as Dictionary).keys():
		var e: Dictionary = _items["cqb_enemies"][id]
		if not species_table.has(str(e.get("species", ""))):
			_err("cqb_enemies", id + ".species", "unknown crew_species id '%s'" % str(e.get("species", "")))
		if not cqb_weapons.has(str(e.get("weapon", ""))):
			_err("cqb_enemies", id + ".weapon", "unknown cqb_weapons id '%s'" % str(e.get("weapon", "")))


func _check_confirmed_values() -> void:
	var contracts: Dictionary = _items.get("contracts", {})
	if _docs.has("contracts"):
		for cid: String in CONFIRMED_MULTIPLIERS.keys():
			var expected: Dictionary = CONFIRMED_MULTIPLIERS[cid]
			var actual: Dictionary = (contracts.get(cid, {}) as Dictionary).get("outcome_multipliers", {})
			for outcome: String in expected.keys():
				if not is_equal_approx(float(actual.get(outcome, -1.0)), float(expected[outcome])):
					_err("contracts", "%s.outcome_multipliers.%s" % [cid, outcome],
						"must be %s (confirmed GDD v0.5)" % str(expected[outcome]))
	if _docs.has("crew_species"):
		var recruit: Array[String] = []
		for sid: String in (_items.get("crew_species", {}) as Dictionary).keys():
			if bool(_items["crew_species"][sid].get("recruitable", false)):
				recruit.append(sid)
		recruit.sort()
		if recruit != RECRUITABLE_SPECIES:
			_err("crew_species", "recruitable", "set [%s] must be [%s] (GDD v0.9)" % [", ".join(recruit), ", ".join(RECRUITABLE_SPECIES)])
		var total: int = 0
		var alien: int = 0
		for sid: String in (_items.get("crew_species", {}) as Dictionary).keys():
			var w: int = int(_items["crew_species"][sid].get("spawn_weight", 0))
			total += w
			if sid != "human":
				alien += w
		if total > 0 and alien * 100 > MAX_ALIEN_SPAWN_PCT * total:
			_err("crew_species", "spawn_weight", "aliens are %d%% of spawns, max %d%% (GDD v0.8)" % [alien * 100 / total, MAX_ALIEN_SPAWN_PCT])
	if _docs.has("cqb_rules"):
		var cqb: Dictionary = _docs["cqb_rules"]
		if not is_equal_approx(float((cqb.get("time", {}) as Dictionary).get("ship_seconds_per_cqb_turn", -1.0)), 2.0):
			_err("cqb_rules", "time.ship_seconds_per_cqb_turn", "must be 2.0 (confirmed v0.2)")
		if int((cqb.get("downed", {}) as Dictionary).get("turns_before_death", -1)) != 2:
			_err("cqb_rules", "downed.turns_before_death", "must be 2 (confirmed v0.4)")
		if int((cqb.get("recall_beacon", {}) as Dictionary).get("cost_cr", -1)) != 250:
			_err("cqb_rules", "recall_beacon.cost_cr", "must be 250 (confirmed v0.4)")
		var squad: Dictionary = cqb.get("squad", {})
		if int(squad.get("min_size", -1)) != 1 or int(squad.get("max_size", -1)) != 4:
			_err("cqb_rules", "squad", "must be min_size 1, max_size 4 (confirmed v0.2)")
		var mv: Dictionary = cqb.get("movement", {})
		if not (typeof(mv.get("diagonal")) == TYPE_BOOL and mv["diagonal"] == true) \
				or not (typeof(mv.get("corner_cutting")) == TYPE_BOOL and mv["corner_cutting"] == false):
			_err("cqb_rules", "movement", "must be diagonal true, corner_cutting false (confirmed v1.2.9)")
		var by_id: Dictionary = {}
		if typeof(cqb.get("stances")) == TYPE_DICTIONARY and typeof(cqb["stances"].get("items")) == TYPE_ARRAY:
			for st: Variant in cqb["stances"]["items"]:
				if typeof(st) == TYPE_DICTIONARY:
					by_id[str((st as Dictionary).get("id", ""))] = st
		for sid: String in CONFIRMED_STANCES.keys():
			var want: Array = CONFIRMED_STANCES[sid]
			var st: Dictionary = by_id.get(sid, {})
			if int(st.get("ap_per_turn", -1)) != int(want[0]) or int(st.get("cells_per_ap", -1)) != int(want[1]):
				_err("cqb_rules", "stances." + sid, "must be ap_per_turn %d, cells_per_ap %d (confirmed v1.2.9)" % [want[0], want[1]])
		if cqb.has("body_parts"):
			var part_ids: Array[String] = []
			if typeof(cqb["body_parts"]) == TYPE_ARRAY:
				for bp: Variant in cqb["body_parts"]:
					if typeof(bp) == TYPE_DICTIONARY:
						part_ids.append(str((bp as Dictionary).get("id", "")))
			part_ids.sort()
			if part_ids != BODY_PARTS:
				_err("cqb_rules", "body_parts", "ids [%s] must be [%s] (GDD ch.9)" % [", ".join(part_ids), ", ".join(BODY_PARTS)])
	var sp_table: Dictionary = _items.get("crew_species", {})
	if _docs.has("crew_species") and sp_table.has("turgan"):
		var mods: Dictionary = (sp_table["turgan"] as Dictionary).get("modifiers", {})
		for k: String in CONFIRMED_TURGAN.keys():
			if int(mods.get(k, -99)) != int(CONFIRMED_TURGAN[k]):
				_err("crew_species", "turgan.modifiers", "must be first_part_injury_ignored_per_battle 1, move_cells_per_ap_delta -1, max_hp 0 (confirmed v1.2.9)")
				break


# --- CQB maps (M1-01), mirror of tools/data_rules.py _check_maps ------------------------

static func _cell_str(c: Variant) -> String:
	if typeof(c) == TYPE_ARRAY:
		var parts: PackedStringArray = []
		for v: Variant in c:
			parts.append(_fmt(v))
		return "[%s]" % ", ".join(parts)
	return str(c)


func _map_err(name: String, key: String, reason: String) -> void:
	errors.append("%s/%s.json: %s: %s" % [MAP_DIR, name, key, reason])


func _check_maps() -> void:
	var dir: String = source_dir.path_join(MAP_DIR)
	var names: Array[String] = []
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				names.append(f.get_basename())
	names.sort()
	if names.is_empty():
		errors.append("%s/: (dir): no map files" % MAP_DIR)
		return
	var grid: Dictionary = {}
	if _docs.has("cqb_rules") and typeof(_docs["cqb_rules"].get("grid")) == TYPE_DICTIONARY:
		grid = _docs["cqb_rules"]["grid"]
	var legend: Dictionary = grid.get("legend", {}) if typeof(grid.get("legend")) == TYPE_DICTIONARY else {}
	var walk_kinds: Array = grid.get("walkable", []) if typeof(grid.get("walkable")) == TYPE_ARRAY else []
	var max_cells: Variant = grid.get("max_map_cells", [0, 0])
	var enemies: Dictionary = _items.get("cqb_enemies", {})
	for name: String in names:
		var json: JSON = JSON.new()
		if json.parse(FileAccess.get_file_as_string(dir.path_join(name + ".json"))) != OK:
			_map_err(name, "(file)", "invalid JSON at line %d" % json.get_error_line())
			continue
		if typeof(json.data) != TYPE_DICTIONARY:
			_map_err(name, "(file)", "top level must be an object")
			continue
		var doc: Dictionary = json.data
		_maps[name] = doc
		if typeof(doc.get("_meta")) != TYPE_DICTIONARY:
			_map_err(name, "_meta", "missing _meta object")
		else:
			var sv: Variant = doc["_meta"].get("schema_version")
			if (typeof(sv) != TYPE_FLOAT and typeof(sv) != TYPE_INT) or int(sv) != 1:
				_map_err(name, "_meta.schema_version", "expected 1, got %s" % _fmt(sv))
			if str(doc["_meta"].get("schema", "")) != "cqb_map":
				_map_err(name, "_meta.schema", "expected 'cqb_map', got '%s'" % str(doc["_meta"].get("schema", "")))
		var missing: bool = false
		for f: String in MAP_FIELDS:
			if not doc.has(f):
				_map_err(name, "(map)", "missing field '%s'" % f)
				missing = true
		if doc.has("id") and str(doc["id"]) != name:
			_map_err(name, "id", "'%s' must match the file name '%s'" % [str(doc["id"]), name])
		if doc.has("name_key") and not _KEY_RE.search(str(doc["name_key"])):
			_map_err(name, "name_key", "'%s' must be UPPER_SNAKE_CASE" % str(doc["name_key"]))
		if missing or legend.is_empty():
			continue
		_check_map_shape(name, doc, legend, walk_kinds, max_cells, enemies)


func _check_map_shape(name: String, doc: Dictionary, legend: Dictionary, walk_kinds: Array, max_cells: Variant, enemies: Dictionary) -> void:
	var rows_v: Variant = doc["rows"]
	var ok_rows: bool = typeof(rows_v) == TYPE_ARRAY and not (rows_v as Array).is_empty()
	if ok_rows:
		for r: Variant in rows_v:
			if typeof(r) != TYPE_STRING:
				ok_rows = false
	if not ok_rows:
		_map_err(name, "rows", "must be a non-empty list of strings")
		return
	var rows: Array = rows_v
	var w: int = (rows[0] as String).length()
	var h: int = rows.size()
	var uneven: bool = false
	for i: int in h:
		if (rows[i] as String).length() != w:
			_map_err(name, "rows[%d]" % i, "length %d != %d" % [(rows[i] as String).length(), w])
			uneven = true
	if uneven:
		return
	if typeof(max_cells) == TYPE_ARRAY and (max_cells as Array).size() == 2 \
			and (w > int(max_cells[0]) or h > int(max_cells[1])):
		_map_err(name, "rows", "size %dx%d exceeds %sx%s" % [w, h, _fmt(max_cells[0]), _fmt(max_cells[1])])
	for y: int in h:
		var r: String = rows[y]
		for x: int in w:
			if not legend.has(r[x]):
				_map_err(name, "rows[%d]" % y, "unknown cell '%s' at x=%d" % [r[x], x])
				break
	var kinds: Dictionary = {}  # Vector2i -> kind
	for y: int in h:
		var r: String = rows[y]
		for x: int in w:
			kinds[Vector2i(x, y)] = str(legend.get(r[x], "wall"))
	var border_ok: bool = true
	for c: Vector2i in kinds.keys():
		if (c.x == 0 or c.y == 0 or c.x == w - 1 or c.y == h - 1) and kinds[c] != "wall":
			border_ok = false
	if not border_ok:
		_map_err(name, "rows", "border must be wall")
	if not kinds.values().has("exit"):
		_map_err(name, "rows", "no exit cell")
	var walk: Array[Vector2i] = []
	for y: int in h:
		for x: int in w:
			if str(kinds[Vector2i(x, y)]) in walk_kinds:
				walk.append(Vector2i(x, y))
	if not walk.is_empty():
		var seen: Dictionary = {walk[0]: true}
		var todo: Array[Vector2i] = [walk[0]]
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not seen.has(n) and kinds.has(n) and str(kinds[n]) in walk_kinds:
					seen[n] = true
					todo.append(n)
		if seen.size() != walk.size():
			_map_err(name, "rows", "%d walkable cells not connected to the rest" % (walk.size() - seen.size()))
	if typeof(doc["rooms"]) == TYPE_ARRAY:
		for room: Variant in doc["rooms"]:
			var rd: Dictionary = room if typeof(room) == TYPE_DICTIONARY else {}
			var rect: Variant = rd.get("rect", [])
			var inside: bool = typeof(rect) == TYPE_ARRAY and (rect as Array).size() == 4
			if inside:
				inside = int(rect[0]) >= 1 and int(rect[1]) >= 1 and int(rect[0]) + int(rect[2]) <= w - 1 and int(rect[1]) + int(rect[3]) <= h - 1
			if not inside:
				_map_err(name, "rooms." + str(rd.get("id", "")), "rect outside map")
	var sp: Dictionary = doc["spawns"] if typeof(doc["spawns"]) == TYPE_DICTIONARY else {}
	var used: Dictionary = {}
	var players: Array = sp.get("player", []) if typeof(sp.get("player")) == TYPE_ARRAY else []
	for i: int in players.size():
		if not _walkable(players[i], kinds, walk_kinds):
			_map_err(name, "spawns.player[%d]" % i, "cell %s is not walkable" % _cell_str(players[i]))
		_use_cell(name, players[i], used)
	var foes: Array = sp.get("enemies", []) if typeof(sp.get("enemies")) == TYPE_ARRAY else []
	for i: int in foes.size():
		var e: Dictionary = foes[i] if typeof(foes[i]) == TYPE_DICTIONARY else {}
		if not enemies.has(str(e.get("enemy", ""))):
			_map_err(name, "spawns.enemies[%d].enemy" % i, "unknown cqb_enemies id '%s'" % str(e.get("enemy", "")))
		if not _walkable(e.get("cell"), kinds, walk_kinds):
			_map_err(name, "spawns.enemies[%d]" % i, "cell %s is not walkable" % _cell_str(e.get("cell")))
		_use_cell(name, e.get("cell"), used)
		var patrol: Array = e.get("patrol", []) if typeof(e.get("patrol")) == TYPE_ARRAY else []
		for j: int in patrol.size():
			if not _walkable(patrol[j], kinds, walk_kinds):
				_map_err(name, "spawns.enemies[%d].patrol[%d]" % [i, j], "cell %s is not walkable" % _cell_str(patrol[j]))


static func _walkable(c: Variant, kinds: Dictionary, walk_kinds: Array) -> bool:
	if typeof(c) != TYPE_ARRAY or (c as Array).size() != 2:
		return false
	var v: Vector2i = Vector2i(int(c[0]), int(c[1]))
	return kinds.has(v) and str(kinds[v]) in walk_kinds


func _use_cell(name: String, c: Variant, used: Dictionary) -> void:
	if typeof(c) != TYPE_ARRAY:
		return
	var key: String = _cell_str(c)
	if used.has(key):
		_map_err(name, "spawns", "cell %s used twice" % key)
	used[key] = true


# --- ship rules and layouts (M2-02), mirror of tools/data_rules.py --------------------

func _ship_err(name: String, key: String, reason: String) -> void:
	errors.append("%s/%s.json: %s: %s" % [SHIP_DIR, name, key, reason])


func _is_num(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


func _is_int(v: Variant) -> bool:
	return _is_num(v) and float(v) == floorf(float(v))


func _check_ship_rules() -> void:
	if not _docs.has("ship_rules") or typeof(_docs["ship_rules"]) != TYPE_DICTIONARY:
		return
	var rules: Dictionary = _docs["ship_rules"]
	if rules.has("tick_hz") and int(rules.get("tick_hz", -1)) != CONFIRMED_TICK_HZ:
		_err("ship_rules", "tick_hz", "must be %d (confirmed v1.2.15)" % CONFIRMED_TICK_HZ)
	var flags: Variant = rules.get("auto_pause")
	if typeof(flags) == TYPE_DICTIONARY:
		var fd: Dictionary = flags
		for k: String in CONFIRMED_AUTO_PAUSE_FLAGS:
			if not fd.has(k):
				_err("ship_rules", "auto_pause.%s" % k, "missing field '%s'" % k)
			elif typeof(fd[k]) != TYPE_BOOL:
				_err("ship_rules", "auto_pause.%s" % k, "must be a bool")
		if fd.get("default_on") == false:
			_err("ship_rules", "auto_pause.default_on", "must be true (confirmed v1.2.15)")
	var outcomes: Variant = rules.get("outcomes")
	if typeof(outcomes) == TYPE_DICTIONARY:
		var od: Dictionary = outcomes
		for k: String in CONFIRMED_OUTCOMES:
			if not od.has(k):
				_err("ship_rules", "outcomes.%s" % k, "missing field '%s' (confirmed v1.2.15)" % k)


## A-05/A-11 floor plan: grid size, room rects, no overlap, links stay physical.
## A ship is one deck: every link must share a wall. Messages match tools/data_rules.py `_check_ship_layout`.
func _check_ship_layout(name: String, doc: Dictionary, room_by_id: Dictionary) -> void:
	var gw: int = -1
	var gh: int = -1
	if doc.has("grid"):
		var grid_v: Variant = doc["grid"]
		if typeof(grid_v) != TYPE_DICTIONARY:
			_ship_err(name, "grid", "must be an object")
		else:
			var grid: Dictionary = grid_v
			for key: String in ["w", "h"]:
				var mx: int = SHIP_GRID_MAX_W if key == "w" else SHIP_GRID_MAX_H
				if not grid.has(key):
					_ship_err(name, "grid.%s" % key, "missing field '%s'" % key)
				elif not _is_int(grid[key]) or int(grid[key]) < 1 or int(grid[key]) > mx:
					_ship_err(name, "grid.%s" % key, "must be an integer 1..%d" % mx)
				elif key == "w":
					gw = int(grid[key])
				else:
					gh = int(grid[key])
	var rects: Dictionary = {}
	var order: Array[String] = []
	for rid: String in room_by_id.keys():
		var room: Dictionary = room_by_id[rid]
		var ok: bool = true
		for spec: Array in [["x", 0], ["y", 0], ["w", 1], ["h", 1]]:
			var key: String = spec[0]
			var lo: int = spec[1]
			if room.has(key) and (not _is_int(room[key]) or float(room[key]) < lo):
				_ship_err(name, "rooms.%s.%s" % [rid, key], "must be an integer >= %d" % lo)
				ok = false
			elif not room.has(key):
				ok = false
		if not ok:
			continue
		var rect: Rect2i = ShipLayout.rect(room)
		rects[rid] = rect
		order.append(rid)
		if gw >= 0 and gh >= 0 and (rect.end.x > gw or rect.end.y > gh):
			_ship_err(name, "rooms.%s" % rid, "extends outside the %dx%d grid" % [gw, gh])
	for j: int in order.size():
		var rid_j: String = order[j]
		for k: int in j:
			var other: String = order[k]
			if ShipLayout.overlaps(rects[rid_j], rects[other]):
				_ship_err(name, "rooms.%s" % rid_j, "overlaps room '%s'" % other)
	for rid: String in order:
		var links_v: Variant = room_by_id[rid].get("links")
		if typeof(links_v) != TYPE_ARRAY:
			continue
		for link: Variant in links_v:
			var lid: String = str(link)
			if not rects.has(lid):
				continue
			var back_v: Variant = room_by_id[lid].get("links")
			if rid > lid and typeof(back_v) == TYPE_ARRAY:
				var back_has: bool = false
				for x: Variant in back_v:
					if str(x) == rid:
						back_has = true
				if back_has:
					continue  # the pair is reported once, from the smaller id
			if not ShipLayout.touches(rects[rid], rects[lid]):
				_ship_err(name, "rooms.%s.links" % rid, "room '%s' shares no wall" % lid)
	if doc.has("exterior"):
		_check_ship_exterior(name, doc["exterior"], rects, order, gw, gh)


static func _point_in_poly(pt: Vector2, poly: PackedVector2Array) -> bool:
	var inside: bool = false
	var n: int = poly.size()
	for i: int in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		if (a.y <= pt.y and pt.y < b.y) or (b.y <= pt.y and pt.y < a.y):
			if pt.x < a.x + (pt.y - a.y) / (b.y - a.y) * (b.x - a.x):
				inside = not inside
	return inside


func _ext_far(x: float, y: float, gw: int, gh: int) -> bool:
	return gw >= 0 and gh >= 0 and (x < -EXT_MARGIN or y < -EXT_MARGIN or x > gw + EXT_MARGIN or y > gh + EXT_MARGIN)


## A-12 exterior: the painted silhouette. Visual only; the sim never reads it.
## Messages match tools/data_rules.py `_check_ship_exterior`.
func _check_ship_exterior(name: String, ext_v: Variant, rects: Dictionary, order: Array[String], gw: int, gh: int) -> void:
	if typeof(ext_v) != TYPE_DICTIONARY:
		_ship_err(name, "exterior", "must be an object")
		return
	var ext: Dictionary = ext_v
	if ext.has("livery"):
		var lv: Variant = ext["livery"]
		var hex_ok: bool = typeof(lv) == TYPE_STRING and (lv as String).length() == 7 and (lv as String).begins_with("#") and (lv as String).substr(1).is_valid_hex_number()
		if not hex_ok:
			_ship_err(name, "exterior.livery", "must be a #rrggbb colour")
	var poly: PackedVector2Array = PackedVector2Array()
	if not ext.has("outline"):
		_ship_err(name, "exterior.outline", "missing field 'outline'")
	elif typeof(ext["outline"]) != TYPE_ARRAY:
		_ship_err(name, "exterior.outline", "must be an array")
	else:
		var outline: Array = ext["outline"]
		for i: int in outline.size():
			var pt: Variant = outline[i]
			if typeof(pt) != TYPE_ARRAY or (pt as Array).size() != 2 or not _is_num((pt as Array)[0]) or not _is_num((pt as Array)[1]):
				_ship_err(name, "exterior.outline[%d]" % i, "must be [x, y] numbers")
				continue
			var v: Vector2 = Vector2(float((pt as Array)[0]), float((pt as Array)[1]))
			if _ext_far(v.x, v.y, gw, gh):
				_ship_err(name, "exterior.outline[%d]" % i, "lies more than %d cells outside the grid" % EXT_MARGIN)
			poly.append(v)
		if outline.size() < 3:
			_ship_err(name, "exterior.outline", "needs at least 3 points")
		elif poly.size() == outline.size():
			for rid: String in order:
				var r: Rect2i = rects[rid]
				var e: float = 0.01
				var x: float = float(r.position.x)
				var y: float = float(r.position.y)
				var w: float = float(r.size.x)
				var h: float = float(r.size.y)
				var probes: Array[Vector2] = [Vector2(x + e, y + e), Vector2(x + w - e, y + e), Vector2(x + e, y + h - e), Vector2(x + w - e, y + h - e), Vector2(x + w / 2.0, y + h / 2.0)]
				for q: Vector2 in probes:
					if not _point_in_poly(q, poly):
						_ship_err(name, "exterior.outline", "does not cover room '%s'" % rid)
						break
	var mods_v: Variant = ext.get("modules", [])
	if typeof(mods_v) != TYPE_ARRAY:
		_ship_err(name, "exterior.modules", "must be an array")
		return
	var mods: Array = mods_v
	for i2: int in mods.size():
		var key: String = "exterior.modules[%d]" % i2
		if typeof(mods[i2]) != TYPE_DICTIONARY:
			_ship_err(name, key, "must be an object")
			continue
		var m: Dictionary = mods[i2]
		var kind: String = str(m.get("kind", "None"))
		if not ShipExterior.EXT_KINDS.has(kind) or typeof(m.get("kind")) != TYPE_STRING:
			_ship_err(name, "%s.kind" % key, "unknown kind '%s'" % kind)
			continue
		var need: Array = [["x", false], ["y", false], ["w", true], ["h", true]]
		if kind == "turret":
			need = [["x", false], ["y", false], ["r", true], ["len", true]]
		elif kind == "antenna":
			need = [["x", false], ["y", false], ["x2", false], ["y2", false]]
		var ok: bool = true
		for spec: Array in need:
			var f: String = spec[0]
			var pos: bool = spec[1]
			if not m.has(f):
				_ship_err(name, "%s.%s" % [key, f], "missing field '%s'" % f)
				ok = false
			elif not _is_num(m[f]) or (pos and float(m[f]) <= 0.0):
				_ship_err(name, "%s.%s" % [key, f], "must be a number > 0" if pos else "must be a number")
				ok = false
		if kind in ["engine", "radiator", "turret"] and not EXT_DIRS.has(str(m.get("dir", ""))):
			_ship_err(name, "%s.dir" % key, "must be one of n, s, e, w")
		if kind == "radiator" and not (_is_num(m.get("reach")) and float(m.get("reach")) > 0.0):
			_ship_err(name, "%s.reach" % key, "must be a number > 0")
		for f2: String in ["barrels", "struts"]:
			if m.has(f2) and not (_is_int(m[f2]) and int(m[f2]) >= 1 and int(m[f2]) <= 4):
				_ship_err(name, "%s.%s" % [key, f2], "must be an integer 1..4")
		if kind == "patch" and not EXT_TONES.has(str(m.get("tone", "rust"))):
			_ship_err(name, "%s.tone" % key, "must be one of " + ", ".join(EXT_TONES))
		if kind == "livery" and not EXT_STYLES.has(str(m.get("style", "band"))):
			_ship_err(name, "%s.style" % key, "must be one of " + ", ".join(EXT_STYLES))
		if ok and EXT_RECT_KINDS.has(kind):
			var mx: float = float(m["x"])
			var my: float = float(m["y"])
			if _ext_far(mx, my, gw, gh) or _ext_far(mx + float(m["w"]), my + float(m["h"]), gw, gh):
				_ship_err(name, key, "lies more than %d cells outside the grid" % EXT_MARGIN)


func _check_ships() -> void:
	var dir: String = source_dir.path_join(SHIP_DIR)
	var names: Array[String] = []
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				names.append(f.get_basename())
	names.sort()
	if names.is_empty():
		errors.append("%s/: (dir): no ship files" % SHIP_DIR)
		return
	var systems_by_id: Dictionary = _items.get("ship_systems", {})
	var weapons_by_id: Dictionary = _items.get("weapons", {})
	for name: String in names:
		var json: JSON = JSON.new()
		if json.parse(FileAccess.get_file_as_string(dir.path_join(name + ".json"))) != OK:
			_ship_err(name, "(file)", "invalid JSON at line %d" % json.get_error_line())
			continue
		if typeof(json.data) != TYPE_DICTIONARY:
			_ship_err(name, "(file)", "top level must be an object")
			continue
		var doc: Dictionary = json.data
		_ships[name] = doc
		if typeof(doc.get("_meta")) != TYPE_DICTIONARY:
			_ship_err(name, "_meta", "missing object")
		else:
			if str(doc["_meta"].get("schema", "")) != "ship":
				_ship_err(name, "_meta.schema", "expected 'ship', got '%s'" % str(doc["_meta"].get("schema", "")))
			var sv: Variant = doc["_meta"].get("schema_version")
			if int(sv if _is_num(sv) else -1) != SCHEMA_VERSION:
				_ship_err(name, "_meta.schema_version", "expected %d, got %s" % [SCHEMA_VERSION, str(doc["_meta"].get("schema_version", ""))])
		for field: String in SHIP_FIELDS:
			if not doc.has(field):
				_ship_err(name, field, "missing field '%s'" % field)
		if doc.has("id") and str(doc["id"]) != name:
			_ship_err(name, "id", "must match file name '%s', got '%s'" % [name, str(doc.get("id", ""))])
		if doc.has("name_key") and not _KEY_RE.search(str(doc["name_key"])):
			_ship_err(name, "name_key", "'%s' must be UPPER_SNAKE_CASE" % str(doc["name_key"]))
		if name == "sparrow":
			for field: String in CONFIRMED_SPARROW.keys():
				if doc.has(field) and int(doc.get(field, -1)) != int(CONFIRMED_SPARROW[field]):
					_ship_err(name, field, "must be %s (confirmed v1.2.15)" % str(int(CONFIRMED_SPARROW[field])))
		var rooms_v: Variant = doc.get("rooms")
		var room_by_id: Dictionary = {}
		if typeof(rooms_v) != TYPE_ARRAY:
			if doc.has("rooms"):
				_ship_err(name, "rooms", "must be an array")
		else:
			var rooms: Array = rooms_v
			for i: int in rooms.size():
				if typeof(rooms[i]) != TYPE_DICTIONARY:
					_ship_err(name, "rooms[%d]" % i, "must be an object")
					continue
				var room: Dictionary = rooms[i]
				var rid: String = str(room.get("id", ""))
				if not room.has("id") or rid.is_empty():
					_ship_err(name, "rooms[%d].id" % i, "missing field 'id'")
					continue
				if not _ID_RE.search(rid):
					_ship_err(name, "rooms.%s" % rid, "'%s' must be lower_snake_case" % rid)
				if room_by_id.has(rid):
					_ship_err(name, "rooms.%s" % rid, "duplicate id")
				room_by_id[rid] = room
				for field: String in ROOM_FIELDS:
					if not room.has(field):
						_ship_err(name, "rooms.%s.%s" % [rid, field], "missing field '%s'" % field)
				if room.has("name_key") and not _KEY_RE.search(str(room["name_key"])):
					_ship_err(name, "rooms.%s.name_key" % rid, "'%s' must be UPPER_SNAKE_CASE" % str(room["name_key"]))
				if room.has("deck"):
					_ship_err(name, "rooms.%s.deck" % rid, "removed field: a ship is one deck (A-11)")
				if room.has("system") and not systems_by_id.has(str(room["system"])):
					_ship_err(name, "rooms.%s.system" % rid, "unknown ship_systems id '%s'" % str(room["system"]))
			for rid: String in room_by_id.keys():
				var room: Dictionary = room_by_id[rid]
				var links_v: Variant = room.get("links")
				if room.has("links") and typeof(links_v) != TYPE_ARRAY:
					_ship_err(name, "rooms.%s.links" % rid, "must be an array")
					continue
				if typeof(links_v) != TYPE_ARRAY:
					continue
				for link: Variant in links_v:
					var lid: String = str(link)
					if not room_by_id.has(lid):
						_ship_err(name, "rooms.%s.links" % rid, "unknown room id '%s'" % lid)
					else:
						var back_v: Variant = room_by_id[lid].get("links")
						var backs: Array = back_v if typeof(back_v) == TYPE_ARRAY else []
						var found: bool = false
						for x: Variant in backs:
							if str(x) == rid:
								found = true
						if not found:
							_ship_err(name, "rooms.%s.links" % rid, "room '%s' does not link back" % lid)
			if not room_by_id.is_empty():
				var start: String = str(room_by_id.keys()[0])
				var seen: Dictionary = {start: true}
				var queue: Array[String] = [start]
				while not queue.is_empty():
					var cur: String = queue.pop_front()
					var links_v: Variant = room_by_id[cur].get("links", [])
					if typeof(links_v) != TYPE_ARRAY:
						continue
					for link: Variant in links_v:
						var lid: String = str(link)
						if room_by_id.has(lid) and not seen.has(lid):
							seen[lid] = true
							queue.append(lid)
				if seen.size() != room_by_id.size():
					_ship_err(name, "rooms", "graph is not connected")
			_check_ship_layout(name, doc, room_by_id)
		var systems_v: Variant = doc.get("systems")
		var used_rooms: Dictionary = {}
		if typeof(systems_v) != TYPE_ARRAY:
			if doc.has("systems"):
				_ship_err(name, "systems", "must be an array")
		else:
			var systems: Array = systems_v
			for i: int in systems.size():
				if typeof(systems[i]) != TYPE_DICTIONARY:
					_ship_err(name, "systems[%d]" % i, "must be an object")
					continue
				var entry: Dictionary = systems[i]
				var rid: String = str(entry.get("room", ""))
				var sid: String = str(entry.get("system", ""))
				if not entry.has("room"):
					_ship_err(name, "systems[%d].room" % i, "missing field 'room'")
				elif not room_by_id.has(rid):
					_ship_err(name, "systems[%d].room" % i, "unknown room id '%s'" % rid)
				if not entry.has("system"):
					_ship_err(name, "systems[%d].system" % i, "missing field 'system'")
				elif not systems_by_id.has(sid):
					_ship_err(name, "systems[%d].system" % i, "unknown ship_systems id '%s'" % sid)
				if not rid.is_empty():
					if used_rooms.has(rid):
						_ship_err(name, "systems[%d].room" % i, "room '%s' already has a system" % rid)
					used_rooms[rid] = true
				if entry.has("level") and systems_by_id.has(sid):
					var lvl: int = int(entry.get("level", -1))
					var mx: int = int(systems_by_id[sid].get("max_level", 0))
					if lvl < 1 or (mx != 0 and lvl > mx):
						_ship_err(name, "systems[%d].level" % i, "must be 1..%d" % mx)
		var loadout_v: Variant = doc.get("loadout")
		if typeof(loadout_v) != TYPE_ARRAY:
			if doc.has("loadout"):
				_ship_err(name, "loadout", "must be an array")
		else:
			var loadout: Array = loadout_v
			var slots: int = int(doc.get("weapon_slots", -1))
			if slots >= 0 and loadout.size() > slots:
				_ship_err(name, "loadout", "has %d weapons but weapon_slots is %d" % [loadout.size(), slots])
			for i: int in loadout.size():
				if typeof(loadout[i]) != TYPE_DICTIONARY:
					_ship_err(name, "loadout[%d]" % i, "must be an object")
					continue
				var entry: Dictionary = loadout[i]
				var rid: String = str(entry.get("room", ""))
				var wid: String = str(entry.get("weapon", ""))
				if not entry.has("room"):
					_ship_err(name, "loadout[%d].room" % i, "missing field 'room'")
				elif not room_by_id.has(rid):
					_ship_err(name, "loadout[%d].room" % i, "unknown room id '%s'" % rid)
				if not entry.has("weapon"):
					_ship_err(name, "loadout[%d].weapon" % i, "missing field 'weapon'")
				elif not weapons_by_id.has(wid):
					_ship_err(name, "loadout[%d].weapon" % i, "unknown weapons id '%s'" % wid)
				elif room_by_id.has(rid):
					var need: String = str(weapons_by_id[wid].get("system", ""))
					var have: String = str(room_by_id[rid].get("system", ""))
					if not need.is_empty() and not have.is_empty() and need != have:
						_ship_err(name, "loadout[%d].room" % i, "weapon '%s' requires system '%s'" % [wid, need])

