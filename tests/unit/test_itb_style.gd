extends GutTest
## SR-7: the ITB-like art variant is opt-in, palette-bound, and never changes sim data.

var reg: DataRegistry
var plan: Dictionary


func before_all() -> void:
	reg = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	plan = reg.ship("sparrow")


func after_each() -> void:
	ItbStyle.set_enabled(false)
	Iso.itb = false


func _board(is_enemy: bool = false) -> Image:
	var tw: int = 32
	var ext: Rect2 = IsoShipPainter.extent(plan, tw)
	var o: Vector2i = Vector2i(int(-ext.position.x), int(-ext.position.y))
	return IsoShipPainter.paint(plan, tw, o, Vector2i(int(ext.size.x), int(ext.size.y)), is_enemy)


func test_default_is_off() -> void:
	assert_false(ItbStyle.enabled, "the pilot style is opt-in")


func test_board_pixels_are_all_palette_colours() -> void:
	ItbStyle.set_enabled(true)
	var img: Image = _board()
	var allowed: Dictionary = {}
	for c: Color in ItbStyle.palette():
		allowed[(c.r8 << 16) | (c.g8 << 8) | c.b8] = true
	var seen: int = 0
	var bad: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a8 == 0:
				continue
			seen += 1
			if not allowed.has((px.r8 << 16) | (px.g8 << 8) | px.b8):
				bad += 1
	assert_gt(seen, 1000, "the board has opaque pixels")
	assert_eq(bad, 0, "every opaque pixel is a palette colour")


func test_silhouette_uses_one_outline_colour() -> void:
	ItbStyle.set_enabled(true)
	var img: Image = _board()
	var outline_n: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a8 != 0 and px.r8 == ItbStyle.OUTLINE.r8 and px.g8 == ItbStyle.OUTLINE.g8 and px.b8 == ItbStyle.OUTLINE.b8:
				outline_n += 1
	assert_gt(outline_n, 200, "the silhouette is outlined in the one near-black")


func test_style_is_a_variant_not_a_replacement() -> void:
	var before: Image = _board()
	ItbStyle.set_enabled(true)
	var itb: Image = _board()
	ItbStyle.set_enabled(false)
	var again: Image = _board()
	assert_ne(before.get_data(), itb.get_data(), "ITB art differs from the default")
	assert_eq(before.get_data(), again.get_data(), "turning it off restores the default pixels")


func test_panel_has_cut_corner_and_border() -> void:
	var img: Image = ItbStyle.panel_image(Vector2i(60, 30), Color.CYAN, {})
	assert_eq(img.get_pixel(0, 0).a8, 0, "top-left corner is cut")
	assert_eq(img.get_pixel(30, 0), ItbStyle.UI_BORDER, "1px steel-blue border")
	assert_eq(img.get_pixel(30, 15), ItbStyle.UI_FILL if 15 % 2 == 0 else ItbStyle.UI_FILL_2, "navy fill")


func test_itb_projection_is_3_to_4_and_default_stays_2_to_1() -> void:
	assert_eq(Iso.half_h(32), 8, "default 2:1")
	Iso.itb = true
	assert_eq(Iso.half_h(32), 12, "ITB 3:4: tile 32 x 24")
	assert_eq(Iso.tile_h(56), 42, "the 56 x 42 diamond")
	Iso.itb = false
	assert_eq(Iso.half_h(32), 8, "flag off again")


func test_itb_tiles_cover_the_plane_exactly_once() -> void:
	Iso.itb = true
	for tw: int in [16, 24, 32, 40, 48, 56, 64]:
		var cover: Dictionary = {}
		for cy: int in range(0, 4):
			for cx: int in range(0, 4):
				var n: Vector2i = Vector2i(Iso.to_screen(Vector2(cx, cy), tw))
				for r: int in Iso.tile_h(tw):
					var sp: Vector2i = Iso.row_span(r, tw)
					for x: int in range(sp.x, sp.y + 1):
						var k: Vector2i = n + Vector2i(x, r)
						cover[k] = int(cover.get(k, 0)) + 1
		var dup: int = 0
		var holes: int = 0
		for k2: Variant in cover.keys():
			if int(cover[k2]) > 1:
				dup += 1
		# Interior pixels of the 4 x 4 block (away from its ragged outer edge) have no holes.
		var c0: Vector2i = Vector2i(Iso.to_screen(Vector2(2, 2), tw))
		for dy: int in range(-Iso.half_h(tw) / 2, Iso.half_h(tw) / 2):
			for dx: int in range(-Iso.half_w(tw) / 2, Iso.half_w(tw) / 2):
				if not cover.has(c0 + Vector2i(dx, dy + Iso.half_h(tw))):
					holes += 1
		assert_eq(dup, 0, "no overlap at tw %d" % tw)
		assert_eq(holes, 0, "no gap at tw %d" % tw)


func test_itb_pick_round_trip_and_crew_frame() -> void:
	Iso.itb = true
	for tw: int in [24, 32, 48]:
		for cy: int in range(0, 6):
			for cx: int in range(0, 6):
				var cell: Vector2i = Vector2i(cx, cy)
				assert_eq(Iso.cell_at(Iso.cell_center(cell, tw), tw), cell, "centre of %s at tw %d picks itself" % [cell, tw])
	var fr: Dictionary = IsoCrewPainter.frame(false, 32, 1, "idle", 0)
	var img: Image = fr["image"]
	var opaque: int = 0
	var ink: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var px: Color = img.get_pixel(x, y)
			if px.a > 0.9:
				opaque += 1
				if px.r8 == ItbStyle.OUTLINE.r8 and px.g8 == ItbStyle.OUTLINE.g8 and px.b8 == ItbStyle.OUTLINE.b8:
					ink += 1
	assert_gt(opaque, 400, "ITB crew frame has a body")
	assert_gt(ink, 60, "ITB crew has the near-black outline")
	assert_gte(IsoCrewPainter.body_h(32), Iso.tile_h(32), "ITB crew is at least a tile tall")
	Iso.itb = false
	assert_lt(IsoCrewPainter.body_h(32), 40, "default crew size unchanged")


# ---- v3: display layout (Art-ITB-23..28) -------------------------------------------------------

func _itb_screen() -> Control:
	var screen: Control = load("res://game/scenes/ship/ship_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.live = false
	ItbStyle.set_enabled(true)  # after _ready (which reads --style) so the board is built in ITB mode
	screen.start_combat(reg, "sparrow", "smuggler_runner", 5)
	return screen


func test_display_layout_is_coarse_valid_and_leaves_the_sim_alone() -> void:
	for id: String in ["sparrow", "smuggler_runner"]:
		var sim: Dictionary = reg.ship(id)
		var d: Dictionary = ShipDisplay.build(sim)
		var cells: int = int(d["grid"]["w"]) * int(d["grid"]["h"])
		assert_lte(cells, 18, "%s: coarse board (%d tiles)" % [id, cells])
		assert_eq((d["rooms"] as Array).size(), (sim["rooms"] as Array).size(), "same rooms")
		var rects: Dictionary = {}
		for rv: Variant in d["rooms"]:
			var r: Dictionary = rv
			rects[str(r["id"])] = ShipLayout.rect(r)
			assert_gte(ShipLayout.rect(r).size.x, 1)
			assert_gte(ShipLayout.rect(r).size.y, 1)
		var ids: Array = rects.keys()
		for i: int in ids.size():
			for j: int in range(i + 1, ids.size()):
				assert_false((rects[ids[i]] as Rect2i).intersects(rects[ids[j]]), "%s/%s do not overlap" % [ids[i], ids[j]])
		for rv2: Variant in sim["rooms"]:
			var a: Dictionary = rv2
			for b: Variant in a.get("links", []):
				var sb: Dictionary = ShipLayout.room(sim, str(b))
				if ShipLayout.touches(ShipLayout.rect(a), ShipLayout.rect(sb)):
					assert_true(ShipLayout.touches(rects[str(a["id"])], rects[str(b)]), "%s-%s still share a wall" % [a["id"], b])
	var bridge: Dictionary = ShipLayout.room(reg.ship("sparrow"), "bridge")
	assert_eq(ShipLayout.rect(bridge), Rect2i(10, 2, 4, 3), "sim plan data is untouched")
	assert_eq(int(ShipDisplay.build(reg.ship("sparrow"))["grid"]["w"]) * int(ShipDisplay.build(reg.ship("sparrow"))["grid"]["h"]), 12, "Sparrow: 12 big tiles")


func test_clicking_each_display_tile_selects_its_room() -> void:
	var screen: Control = _itb_screen()
	var map: ShipMapView = screen._map
	map._process(0.0)
	assert_true(map.display_layout())
	var offsets: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(0.85, 0.85), Vector2(0.15, 0.85), Vector2(0.85, 0.15), Vector2(0.3, 0.3), Vector2(0.1, 0.1), Vector2(0.5, 0.15), Vector2(0.15, 0.5), Vector2(0.5, 0.85), Vector2(0.85, 0.5)]
	for side: Array in [[screen.combat.player, false], [screen.combat.enemy, true]]:
		var ship: ShipState = side[0]
		var plan: Dictionary = map._plan(ship)
		var m: Dictionary = map.view_metrics(ship, map.area_for(side[1]))
		var tw: int = int(m["cell"])
		var origin: Vector2 = m["origin"]
		for rv: Variant in plan["rooms"]:
			var room: Dictionary = rv
			var rc: Rect2i = ShipLayout.rect(room)
			var clicks: int = 0
			for y: int in range(rc.position.y, rc.end.y):
				for x: int in range(rc.position.x, rc.end.x):
					for off: Vector2 in offsets:
						var pt: Vector2 = origin + Iso.to_screen(Vector2(x, y) + off, tw)
						# The deck plane always inverts to the tile (the same transform the painter uses).
						assert_eq(str(ShipLayout.room_at(plan, Iso.cell_at(pt - origin, tw)).get("id", "")), str(room["id"]))
						var tall: String = map._tall_hit(ship, plan, origin, tw, pt)
						if tall != "" and tall != str(room["id"]):
							continue  # another room's crew body or machine stands there: it selects its own room
						var hit: Dictionary = map.room_at(pt)
						assert_eq(str(hit.get("room", "")), str(room["id"]), "click in %s tile (%d,%d)" % [room["id"], x, y])
						clicks += 1
			assert_gt(clicks, 0, "room %s can be clicked" % room["id"])
	# Crew stand on their own room's tiles.
	for k: Variant in map._crew_nodes.keys():
		var spr: Node2D = map._crew_nodes[k] as Node2D
		var is_enemy: bool = str(k).begins_with("enemy")
		var ship2: ShipState = screen.combat.enemy if is_enemy else screen.combat.player
		var m2: Dictionary = map.view_metrics(ship2, map.area_for(is_enemy))
		var rp: Vector2 = Iso.to_plan(spr.position - (m2["origin"] as Vector2), int(m2["cell"]))
		var src: Dictionary = ShipLayout.room(map._plan(ship2), str(spr.get_meta("room", "")))
		assert_true(Rect2(ShipLayout.rect(src)).grow(0.25).has_point(rp), "%s stands in its room (%s)" % [k, rp])
	# Arrow keys still find neighbours on the display board.
	var moved: int = 0
	for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if screen._neighbor(screen.combat.player, "life", dv) != "":
			moved += 1
	assert_gte(moved, 2, "arrow keys move between display rooms")


func test_display_board_is_bigger_and_default_is_untouched() -> void:
	var screen: Control = _itb_screen()
	var map: ShipMapView = screen._map
	var pm: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	assert_gte(int(pm["cell"]), 48, "ITB display tiles are big (v2 used 32)")
	ItbStyle.set_enabled(false)
	Iso.itb = false
	var plain: Dictionary = map.view_metrics(screen.combat.player, map.area_for(false))
	assert_eq(int(plain["cell"]), 28, "default style keeps the 28 px board")
