"""A-05/A-11: ship floor plans (one deck, room x,y,w,h in 32px cells) validate and keep the old links."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

DATA = ROOT / "data"
GOLDEN = json.loads((ROOT / "tests/fixtures/expected_errors.json").read_text(encoding="utf-8"))

# Link graphs as they were before A-05 (M2-02). Neither the floor plan nor the single-deck change (A-11) may change them.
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

    def test_room_counts_and_one_deck(self) -> None:
        for name, count in ROOM_COUNTS.items():
            ship = load(name)
            self.assertEqual(len(ship["rooms"]), count, name)
            for r in ship["rooms"]:
                self.assertNotIn("deck", r, f"{name}.{r['id']}: A-11 removed the deck field")
                self.assertNotIn("deck", data_rules.ROOM_FIELDS)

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

    def test_no_two_rooms_overlap(self) -> None:
        for name in OLD_LINKS:
            rooms = load(name)["rooms"]
            for i, a in enumerate(rooms):
                for b in rooms[:i]:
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
                self.assertTrue(data_rules._rects_touch(ra, rb), f"{name}: {a_id}-{b_id} no shared wall")

    def test_frozen_sim_data_has_the_same_plan(self) -> None:
        frozen = ROOT / "tests/fixtures/sim_golden/data"
        for name in OLD_LINKS:
            # Numbers in the frozen copy may differ from live tuning; the plan itself must not.
            def plan(ship):
                return (ship["grid"], [(r["id"], r["x"], r["y"], r["w"], r["h"], r["links"]) for r in ship["rooms"]])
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
        for text in ("overlaps room 'rail_a'", "extends outside the 10x5 grid",
                     "shares no wall", "removed field: a ship is one deck",
                     "must be an integer >= 0", "must be an integer >= 1", "missing field 'w'",
                     "does not cover room 'bridge'", "unknown kind 'laser'", "must be one of n, s, e, w"):
            self.assertIn(text, joined)


class ExteriorRules(unittest.TestCase):
    """A-12: optional `exterior` silhouette block (outline polygon + external modules)."""

    def _errs(self, ext, rects=None, gw=14, gh=7):
        out = []
        data_rules._check_ship_exterior(ext, rects or {"bridge": (10, 2, 4, 3)}, gw, gh,
                                        lambda k, r: out.append(f"{k}: {r}"))
        return out

    def test_real_ships_have_valid_exteriors(self):
        for name in ("sparrow", "smuggler_runner"):
            doc = json.loads((DATA / "ships" / f"{name}.json").read_text(encoding="utf-8"))
            self.assertIn("exterior", doc)
            rects = {r["id"]: (r["x"], r["y"], r["w"], r["h"]) for r in doc["rooms"]}
            self.assertEqual(self._errs(doc["exterior"], rects, doc["grid"]["w"], doc["grid"]["h"]), [])

    def test_outline_must_cover_rooms_and_modules_are_checked(self):
        ext = {"livery": "red", "outline": [[0, 0], [12, 0], [12, 8]],
               "modules": [{"kind": "radiator", "x": 1, "y": 1, "w": 1, "h": 0, "dir": "n"},
                           {"kind": "pod", "x": 30, "y": 0, "w": 1, "h": 1, "struts": 9},
                           {"kind": "patch", "x": 0, "y": 0, "w": 1, "h": 1, "tone": "gold"}]}
        errs = self._errs(ext)
        self.assertIn("exterior.livery: must be a #rrggbb colour", errs)
        self.assertIn("exterior.outline: does not cover room 'bridge'", errs)
        self.assertIn("exterior.modules[0].h: must be a number > 0", errs)
        self.assertIn("exterior.modules[0].reach: must be a number > 0", errs)
        self.assertIn("exterior.modules[1].struts: must be an integer 1..4", errs)
        self.assertIn("exterior.modules[1]: lies more than 6 cells outside the grid", errs)
        self.assertIn("exterior.modules[2].tone: must be one of rust, primer, bare, navy", errs)
        self.assertEqual(self._errs({"outline": [[0, 0], [1, 1]]}, {}), ["exterior.outline: needs at least 3 points"])


if __name__ == "__main__":
    unittest.main()
