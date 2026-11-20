extends GutTest
## A-05: ship floor plans (room x,y,w,h in 32px cells): ShipLayout geometry, link anchors,
## the old link graph kept, and the bad-layout fixture matching the Python golden list.

const FIXTURES: String = "res://tests/fixtures"
const OLD_LINKS: Dictionary = {
	"sparrow": [
		"bridge-life", "bridge-rail_a", "bridge-rail_b", "brig-life", "brig-rail_b", "drive-fold",
		"drive-pod", "drive-reactor", "life-reactor", "pdc-rail_a", "pdc-reactor", "radiators-reactor",
	],
	"smuggler_runner": [
		"bridge-life", "bridge-pdc", "drive-fold", "drive-reactor", "life-reactor", "pdc-rail",
		"pdc-reactor", "radiators-reactor",
	],
}
const ROOM_COUNTS: Dictionary = {"sparrow": 11, "smuggler_runner": 8}


func _registry() -> DataRegistry:
	var reg: DataRegistry = DataRegistry.new()
	assert_true(reg.load_dir("res://data"), str(reg.errors))
	return reg


func _edges(ship: Dictionary) -> Array:
	var seen: Dictionary = {}
	for r: Dictionary in ship["rooms"]:
		for link: Variant in r["links"]:
			var pair: Array = [str(r["id"]), str(link)]
			pair.sort()
			seen["%s-%s" % pair] = true
	var out: Array = seen.keys()
	out.sort()
	return out


func test_touches_needs_a_shared_wall_cell() -> void:
	assert_true(ShipLayout.touches(Rect2i(0, 0, 2, 2), Rect2i(2, 1, 2, 2)))
	assert_false(ShipLayout.touches(Rect2i(0, 0, 2, 2), Rect2i(2, 2, 2, 2)), "corner only")
	assert_false(ShipLayout.touches(Rect2i(0, 0, 2, 2), Rect2i(3, 0, 2, 2)), "a gap")
	assert_false(ShipLayout.touches(Rect2i(0, 0, 3, 3), Rect2i(1, 1, 3, 3)), "overlap is not a wall")
	assert_true(ShipLayout.overlaps(Rect2i(0, 0, 3, 3), Rect2i(2, 2, 3, 3)))
	assert_false(ShipLayout.overlaps(Rect2i(0, 0, 2, 2), Rect2i(2, 0, 2, 2)), "edge only")


func test_room_counts_and_decks() -> void:
	var reg: DataRegistry = _registry()
	for id: String in ROOM_COUNTS.keys():
		var ship: Dictionary = reg.ship(id)
		assert_eq((ship["rooms"] as Array).size(), int(ROOM_COUNTS[id]), id)
		assert_eq(ShipLayout.decks(ship), [0, 1, 2] as Array[int], id)
		var total: int = 0
		for d: int in ShipLayout.decks(ship):
			total += ShipLayout.rooms_on_deck(ship, d).size()
		assert_eq(total, int(ROOM_COUNTS[id]), id)


func test_old_links_are_kept() -> void:
	var reg: DataRegistry = _registry()
	for id: String in OLD_LINKS.keys():
		assert_eq(_edges(reg.ship(id)), OLD_LINKS[id], id)


func test_every_link_has_a_physical_anchor() -> void:
	var reg: DataRegistry = _registry()
	for id: String in OLD_LINKS.keys():
		var ship: Dictionary = reg.ship(id)
		for r: Dictionary in ship["rooms"]:
			for link: Variant in r["links"]:
				var anchor: Dictionary = ShipLayout.link_anchor(ship, str(r["id"]), str(link))
				assert_false(anchor.is_empty(), "%s %s->%s" % [id, r["id"], link])
				var other: Dictionary = ShipLayout.room(ship, str(link))
				if anchor["kind"] == "door":
					assert_eq(r["deck"], other["deck"])
					assert_true(ShipLayout.rect(r).has_point(anchor["a_cell"]), "a_cell in room")
					assert_true(ShipLayout.rect(other).has_point(anchor["b_cell"]), "b_cell in room")
					var d: Vector2i = (anchor["b_cell"] as Vector2i) - (anchor["a_cell"] as Vector2i)
					assert_eq(absi(d.x) + absi(d.y), 1, "door cells are neighbours")
				else:
					assert_eq(absi(int(r["deck"]) - int(other["deck"])), 1)
					assert_true(ShipLayout.rect(r).has_point(anchor["cell"]), "hatch in room")
					assert_true(ShipLayout.rect(other).has_point(anchor["cell"]), "hatch in linked room")


func test_unlinked_rooms_have_no_anchor() -> void:
	var ship: Dictionary = _registry().ship("sparrow")
	assert_true(ShipLayout.link_anchor(ship, "bridge", "fold").is_empty())
	assert_true(ShipLayout.link_anchor(ship, "bridge", "no_such_room").is_empty())


func test_room_at_and_grid_size() -> void:
	var ship: Dictionary = _registry().ship("sparrow")
	assert_eq(ShipLayout.grid_size(ship), Vector2i(16, 8))
	assert_eq(ShipLayout.room_at(ship, 2, Vector2i(4, 3))["id"], "bridge")
	assert_eq(ShipLayout.room_at(ship, 1, Vector2i(4, 3))["id"], "rail_a")
	assert_true(ShipLayout.room_at(ship, 1, Vector2i(0, 0)).is_empty(), "open hull")


func test_door_cells_for_known_links() -> void:
	var ship: Dictionary = _registry().ship("sparrow")
	var door: Dictionary = ShipLayout.link_anchor(ship, "rail_a", "pdc")
	assert_eq(door["kind"], "door")
	assert_eq(door["a_cell"], Vector2i(2, 3))
	assert_eq(door["b_cell"], Vector2i(2, 4))
	var hatch: Dictionary = ShipLayout.link_anchor(ship, "bridge", "life")
	assert_eq(hatch["kind"], "hatch")
	assert_eq(hatch["cell"], Vector2i(7, 3))
