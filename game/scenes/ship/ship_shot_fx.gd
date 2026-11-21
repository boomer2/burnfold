class_name ShipShotFx
extends RefCounted
## ISO-8d: shot effects over the two ship boards. Visual only: each frame it reads the sim's
## weapon state (mount charge, shots in flight, hull) and never changes it.
##  * A shot leaves its mount: muzzle flash on the mount room and a slug that crosses the screen
##    to the targeted room. Screen flight takes at least SLUG_SEC (rail shots resolve in one sim
##    tick), longer when the sim flight is longer (torpedoes), and waits for the sim to resolve.
##  * Arrival: if the defender's hull went down when the shot resolved, a hit burst; otherwise
##    the slug overshoots the room and fades (miss or intercepted).
##  * A mount whose charge drops from full with no shot in flight (a weapon that resolves at
##    once) gets the same flash and slug, already resolved.

const FULL: int = 1000
const FLASH_SEC: float = 0.12
const SLUG_SEC: float = 0.3
const IMPACT_SEC: float = 0.36
const MISS_SEC: float = 0.22
const MISS_OVERSHOOT: float = 16.0
const SLUG: Color = Color(1.0, 0.93, 0.7)
const TRAIL: Color = Color(1.0, 0.62, 0.22)
const BURST: Color = Color(1.0, 0.55, 0.15)

## Short effects: {kind: "flash"|"impact"|"miss", a, b, t, dur}
var fx: Array[Dictionary] = []
## Slugs: key -> {side, from, target, t, dur, resolved, hit}
var slugs: Dictionary = {}
var _charge: Dictionary = {}   # "side:room" -> last charge_milli
var _target: Dictionary = {}   # "side:room" -> last target room
var _hull: Dictionary = {}     # side -> last hull
var _ready: bool = false
var _seen: Dictionary = {}     # shot keys already seen (in flight now)
var _seq: int = 0


static func other(side: String) -> String:
	return "enemy" if side == "player" else "player"


## One frame. `pos` is Callable(side, room) -> Vector2 on screen (Vector2.INF when unknown).
func observe(combat: ShipCombat, pos: Callable, delta: float) -> void:
	_age(delta, pos)
	if combat == null or combat.player == null or combat.enemy == null:
		return
	var hz: float = float(maxi(1, combat.tick_hz))
	var hull_now: Dictionary = {"player": combat.player.hull, "enemy": combat.enemy.hull}
	for side: String in ["player", "enemy"]:
		var wpn: ShipWeapons = combat.player_weapons if side == "player" else combat.enemy_weapons
		if wpn == null:
			continue
		var d: String = other(side)
		var dropped: bool = _ready and int(hull_now[d]) < int(_hull.get(d, hull_now[d]))
		var st: Dictionary = wpn.state_dict()
		# Mounts that fired since the last frame: charge fell from full.
		var fired: Array[Dictionary] = []
		for mv: Variant in st.get("mounts", []):
			var m: Dictionary = mv
			var key: String = "%s:%s" % [side, str(m["room"])]
			var ch: int = int(m.get("charge_milli", 0))
			if str(m.get("target", "")) != "":
				_target[key] = str(m["target"])
			if _ready and int(_charge.get(key, ch)) >= FULL and ch < FULL:
				fired.append({"room": str(m["room"]), "target": str(_target.get(key, "")), "weapon": str(m.get("weapon", ""))})
			_charge[key] = ch
		# New shots in flight leave from the mount that fired at that room (state has no "from").
		var live: Dictionary = {}
		for sv: Variant in st.get("shots", []):
			var sh: Dictionary = sv
			var k: String = "%s:%d" % [side, int(sh["id"])]
			live[k] = true
			if _seen.has(k):
				continue
			_seen[k] = true
			if not _ready:
				continue
			var from: String = ""
			for fi: int in fired.size():
				if fired[fi]["target"] == str(sh.get("target", "")):
					from = fired[fi]["room"]
					fired.remove_at(fi)
					break
			if from == "":
				for mv2: Variant in st.get("mounts", []):
					if str((mv2 as Dictionary).get("weapon", "")) == str(sh.get("weapon", "")):
						from = str((mv2 as Dictionary)["room"])
						break
			_launch(k, side, from, str(sh.get("target", "")), maxf(SLUG_SEC, float(int(sh.get("ticks_left", 1))) / hz), pos)
		for k4: Variant in _seen.keys():
			if str(k4).begins_with(side + ":") and not live.has(k4):
				_seen.erase(k4)
		for k2: Variant in slugs.keys():
			var sl: Dictionary = slugs[k2]
			if str(sl["side"]) == side and not bool(sl["resolved"]) and not str(k2).contains(":now") and not live.has(k2):
				sl["resolved"] = true
				sl["hit"] = dropped
		# Fired with no shot in flight: the sim resolved it at once.
		for f: Dictionary in fired:
			var k3: String = "%s:now%d" % [side, _seq]
			_seq += 1
			_launch(k3, side, str(f["room"]), str(f["target"]), SLUG_SEC, pos)
			if slugs.has(k3):
				slugs[k3]["resolved"] = true
				slugs[k3]["hit"] = dropped
	_hull = hull_now
	_ready = true


func _launch(k: String, side: String, from: String, target: String, dur: float, pos: Callable) -> void:
	var a: Vector2 = pos.call(side, from)
	var b: Vector2 = pos.call(other(side), target)
	if a == Vector2.INF or b == Vector2.INF:
		return
	fx.append({"kind": "flash", "a": a, "b": a, "t": 0.0, "dur": FLASH_SEC})
	slugs[k] = {"side": side, "from": from, "target": target, "t": 0.0, "dur": dur, "resolved": false, "hit": false}


func _age(delta: float, pos: Callable) -> void:
	var keep: Array[Dictionary] = []
	for e: Dictionary in fx:
		e["t"] = float(e["t"]) + maxf(0.0, delta)
		if float(e["t"]) < float(e["dur"]):
			keep.append(e)
	fx = keep
	for k: Variant in slugs.keys():
		var s: Dictionary = slugs[k]
		s["t"] = float(s["t"]) + maxf(0.0, delta)
		if float(s["t"]) >= float(s["dur"]) and bool(s["resolved"]):
			var a: Vector2 = pos.call(str(s["side"]), str(s["from"]))
			var b: Vector2 = pos.call(other(str(s["side"])), str(s["target"]))
			if a != Vector2.INF and b != Vector2.INF:
				if bool(s["hit"]):
					fx.append({"kind": "impact", "a": b, "b": b, "t": 0.0, "dur": IMPACT_SEC})
				else:
					fx.append({"kind": "miss", "a": b, "b": b + (b - a).normalized() * MISS_OVERSHOOT, "t": 0.0, "dur": MISS_SEC})
			slugs.erase(k)


## 0..1 along the screen path; an unresolved shot waits just short of the room.
static func slug_progress(s: Dictionary) -> float:
	var k: float = clampf(float(s["t"]) / maxf(0.001, float(s["dur"])), 0.0, 1.0)
	return k if bool(s["resolved"]) else minf(k, 0.96)


func draw(ci: CanvasItem, pos: Callable) -> void:
	for k: Variant in slugs.keys():
		var s: Dictionary = slugs[k]
		var a: Vector2 = pos.call(str(s["side"]), str(s["from"]))
		var b: Vector2 = pos.call(other(str(s["side"])), str(s["target"]))
		if a != Vector2.INF and b != Vector2.INF:
			_slug(ci, a, b, slug_progress(s), 1.0)
	for e: Dictionary in fx:
		var t: float = clampf(float(e["t"]) / float(e["dur"]), 0.0, 1.0)
		var p: Vector2 = (e["a"] as Vector2).floor()
		match str(e["kind"]):
			"flash":
				var r: float = floorf(2.0 + 3.0 * (1.0 - t))
				ci.draw_rect(Rect2(p - Vector2(r, 0), Vector2(r * 2.0 + 1.0, 1.0)), Color(SLUG, 1.0 - t))
				ci.draw_rect(Rect2(p - Vector2(0, r), Vector2(1.0, r * 2.0 + 1.0)), Color(SLUG, 1.0 - t))
				ci.draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color(1, 1, 1, 1.0 - t))
			"miss":
				_slug(ci, e["a"], e["b"], t, 1.0 - t)
			"impact":
				var rr: float = 2.0 + 7.0 * t
				ci.draw_circle(p, rr, Color(BURST, 0.55 * (1.0 - t)))
				ci.draw_circle(p, maxf(1.0, rr * 0.45), Color(SLUG, 1.0 - t))
				for i: int in 6:
					var dv: Vector2 = Vector2.RIGHT.rotated(float(i) * TAU / 6.0 + 0.4) * (3.0 + 9.0 * t)
					ci.draw_rect(Rect2((p + dv * Vector2(1.0, 0.6)).floor(), Vector2.ONE), Color(TRAIL, 1.0 - t))


func _slug(ci: CanvasItem, a: Vector2, b: Vector2, k: float, alpha: float) -> void:
	var p: Vector2 = a.lerp(b, k).floor()
	var dir: Vector2 = (b - a).normalized()
	ci.draw_line(p - dir * 14.0, p - dir * 4.0, Color(TRAIL, 0.45 * alpha), 1.0)
	ci.draw_line(p - dir * 4.0, p, Color(SLUG, alpha), 2.0)
