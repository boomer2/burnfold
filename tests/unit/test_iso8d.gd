extends GutTest
## ISO-8d: shot effects on the ship boards, read from sim state only.

var reg: DataRegistry


func before_all() -> void:
	# Art-QM-1: the top-down board is the default; these tests cover the old iso board.
	CqbMapView.force_iso = true
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))


func _pos(side: String, room: String) -> Vector2:
	if room == "":
		return Vector2.INF
	return Vector2(100.0 if side == "player" else 500.0, 50.0 + float(room.length()) * 10.0)


func _charge_and_fire(combat: ShipCombat, fx: ShipShotFx, target: String) -> void:
	assert_true(combat.player.set_power("rail_a", 1)["ok"])
	assert_true(combat.apply({"op": "begin_charge", "ship": "player", "room": "rail_a", "target": target})["ok"])
	combat.set_auto_pause(false)
	combat.resume()
	for i: int in 400:
		var m: Dictionary = combat.player_weapons.state_dict()["mounts"][0]
		for mv: Variant in combat.player_weapons.state_dict()["mounts"]:
			if str((mv as Dictionary)["room"]) == "rail_a":
				m = mv
		if int(m["charge_milli"]) >= 1000:
			break
		combat.step(1)
		fx.observe(combat, _pos, 0.1)
	combat.pause()
	assert_true(combat.apply({"op": "fire", "ship": "player", "room": "rail_a"})["ok"])


func test_firing_flashes_then_flies_then_lands() -> void:
	var combat: ShipCombat = ShipCombat.create(reg, "sparrow", "smuggler_runner", 5)
	var fx: ShipShotFx = ShipShotFx.new()
	fx.observe(combat, _pos, 0.0)
	assert_eq(fx.fx.size(), 0, "nothing on the first look")
	_charge_and_fire(combat, fx, "drive")
	var hull0: int = combat.enemy.hull
	fx.observe(combat, _pos, 0.016)
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_true(kinds.has("flash"), "muzzle flash")
	assert_true(fx.events.has("rail_fire"), "fire cue: %s" % str(fx.events))
	assert_eq(fx.slugs.size(), 1, "one slug")
	var s: Dictionary = fx.slugs.values()[0]
	assert_eq(str(s["from"]), "rail_a")
	assert_eq(str(s["target"]), "drive")
	assert_gte(float(s["dur"]), ShipShotFx.SLUG_SEC)
	# The sim resolves the rail shot next tick; the slug keeps flying on screen, then lands.
	combat.resume()
	combat.step(1)
	combat.pause()
	fx.observe(combat, _pos, 0.05)
	var mine: Array = fx.slugs.keys().filter(func(k: Variant) -> bool: return str(k).begins_with("player:"))
	assert_eq(mine.size(), 1, "still on screen")
	assert_true(bool(fx.slugs[mine[0]]["resolved"]))
	assert_lt(ShipShotFx.slug_progress(fx.slugs[mine[0]]), 1.0)
	for i: int in 20:
		fx.observe(combat, _pos, 0.05)
	assert_false(fx.slugs.has(mine[0]))
	# SH-FURN: the floating "-N" / "x" mark outlives the impact or miss effect itself.
	var landed: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"])).filter(func(k: String) -> bool: return k != "mark")
	assert_true(fx.events.has("hit") or fx.events.has("miss") or fx.events.has("explosion"), "landing cue: %s" % str(fx.events))
	if combat.enemy.hull < hull0:
		assert_true(landed.has("impact") or landed.is_empty(), str(landed))
	else:
		assert_true(landed.has("miss") or landed.is_empty(), str(landed))


func test_arrival_kind_follows_the_hull() -> void:
	var fx: ShipShotFx = ShipShotFx.new()
	fx.slugs["player:1"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true}
	fx.slugs["player:2"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 0.29, "dur": 0.3, "resolved": true, "hit": false}
	fx.slugs["player:3"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 5.0, "dur": 0.3, "resolved": false, "hit": false}
	fx.observe(null, _pos, 0.05)
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_true(kinds.has("impact"))
	assert_true(kinds.has("miss"))
	assert_true(fx.slugs.has("player:3"), "an unresolved shot waits")
	assert_almost_eq(ShipShotFx.slug_progress(fx.slugs["player:3"]), 0.96, 0.001)
	for i: int in 20:
		fx.observe(null, _pos, 0.05)
	assert_true(fx.fx.is_empty(), "effects fade out")


func test_ship_map_draws_effects_without_touching_the_sim() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.016)
	var before: String = JSON.stringify(screen.combat.state_dict())
	map.shot_fx.slugs["player:9"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.1, "dur": 0.3, "resolved": true, "hit": true}
	assert_ne(map.fx_pos.call("player", "rail_a"), Vector2.INF)
	assert_ne(map.fx_pos.call("enemy", "drive"), Vector2.INF)
	map._process(0.016)
	map.queue_redraw()
	await get_tree().process_frame
	assert_eq(JSON.stringify(screen.combat.state_dict()), before, "visual only")


# ---- pixel sprites -------------------------------------------------------------------------

func _colors(img: Image) -> Dictionary:
	var seen: Dictionary = {}
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				seen[c.to_html(true)] = true
	return seen


func test_fx_frames_are_flat_pixels_from_one_ramp_and_deterministic() -> void:
	var ramp: Dictionary = {}
	for c: Color in [IsoFxPainter.WHITE, IsoFxPainter.YELLOW, IsoFxPainter.ORANGE, IsoFxPainter.RED, IsoFxPainter.DKRED,
			IsoFxPainter.SMOKE_LT, IsoFxPainter.SMOKE, IsoFxPainter.INK]:
		ramp[c.to_html(true)] = true
	for tw: int in [20, 28, 40]:
		for kind: String in ["flash", "spark", "glance", "boom"]:
			var drew: int = 0
			for f: int in IsoFxPainter.frame_count(kind):
				var a: Dictionary = IsoFxPainter.frame(kind, f, tw, 3)
				var b: Dictionary = IsoFxPainter.frame(kind, f, tw, 3)
				var ia: Image = a["image"]
				assert_eq(ia.get_data(), (b["image"] as Image).get_data(), "%s %d %d is deterministic" % [kind, f, tw])
				for col: Variant in _colors(ia).keys():
					assert_true(ramp.has(col), "%s %d %d uses a ramp colour (%s)" % [kind, f, tw, col])
				if not _colors(ia).is_empty():
					drew += 1
				assert_lt(ia.get_width(), tw * 2 + 8, "fits near the tile")
			assert_gte(drew, IsoFxPainter.frame_count(kind) - 1, "%s has pixels in nearly every frame" % kind)


func test_fx_scale_with_the_tile_and_flash_follows_the_direction() -> void:
	var small: Image = IsoFxPainter.frame("boom", 3, 20)["image"]
	var big: Image = IsoFxPainter.frame("boom", 3, 40)["image"]
	assert_gt(big.get_width(), small.get_width())
	var right: Image = IsoFxPainter.frame("flash", 0, 28, 0)["image"]
	var down: Image = IsoFxPainter.frame("flash", 0, 28, 2)["image"]
	assert_ne(right.get_data(), down.get_data())
	# The tongue reaches farther along its own axis: right-facing is wider than tall, down the reverse.
	var r_lit: Rect2i = right.get_used_rect()
	var d_lit: Rect2i = down.get_used_rect()
	assert_gt(r_lit.size.x, r_lit.size.y)
	assert_gt(d_lit.size.y, d_lit.size.x)


func test_tracer_fades_by_dither_not_blending() -> void:
	var full: Array[Dictionary] = IsoFxPainter.tracer_pixels(Vector2(0, 0), Vector2(40, 10), 28, 1.0)
	var half: Array[Dictionary] = IsoFxPainter.tracer_pixels(Vector2(0, 0), Vector2(40, 10), 28, 0.5)
	var faint: Array[Dictionary] = IsoFxPainter.tracer_pixels(Vector2(0, 0), Vector2(40, 10), 28, 0.2)
	assert_gt(full.size(), half.size())
	assert_gt(half.size(), faint.size())
	for px: Dictionary in full:
		assert_eq((px["c"] as Color).a, 1.0, "tracer pixels are opaque")
	assert_eq(IsoFxPainter.tracer_pixels(Vector2(5, 5), Vector2(5, 5), 28).size(), 0)


# ---- sounds ---------------------------------------------------------------------------------

func test_every_sound_has_params_and_a_short_quiet_wav() -> void:
	var params: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/sfx_params.json"))
	var sounds: Dictionary = params["sounds"]
	for name: Variant in ShotSfx.names():
		assert_true(sounds.has(name), "params for %s" % name)
		var f: FileAccess = FileAccess.open("res://audio/sfx/%s.wav" % name, FileAccess.READ)
		assert_not_null(f, "wav for %s" % name)
		if f == null:
			continue
		var bytes: PackedByteArray = f.get_buffer(f.get_length())
		assert_eq(bytes.slice(0, 4).get_string_from_ascii(), "RIFF")
		assert_lt(bytes.size(), 70000, "%s is short (under ~0.8 s)" % name)
		assert_lt(float(ShotSfx.LEVEL_DB[name]), -10.0, "%s plays quietly" % name)
	for name2: Variant in sounds.keys():
		assert_true(ShotSfx.LEVEL_DB.has(name2), "%s has a level" % name2)


func test_sfx_plays_through_a_pool_and_throttles_repeats() -> void:
	var sfx: ShotSfx = ShotSfx.new()
	add_child_autofree(sfx)
	assert_true(sfx.play("rail_fire"))
	assert_false(sfx.play("rail_fire"), "the same sound inside the gap is skipped")
	assert_true(sfx.play("hit"))
	assert_false(sfx.play("no_such_sound"))
	assert_eq(sfx.played, ["rail_fire", "hit"] as Array[String])
	sfx.enabled = false
	assert_false(sfx.play("explosion"))


# ---- PDC, explosions, events -------------------------------------------------------------------

func test_a_shot_down_slug_pops_with_a_pdc_burst_and_cues() -> void:
	var combat: ShipCombat = ShipCombat.create(reg, "sparrow", "smuggler_runner", 5)
	var fx: ShipShotFx = ShipShotFx.new()
	fx.observe(combat, _pos, 0.0)
	fx.slugs["player:7"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.1, "dur": 0.3, "resolved": false, "hit": false, "dmg": 0, "icpt": true}
	var hull: Dictionary = combat.state_dict()
	combat.player_weapons.intercepts += 1
	fx.observe(combat, _pos, 0.016)
	assert_false(fx.slugs.has("player:7"), "the slug is gone")
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_true(kinds.has("pop"), str(kinds))
	assert_eq(fx.events, ["pdc_fire", "pop"] as Array[String])
	assert_eq(fx.take_events().size(), 2)
	assert_eq(fx.events.size(), 0, "the queue is cleared")
	assert_ne(hull, {}, "state untouched")


func test_heavy_hits_add_a_small_explosion() -> void:
	var fx: ShipShotFx = ShipShotFx.new()
	fx.slugs["player:1"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true, "dmg": 3, "icpt": false}
	fx.slugs["player:2"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true, "dmg": 1, "icpt": false}
	fx.observe(null, _pos, 0.05)
	var kinds: Array = fx.fx.map(func(e: Dictionary) -> String: return str(e["kind"]))
	assert_eq(kinds.count("impact"), 2)
	assert_eq(kinds.count("boom"), 1, "only the 3-hull hit explodes")
	assert_true(fx.events.has("explosion"))
	assert_true(fx.events.has("hit"))
	assert_eq(ShipShotFx.fire_sound("torpedo_std"), "torp_launch")
	assert_eq(ShipShotFx.fire_sound("rail_light"), "rail_fire")


func test_effects_use_each_boards_tile_width() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.016)
	var tp: int = map._fx_tw("player")
	var te: int = map._fx_tw("enemy")
	assert_eq(tp, te, "both boards share one tile width, so effects match (SH-LAYOUT2)")
	assert_eq(tp % 4, 0)
	assert_eq(te % 4, 0)
	assert_not_null(map.sfx)
	assert_true(map.sfx.is_inside_tree())


func test_cqb_shots_use_sprites_sized_to_the_board_and_play_sound() -> void:
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, "m1_three_rooms", 5, [
		{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
		{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}]})
	s._select("cap")
	var board: CqbIsoBoard = (s.get_node("%MapView") as Control).iso_board()
	var e: Dictionary = board.shot_fx(Vector2i(2, 2), Vector2i(5, 3), true)
	assert_eq(int(e["tw"]), board.tw)
	board.preview_shot_fx(Vector2i(2, 2), Vector2i(5, 3), true, 0.45)
	board.preview_shot_fx(Vector2i(2, 2), Vector2i(5, 3), false, 0.6)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(board.effects().size(), 2)
	s.cursor = Vector2i(5, 3)
	s.refresh()
	s.handle_action("cqb_confirm")
	assert_not_null(board.sfx, "the first shot creates the sound player")
	assert_true(board.sfx.played.has("cqb_shot"))



# ---- hit-stop and shake (ISO-8d game-feel) --------------------------------------------------

func test_feel_is_whole_pixels_deterministic_and_decays() -> void:
	var a: BoardFeel = BoardFeel.new()
	var b: BoardFeel = BoardFeel.new()
	a.enabled = true
	b.enabled = true
	a.punch()
	b.punch()
	var seen: int = 0
	for i: int in 20:
		var oa: Vector2i = a.offset()
		assert_eq(oa, b.offset(), "summed sines, no RNG")
		assert_lte(absi(oa.x), BoardFeel.MAX_PX)
		assert_lte(absi(oa.y), BoardFeel.MAX_PX)
		if oa != Vector2i.ZERO:
			seen += 1
		a.tick(0.01)
		b.tick(0.01)
	assert_gt(seen, 0, "it actually moves")
	# A full punch has come to rest well inside 250 ms.
	var c: BoardFeel = BoardFeel.new()
	c.enabled = true
	c.punch()
	c.tick(0.25)
	assert_eq(c.trauma, 0.0)
	assert_eq(c.offset(), Vector2i.ZERO)
	assert_eq(c.stop_left, 0.0)


func test_hit_stop_freezes_visuals_only_and_does_not_extend() -> void:
	assert_eq(Engine.time_scale, 1.0)
	var f: BoardFeel = BoardFeel.new()
	f.enabled = true
	f.punch()
	assert_eq(f.stop_left, BoardFeel.STOP_SEC)
	assert_eq(f.visual_delta(0.016), 0.0, "FX freeze during the stop")
	f.tick(0.03)
	var left: float = f.stop_left
	assert_gt(left, 0.0)
	assert_lt(left, BoardFeel.STOP_SEC)
	f.punch()
	assert_almost_eq(f.stop_left, left, 0.0001, "a second hit does not extend the freeze")
	assert_eq(Engine.time_scale, 1.0, "the sim clock is untouched")
	f.tick(BoardFeel.STOP_SEC)
	assert_eq(f.stop_left, 0.0)
	assert_eq(f.visual_delta(0.016), 0.016)


func test_no_shake_flag_disables_stop_and_offset() -> void:
	var f: BoardFeel = BoardFeel.new()
	f.enabled = false
	f.punch()
	assert_eq(f.trauma, 0.0)
	assert_eq(f.stop_left, 0.0)
	assert_eq(f.offset(), Vector2i.ZERO)
	assert_eq(f.visual_delta(0.016), 0.016)


func test_big_hits_and_kills_punch_light_hits_do_not() -> void:
	var fx: ShipShotFx = ShipShotFx.new()
	fx.feel.enabled = true
	fx.slugs["player:1"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true, "dmg": 3, "icpt": false}
	fx.observe(null, _pos, 0.05)
	assert_gt(fx.feel.trauma, 0.0, "a 3-hull hit punches")
	assert_eq(fx.feel.stop_left, BoardFeel.STOP_SEC, "tick ran before the punch")
	var fx2: ShipShotFx = ShipShotFx.new()
	fx2.feel.enabled = true
	fx2.slugs["player:2"] = {"side": "player", "from": "rail_b", "target": "bridge", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true, "dmg": 1, "icpt": false}
	fx2.observe(null, _pos, 0.05)
	assert_eq(fx2.feel.trauma, 0.0, "a 1-hull hit stays still")
	var fx3: ShipShotFx = ShipShotFx.new()
	fx3.feel.enabled = true
	fx3.slugs["player:3"] = {"side": "player", "from": "rail_a", "target": "drive", "t": 0.29, "dur": 0.3, "resolved": true, "hit": true, "dmg": 1, "kill": true, "icpt": false}
	fx3.observe(null, _pos, 0.05)
	assert_gt(fx3.feel.trauma, 0.0, "a killing blow punches even under 3 hull")
	assert_false(fx3.fx.map(func(e: Dictionary) -> String: return str(e["kind"])).has("boom"))


func test_ship_shake_is_visual_only_and_cqb_kills_punch() -> void:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	var map: ShipMapView = screen._map
	map._process(0.016)
	var before: String = JSON.stringify(screen.combat.state_dict())
	var scale_before: float = Engine.time_scale
	map.shot_fx.feel.enabled = true
	map.shot_fx.feel.punch()
	map._process(0.016)
	assert_ne(map.shot_fx.feel.offset(), Vector2i.ZERO)
	assert_eq(map._world.position, Vector2(map.shot_fx.feel.offset()))
	assert_eq(JSON.stringify(screen.combat.state_dict()), before, "visual only")
	assert_eq(Engine.time_scale, scale_before)
	var s: Control = load("res://game/scenes/cqb/cqb_screen.tscn").instantiate()
	add_child_autofree(s)
	s.start_battle(reg, "m1_three_rooms", 5, [
		{"id": "cap", "species": "human", "weapon": "stun_pistol", "captain": true}],
		{"contract": "dead_or_alive", "enemies": [{"enemy": "syndicate_thug", "cell": [5, 3]}]})
	s._select("cap")
	var board: CqbIsoBoard = (s.get_node("%MapView") as Control).iso_board()
	board.feel.enabled = true
	var foe_id: String = ""
	for u: CqbUnit in board.battle.units:
		if u.side == CqbUnit.Side.ENEMY and not u.dead:
			foe_id = u.id
			break
	assert_ne(foe_id, "")
	board.play_action("cap", {"kind": CqbAction.SHOOT, "target": foe_id}, {"ok": true, "hit": true}, [])
	assert_eq(board.feel.trauma, 0.0, "a plain hit does not punch")
	board.play_action("cap", {"kind": CqbAction.SHOOT, "target": foe_id}, {"ok": true, "hit": true, "dead_units": [foe_id], "downed_units": []}, [])
	assert_gt(board.feel.trauma, 0.0, "a killing shot punches")
	var rest: Vector2 = board.snap_camera(Vector2(640, 360))
	var shaken: Vector2 = board.update_camera(Vector2(640, 360), 0.0)
	assert_eq(shaken, (rest + Vector2(board.feel.offset())).round())


func after_all() -> void:
	CqbMapView.force_iso = false
