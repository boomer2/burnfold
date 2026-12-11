class_name RetroShips
extends RefCounted
## Hard-SF ship combat plate. Right-facing allied hulls on the left, left-facing
## hostile hulls on the right, kinetic turrets, thruster plumes and impact FX.
## No energy-shield bubble is drawn. Visual only: the sim is not read for writes.

## Mount anchor inside a hull rect (0–1). Hostile x is mirrored by the caller.
const MOUNT: Dictionary = {
	"turret_railgun": Vector2(0.78, 0.28),
	"turret_pdc": Vector2(0.50, 0.16),
	"turret_missile": Vector2(0.60, 0.72),
	"turret_flak": Vector2(0.34, 0.22),
}


static func draw(ci: CanvasItem, combat: ShipCombat, fx: ShipShotFx, shake: Vector2) -> void:
	if combat == null or combat.player == null:
		return
	var player_area: Rect2 = ShipHudLayout.ship_tile_area(false, true)
	var enemy_area: Rect2 = ShipHudLayout.ship_tile_area(true, true)
	var player_hull: Rect2 = _hull(ci, combat.player, player_area, false, shake)
	var enemy_hull: Rect2 = Rect2()
	if combat.enemy != null:
		enemy_hull = _hull(ci, combat.enemy, enemy_area, true, shake)
	_hazards(ci, combat.player_hazards, player_hull, false)
	if combat.enemy_hazards != null:
		_hazards(ci, combat.enemy_hazards, enemy_hull, true)
	if fx != null:
		_shots(ci, fx, player_hull, enemy_hull, shake)


static func _hull(ci: CanvasItem, ship: ShipState, area: Rect2, enemy: bool, shake: Vector2) -> Rect2:
	var tex: Texture2D = RetroArt.texture(RetroArt.hull_id(ship.ship_id, enemy))
	if tex == null:
		return Rect2()
	var size: Vector2 = tex.get_size()
	var max_w: float = maxf(8.0, area.size.x - 28.0)
	var max_h: float = maxf(8.0, area.size.y - 20.0)
	var s: float = minf(1.0, minf(max_w / size.x, max_h / size.y))
	var dest: Vector2 = Vector2(floorf(size.x * s), floorf(size.y * s))
	var origin: Vector2 = area.position + (area.size - dest) * 0.5 + shake
	origin = origin.floor()
	var rect: Rect2 = Rect2(origin, dest)
	_plume(ci, rect, enemy)
	ci.draw_texture_rect(tex, rect, false)
	var systems: PackedStringArray = _systems(ship)
	for id: String in RetroArt.mounts_for(enemy, systems):
		_mount(ci, id, rect, enemy)
	return rect


static func _plume(ci: CanvasItem, hull: Rect2, enemy: bool) -> void:
	var tex: Texture2D = RetroArt.texture("fx_thruster_plume")
	if tex == null or hull.size == Vector2.ZERO:
		return
	var wobble: float = float(int(Time.get_ticks_msec() / 90) % 2)
	var plume: Texture2D = RetroArt.flipped_texture("fx_thruster_plume") if enemy else tex
	if plume == null:
		return
	var s: Vector2 = plume.get_size()
	# Allied art faces right, so the engines are on the left. Hostile art faces left.
	var x: float = hull.position.x - s.x + 8.0 if not enemy else hull.end.x - 6.0
	var y: float = hull.position.y + hull.size.y * 0.42 - s.y * 0.5 + wobble
	ci.draw_texture(plume, Vector2(x, y).floor())


static func _mount(ci: CanvasItem, id: String, hull: Rect2, enemy: bool) -> void:
	var tex: Texture2D = RetroArt.flipped_texture(id) if enemy else RetroArt.texture(id)
	if tex == null:
		return
	var uv: Vector2 = MOUNT.get(id, Vector2(0.5, 0.4))
	var fx: float = 1.0 - uv.x if enemy else uv.x
	var at: Vector2 = hull.position + Vector2(hull.size.x * fx, hull.size.y * uv.y)
	ci.draw_texture(tex, (at - tex.get_size() * 0.5).floor())


static func _hazards(ci: CanvasItem, hz: ShipHazards, hull: Rect2, enemy: bool) -> void:
	if hz == null or hz.ship == null or hull.size == Vector2.ZERO:
		return
	var fire: bool = false
	var breached: bool = false
	for rid: String in hz.ship.rooms.keys():
		if hz.is_on_fire(rid):
			fire = true
		if hz.is_breached(rid):
			breached = true
	if fire:
		_icon(ci, "hazard_fire", hull.position + Vector2(hull.size.x * (0.35 if enemy else 0.62), hull.size.y * 0.55))
	if breached:
		_icon(ci, "fx_breach_spark", hull.position + Vector2(hull.size.x * (0.22 if enemy else 0.78), hull.size.y * 0.48))


static func _shots(ci: CanvasItem, fx: ShipShotFx, player_hull: Rect2, enemy_hull: Rect2, shake: Vector2) -> void:
	for k: Variant in fx.slugs.keys():
		var s: Dictionary = fx.slugs[k]
		var from_enemy: bool = str(s.get("side", "player")) == "enemy"
		var a: Vector2 = _muzzle(from_enemy, str(s.get("wk", "kinetic")), player_hull, enemy_hull) + shake
		var b: Vector2 = _impact(not from_enemy, player_hull, enemy_hull) + shake
		var head: Vector2 = a.lerp(b, ShipShotFx.slug_progress(s))
		# Kinetic streak only. Lasers use the same tracer; there is no beam glow.
		_icon(ci, "fx_pdc_tracer", head)
		_icon(ci, "fx_railgun_flash", a)
	for e: Dictionary in fx.fx:
		var kind: String = str(e.get("kind", ""))
		if kind == "glow" or kind == "mark":
			continue
		var on_enemy: bool = str(e.get("side", "enemy")) == "enemy"
		var at: Vector2 = shake
		if kind == "flash":
			at += _muzzle(on_enemy, "kinetic", player_hull, enemy_hull)
			_icon(ci, "fx_railgun_flash", at)
		elif kind == "boom":
			at += _impact(on_enemy, player_hull, enemy_hull)
			_icon(ci, "fx_explosion_large", at)
		elif kind == "smoke" or kind == "debris":
			at += _impact(on_enemy, player_hull, enemy_hull)
			_icon(ci, "fx_debris_smoke", at)
		else:
			at += _impact(on_enemy, player_hull, enemy_hull)
			_icon(ci, "fx_impact_sparks", at)
			if kind == "burst":
				_icon(ci, "fx_pdc_tracer", at + Vector2(-8, 2))


static func _muzzle(enemy: bool, wk: String, player_hull: Rect2, enemy_hull: Rect2) -> Vector2:
	var hull: Rect2 = enemy_hull if enemy else player_hull
	var id: String = "turret_railgun"
	if wk == "missile":
		id = "turret_missile"
	elif wk == "laser":
		id = "turret_pdc"
	var uv: Vector2 = MOUNT.get(id, Vector2(0.7, 0.3))
	var fx: float = 1.0 - uv.x if enemy else uv.x
	if hull.size == Vector2.ZERO:
		return Vector2.ZERO
	return hull.position + Vector2(hull.size.x * fx, hull.size.y * uv.y)


static func _impact(on_enemy: bool, player_hull: Rect2, enemy_hull: Rect2) -> Vector2:
	var hull: Rect2 = enemy_hull if on_enemy else player_hull
	if hull.size == Vector2.ZERO:
		return Vector2.ZERO
	var x: float = 0.30 if on_enemy else 0.70
	return hull.position + Vector2(hull.size.x * x, hull.size.y * 0.48)


static func _icon(ci: CanvasItem, id: String, at: Vector2) -> void:
	var tex: Texture2D = RetroArt.texture(id)
	if tex == null:
		return
	ci.draw_texture(tex, (at - tex.get_size() * 0.5).floor())


static func _systems(ship: ShipState) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for rid: String in ship.rooms.keys():
		var sys: String = str((ship.rooms[rid] as Dictionary).get("system", ""))
		if sys != "" and not out.has(sys):
			out.append(sys)
	return out
