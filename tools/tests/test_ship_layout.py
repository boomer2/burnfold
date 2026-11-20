"""A-05: ship floor plans (room x,y,w,h in 32px cells) validate and keep the old links."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

DATA = ROOT / "data"
GOLDEN = json.loads((ROOT / "tests/fixtures/expected_errors.json").read_text(encoding="utf-8"))

# Link graphs as they were before A-05 (M2-02). The floor plan must not change them.
OLD_LINKS = {
    "sparrow": [
        ("bridge", "life"), ("bridge", "rail_a"), ("bridge", "rail_b"), ("brig", "life"),
        ("brig", "rail_b"), ("drive", "fold"), ("drive", "pod"), ("drive", "reactor"),
        ("life", "reactor"), ("pdc", "rail_a"), ("pdc", "reactor"), ("radiators", "reactor"),
    ],
    "smuggler_runner": [
        ("bridge", "life"), ("bridge", "pdc"), ("drive", "fold"), ("drive", "reactor"),
        ("life", "reactor"), ("pdc", "rail"), ("pdc", "reactor"), ("radiators", "reactor"),
    ],
}
ROOM_COUNTS = {"sparrow": 11, "smuggler_runner": 8}


def load(name, base=DATA):
    return json.loads((base / "ships" / f"{name}.json").read_text(encoding="utf-8"))


def edges(ship):
    return sorted({tuple(sorted((r["id"], link))) for r in ship["rooms"] for link in r["links"]})


class TestShipLayout(unittest.TestCase):
    def test_real_floor_plans_validate(self) -> None:
        errors, _ = data_rules.validate(DATA)
        self.assertEqual(errors, [])

    def test_room_counts_and_three_decks(self) -> None:
        for name, count in ROOM_COUNTS.items():
            ship = load(name)
            self.assertEqual(len(ship["rooms"]), count, name)
            self.assertEqual(sorted({r["deck"] for r in ship["rooms"]}), [0, 1, 2], name)

    def test_links_are_unchanged(self) -> None:
        for name, want in OLD_LINKS.items():
            self.assertEqual(edges(load(name)), want, name)

    def test_every_room_has_integer_cells_inside_the_grid(self) -> None:
        for name in OLD_LINKS:
            ship = load(name)
            gw, gh = ship["grid"]["w"], ship["grid"]["h"]
            self.assertLessEqual(gw, data_rules.SHIP_GRID_MAX_W)
            self.assertLessEqual(gh, data_rules.SHIP_GRID_MAX_H)
            for r in ship["rooms"]:
                for k in "xywh":
                    self.assertIsInstance(r[k], int, f"{name}.{r['id']}.{k}")
                self.assertGreaterEqual(r["x"], 0)
                self.assertGreaterEqual(r["y"], 0)
                self.assertGreaterEqual(r["w"], 1)
                self.assertGreaterEqual(r["h"], 1)
                self.assertLessEqual(r["x"] + r["w"], gw, f"{name}.{r['id']}")
                self.assertLessEqual(r["y"] + r["h"], gh, f"{name}.{r['id']}")

    def test_no_two_rooms_overlap_on_a_deck(self) -> None:
        for name in OLD_LINKS:
            rooms = load(name)["rooms"]
            for i, a in enumerate(rooms):
                for b in rooms[:i]:
                    if a["deck"] == b["deck"]:
                        self.assertFalse(
                            data_rules._rects_overlap((a["x"], a["y"], a["w"], a["h"]), (b["x"], b["y"], b["w"], b["h"])),
                            f"{name}: {a['id']} overlaps {b['id']}")

    def test_links_are_physical(self) -> None:
        for name in OLD_LINKS:
            ship = load(name)
            by_id = {r["id"]: r for r in ship["rooms"]}
            for a_id, b_id in edges(ship):
                a, b = by_id[a_id], by_id[b_id]
                ra, rb = (a["x"], a["y"], a["w"], a["h"]), (b["x"], b["y"], b["w"], b["h"])
                if a["deck"] == b["deck"]:
                    self.assertTrue(data_rules._rects_touch(ra, rb), f"{name}: {a_id}-{b_id} no shared wall")
                else:
                    self.assertEqual(abs(a["deck"] - b["deck"]), 1, f"{name}: {a_id}-{b_id}")
                    self.assertTrue(data_rules._rects_overlap(ra, rb), f"{name}: {a_id}-{b_id} no shared cell")

    def test_frozen_sim_data_has_the_same_plan(self) -> None:
        frozen = ROOT / "tests/fixtures/sim_golden/data"
        for name in OLD_LINKS:
            # Numbers in the frozen copy may differ from live tuning; the plan itself must not.
            def plan(ship):
                return (ship["grid"], [(r["id"], r["deck"], r["x"], r["y"], r["w"], r["h"], r["links"]) for r in ship["rooms"]])
            self.assertEqual(plan(load(name, frozen)), plan(load(name)), name)

    def test_geometry_helpers(self) -> None:
        self.assertTrue(data_rules._rects_touch((0, 0, 2, 2), (2, 1, 2, 2)))
        self.assertFalse(data_rules._rects_touch((0, 0, 2, 2), (2, 2, 2, 2)))  # corner only
        self.assertFalse(data_rules._rects_touch((0, 0, 2, 2), (3, 0, 2, 2)))  # a gap
        self.assertFalse(data_rules._rects_touch((0, 0, 3, 3), (1, 1, 3, 3)))  # overlap is not a wall
        self.assertTrue(data_rules._rects_overlap((0, 0, 3, 3), (2, 2, 3, 3)))
        self.assertFalse(data_rules._rects_overlap((0, 0, 2, 2), (2, 0, 2, 2)))  # edge only

    def test_bad_layout_fixture_matches_golden(self) -> None:
        errors, _ = data_rules.validate(DATA, ROOT / "tests/fixtures/data_bad_layout")
        self.assertEqual(data_rules.normalize(errors), GOLDEN["data_bad_layout"])
        joined = "\n".join(errors)
        for text in ("overlaps room 'rail_a' on deck 1", "extends outside the 12x6 grid",
                     "is 2 decks away", "shares no wall", "shares no cell",
                     "must be an integer >= 0", "must be an integer >= 1", "missing field 'w'"):
            self.assertIn(text, joined)


if __name__ == "__main__":
    unittest.main()
