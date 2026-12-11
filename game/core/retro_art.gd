class_name RetroArt
extends RefCounted
## Retro pixel pack (art/retro). Nearest-neighbour PNGs for CQB cells, actors,
## kinetic ships, turrets, portraits, FX and space sectors. No energy-shield art.
## Visual only.

const DIR: String = "res://art/retro"
const CELL: int = 16
const ACTOR_H: int = 28
const PORTRAIT: int = 32

const TILES: PackedStringArray = [
	"floor_deck", "floor_grate", "floor_scorch", "floor_elevator",
	"wall_north", "wall_side", "wall_corner", "wall_pipes",
	"door_airlock_closed", "door_airlock_open",
	"prop_console", "prop_locker", "prop_crate_olive", "prop_crate_steel",
	"prop_barrel", "hazard_fire",
]
const CREW: PackedStringArray = ["captain", "engineer", "gunner", "medic"]
const FOES: PackedStringArray = ["raider", "breacher", "sniper", "zealot"]
const ACTS: PackedStringArray = ["idle", "walk1", "walk2", "fire"]
const RIGHT_HULLS: PackedStringArray = ["ship_allied_haulcraft", "ship_allied_escort", "ship_raider_barge"]
const LEFT_HULLS: PackedStringArray = ["ship_pirate_transport", "ship_corp_frigate", "ship_salvage_dreadnought"]
const TURRETS: PackedStringArray = ["turret_railgun", "turret_pdc", "turret_missile", "turret_flak"]
const FX: PackedStringArray = [
	"fx_railgun_flash", "fx_pdc_tracer", "fx_impact_sparks", "fx_explosion_small",
	"fx_explosion_large", "fx_debris_smoke", "fx_thruster_plume", "fx_breach_spark",
]
const BACKDROPS: PackedStringArray = [
	"bg_asteroid_belt", "bg_orbital_rim", "bg_derelict_graveyard", "bg_frontier_relay",
]
## Gunmetal well and ochre hairline behind a bust (Cold Signal hazard yellow, darkened).
const WELL: Color = Color8(22, 20, 18)
const OCHRE: Color = Color8(176, 132, 56)

static var _tex: Dictionary = {}
static var _img: Dictionary = {}


static func all_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for id: String in TILES:
		out.append(id)
	for role: String in CREW:
		for act: String in ACTS:
			out.append("%s_%s" % [role, act])
	for role2: String in FOES:
		for act2: String in ACTS:
			out.append("%s_%s" % [role2, act2])
	for id2: String in RIGHT_HULLS:
		out.append(id2)
	for id3: String in LEFT_HULLS:
		out.append(id3)
	for id4: String in TURRETS:
		out.append(id4)
	for role3: String in CREW:
		out.append("portrait_%s" % role3)
	for role4: String in FOES:
		out.append("portrait_%s" % role4)
	for id5: String in FX:
		out.append(id5)
	for id6: String in BACKDROPS:
		out.append(id6)
	return out


static func folder_of(id: String) -> String:
	if id.begins_with("bg_"):
		return "backdrops"
	if id.begins_with("ship_"):
		return "ships"
	if id.begins_with("turret_"):
		return "turrets"
	if id.begins_with("portrait_"):
		return "portraits"
	if id.begins_with("fx_"):
		return "fx"
	for role: String in CREW:
		if id.begins_with(role + "_"):
			return "crew"
	for role2: String in FOES:
		if id.begins_with(role2 + "_"):
			return "enemies"
	return "tiles"


static func path_for(id: String) -> String:
	return "%s/%s/%s.png" % [DIR, folder_of(id), id]


static func has(id: String) -> bool:
	return FileAccess.file_exists(path_for(id))


static func texture(id: String) -> Texture2D:
	if _tex.has(id):
		return _tex[id] as Texture2D
	var tex: Texture2D = load(path_for(id)) as Texture2D
	_tex[id] = tex
	return tex


static func flipped_texture(id: String) -> Texture2D:
	var key: String = id + "#tf"
	if _tex.has(key):
		return _tex[key] as Texture2D
	var img: Image = image(id, true)
	if img == null:
		return null
	var tex: Texture2D = ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex


static func image(id: String, flip: bool = false) -> Image:
	var key: String = id if not flip else id + "#f"
	if _img.has(key):
		return _img[key] as Image
	var tex: Texture2D = texture(id)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null:
		return null
	img = img.duplicate()
	if flip:
		img.flip_x()
	_img[key] = img
	return img


## Leftward facings (SW, W, NW). North and south keep the authored right-facing sprite.
static func facing_left(dir8: int) -> bool:
	return dir8 == 3 or dir8 == 4 or dir8 == 5


static func actor_id(role: String, act: String) -> String:
	var id: String = "%s_%s" % [role, act]
	if has(id) or texture(id) != null:
		return id
	return "%s_idle" % role


static func actor_image(role: String, act: String, flip: bool) -> Image:
	if role == "":
		return null
	return image(actor_id(role, act), flip)


static func actor_anchor(role: String, act: String, flip: bool) -> Vector2:
	var img: Image = actor_image(role, act, flip)
	if img == null:
		return Vector2.ZERO
	# Feet sit on the bottom centre. Flip mirrors the picture; the centre stays put.
	return Vector2(float(img.get_width()) * 0.5, float(img.get_height()))


## Square bust. `size` 32 is the file; other sizes are a nearest downsample.
static func bust(role: String, dead: bool, size: int = PORTRAIT) -> Image:
	var key: String = "bust:%s:%s:%d" % [role, dead, size]
	if _img.has(key):
		return _img[key] as Image
	var img: Image = image("portrait_%s" % role, false)
	if img == null:
		return null
	var out: Image = img.duplicate()
	if out.get_width() != size or out.get_height() != size:
		out.resize(size, size, Image.INTERPOLATE_NEAREST)
	if dead:
		_grey(out)
	_img[key] = out
	return out


static func ship_role(member: Dictionary, index: int, enemy: bool) -> String:
	if enemy:
		return FOES[posmod(index, FOES.size())]
	if bool(member.get("captain", false)) or index == 0:
		return "captain"
	var crew: PackedStringArray = PackedStringArray(["gunner", "medic", "engineer"])
	return crew[posmod(maxi(0, index - 1), crew.size())]


static func hull_id(ship_id: String, enemy: bool) -> String:
	if ship_id == "sparrow":
		return "ship_allied_escort"
	if ship_id == "smuggler_runner":
		return "ship_pirate_transport"
	var bank: PackedStringArray = LEFT_HULLS if enemy else RIGHT_HULLS
	return bank[posmod(absi(ship_id.hash()), bank.size())]


## Kinetic mounts only. Player ships carry a missile rack; hostile ships carry flak.
## Neither draws an energy shield.
static func mounts_for(enemy: bool, systems: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if systems.has("railgun_mount"):
		out.append("turret_railgun")
	if systems.has("pdc"):
		out.append("turret_pdc")
	if systems.has("torpedo_bay") or systems.has("torpedo"):
		out.append("turret_missile")
	if enemy:
		if not out.has("turret_flak"):
			out.append("turret_flak")
	elif not out.has("turret_missile"):
		out.append("turret_missile")
	if out.is_empty():
		out.append("turret_railgun")
		out.append("turret_pdc")
	return out


static func _grey(img: Image) -> void:
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var l: float = c.get_luminance() * 0.45
			img.set_pixel(x, y, Color(l, l, l * 1.04, c.a))
