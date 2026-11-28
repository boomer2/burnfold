class_name ShotSfx
extends Node
## ISO-8d: plays the short shot sounds (audio/sfx/*.wav, made by tools/gen_sfx.py from
## tools/sfx_params.json). A tiny pool of AudioStreamPlayers on the Master bus, quiet, with a
## minimum gap per sound so a volley never stacks. Playback never reads or writes game state.

const DIR: String = "res://audio/sfx/"
## Per-sound level in dB (the files are normalised to the same peak).
const LEVEL_DB: Dictionary = {
	"pdc_fire": -17.0, "rail_fire": -15.0, "torp_launch": -17.0, "hit": -15.0,
	"explosion": -13.0, "miss": -22.0, "pop": -17.0, "cqb_shot": -16.0,
}
const POOL: int = 6
const MIN_GAP_MSEC: int = 45

var enabled: bool = true
## Names played so far (tests and the debug log read it); capped.
var played: Array[String] = []
var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _last_msec: Dictionary = {}
var _next: int = 0


static func names() -> Array:
	return LEVEL_DB.keys()


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a == "--no-sfx":
			enabled = false
	for i: int in POOL:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Play one sound by name. Returns true when a player was started.
func play(sound: String) -> bool:
	if not enabled or not LEVEL_DB.has(sound) or _players.is_empty():
		return false
	var now: int = Time.get_ticks_msec()
	if now - int(_last_msec.get(sound, -100000)) < MIN_GAP_MSEC:
		return false
	_last_msec[sound] = now
	if not _streams.has(sound):
		_streams[sound] = load(DIR + sound + ".wav") as AudioStream
	var st: AudioStream = _streams[sound] as AudioStream
	if st == null:
		return false
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = st
	p.volume_db = float(LEVEL_DB[sound])
	p.play()
	played.append(sound)
	if played.size() > 64:
		played.remove_at(0)
	return true
