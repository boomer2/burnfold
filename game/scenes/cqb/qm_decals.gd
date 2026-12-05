class_name QmDecals
extends RefCounted
## Art-QM-7: permanent marks on the top-down CQB deck: blood under hit, downed and dead units,
## scorch where a missed shot strikes a wall (chips on the floor when it strikes nothing), and a
## spent casing at the shooter's feet. Made from shot results the screen already has, with a
## variant seeded from the shot, placed in board pixels, and painted into a layer under the light
## overlay (so the light map darkens them and remembered tiles still show them). View only.

const T: int = QmTilePainter.T
const BLOOD: Array[Color] = [Color8(112, 14, 18), Color8(138, 24, 24), Color8(76, 9, 13)]
const SOOT: Array[Color] = [Color8(14, 12, 11), Color8(26, 22, 19), Color8(40, 33, 26)]
const EMBER: Color = Color8(92, 52, 26)
const CHIP: Array[Color] = [Color8(110, 116, 120), Color8(70, 74, 78)]
const BRASS: Color = Color8(196, 158, 64)
const BRASS_DARK: Color = Color8(112, 86, 34)
## How far past the target a missed round is followed looking for a wall (px).
const MISS_REACH: float = 6.0 * T


static func seed_of(parts: Array) -> int:
	return hash(parts) & 0x7fffffff


## Decals for one shot. `res` is the battle's shot result (hit, damage, nonlethal, dead_units,
## downed_units); `target_id` names who was shot at.
static func from_shot(g: CqbGrid, from_cell: Vector2i, to_cell: Vector2i, target_id: String, res: Dictionary, seed: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed
	var a: Vector2 = QmTilePainter.cell_center(from_cell)
	var b: Vector2 = QmTilePainter.cell_center(to_cell)
	var dir: Vector2 = (b - a).normalized() if b != a else Vector2.RIGHT
	var side: Vector2 = Vector2(-dir.y, dir.x)
	# The casing flies out to the shooter's right.
	out.append({"kind": "casing", "pos": (a + side * rng.randf_range(3.0, 6.0) + dir * rng.randf_range(-2.0, 2.0)).round(), "seed": rng.randi()})
	var hit: bool = bool(res.get("hit", false))
	if hit and int(res.get("damage", 0)) > 0 and not bool(res.get("nonlethal", false)):
		out.append({"kind": "blood", "pos": (b + dir * rng.randf_range(2.0, 4.0) + side * rng.randf_range(-2.0, 2.0)).round(),
				"dir": dir, "size": 3, "seed": rng.randi()})
	var dead: Array = res.get("dead_units", []) as Array
	var down: Array = res.get("downed_units", []) as Array
	if target_id in dead or target_id in down:
		out.append({"kind": "pool", "pos": (b + Vector2(rng.randf_range(-1.0, 1.0), 3.0)).round(),
				"size": 5 if target_id in dead else 4, "seed": rng.randi()})
	if not hit:
		var at: Dictionary = strike_point(g, b, dir)
		if bool(at["wall"]):
			out.append({"kind": "scorch", "pos": (at["pos"] as Vector2).round(), "seed": rng.randi()})
		else:
			var sgn: float = 1.0 if rng.randi() % 2 == 0 else -1.0
			out.append({"kind": "chips", "pos": (b + dir * 10.0 + side * sgn * 6.0).round(), "seed": rng.randi()})
	return out


## Where a missed round stops: the last floor pixel before the first wall or shut door past the
## target ({"pos", "wall": true}), or {"pos": end, "wall": false} if it flies on.
static func strike_point(g: CqbGrid, from: Vector2, dir: Vector2) -> Dictionary:
	var prev: Vector2 = from
	var d: float = 2.0
	while d <= MISS_REACH:
		var p: Vector2 = from + dir * d
		var c: Vector2i = QmTilePainter.cell_at(p)
		if not g.in_bounds(c) or g.kind_at(c) == CqbGrid.Kind.WALL \
				or (g.kind_at(c) == CqbGrid.Kind.DOOR and g.door_state(c) != CqbGrid.DoorState.OPEN):
			return {"pos": prev, "wall": true}
		prev = p
		d += 2.0
	return {"pos": from + dir * MISS_REACH, "wall": false}


static func _put(img: Image, p: Vector2i, col: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
		img.set_pixelv(p, col)


static func paint(img: Image, d: Dictionary) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(d.get("seed", 0))
	var o: Vector2i = Vector2i(d["pos"] as Vector2)
	match str(d["kind"]):
		"blood", "pool":
			var r: int = int(d.get("size", 2))
			for y: int in range(-r, r + 1):
				for x: int in range(-r - 1, r + 2):
					var q: float = Vector2(x * 0.8, y).length()
					if q <= r - 0.3 or (q <= r + 0.6 and rng.randf() < 0.45):
						_put(img, o + Vector2i(x, y), BLOOD[0] if q < r * 0.6 else BLOOD[rng.randi() % 3])
			if str(d["kind"]) == "blood":
				var dir: Vector2 = d.get("dir", Vector2.RIGHT)
				for i: int in 2 + rng.randi() % 3:
					var at: Vector2 = Vector2(o) + dir * rng.randf_range(r + 2.0, r + 7.0) + Vector2(-dir.y, dir.x) * rng.randf_range(-2.0, 2.0)
					_put(img, Vector2i(at.round()), BLOOD[rng.randi() % 3])
			else:
				_put(img, o + Vector2i(-1, -1), BLOOD[1])
		"scorch":
			for y: int in range(-3, 4):
				for x: int in range(-3, 4):
					var q2: float = Vector2(x, y).length()
					if q2 <= 1.5 or (q2 <= 3.2 and rng.randf() < 0.5):
						_put(img, o + Vector2i(x, y), SOOT[mini(2, int(q2 * 0.8))])
			_put(img, o, EMBER)
		"chips":
			for i: int in 3 + rng.randi() % 3:
				_put(img, o + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-2, 2)), CHIP[rng.randi() % 2])
		"casing":
			_put(img, o, BRASS)
			_put(img, o + Vector2i(1, 0) if rng.randi() % 2 == 0 else o + Vector2i(0, 1), BRASS_DARK)
