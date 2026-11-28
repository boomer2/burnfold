class_name BoardFeel
extends RefCounted
## ISO-8d game-feel (ideas from the Apache-2.0 game-feel skill, original numbers): a short
## hit-stop and a trauma-based board shake on a big hit. Visual only. It never changes the
## sim, never uses the sim RNG, and never sets Engine.time_scale (that would stall the sim
## and input). Hit-stop zeros the visual delta fed to FX and board animation for STOP_SEC;
## shake is summed sines under a decaying trauma^2, snapped to whole pixels, at most MAX_PX.

const STOP_SEC: float = 0.05
const DECAY: float = 5.0
const TRAUMA_LARGE: float = 1.0
const MAX_PX: int = 3
const FREQ_X: float = 1.7
const FREQ_Y: float = 2.3
const RATE: float = 30.0
const SETTINGS_SECTION: String = "general"
const SETTINGS_KEY: String = "shake"


var enabled: bool = true
var trauma: float = 0.0
var stop_left: float = 0.0
var _t: float = 0.0
var _phase: float = 0.0


## Off when the command line has `--no-shake`, or when user://settings.cfg sets [general] shake=false.
static func enabled_from_env() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a == "--no-shake":
			return false
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK and cfg.has_section_key(SETTINGS_SECTION, SETTINGS_KEY):
		return bool(cfg.get_value(SETTINGS_SECTION, SETTINGS_KEY, true))
	return true


func _init() -> void:
	enabled = enabled_from_env()


## A big hit. Trauma stacks; a stop already running is left alone (a second hit does not
## extend the freeze).
func punch(amount: float = TRAUMA_LARGE) -> void:
	if not enabled:
		return
	trauma = clampf(trauma + amount, 0.0, 1.0)
	if stop_left <= 0.0:
		stop_left = STOP_SEC
	_phase += 1.7


## Advance with real time: shake keeps decaying during hit-stop, and the stop itself counts
## down in real time too.
func tick(real_dt: float) -> void:
	var dt: float = maxf(0.0, real_dt)
	if stop_left > 0.0:
		stop_left = maxf(0.0, stop_left - dt)
	if trauma <= 0.0:
		trauma = 0.0
		return
	trauma = maxf(trauma - DECAY * dt, 0.0)
	_t += dt * RATE
	if trauma == 0.0:
		_t = 0.0


## Delta to feed FX and board animation. Zero during an enabled hit-stop; the sim and input
## keep the raw frame delta.
func visual_delta(delta: float) -> float:
	if enabled and stop_left > 0.0:
		return 0.0
	return delta


## Whole-pixel board offset. Zero when disabled, at rest, or when trauma has decayed.
func offset() -> Vector2i:
	if not enabled or trauma <= 0.0:
		return Vector2i.ZERO
	var shake: float = trauma * trauma
	var x: float = sin((_t + _phase) * FREQ_X) * float(MAX_PX) * shake
	var y: float = sin((_t + _phase) * FREQ_Y) * float(MAX_PX) * shake
	return Vector2i(roundi(x), roundi(y))
