"""Art-QM-5: data/cqb_palettes.json checks in tools/validate_data.py. Run: python3 -m unittest discover -s tools/tests"""
import copy, json, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import validate_data  # noqa: E402


def check(doc):
    validate_data.errors.clear()
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / "cqb_palettes.json").write_text(json.dumps(doc), encoding="utf-8")
        validate_data.check_palettes(d)
    out = list(validate_data.errors)
    validate_data.errors.clear()
    return out


class PaletteCheck(unittest.TestCase):
    def setUp(self):
        self.doc = json.loads((ROOT / "data" / "cqb_palettes.json").read_text(encoding="utf-8"))

    def test_real_palettes_pass(self):
        self.assertEqual(check(self.doc), [])
        self.assertGreaterEqual(len(self.doc["items"]), 4)

    def test_bad_colour_unknown_reference_and_default_fail(self):
        bad = copy.deepcopy(self.doc)
        bad["items"][0]["colors"]["floor"] = [300, 0, 0]
        del bad["items"][1]["colors"]["wall"]
        bad["items"][2]["memory"] = [1, 2, 3]
        bad["select"]["enemies"]["syndicate_thug"] = "nowhere"
        bad["default"] = "missing"
        errs = "\n".join(check(bad))
        self.assertIn("derelict.colors.floor", errs)
        self.assertIn(".colors.wall", errs)
        self.assertIn(".memory", errs)
        self.assertIn("select.enemies.syndicate_thug: unknown palette 'nowhere'", errs)
        self.assertIn("default: unknown palette 'missing'", errs)

    def test_duplicate_ids_fail(self):
        bad = copy.deepcopy(self.doc)
        bad["items"].append(copy.deepcopy(bad["items"][0]))
        self.assertTrue(any("duplicate 'derelict'" in e for e in check(bad)))

    def test_folders_without_palettes_are_skipped(self):
        validate_data.errors.clear()
        with tempfile.TemporaryDirectory() as d:
            validate_data.check_palettes(d)
        self.assertEqual(validate_data.errors, [])


if __name__ == "__main__":
    unittest.main()
