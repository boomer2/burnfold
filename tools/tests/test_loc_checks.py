"""M0-10: each broken-on-purpose localization case must fail with exactly the expected errors.
Cases: tests/fixtures/loc_cases/cases.json. Run: python3 -m unittest discover -s tools/tests"""
import csv, json, shutil, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CASES = json.loads((ROOT / "tests/fixtures/loc_cases/cases.json").read_text(encoding="utf-8"))["cases"]


def run_validator(*args):
    p = subprocess.run([sys.executable, str(ROOT / "tools/validate_data.py"), *args], cwd=ROOT,
                       capture_output=True, text=True, encoding="utf-8")
    return p.returncode, [l[6:] for l in p.stdout.splitlines() if l.startswith("ERROR ")], p.stdout


def apply(rows, case, step):
    hdr = rows[0]
    if case["op"] == "delete":
        return [r for r in rows if r[0] != case["key"]]
    if case["op"] == "add":
        return rows + [case["row"]]
    col = hdr.index(step["lang"])
    for r in rows[1:]:
        if r[0] == step["key"]:
            r[col] = step["value"]
            return rows
    raise AssertionError(f"key {step['key']} not found")


class LocChecks(unittest.TestCase):
    def test_real_files_are_clean(self):
        code, errs, out = run_validator("--strict")
        self.assertEqual((code, errs), (0, []), out)

    def test_each_broken_case_fails_with_exactly_its_errors(self):
        self.assertGreaterEqual(len(CASES), 8)
        for case in CASES:
            with self.subTest(case["name"]):
                with tempfile.TemporaryDirectory() as tmp:
                    files = {"strings": Path(tmp) / "strings.csv", "glossary": Path(tmp) / "glossary.csv"}
                    shutil.copy(ROOT / "localization/strings.csv", files["strings"])
                    shutil.copy(ROOT / "localization/glossary.csv", files["glossary"])
                    path = files[case["file"]]
                    with path.open(encoding="utf-8", newline="") as f:
                        rows = list(csv.reader(f))
                    rows = apply(rows, case, case)
                    if "then" in case:
                        rows = apply(rows, case, case["then"])
                    with path.open("w", encoding="utf-8", newline="") as f:
                        csv.writer(f, lineterminator="\n").writerows(rows)
                    code, errs, out = run_validator("--strings", str(files["strings"]), "--glossary", str(files["glossary"]))
                self.assertEqual(code, 1, out)
                self.assertEqual(len(errs), len(case["expect"]), out)
                for want in case["expect"]:
                    self.assertTrue(any(want in e for e in errs), f"missing '{want}' in:\n{out}")


if __name__ == "__main__":
    unittest.main()
