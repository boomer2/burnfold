class_name DataRegistry
extends RefCounted
## Loads and validates every data/*.json file and offers id lookups (M0-04).
## Pure logic: no Node or scene dependencies, so tests and headless sims can use it directly.
## Rules mirror docs/data_schema.md and tools/validate_data.py. Each error reads "file: key: reason".
## M0-05: Python and Godot must report the SAME errors for every fixture; the shared golden list is
## tests/fixtures/expected_errors.json (checked by test_data_registry.gd and tools/tests/).

const SCHEMA_VERSION: int = 1

## Files that hold an `items` array, and the fields every item must have.
const ITEM_FILES: Dictionary = {
	"ship_systems": ["id", "name_key", "category", "max_level", "power_per_level", "mvp"],
	"weapons": ["id", "name_key", "type", "system", "power", "charge_sec", "damage", "pdc_interceptable", "mvp"],
	"crew_species": ["id", "name_key", "recruitable", "mvp", "spawn_weight", "speech", "interjection_ids"],
	"crew_traits": ["id", "name_key", "desc_key", "polarity", "effects", "species_allowed", "mvp"],
	"contracts": ["id", "name_key", "outcome_multipliers", "mvp"],
	"factions": ["id", "name_key", "kind", "mvp"],
}
## Files that are a single rules object (no `items`), and their required top-level blocks.
const RULE_FILES: Dictionary = {
	"notoriety": ["range", "stages", "increases", "decreases", "inspection"],
	"cqb_rules": ["time", "squad", "grid", "action_points", "downed", "recall_beacon", "breach", "decompression"],
}
## Expected `_meta.schema` per file.
const SCHEMA_NAMES: Dictionary = {
	"ship_systems": "ship_system", "weapons": "weapon", "crew_species": "crew_species",
	"crew_traits": "crew_trait", "contracts": "contract_type", "factions": "faction",
	"notoriety": "notoriety_rules", "cqb_rules": "cqb_rules",
}
## Allowed values for enum fields (file -> field -> values). Keep in sync with docs/data_schema.md.
const ENUMS: Dictionary = {
	"ship_systems": {"category": ["hull", "subsystem", "system"]},
	"weapons": {"type": ["emp_torpedo", "railgun", "torpedo"]},
	"crew_species": {"speech": ["common", "common_no_humor", "common_with_interjections", "interjection_only", "pictograph_only"]},
	"crew_traits": {"polarity": ["flavor", "mixed", "negative", "positive"]},
	"factions": {"kind": ["government", "guild", "syndicate"]},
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

static var _ID_RE: RegEx = RegEx.create_from_string("^[a-z][a-z0-9_]*$")
static var _KEY_RE: RegEx = RegEx.create_from_string("^[A-Z][A-Z0-9_]*$")

var errors: Array[String] = []
var source_dir: String = ""

var _docs: Dictionary = {}   # file stem -> full parsed Dictionary
var _items: Dictionary = {}  # file stem -> { id -> item Dictionary }


## Loads every required file from `dir_path` and validates it. Returns true when there are no errors.
func load_dir(dir_path: String) -> bool:
	errors.clear()
	_docs.clear()
	_items.clear()
	source_dir = dir_path
	for stem: String in ITEM_FILES.keys() + RULE_FILES.keys():
		_load_file(stem)
	_check_items()
	_check_rules()
	_check_references()
	_check_confirmed_values()
	return errors.is_empty()


func is_valid() -> bool:
	return errors.is_empty() and not _docs.is_empty()


## Number of data files that parsed (8 when everything is present).
func file_count() -> int:
	return _docs.size()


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
		if typeof(doc["_meta"].get("schema_version")) != TYPE_FLOAT and typeof(doc["_meta"].get("schema_version")) != TYPE_INT \
				or int(doc["_meta"]["schema_version"]) != SCHEMA_VERSION:
			_err(stem, "_meta.schema_version", "expected %d, got %s" % [SCHEMA_VERSION, _fmt(doc["_meta"].get("schema_version"))])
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
