class_name SeededRng
extends RefCounted
## Deterministic RNG service (M0-06). One career seed -> one independent stream per purpose.
## Using one stream never changes another stream's sequence. Never call global randi()/randf()
## in game code: tests/unit/test_rng.gd scans game/ and fails on them.
## Stream seeds are derived by XOR with fixed salts (no overflow, engine independent);
## each stream is a Godot RandomNumberGenerator (PCG32), stable within the pinned Godot 4.7.2.

const STREAMS: Array[String] = ["galaxy", "contracts", "combat", "cqb", "loot", "events"]
## Fixed 62-bit salts, one per stream. Changing them changes every generated career: don't.
const SALTS: Dictionary = {
	"galaxy": 0x2545F4914F6CDD1D,
	"contracts": 0x1B873593A54FF53A,
	"combat": 0x27D4EB2F165667C5,
	"cqb": 0x0C2B2AE35A2B0F6D,
	"loot": 0x3C6EF372FE94F82B,
	"events": 0x1F83D9AB5BE0CD19,
}
const STATE_VERSION: int = 1

var career_seed: int = 0
var _streams: Dictionary = {}  # name -> RandomNumberGenerator


func _init(seed_value: int = 0) -> void:
	setup(seed_value)


## Resets every stream from one career seed.
func setup(seed_value: int) -> void:
	career_seed = seed_value
	_streams.clear()
	for name: String in STREAMS:
		var r: RandomNumberGenerator = RandomNumberGenerator.new()
		r.seed = seed_value ^ int(SALTS[name])
		_streams[name] = r


## A fresh career seed from the clock (the only non-deterministic entry point).
static func make_career_seed() -> int:
	return (Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0)) & 0x7FFFFFFFFFFFFFFF


func has_stream(name: String) -> bool:
	return _streams.has(name)


func stream(name: String) -> RandomNumberGenerator:
	if not _streams.has(name):
		push_error("SeededRng: unknown stream '%s' (known: %s)" % [name, ", ".join(STREAMS)])
		return null
	return _streams[name]


func next_int(name: String) -> int:
	var r: RandomNumberGenerator = stream(name)
	return 0 if r == null else int(r.randi())


func next_float(name: String) -> float:
	var r: RandomNumberGenerator = stream(name)
	return 0.0 if r == null else r.randf()


func int_range(name: String, from: int, to: int) -> int:
	var r: RandomNumberGenerator = stream(name)
	return from if r == null else r.randi_range(from, to)


func float_range(name: String, from: float, to: float) -> float:
	var r: RandomNumberGenerator = stream(name)
	return from if r == null else r.randf_range(from, to)


## True with probability pct/100.
func chance_pct(name: String, pct: float) -> bool:
	return next_float(name) * 100.0 < pct


func pick(name: String, items: Array) -> Variant:
	if items.is_empty():
		push_error("SeededRng.pick: empty array (stream '%s')" % name)
		return null
	return items[int_range(name, 0, items.size() - 1)]


## Index chosen by non-negative weights; -1 if all weights are zero.
func weighted_index(name: String, weights: Array) -> int:
	var total: float = 0.0
	for w: Variant in weights:
		total += maxf(0.0, float(w))
	if total <= 0.0:
		return -1
	var roll: float = next_float(name) * total
	for i: int in weights.size():
		roll -= maxf(0.0, float(weights[i]))
		if roll < 0.0:
			return i
	return weights.size() - 1


## Deterministic Fisher-Yates shuffle (returns a new array).
func shuffled(name: String, items: Array) -> Array:
	var out: Array = items.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = int_range(name, 0, i)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## JSON-safe state. 64-bit ints are stored as strings because JSON numbers are doubles.
func get_state() -> Dictionary:
	var streams: Dictionary = {}
	for name: String in STREAMS:
		var r: RandomNumberGenerator = _streams[name]
		streams[name] = {"seed": str(r.seed), "state": str(r.state)}
	return {"version": STATE_VERSION, "career_seed": str(career_seed), "streams": streams}


func set_state(state: Dictionary) -> bool:
	if int(state.get("version", -1)) != STATE_VERSION or typeof(state.get("streams")) != TYPE_DICTIONARY:
		push_error("SeededRng.set_state: unsupported or malformed state")
		return false
	setup(str(state.get("career_seed", "0")).to_int())
	for name: String in STREAMS:
		var s: Dictionary = state["streams"].get(name, {})
		if s.is_empty():
			push_error("SeededRng.set_state: missing stream '%s'" % name)
			return false
		var r: RandomNumberGenerator = _streams[name]
		r.seed = str(s["seed"]).to_int()
		r.state = str(s["state"]).to_int()
	return true
