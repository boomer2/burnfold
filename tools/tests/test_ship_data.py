"""M2-02: ship_rules and ship layouts validate; confirmed values are locked."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

DATA = ROOT / "data"
GOLDEN = json.loads((ROOT / "tests/fixtures/expected_errors.json").read_text(encoding="utf-8"))


class TestShipData(unittest.TestCase):
    def test_real_data_has_no_ship_errors(self) -> None:
        errors, docs = data_rules.validate(DATA)
        self.assertEqual(errors, [])
        self.assertEqual(docs["ship_rules"]["tick_hz"], 10)
        self.assertEqual(sorted(docs["ships"]), ["smuggler_runner", "sparrow"])

    def test_tick_hz_must_be_ten(self) -> None:
        self.assertEqual(docs_sparrow_note(), 10)
        errors, _ = data_rules.validate(DATA, ROOT / "tests/fixtures/data_bad_ship")
        self.assertIn("ship_rules.json: tick_hz: must be 10 (confirmed v1.2.15)", errors)

    def test_sparrow_confirmed_stats_are_enforced(self) -> None:
        ship = json.loads((DATA / "ships/sparrow.json").read_text(encoding="utf-8"))
        self.assertEqual(ship["hull"], 20)
        self.assertEqual(ship["reactor_power"], 6)
        self.assertEqual(ship["crew_capacity"], 3)
        self.assertEqual(ship["weapon_slots"], 2)
        self.assertEqual(ship["brig_berths"], 1)
        errors, _ = data_rules.validate(DATA, ROOT / "tests/fixtures/data_bad_ship")
        self.assertIn("ships/sparrow.json: crew_capacity: must be 3 (confirmed v1.2.15)", errors)

    def test_bad_ship_fixture_matches_golden(self) -> None:
        errors, _ = data_rules.validate(DATA, ROOT / "tests/fixtures/data_bad_ship")
        self.assertEqual(data_rules.normalize(errors), GOLDEN["data_bad_ship"])
        joined = "\n".join(errors)
        self.assertIn("unknown room id 'no_such_room'", joined)
        self.assertIn("unknown ship_systems id 'no_such_system'", joined)
        self.assertIn("unknown weapons id 'no_such_gun'", joined)


def docs_sparrow_note() -> int:
    return json.loads((DATA / "ship_rules.json").read_text(encoding="utf-8"))["tick_hz"]


if __name__ == "__main__":
    unittest.main()
