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

##  * The art is IsoFxPainter pixel sprites (muzzle flash, hit spark, small explosion, glance /
##    PDC pop) and dithered 1px tracers, sized by each board's tile width.
##  * A shot the defender's PDC shot down (the attacker's `intercepts` rose) pops mid-flight with
##    a short PDC burst from the defender's pdc room.
##  * `events` queues sound cues ("rail_fire", "torp_launch", "pdc_fire", "pop", "hit",
##    "explosion", "miss"); the board plays them through ShotSfx and clears the queue.

const FULL: int = 1000
const FLASH_SEC: float = 0.12
const SLUG_SEC: float = 0.3
const IMPACT_SEC: float = 0.30
const BOOM_SEC: float = 0.48
const POP_SEC: float = 0.20
const BURST_SEC: float = 0.16
const MISS_SEC: float = 0.22
const MISS_OVERSHOOT: float = 16.0
## SH-FURN: laser beam time on screen, heat glow, debris, smoke column and floating mark times.
const LASER_SEC: float = 0.2
const GLOW_SEC: float = 0.5
const DEBRIS_SEC: float = 0.4
const SMOKE_SEC: float = 1.0
const MARK_SEC: float = 0.9
## Hull lost in one resolved shot at which the hit is a small explosion, not just a spark.
const BOOM_DMG: int = 3
## Effects are drawn this many tile-widths above the deck point (a machine's height).
const LIFT: float = 0.15

## Short effects: {kind: "flash"|"impact"|"boom"|"pop"|"burst"|"miss", a, b, t, dur, side, dir}
var fx: Array[Dictionary] = []
## Slugs: key -> {side, from, target, t, dur, resolved, hit, dmg, icpt}
var slugs: Dictionary = {}
## Sound cues since the last `take_events()`.
var events: Array[String] = []
## ISO-8d: hit-stop + shake on a big hit (visual only).
var feel: BoardFeel = BoardFeel.new()
## Tile width of a board by side ("player" / "enemy"); the ship map sets its real metrics.
var tw_of: Callable = Callable(ShipShotFx, "default_tw")
var _inter: Dictionary = {}    # side -> last attacker `intercepts`
var _charge: Dictionary = {}   # "side:room" -> last charge_milli
var _target: Dictionary = {}   # "side:room" -> last target room
var _hull: Dictionary = {}     # side -> last hull
var _ready: bool = false
var _seen: Dictionary = {}     # shot keys already seen (in flight now)
var _seq: int = 0
## Screenshot/dev only: `demo_volley` freezes the effects so a screenshot catches them mid-air.
var frozen: bool = false


static func other(side: String) -> String:
	return "enemy" if side == "player" else "player"


static func default_tw(side: String) -> int:
	return 28 if side == "player" else 20


func take_events() -> Array[String]:
	var out: Array[String] = events
	events = []
	return out


static func fire_sound(weapon: String) -> String:
	return "torp_launch" if weapon.begins_with("torp") else "rail_fire"


## One frame. `pos` is Callable(side, room) -> Vector2 on screen (Vector2.INF when unknown).
func observe(combat: ShipCombat, pos: Callable, delta: float) -> void:
	if frozen:
		return
	feel.tick(delta)
	_age(feel.visual_delta(delta), pos)
	if combat == null or combat.player == null or combat.enemy == null:
		return
	var hz: float = float(maxi(1, combat.tick_hz))
	for sd: String in ["player", "enemy"]:
		var ship: ShipState = combat.player if sd == "player" else combat.enemy
		_rooms_of[sd] = ""
		for rid: String in ship.rooms.keys():
			if str((ship.rooms[rid] as Dictionary).get("system", "")) == "pdc":
				_rooms_of[sd] = rid
	var hull_now: Dictionary = {"player": combat.player.hull, "enemy": combat.enemy.hull}
	for side: String in ["player", "enemy"]:
		var wpn: ShipWeapons = combat.player_weapons if side == "player" else combat.enemy_weapons
		if wpn == null:
			continue
		var d: String = other(side)
		var drop: int = maxi(0, int(_hull.get(d, hull_now[d])) - int(hull_now[d])) if _ready else 0
		var dropped: bool = drop > 0
		var inter_new: int = maxi(0, wpn.intercepts - int(_inter.get(side, wpn.intercepts))) if _ready else 0
		_inter[side] = wpn.intercepts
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
			_launch(k, side, from, str(sh.get("target", "")), maxf(SLUG_SEC, float(int(sh.get("ticks_left", 1))) / hz), pos, str(sh.get("weapon", "")))
			if slugs.has(k):
				slugs[k]["icpt"] = bool(sh.get("interceptable", false))
		for k4: Variant in _seen.keys():
			if str(k4).begins_with(side + ":") and not live.has(k4):
				_seen.erase(k4)
		for k2: Variant in slugs.keys():
			var sl: Dictionary = slugs[k2]
			if str(sl["side"]) == side and not bool(sl["resolved"]) and not str(k2).contains(":now") and not live.has(k2):
				if bool(sl.get("icpt", false)) and inter_new > 0 and not dropped:
					inter_new -= 1
					_intercept(k2, pos)
					continue
				sl["resolved"] = true
				sl["hit"] = dropped
				sl["dmg"] = drop
				sl["kill"] = dropped and int(hull_now[d]) <= 0
		# Fired with no shot in flight: the sim resolved it at once.
		for f: Dictionary in fired:
			var k3: String = "%s:now%d" % [side, _seq]
			_seq += 1
			_launch(k3, side, str(f["room"]), str(f["target"]), SLUG_SEC, pos, str(f["weapon"]))
			if slugs.has(k3):
				slugs[k3]["resolved"] = true
				slugs[k3]["hit"] = dropped
				slugs[k3]["dmg"] = drop
				slugs[k3]["kill"] = dropped and int(hull_now[d]) <= 0
	_hull = hull_now
	_ready = true


func _launch(k: String, side: String, from: String, target: String, dur: float, pos: Callable, weapon: String = "") -> void:
	var a: Vector2 = pos.call(side, from)
	var b: Vector2 = pos.call(other(side), target)
	if a == Vector2.INF or b == Vector2.INF:
		return
	var wk: String = IsoFxPainter.kind_of(weapon)
	fx.append({"kind": "flash", "a": a, "b": a, "t": 0.0, "dur": FLASH_SEC, "side": side, "dir": b - a})
	if wk == "laser":
		# The muzzle burns: a heat glow on the mount while the beam is up.
		fx.append({"kind": "glow", "a": a, "b": a, "t": 0.0, "dur": GLOW_SEC, "side": side, "k": 0.5})
		dur = minf(dur, LASER_SEC)
	events.append(fire_sound(weapon))
	slugs[k] = {"side": side, "from": from, "target": target, "t": 0.0, "dur": dur, "resolved": false, "hit": false, "dmg": 0, "icpt": false, "wk": wk}


## The defender's PDC shot this slug down: a burst from its pdc room, a pop where the slug was.
func _intercept(k: Variant, pos: Callable) -> void:
	var s: Dictionary = slugs[k]
	var side: String = str(s["side"])
	var d: String = other(side)
	var a: Vector2 = pos.call(side, str(s["from"]))
	var b: Vector2 = pos.call(d, str(s["target"]))
	slugs.erase(k)
	events.append("pdc_fire")
	if a == Vector2.INF or b == Vector2.INF:
		return
	var at: Vector2 = a.lerp(b, minf(slug_progress(s), 0.96))
	var pdc: Vector2 = pos.call(d, _pdc_room(d))
	if pdc != Vector2.INF:
		fx.append({"kind": "flash", "a": pdc, "b": pdc, "t": 0.0, "dur": FLASH_SEC, "side": d, "dir": at - pdc})
		fx.append({"kind": "burst", "a": pdc, "b": at, "t": 0.0, "dur": BURST_SEC, "side": d})
	fx.append({"kind": "pop", "a": at, "b": at, "t": -0.06, "dur": POP_SEC, "side": d})
	events.append("pop")


var _rooms_of: Dictionary = {}   # side -> pdc room id


func _pdc_room(side: String) -> String:
	return str(_rooms_of.get(side, ""))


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
			var side: String = str(s["side"])
			var a: Vector2 = pos.call(side, str(s["from"]))
			var b: Vector2 = pos.call(other(side), str(s["target"]))
			if a != Vector2.INF and b != Vector2.INF:
				var dside: String = other(side)
				var wk: String = str(s.get("wk", "kinetic"))
				if bool(s["hit"]):
					var dmg: int = int(s.get("dmg", 0))
					var heavy: bool = dmg >= BOOM_DMG or wk == "missile"
					match wk:
						"laser":
							fx.append({"kind": "glow", "a": b, "b": b, "t": 0.0, "dur": GLOW_SEC, "side": dside, "k": 1.0})
						"missile":
							fx.append({"kind": "impact", "a": b, "b": b, "t": 0.0, "dur": IMPACT_SEC, "side": dside})
						_:
							fx.append({"kind": "impact", "a": b, "b": b, "t": 0.0, "dur": IMPACT_SEC, "side": dside})
							fx.append({"kind": "debris", "a": b, "b": b, "t": 0.0, "dur": DEBRIS_SEC, "side": dside, "seed": _seq})
					if heavy:
						fx.append({"kind": "boom", "a": b, "b": b, "t": 0.12 if wk != "missile" else 0.04, "dur": BOOM_SEC, "side": dside})
						events.append("explosion")
					else:
						events.append("hit")
					if wk == "missile":
						fx.append({"kind": "smoke", "a": b, "b": b, "t": 0.0, "dur": SMOKE_SEC, "side": dside})
					fx.append({"kind": "mark", "a": b, "b": b, "t": 0.0, "dur": MARK_SEC, "side": dside, "text": "-%d" % maxi(1, dmg), "hit": true})
					_seq += 1
					if heavy or bool(s.get("kill", false)):
						feel.punch()
				else:
					fx.append({"kind": "miss", "a": a, "b": b + (b - a).normalized() * MISS_OVERSHOOT, "t": 0.0, "dur": MISS_SEC, "side": dside, "from": b, "wk": wk})
					fx.append({"kind": "mark", "a": b, "b": b, "t": 0.0, "dur": MARK_SEC, "side": dside, "text": "x", "hit": false})
					events.append("miss")
			slugs.erase(k)


## 0..1 along the screen path; an unresolved shot waits just short of the room.
static func slug_progress(s: Dictionary) -> float:
	var k: float = clampf(float(s["t"]) / maxf(0.001, float(s["dur"])), 0.0, 1.0)
	return k if bool(s["resolved"]) else minf(k, 0.96)


func _lift(side: String) -> Vector2:
	return Vector2(0.0, floorf(float(int(tw_of.call(side))) * LIFT))


func draw(ci: CanvasItem, pos: Callable) -> void:
	for k: Variant in slugs.keys():
		var s: Dictionary = slugs[k]
		var side: String = str(s["side"])
		var a: Vector2 = pos.call(side, str(s["from"]))
		var b: Vector2 = pos.call(other(side), str(s["target"]))
		if a != Vector2.INF and b != Vector2.INF:
			var lf: Vector2 = _lift(side)
			var from: Vector2 = a - lf
			_draw_slug(ci, str(s.get("wk", "kinetic")), from, from.lerp(b - _lift(other(side)), slug_progress(s)), int(tw_of.call(side)), float(s["t"]))
	for e: Dictionary in fx:
		var side2: String = str(e["side"])
		var tw: int = int(tw_of.call(side2))
		var tt: float = float(e["t"])
		if tt < 0.0:
			continue
		var p: Vector2 = ((e["a"] as Vector2) - _lift(side2)).floor()
		match str(e["kind"]):
			"flash":
				IsoFxPainter.draw(ci, "flash", IsoFxPainter.frame_at("flash", tt), tw, p, IsoShipPainter.dir8(e.get("dir", Vector2.RIGHT)))
			"miss":
				var k2: float = clampf(tt / float(e["dur"]), 0.0, 1.0)
				var lift: Vector2 = _lift(side2)
				var a2: Vector2 = (e["a"] as Vector2) - lift
				var b2: Vector2 = (e["b"] as Vector2) - lift
				_draw_slug(ci, str(e.get("wk", "kinetic")), a2, ((e["from"] as Vector2) - lift).lerp(b2, k2), tw, tt, 1.0 - k2)
			"impact":
				IsoFxPainter.draw(ci, "spark", IsoFxPainter.frame_at("spark", tt), tw, p)
			"boom":
				IsoFxPainter.draw(ci, "boom", IsoFxPainter.frame_at("boom", tt), tw, p)
			"pop":
				IsoFxPainter.draw(ci, "glance", IsoFxPainter.frame_at("glance", tt), tw, p)
			"glow":
				IsoFxPainter.paint(ci, IsoFxPainter.heat_glow_pixels(p, tw, tt, float(e.get("k", 1.0))))
			"debris":
				IsoFxPainter.paint(ci, IsoFxPainter.debris_pixels(p, tw, tt, int(e.get("seed", 0))))
			"smoke":
				IsoFxPainter.paint(ci, IsoFxPainter.smoke_pixels(p, tw, tt))
			"mark":
				var up: float = floorf(tt / float(e["dur"]) * float(tw) * 0.7)
				var mk: Vector2i = Vector2i(int(p.x) - 6, int(p.y) - int(float(tw) * 0.9) - int(up))
				var fade: float = clampf(tt / float(e["dur"]), 0.0, 1.0)
				if fade < 0.75 or int(tt * 30.0) % 2 == 0:
					IsoFxPainter.paint(ci, IsoFxPainter.glyph_pixels(str(e["text"]), mk, Color8(255, 96, 64) if bool(e.get("hit", true)) else IsoFxPainter.MISS_GREY))
			"burst":
				var lf2: Vector2 = _lift(side2)
				var pa: Vector2 = (e["a"] as Vector2) - lf2
				var pb: Vector2 = (e["b"] as Vector2) - lf2
				for i: int in 3:
					var kk: float = (tt - float(i) * 0.035) / (float(e["dur"]) * 0.6)
					if kk > 0.0 and kk < 1.0:
						IsoFxPainter.draw_tracer(ci, pa, pa.lerp(pb, kk), tw, 1.0)


## One slug of kind `wk` ("kinetic" | "laser" | "missile") from `from` to its head. `alpha`
## fades it by dither (misses).
func _draw_slug(ci: CanvasItem, wk: String, from: Vector2, head: Vector2, tw: int, t: float, alpha: float = 1.0) -> void:
	match wk:
		"laser":
			IsoFxPainter.paint(ci, IsoFxPainter.laser_pixels(from, head, tw, t, alpha))
		"missile":
			var sheet: Dictionary = StackArt.sheet("missile")
			IsoFxPainter.paint(ci, IsoFxPainter.missile_pixels(from, head, tw, t, alpha, sheet.is_empty()))
			if not sheet.is_empty() and alpha > 0.5 and from.distance_to(head) >= 1.0:
				# Stacked body facing the flight path (ground heading = screen heading un-squashed).
				var ang: float = StackArt.ground_angle(head - from, float(sheet["squash"]))
				StackArt.draw(ci, "missile", head, StackArt.frame_of(ang))
		_:
			IsoFxPainter.paint(ci, IsoFxPainter.kinetic_pixels(from, head, tw, alpha))


## Screenshot/dev only: a frozen mid-volley with one slug of each weapon kind in flight and an
## impact frame already playing at each target. Reads `pos` like `observe`; changes no sim state.
func demo_volley(pos: Callable, shots: Array) -> void:
	frozen = true
	for sh: Dictionary in shots:
		var wk: String = IsoFxPainter.kind_of(str(sh["weapon"]))
		var from: String = str(sh["from"])
		var target: String = str(sh["target"])
		var a: Vector2 = pos.call("player", from)
		var b: Vector2 = pos.call("enemy", target)
		if a == Vector2.INF or b == Vector2.INF:
			continue
		var k: String = "demo:%d" % _seq
		_seq += 1
		var u: float = float(sh.get("at", 0.55))
		slugs[k] = {"side": "player", "from": from, "target": target, "t": SLUG_SEC * u * 10.0, "dur": SLUG_SEC * 10.0, "resolved": true, "hit": true, "dmg": 2, "icpt": false, "wk": wk}
		fx.append({"kind": "flash", "a": a, "b": a, "t": 0.02, "dur": FLASH_SEC, "side": "player", "dir": b - a})
		if wk == "laser":
			fx.append({"kind": "glow", "a": a, "b": a, "t": 0.05, "dur": GLOW_SEC, "side": "player", "k": 0.5})
		if bool(sh.get("impact", false)):
			match wk:
				"laser":
					fx.append({"kind": "glow", "a": b, "b": b, "t": 0.08, "dur": GLOW_SEC, "side": "enemy", "k": 1.0})
				"missile":
					fx.append({"kind": "boom", "a": b, "b": b, "t": 0.2, "dur": BOOM_SEC, "side": "enemy"})
					fx.append({"kind": "smoke", "a": b, "b": b, "t": 0.5, "dur": SMOKE_SEC, "side": "enemy"})
				_:
					fx.append({"kind": "impact", "a": b, "b": b, "t": 0.08, "dur": IMPACT_SEC, "side": "enemy"})
					fx.append({"kind": "debris", "a": b, "b": b, "t": 0.12, "dur": DEBRIS_SEC, "side": "enemy", "seed": 3})
			fx.append({"kind": "mark", "a": b, "b": b, "t": 0.15, "dur": MARK_SEC, "side": "enemy", "text": "-2", "hit": true})
