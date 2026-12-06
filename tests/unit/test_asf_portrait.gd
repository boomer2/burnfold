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


func test_captain_uses_the_32px_asf_bust_others_fall_back() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = s.battle.unit("cap")
	var gun: CqbUnit = s.battle.unit("gun")
	var thug: CqbUnit = s.battle.unit("syndicate_thug_0")
	assert_eq(AsfPortrait.look_for(cap, 0), "captain")
	assert_eq(AsfPortrait.path_for("captain"), "res://art/portraits/crew_captain.png")
	assert_not_null(AsfPortrait.load_look("captain"), "the captain PNG is in the project")
	assert_null(AsfPortrait.load_look("deckhand"), "no other looks have a file yet")
	var pc: Image = AsfPortrait.for_unit(cap, 0)
	var pg: Image = AsfPortrait.for_unit(gun, 1)
	var pt: Image = AsfPortrait.for_unit(thug, 0)
	assert_eq(pc.get_size(), Vector2i(AsfPortrait.SIZE, AsfPortrait.SIZE))
	assert_eq(pg.get_size(), Vector2i(24, 24), "deckhand falls back to the code painter")
	assert_eq(pt.get_size(), Vector2i(24, 24), "hostiles fall back to the code painter")
	assert_ne(pc.get_data(), pg.get_data())
	# The painter path is unchanged.
	assert_eq(CqbIsoHud.portrait_for(cap, 0).get_size(), Vector2i(24, 24))


func test_asf_bust_is_on_the_captain_swatch_and_has_suit_face_and_outline() -> void:
	var img: Image = AsfPortrait.load_look("captain")
	assert_not_null(img)
	# Captain swatch (art/portraits/palette.json looks.captain).
	var swatch: Array[Color] = [
		Color8(10, 11, 14), Color8(18, 34, 40), Color8(14, 26, 30),
		Color8(196, 150, 118), Color8(150, 108, 84), Color8(168, 170, 172), Color8(134, 136, 138),
		Color8(120, 120, 122), Color8(30, 26, 26), Color8(232, 228, 220), Color8(96, 56, 48),
		Color8(222, 228, 236), Color8(160, 168, 182), Color8(248, 250, 252),
		Color8(206, 44, 38), Color8(218, 97, 92), Color8(64, 70, 80), Color8(102, 107, 115),
		Color8(30, 46, 66), Color8(140, 222, 246), Color8(44, 48, 56),
	]
	var ink: int = 0
	var band: int = 0
	var skin: int = 0
	var eyes: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			var ok: bool = false
			for s: Color in swatch:
				if c.is_equal_approx(s):
					ok = true
					break
			assert_true(ok, "off-swatch %s at %s" % [c, Vector2i(x, y)])
			if c.is_equal_approx(Color8(10, 11, 14)):
				ink += 1
			elif c.is_equal_approx(Color8(206, 44, 38)) or c.is_equal_approx(Color8(218, 97, 92)):
				band += 1
			elif c.is_equal_approx(Color8(196, 150, 118)) or c.is_equal_approx(Color8(150, 108, 84)):
				skin += 1
			elif c.is_equal_approx(Color8(30, 26, 26)) or c.is_equal_approx(Color8(232, 228, 220)):
				eyes += 1
	assert_gt(ink, 20, "closed 1px outline")
	assert_gt(band, 20, "red shoulder bands")
	assert_gt(skin, 10, "captain skin")
	assert_gt(eyes, 2, "eyes survive the majority vote")


func test_dead_captain_is_a_greyed_copy() -> void:
	var s: Control = _screen()
	var cap: CqbUnit = s.battle.unit("cap")
	var live: Image = AsfPortrait.for_unit(cap, 0)
	cap.dead = true
	var dead: Image = AsfPortrait.for_unit(cap, 0)
	assert_eq(dead.get_size(), live.get_size())
	assert_ne(dead.get_data(), live.get_data())
	# The cache still holds the colour bust.
	assert_eq(AsfPortrait.load_look("captain").get_data(), live.get_data())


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
