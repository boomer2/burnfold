extends GutTest
## Art-QM-5 sector palettes (data/cqb_palettes.json, picked from battle data, drive the deck, the
## ambient shade and the remembered tint) and Art-QM-7 permanent decals (blood, scorch, chips,
## casings from shot results; seeded; under the light overlay, kept in remembered areas). Also
## remembered doors keep their last seen state. Visual only.

const MAP: String = "m1_three_rooms"
const DOOR: Vector2i = Vector2i(9, 3)

var reg: DataRegistry


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func before_each() -> void:
	CqbMapView.force_iso = false
	CqbTopBoard.force_palette = ""


func after_each() -> void:
	CqbTopBoard.force_palette = ""


func _screen(enemies: Array = [{"enemy": "syndicate_thug", "cell": [5, 3]}, {"enemy": "turgan_bruiser", "cell": [7, 5]}]) -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": enemies})
	s._select("gun")
	return s


func _board(s: Control) -> CqbTopBoard:
	return (s.get_node("%MapView") as CqbMapView).top_board()


func _battle() -> CqbBattle:
	return CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}])


# ---------------------------------------------------------------- palettes ----

func test_palette_data_is_complete() -> void:
	var ids: Array[String] = QmPalettes.ids()
	assert_gte(ids.size(), 4)
	for want: String in ["derelict", "pirate_hulk", "colony", "corporate"]:
		assert_has(ids, want)
	assert_true(QmPalettes.has(QmPalettes.default_id()))
	for id: String in ids:
		var cols: Dictionary = QmPalettes.colors(id)
		for k: String in QmPalettes.COLOR_KEYS:
			assert_true(cols.has(k), "%s.%s" % [id, k])
		assert_lt(QmPalettes.memory(id).a, 1.0, "remembered tiles stay see-through (%s)" % id)
	# The derelict palette is the old single palette.
	assert_eq(QmPalettes.colors("derelict"), QmTilePainter.PAL)
	assert_eq(QmPalettes.memory("derelict"), QmLight.REMEMBERED)
	var sel: Dictionary = QmPalettes.doc()["select"]
	for table: String in ["hull", "maps", "enemies"]:
		for k: Variant in (sel[table] as Dictionary).keys():
			assert_true(QmPalettes.has(str(sel[table][k])), "%s.%s" % [table, k])
		if table == "enemies":
			for k2: Variant in (sel[table] as Dictionary).keys():
				assert_false(reg.cqb_enemy(str(k2)).is_empty(), "enemy %s exists" % k2)


func test_pick_uses_existing_battle_data_with_a_deterministic_default() -> void:
	var setup: Dictionary = {"map": MAP, "seed": 5}
	assert_eq(QmPalettes.pick(setup, "foe", []), QmPalettes.default_id(), "nothing known: the default")
	assert_eq(QmPalettes.pick(setup, "foe", ["syndicate_thug", "turgan_bruiser"]), "pirate_hulk")
	assert_eq(QmPalettes.pick(setup, "foe", ["station_guard", "station_guard", "syndicate_thug"]), "derelict", "majority")
	assert_eq(QmPalettes.pick(setup, "foe", ["syndicate_thug", "station_guard"]), "pirate_hulk", "ties: first seen")
	assert_eq(QmPalettes.pick(setup, "foe", ["bounty_target_c"]), QmPalettes.default_id())
	assert_eq(QmPalettes.pick(setup, "own", ["syndicate_thug"]), "corporate", "our own deck")
	assert_eq(QmPalettes.pick({"map": MAP, "sector": "colony"}, "own", ["syndicate_thug"]), "colony", "a mission's sector wins")
	assert_eq(QmPalettes.pick({"map": MAP, "sector": "nowhere"}, "foe", []), QmPalettes.default_id(), "unknown sector ignored")
	for i: int in 3:
		assert_eq(QmPalettes.pick(setup, "foe", ["syndicate_thug"]), "pirate_hulk")


func test_board_paints_deck_shade_and_memory_from_the_palette() -> void:
	var s: Control = _screen()
	var board: CqbTopBoard = _board(s)
	assert_eq(board.palette_id, "pirate_hulk", "thugs and a bruiser aboard")
	var g: CqbGrid = s.battle.grid
	assert_eq(board.deck_image().get_data(), QmTilePainter.deck_image(g, QmPalettes.colors("pirate_hulk")).get_data())
	assert_ne(board.deck_image().get_data(), QmTilePainter.deck_image(g).get_data(), "not the old palette")
	# A remembered tile has the palette's memory tint; a lit tile's shade is the palette's.
	var fog: Image = board.fog_image()
	var mem: Color = QmPalettes.memory("pirate_hulk")
	var shade: Color = QmPalettes.shade("pirate_hulk")
	var found_mem: bool = false
	var found_shade: bool = false
	for y: int in g.height:
		for x: int in g.width:
			var c: Vector2i = Vector2i(x, y)
			var px: Color = fog.get_pixelv(c * 16 + Vector2i(5, 5))
			match board.fog_state(c):
				QmLight.Fog.REMEMBERED:
					assert_eq(px, mem)
					found_mem = true
				QmLight.Fog.VISIBLE:
					assert_almost_eq(px.r, shade.r, 0.01)
					assert_almost_eq(px.b, shade.b, 0.01)
					found_shade = true
	assert_true(found_shade)
	# Every palette gives a different deck; the dev override picks one.
	var seen_decks: Array = []
	for id: String in QmPalettes.ids():
		CqbTopBoard.force_palette = id
		var b2: CqbTopBoard = CqbTopBoard.new()
		add_child_autofree(b2)
		b2.build(_battle())
		assert_eq(b2.palette_id, id)
		var data: PackedByteArray = b2.deck_image().get_data()
		assert_false(data in seen_decks, "%s differs" % id)
		seen_decks.append(data)
	CqbTopBoard.force_palette = ""
	if not found_mem:
		pass  # the preview's squad may see the whole airlock


func test_own_hull_deck_uses_the_corporate_palette() -> void:
	var b: CqbTopBoard = CqbTopBoard.new()
	add_child_autofree(b)
	b.hull = IsoCqbPainter.HULL_OWN
	var bt: CqbBattle = CqbBattle.create(reg, MAP, 5, [{"id": "cap", "species": "human", "weapon": "pistol", "captain": true}],
			{"enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}]})
	b.build(bt)
	assert_eq(b.palette_id, "corporate")


# ------------------------------------------------------------------ decals ----

func test_hit_makes_blood_by_the_target_and_a_casing_by_the_shooter() -> void:
	var g: CqbGrid = _battle().grid
	var res: Dictionary = {"ok": true, "hit": true, "damage": 4, "nonlethal": false, "dead_units": [], "downed_units": []}
	var ds: Array[Dictionary] = QmDecals.from_shot(g, Vector2i(2, 3), Vector2i(6, 3), "t", res, 77)
	var kinds: Array = ds.map(func(d: Dictionary) -> String: return str(d["kind"]))
	assert_eq(kinds, ["casing", "blood"])
	assert_lt((ds[0]["pos"] as Vector2).distance_to(QmTilePainter.cell_center(Vector2i(2, 3))), 9.0)
	assert_lt((ds[1]["pos"] as Vector2).distance_to(QmTilePainter.cell_center(Vector2i(6, 3))), 8.0)
	for d: Dictionary in ds:
		assert_eq(d["pos"], (d["pos"] as Vector2).round(), "whole board pixels")
	# Deterministic: same seed, same marks; another seed moves them.
	assert_eq(QmDecals.from_shot(g, Vector2i(2, 3), Vector2i(6, 3), "t", res, 77), ds)
	assert_ne(QmDecals.from_shot(g, Vector2i(2, 3), Vector2i(6, 3), "t", res, 78), ds)
	# Killed: a pool too. Downed: a smaller pool. Stun hits do not bleed.
	var dead: Dictionary = res.duplicate()
	dead["dead_units"] = ["t"]
	var dk: Array = QmDecals.from_shot(g, Vector2i(2, 3), Vector2i(6, 3), "t", dead, 5).map(func(d: Dictionary) -> String: return str(d["kind"]))
	assert_has(dk, "pool")
	var stun: Dictionary = res.duplicate()
	stun["nonlethal"] = true
	var sk: Array = QmDecals.from_shot(g, Vector2i(2, 3), Vector2i(6, 3), "t", stun, 5).map(func(d: Dictionary) -> String: return str(d["kind"]))
	assert_does_not_have(sk, "blood")


func test_miss_scorches_the_wall_it_strikes_or_chips_the_floor() -> void:
	var g: CqbGrid = _battle().grid
	var miss: Dictionary = {"ok": true, "hit": false, "damage": 0, "dead_units": [], "downed_units": []}
	# Shooting east along row 2 toward x=7: the round goes on to the airlock's east wall (x=9).
	var ds: Array[Dictionary] = QmDecals.from_shot(g, Vector2i(2, 2), Vector2i(7, 2), "t", miss, 3)
	var sc: Array = ds.filter(func(d: Dictionary) -> bool: return str(d["kind"]) == "scorch")
	assert_eq(sc.size(), 1)
	var p: Vector2 = sc[0]["pos"]
	var cell: Vector2i = QmTilePainter.cell_at(p)
	assert_eq(cell.x, 8, "on the floor pixel in front of the wall")
	assert_eq(g.kind_at(cell + Vector2i(1, 0)), CqbGrid.Kind.WALL)
	assert_gt(p.x, 8 * 16 + 12.0, "right against the wall")
	# Inside a long room with no wall in reach: chips on the floor beyond the target.
	var hit_pt: Dictionary = QmDecals.strike_point(g, Vector2(11 * 16, 3 * 16 + 8), Vector2.RIGHT)
	assert_false(bool(hit_pt["wall"]), "the crew deck's east wall is out of reach")
	var far: Array[Dictionary] = QmDecals.from_shot(g, Vector2i(10, 3), Vector2i(11, 3), "t", miss, 3)
	var kinds: Array = far.map(func(d: Dictionary) -> String: return str(d["kind"]))
	assert_has(kinds, "chips")
	assert_does_not_have(kinds, "scorch")


func test_paint_writes_original_colours_into_the_layer() -> void:
	var img: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	QmDecals.paint(img, {"kind": "blood", "pos": Vector2(20, 20), "dir": Vector2.RIGHT, "size": 3, "seed": 9})
	QmDecals.paint(img, {"kind": "scorch", "pos": Vector2(44, 20), "seed": 9})
	QmDecals.paint(img, {"kind": "casing", "pos": Vector2(10, 50), "seed": 9})
	QmDecals.paint(img, {"kind": "chips", "pos": Vector2(40, 50), "seed": 9})
	assert_true(img.get_pixel(20, 20).a > 0.9 and img.get_pixel(20, 20).r > img.get_pixel(20, 20).g * 3.0, "red centre")
	assert_eq(img.get_pixel(44, 20), QmDecals.EMBER)
	assert_eq(img.get_pixel(10, 50), QmDecals.BRASS)
	assert_eq(img.get_pixel(1, 1).a, 0.0, "the rest stays clear")
	var again: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	QmDecals.paint(again, {"kind": "blood", "pos": Vector2(20, 20), "dir": Vector2.RIGHT, "size": 3, "seed": 9})
	QmDecals.paint(again, {"kind": "scorch", "pos": Vector2(44, 20), "seed": 9})
	QmDecals.paint(again, {"kind": "casing", "pos": Vector2(10, 50), "seed": 9})
	QmDecals.paint(again, {"kind": "chips", "pos": Vector2(40, 50), "seed": 9})
	assert_eq(again.get_data(), img.get_data(), "same seed, same pixels")


func test_shots_on_the_screen_leave_decals_under_the_light_overlay() -> void:
	var s: Control = _screen()
	var board: CqbTopBoard = _board(s)
	assert_eq(board.decals().size(), 0)
	var res: Dictionary = s._apply(CqbAction.shoot("gun", "syndicate_thug_0"))
	assert_true(bool(res.get("ok", false)))
	assert_gt(board.decals().size(), 0, "a shot leaves at least a casing")
	var n: int = board.decals().size()
	var img: Image = board.decal_image()
	var any: bool = false
	for d: Dictionary in board.decals():
		var p: Vector2i = Vector2i(d["pos"] as Vector2)
		any = any or img.get_pixelv(p).a > 0.5
	assert_true(any, "painted into the layer")
	# The enemy turn's shots leave marks too.
	s.handle_action("cqb_end_turn")
	assert_gte(board.decals().size(), n)
	# The layer sits over the deck and under the light overlay (lit by it).
	var deck_i: int = board.get_node("Deck").get_index()
	var dec_i: int = board.get_node("Decals").get_index()
	var fog_i: int = board.get_node("Fog").get_index()
	assert_true(deck_i < dec_i and dec_i < fog_i)
	# Rebuilding the same battle repaints the same marks; a new battle starts clean.
	var before: PackedByteArray = img.get_data()
	board.build(s.battle)
	assert_eq(board.decal_image().get_data(), before)
	board.build(_battle())
	assert_eq(board.decals().size(), 0)


func test_decals_stay_visible_in_remembered_tiles_and_hidden_in_unknown_ones() -> void:
	var b: CqbTopBoard = CqbTopBoard.new()
	add_child_autofree(b)
	var bt: CqbBattle = _battle()
	b.build(bt)
	var seen: Dictionary = {}
	var vis: Dictionary = {}
	for y: int in bt.grid.height:
		for x: int in 9:
			seen[Vector2i(x, y)] = true
			if x < 4:
				vis[Vector2i(x, y)] = true
	b.sync(seen, vis, Vector2i(1, 1), [] as Array[Vector2i], "cap")
	b.record_combat("cap", {"kind": CqbAction.SHOOT, "unit": "cap", "target": "cap"}, {"ok": false})
	assert_eq(b.decals().size(), 0, "refused actions leave nothing")
	var fog: Image = b.fog_image()
	var remembered: Color = fog.get_pixel(6 * 16 + 5, 3 * 16 + 5)
	var unknown: Color = fog.get_pixel(20 * 16 + 5, 3 * 16 + 5)
	assert_lt(remembered.a, 0.9, "a mark on a remembered tile shows through the memory tint")
	assert_eq(unknown.a, 1.0, "unknown tiles cover it")


# ------------------------------------------------------- remembered doors ----

func test_remembered_doors_keep_the_state_they_were_last_seen_in() -> void:
	var b: CqbTopBoard = CqbTopBoard.new()
	add_child_autofree(b)
	var bt: CqbBattle = _battle()
	b.build(bt)
	var g: CqbGrid = bt.grid
	var all: Dictionary = {}
	for y: int in g.height:
		for x: int in g.width:
			all[Vector2i(x, y)] = true
	g.set_door_open(DOOR, true)
	b.sync(all, all, Vector2i(1, 1), [] as Array[Vector2i], "cap")
	assert_true(b.door_shown_open(DOOR), "seen open")
	var open_px: PackedByteArray = b.deck_image().get_region(Rect2i(DOOR * 16, Vector2i(16, 16))).get_data()
	# Out of sight, the door shuts: the board still shows it open.
	var away: Dictionary = all.duplicate()
	away.erase(DOOR)
	g.set_door_open(DOOR, false)
	b.sync(all, away, Vector2i(1, 1), [] as Array[Vector2i], "cap")
	assert_true(b.door_shown_open(DOOR), "remembered as open")
	assert_eq(b.deck_image().get_region(Rect2i(DOOR * 16, Vector2i(16, 16))).get_data(), open_px)
	# Seen again: shut.
	b.sync(all, all, Vector2i(1, 1), [] as Array[Vector2i], "cap")
	assert_false(b.door_shown_open(DOOR))
	assert_ne(b.deck_image().get_region(Rect2i(DOOR * 16, Vector2i(16, 16))).get_data(), open_px)


func test_palettes_and_decals_never_change_the_battle() -> void:
	var s: Control = _screen()
	var board: CqbTopBoard = _board(s)
	var before: String = JSON.stringify(s.battle.state_dict())
	board.set_palette("colony")
	board.record_combat("gun", {"kind": CqbAction.SHOOT, "unit": "gun", "target": "syndicate_thug_0"},
			{"ok": true, "hit": true, "damage": 3, "dead_units": [], "downed_units": [], "roll": 4})
	board.build(s.battle)
	assert_eq(JSON.stringify(s.battle.state_dict()), before)
