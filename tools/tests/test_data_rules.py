"""M0-05: the Python data rules must report exactly the golden errors that Godot's DataRegistry reports.
Run: python3 -m unittest discover -s tools/tests"""
import json, subprocess, sys, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

GOLDEN = json.loads((ROOT / "tests/fixtures/expected_errors.json").read_text(encoding="utf-8"))


def run(name):
    if name == "_real_data":
        errs, _ = data_rules.validate(ROOT / "data")
    elif name == "_missing_dir":
        errs, _ = data_rules.validate(ROOT / "tests/fixtures/does_not_exist")
    else:
        errs, _ = data_rules.validate(ROOT / "data", ROOT / "tests/fixtures" / name)
    return data_rules.normalize(errs)


class DataRules(unittest.TestCase):
    def test_every_fixture_matches_golden(self):
        cases = [k for k in GOLDEN if not k.startswith("_comment")]
        self.assertGreaterEqual(len(cases), 8)
        for name in cases:
            with self.subTest(name):
                self.assertEqual(run(name), GOLDEN[name])

    def test_every_fixture_folder_is_in_golden(self):
        folders = {p.name for p in (ROOT / "tests/fixtures").iterdir() if p.is_dir() and p.name.startswith("data_")}
        self.assertEqual(folders, {k for k in GOLDEN if k.startswith("data_")})

    def test_confirmed_values_are_caught(self):
        got = "\n".join(GOLDEN["data_bad_confirmed"] + GOLDEN["data_bad_version"])
        for needle in ("kill_only.outcome_multipliers.kill", "dead_or_alive.outcome_multipliers.destroy",
                       "ship_seconds_per_cqb_turn", "downed.turns_before_death", "recall_beacon.cost_cr"):
            self.assertIn(needle, got)

    def test_cli_fails_on_fixture_and_passes_on_real_data(self):
        bad = subprocess.run([sys.executable, "tools/validate_data.py", "--data-overlay", "tests/fixtures/data_bad_ref"],
                             cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(bad.returncode, 1, bad.stdout)
        self.assertIn("unknown ship_systems id 'no_such_mount'", bad.stdout)
        good = subprocess.run([sys.executable, "tools/validate_data.py", "--strict"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(good.returncode, 0, good.stdout)


if __name__ == "__main__":
    unittest.main()
