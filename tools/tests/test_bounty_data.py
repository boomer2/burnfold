import csv
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DATA = json.loads((ROOT / "data" / "bounty_board.json").read_text(encoding="utf-8"))
CONTRACTS = json.loads((ROOT / "data" / "contracts.json").read_text(encoding="utf-8"))


def string_keys():
    with open(ROOT / "localization" / "strings.csv", newline="", encoding="utf-8") as f:
        return {r["keys"]: r for r in csv.DictReader(f)}


class BountyBoardData(unittest.TestCase):
    def test_weights_name_real_contract_types_and_tiers(self):
        b = DATA["board"]
        types = {c["id"] for c in CONTRACTS["items"]}
        tiers = {t["tier"] for t in CONTRACTS["tiers"]}
        self.assertEqual(set(b["terms_weights"]), types)
        self.assertEqual(set(b["tier_weights"]), tiers)
        self.assertEqual({int(k) for k in b["count_weights"]}, {2, 3, 4})
        issuers = {i["faction"] for i in CONTRACTS["issuers"]}
        self.assertTrue(set(b["issuers"]) <= issuers)
        for w in (b["count_weights"], b["tier_weights"], b["terms_weights"]):
            self.assertGreater(sum(w.values()), 0)

    def test_targets_cover_the_three_wanted_faces_twice(self):
        faces = {}
        for t in DATA["targets"]:
            faces.setdefault(t["face"], set()).add(t["variant"])
            self.assertTrue((ROOT / "art" / "portraits" / f"{t['face']}.png").is_file(), t["face"])
            self.assertEqual(len(t["crimes"]), 2)
        self.assertEqual(faces, {"wanted_0": {0, 1}, "wanted_1": {0, 1}, "wanted_2": {0, 1}})
        self.assertEqual(len({t["id"] for t in DATA["targets"]}), len(DATA["targets"]))

    def test_systems_are_unique_real_star_names(self):
        ids = [s["id"] for s in DATA["systems"]]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertGreaterEqual(len(ids), 6)  # a 4-contract board needs 4 different systems plus the stop

    def test_every_key_has_all_four_languages(self):
        keys = string_keys()
        used = [s["name_key"] for s in DATA["systems"]] + [s["station_key"] for s in DATA["systems"]]
        for t in DATA["targets"]:
            used += [t["name_key"], t["alias_key"]] + t["crimes"]
        for k in used:
            self.assertIn(k, keys, k)
            for lang in ("en", "ko", "ja", "zh_Hans"):
                self.assertTrue(keys[k][lang].strip(), f"{k} [{lang}]")

    def test_rules_file_lists_every_rule(self):
        text = (ROOT / "docs" / "rules" / "BOUNTY_BOARD.md").read_text(encoding="utf-8")
        for n in range(1, 15):
            self.assertIn(f"**B{n}**", text, f"B{n}")
        self.assertIn("a05b7729bd3e8872357f279a8c9173b04b9ad3d533792fba8ed3d12b7c6f613d", text)


class StationRules(unittest.TestCase):
    def test_rules_file_lists_every_rule_and_the_hash(self):
        text = (ROOT / "docs" / "rules" / "STATION.md").read_text(encoding="utf-8")
        for n in range(1, 6):
            self.assertIn(f"**S{n}**", text, f"S{n}")
        self.assertIn("a05b7729bd3e8872357f279a8c9173b04b9ad3d533792fba8ed3d12b7c6f613d", text)

    def test_station_strings_have_four_languages(self):
        keys = string_keys()
        station = [k for k in keys if k.startswith("UI_STATION_") or k == "UI_DEBUG_STATION"]
        self.assertGreaterEqual(len(station), 28)
        for k in station:
            for lang in ("en", "ko", "ja", "zh_Hans"):
                self.assertTrue(keys[k][lang].strip(), f"{k} [{lang}]")


if __name__ == "__main__":
    unittest.main()
