"""M1-01 CQB data rules (Python side of the dual validator). Run: python3 -m unittest discover -s tools/tests"""
import copy
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

RULES = json.loads((ROOT / "data/cqb_rules.json").read_text(encoding="utf-8"))
MAP = json.loads((ROOT / "data/cqb_maps/m1_three_rooms.json").read_text(encoding="utf-8"))


class CqbDataTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        (self.tmp / "cqb_maps").mkdir()

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def errors(self, rules=None, game_map=None, map_name="m1_three_rooms"):
        if rules is not None:
            (self.tmp / "cqb_rules.json").write_text(json.dumps(rules), encoding="utf-8")
        if game_map is not None:
            (self.tmp / "cqb_maps" / f"{map_name}.json").write_text(json.dumps(game_map), encoding="utf-8")
        errs, _ = data_rules.validate(ROOT / "data", self.tmp)
        return errs

    def test_real_data_is_clean(self):
        self.assertEqual(self.errors(), [])

    def test_every_confirmed_stance_value_is_locked(self):
        for i, field in [(0, "ap_per_turn"), (1, "cells_per_ap"), (2, "cells_per_ap")]:
            r = copy.deepcopy(RULES)
            r["stances"]["items"][i][field] += 1
            sid = r["stances"]["items"][i]["id"]
            self.assertTrue(any(e.startswith(f"cqb_rules.json: stances.{sid}: must be") for e in self.errors(r)), sid)
        r = copy.deepcopy(RULES)
        r["stances"]["items"] = r["stances"]["items"][:2]
        self.assertIn("cqb_rules.json: stances.sprint: must be ap_per_turn 4, cells_per_ap 3 (confirmed v1.2.9)", self.errors(r))

    def test_movement_and_squad_are_locked(self):
        r = copy.deepcopy(RULES)
        r["movement"]["diagonal"] = False
        r["squad"]["max_size"] = 5
        errs = self.errors(r)
        self.assertIn("cqb_rules.json: movement: must be diagonal true, corner_cutting false (confirmed v1.2.9)", errs)
        self.assertIn("cqb_rules.json: squad: must be min_size 1, max_size 4 (confirmed v0.2)", errs)

    def test_map_shape_rules(self):
        m = copy.deepcopy(MAP)
        m["rows"][-1] = m["rows"][-1][:-1] + "."  # hole in the border
        self.assertIn("cqb_maps/m1_three_rooms.json: rows: border must be wall", self.errors(game_map=m))
        m = copy.deepcopy(MAP)
        m["rows"] = m["rows"] + ["#" * 30] * 20  # 30 x 28 > 40 x 22
        self.assertIn("cqb_maps/m1_three_rooms.json: rows: size 30x28 exceeds 40x22", self.errors(game_map=m))
        m = copy.deepcopy(MAP)
        m["spawns"]["player"][0] = [3, 3]  # low cover is not walkable
        self.assertIn("cqb_maps/m1_three_rooms.json: spawns.player[0]: cell [3, 3] is not walkable", self.errors(game_map=m))
        m = copy.deepcopy(MAP)
        del m["spawns"]
        self.assertIn("cqb_maps/m1_three_rooms.json: (map): missing field 'spawns'", self.errors(game_map=m))

    def test_missing_map_folder_is_an_error(self):
        errs, _ = data_rules.validate(self._data_without_maps())
        self.assertIn("cqb_maps/: (dir): no map files", errs)

    def _data_without_maps(self):
        d = self.tmp / "nomaps"
        d.mkdir()
        for f in (ROOT / "data").glob("*.json"):
            shutil.copy(f, d / f.name)
        return d

    def test_cli_catches_a_missing_cqb_string(self):
        strings = (ROOT / "localization/strings.csv").read_text(encoding="utf-8")
        cut = "\n".join(l for l in strings.splitlines() if not l.startswith("CQB_STANCE_SPRINT,")) + "\n"
        p = self.tmp / "strings.csv"
        p.write_text(cut, encoding="utf-8")
        res = subprocess.run([sys.executable, "tools/validate_data.py", "--strings", str(p)], cwd=ROOT,
                             capture_output=True, text=True)
        self.assertNotEqual(res.returncode, 0)
        self.assertIn("data key 'CQB_STANCE_SPRINT' (cqb_rules.stances.sprint.name_key) is missing", res.stdout + res.stderr)


if __name__ == "__main__":
    unittest.main()
