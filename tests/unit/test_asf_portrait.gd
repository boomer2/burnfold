extends GutTest
## ASF v0.7 captain portrait pilot: the selected unit uses a 32x32 pre-pixelized bust
## when the file exists, and the 24x24 code painter when it does not. Visual only.

const MAP: String = "m1_three_rooms"

var reg: DataRegistry


func before_all() -> void:
	CqbMapView.force_iso = false
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func after_each() -> void:
	AsfPortrait.clear_cache()
	CqbMapView.force_iso = false


func _screen() -> Control:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, MAP, 5, [
			{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true},
			{"id": "gun", "species": "human", "weapon": "carbine"}],
			{"contract": "dead_or_alive", "enemies": [
				{"enemy": "syndicate_thug", "cell": [5, 3]},
				{"enemy": "turgan_bruiser", "cell": [7, 5]}]})
	s._select("cap")
	return s


func _unit_with(s: Control, id: String, species: String, captain: bool) -> CqbUnit:
	var u: CqbUnit = s.battle.unit(id)
	u.species = species
	u.captain = captain
	return u


func test_every_crew_look_has_a_32px_bust_and_hostiles_fall_back() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = _unit_with(s, "cap", "human", true)
	var gun: CqbUnit = _unit_with(s, "gun", "human", false)
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	var tg: CqbUnit = s.battle.unit("turgan_bruiser_0")
	# (unit, roster index, expected look)
	var cases: Array = [[cap, 0, "captain"], [gun, 1, "deckhand"], [gun, 2, "human"]]
	var seen: Array[PackedByteArray] = []
	for c: Array in cases:
		assert_eq(AsfPortrait.look_for(c[0], c[1]), c[2])
	gun.species = "turgan"
	cases.append([gun, 3, "turgan"])
	assert_eq(AsfPortrait.look_for(gun, 3), "turgan")
	for look: String in AsfPortrait.CREW_LOOKS:
		assert_eq(AsfPortrait.path_for(look), "res://art/portraits/crew_%s.png" % look)
		var raw: Image = AsfPortrait.load_look(look)
		assert_not_null(raw, "%s has a file, so no crew look falls back to the painter" % look)
		assert_eq(raw.get_size(), Vector2i(AsfPortrait.SIZE, AsfPortrait.SIZE))
		seen.append(raw.get_data())
	for i: int in seen.size():
		for j: int in range(i + 1, seen.size()):
			assert_ne(seen[i], seen[j], "every crew face differs")
	for c: Array in cases:
		var img: Image = AsfPortrait.for_unit(c[0], c[1])
		assert_eq(img.get_size(), Vector2i(AsfPortrait.SIZE, AsfPortrait.SIZE), "%s uses the ASF bust" % c[2])
	# Hostiles have no file yet (foe_* looks) and must NOT pick up the crew turgan face.
	assert_eq(AsfPortrait.look_for(tg, 0), "foe_turgan")
	assert_eq(AsfPortrait.look_for(thug, 0), "foe_thug")
	assert_null(AsfPortrait.load_look("foe_turgan"))
	assert_eq(AsfPortrait.for_unit(thug, 0).get_size(), Vector2i(24, 24), "hostiles keep the code painter")
	assert_eq(AsfPortrait.for_unit(tg, 0).get_size(), Vector2i(24, 24))
	# A missing crew file still falls back to the painter.
	assert_null(AsfPortrait.load_look("nobody"))


func test_chest_number_is_stamped_per_roster_slot_without_touching_the_source() -> void:
	var s: Control = _screen()
	var gun: CqbUnit = _unit_with(s, "gun", "human", false)
	var raw: Image = AsfPortrait.load_look("deckhand")
	var before: PackedByteArray = raw.get_data()
	var one: Image = AsfPortrait.for_unit(gun, 0)
	var two: Image = AsfPortrait.for_unit(gun, 1)
	assert_ne(one.get_data(), two.get_data(), "slot 1 and slot 2 digits differ")
	var rows: Array = IsoHudStyle.DIGITS["2"]
	for ry: int in rows.size():
		for rx: int in 3:
			var want: bool = str(rows[ry])[rx] == "1"
			var c: Color = two.get_pixel(AsfPortrait.NUM_ORIGIN.x + rx, AsfPortrait.NUM_ORIGIN.y + ry)
			if want:
				assert_true(c.is_equal_approx(AsfPortrait.NUM_COLOR), "digit pixel %d,%d" % [rx, ry])
	assert_eq(raw.get_data(), before, "the cached source has no number")


func _palette_doc() -> Dictionary:
	var f: FileAccess = FileAccess.open("res://art/portraits/palette.json", FileAccess.READ)
	assert_not_null(f)
	return JSON.parse_string(f.get_as_text())


func test_each_bust_is_on_its_own_swatch_and_has_suit_face_and_outline() -> void:
	var doc: Dictionary = _palette_doc()
	for look: String in AsfPortrait.CREW_LOOKS:
		var img: Image = AsfPortrait.load_look(look)
		assert_not_null(img)
		var swatch: Array[Color] = []
		for src: Dictionary in [doc["shared"], doc["looks"][look]]:
			for k: String in src:
				var rgb: Array = src[k]
				swatch.append(Color8(int(rgb[0]), int(rgb[1]), int(rgb[2])))
		var shared: Dictionary = doc["shared"]
		var ink: Color = Color8(int(shared["ink"][0]), int(shared["ink"][1]), int(shared["ink"][2]))
		var band: Color = Color8(int(shared["band"][0]), int(shared["band"][1]), int(shared["band"][2]))
		var lk: Dictionary = doc["looks"][look]
		var skin: Color = Color8(int(lk["skin"][0]), int(lk["skin"][1]), int(lk["skin"][2]))
		var n_ink: int = 0
		var n_band: int = 0
		var n_skin: int = 0
		for y: int in img.get_height():
			for x: int in img.get_width():
				var c: Color = img.get_pixel(x, y)
				var ok: bool = false
				for sw: Color in swatch:
					if c.is_equal_approx(sw):
						ok = true
						break
				assert_true(ok, "%s: off its swatch %s at %s" % [look, c, Vector2i(x, y)])
				if c.is_equal_approx(ink):
					n_ink += 1
				elif c.is_equal_approx(band):
					n_band += 1
				elif c.is_equal_approx(skin):
					n_skin += 1
		assert_gt(n_ink, 20, "%s: closed 1px outline" % look)
		assert_gt(n_band, 20, "%s: red shoulder bands" % look)
		assert_gt(n_skin, 10, "%s: its own skin" % look)


func test_dead_captain_is_a_greyed_copy() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = s.battle.unit("cap")
	var live: Image = AsfPortrait.for_unit(cap, 0)
	cap.dead = true
	var dead: Image = AsfPortrait.for_unit(cap, 0)
	assert_eq(dead.get_size(), live.get_size())
	assert_ne(dead.get_data(), live.get_data())
	# The cached colour bust is not greyed.
	cap.dead = false
	assert_eq(AsfPortrait.for_unit(cap, 0).get_data(), live.get_data())


func test_thin_hud_portrait_well_is_32px_and_stays_in_the_unit_plate() -> void:
	var s: Control = _screen()
	var hud: CqbThinHud = s.iso_hud() as CqbThinHud
	var box: Rect2 = hud.portrait_rect()
	assert_eq(box.size, Vector2(32, 32))
	assert_true(CqbThinHud.UNIT_R.encloses(box), "the well stays in the unit plate")
	# Flush with the stance row and the kit slots, but still inside the plate.
	assert_eq(box.end.x, hud.stance_rect(0).position.x)
	assert_eq(box.end.y, hud.slot_rect(0).position.y)
	assert_lt(hud.covered_fraction(), 0.25)
