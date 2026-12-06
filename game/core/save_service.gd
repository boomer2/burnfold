class_name SaveService
extends RefCounted
## Save system stub (M0-08). One JSON file per save:
##   save_version, saved_at (UTC), ironman, career_seed, rng_state (SeededRng), time_state (GameTime), payload.
## Saving is refused while in combat (UI_SAVE_BLOCKED_COMBAT). Older saves go through migration_hook.
## No Node dependencies: the `Saves` autoload wraps this for scenes.

## v2 (R21, 2026-12-06): payload.crew[] members carry "implants" {head, torso, arms, legs} (implant id or "")
## and "implants_off" (slots switched off by rejection, R19). v1 saves migrate built in (migrate_v1_to_v2).
## Part HP is battle-only and lasting injuries are deferred, so neither is saved.
## v3 (2026-12-06, station + bounty saves): payload.bounty (BountyCareer.to_dict) holds the wallet, notoriety, the
## accepted contract, the current stop's board and the completed contracts. Saves without it start a fresh bounty
## career for the saved seed (migrate_v2_to_v3 only bumps the version).
const SAVE_VERSION: int = 3
const IMPLANT_SLOTS: Array[String] = ["head", "torso", "arms", "legs"]
const ERR_BLOCKED_COMBAT: String = "UI_SAVE_BLOCKED_COMBAT"  # localization key (strings.csv)
# Internal error codes (UI strings for these come with the save/load screen, not M0):
const ERR_IO: String = "save_io_failed"
const ERR_CORRUPT: String = "save_corrupt"
const ERR_TOO_NEW: String = "save_version_too_new"
const ERR_NO_MIGRATION: String = "save_migration_missing"
const ERR_MIGRATION_FAILED: String = "save_migration_failed"

## True while ship combat or CQB is running. Set by the combat scenes.
var in_combat: bool = false
## Ironman placeholder: stored in the save. Rules (single slot, save on quit only) are decided later.
var ironman: bool = false
## func(old_save: Dictionary, from_version: int) -> Dictionary  (must return save_version == SAVE_VERSION)
var migration_hook: Callable = Callable()
## func() -> String. Injectable so tests get a fixed date.
var clock_source: Callable = func() -> String: return Time.get_datetime_string_from_system(true) + "Z"


func can_save() -> bool:
	return not in_combat


## Builds the save dictionary without writing it.
func build(rng: SeededRng, game_time: GameTime, payload: Dictionary = {}) -> Dictionary:
	return {
		"save_version": SAVE_VERSION,
		"saved_at": String(clock_source.call()),
		"ironman": ironman,
		"career_seed": str(rng.career_seed),
		"rng_state": rng.get_state(),
		"time_state": game_time.get_state() if game_time != null else {},
		"payload": payload.duplicate(true),
	}


## Writes atomically (temp file + rename). Returns {ok, error_key, path}.
func save_to(path: String, rng: SeededRng, game_time: GameTime, payload: Dictionary = {}) -> Dictionary:
	if in_combat:
		return {"ok": false, "error_key": ERR_BLOCKED_COMBAT, "path": path}
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("SaveService: cannot write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return {"ok": false, "error_key": ERR_IO, "path": path}
	f.store_string(JSON.stringify(build(rng, game_time, payload), "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(tmp, path) != OK:
		push_error("SaveService: cannot move %s to %s" % [tmp, path])
		return {"ok": false, "error_key": ERR_IO, "path": path}
	return {"ok": true, "error_key": "", "path": path}


## Reads and (if needed) migrates a save. Returns {ok, error_key, data}.
func load_from(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error_key": ERR_IO, "data": {}}
	var json: JSON = JSON.new()  # JSON.new().parse() reports errors quietly (parse_string() logs them)
	var parsed: Variant = null
	if json.parse(FileAccess.get_file_as_string(path)) == OK:
		parsed = json.data
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("save_version"):
		push_error("SaveService: %s is not a valid save file" % path)
		return {"ok": false, "error_key": ERR_CORRUPT, "data": {}}
	return migrate(parsed as Dictionary)


## Brings a save dictionary to SAVE_VERSION. Older -> migration_hook; newer -> refused.
func migrate(data: Dictionary) -> Dictionary:
	var version: int = int(data.get("save_version", 0))
	if version == SAVE_VERSION:
		return {"ok": true, "error_key": "", "data": data}
	if version > SAVE_VERSION:
		push_error("SaveService: save_version %d is newer than this build (%d)" % [version, SAVE_VERSION])
		return {"ok": false, "error_key": ERR_TOO_NEW, "data": {}}
	if version == 1 and not migration_hook.is_valid():
		return {"ok": true, "error_key": "", "data": migrate_v2_to_v3(migrate_v1_to_v2(data.duplicate(true)))}
	if version == 2 and not migration_hook.is_valid():
		return {"ok": true, "error_key": "", "data": migrate_v2_to_v3(data.duplicate(true))}
	if not migration_hook.is_valid():
		push_error("SaveService: save_version %d needs migration but no hook is set" % version)
		return {"ok": false, "error_key": ERR_NO_MIGRATION, "data": {}}
	var migrated: Variant = migration_hook.call(data.duplicate(true), version)
	if not (migrated is Dictionary) or int((migrated as Dictionary).get("save_version", -1)) != SAVE_VERSION:
		push_error("SaveService: migration from save_version %d failed" % version)
		return {"ok": false, "error_key": ERR_MIGRATION_FAILED, "data": {}}
	return {"ok": true, "error_key": "", "data": migrated}


## Built-in v2 -> v3 step: nothing to convert (payload.bounty is optional), so only the version moves.
static func migrate_v2_to_v3(data: Dictionary) -> Dictionary:
	data["save_version"] = 3
	return data


## Built-in v1 -> v2 step (R21): every payload.crew member gets empty implants and implants_off.
static func migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	var payload: Variant = data.get("payload", {})
	if payload is Dictionary and (payload as Dictionary).get("crew") is Array:
		for m: Variant in payload["crew"]:
			if not m is Dictionary:
				continue
			var cur: Variant = (m as Dictionary).get("implants", {})
			var lo: Dictionary = cur if cur is Dictionary else {}
			for s: String in IMPLANT_SLOTS:
				lo[s] = str(lo.get(s, ""))
			m["implants"] = lo
			if not (m as Dictionary).get("implants_off") is Array:
				m["implants_off"] = []
	data["save_version"] = 2
	return data


## Quick look at a save without migrating or applying it (debug screen, slot lists).
## Returns {exists: bool, ok: bool, save_version, saved_at, career_seed, ironman}.
func peek(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "ok": false}
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not (json.data is Dictionary):
		return {"exists": true, "ok": false}
	var d: Dictionary = json.data
	return {
		"exists": true,
		"ok": d.has("save_version"),
		"save_version": int(d.get("save_version", 0)),
		"saved_at": str(d.get("saved_at", "")),
		"career_seed": str(d.get("career_seed", "")),
		"ironman": bool(d.get("ironman", false)),
	}


## Restores RNG and game time from a loaded save. Returns false if the RNG state is invalid.
func apply(data: Dictionary, rng: SeededRng, game_time: GameTime) -> bool:
	if not rng.set_state(data.get("rng_state", {})):
		return false
	if game_time != null:
		game_time.set_state(data.get("time_state", {}))
	ironman = bool(data.get("ironman", false))
	return true
