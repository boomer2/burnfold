"""Tests for tools/validate_data.py (M0-11 glyph check). Run: python3 -m unittest discover -s tools/tests"""
import subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VALIDATOR = ROOT / "tools" / "validate_data.py"


def run(*args):
    p = subprocess.run([sys.executable, str(VALIDATOR), *args], cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    return p.returncode, p.stdout + p.stderr


class GlyphCheck(unittest.TestCase):
    def test_real_data_passes_with_no_warnings(self):
        code, out = run("--strict")
        self.assertEqual(code, 0, out)
        self.assertNotIn("glyph", out.lower())
        self.assertIn("0 errors, 0 warnings", out)

    def test_missing_glyph_fixture_fails(self):
        code, out = run("--strings", "tests/fixtures/loc_missing_glyph/strings.csv")
        self.assertEqual(code, 1, out)
        self.assertIn("UI_TEST_MISSING_GLYPH [zh_Hans]", out)
        self.assertIn("U+20000", out)
        self.assertEqual(out.count("characters missing"), 1, out)

    def test_missing_font_files_fail(self):
        with tempfile.TemporaryDirectory() as empty:
            code, out = run("--fonts", empty)
        self.assertEqual(code, 1, out)
        for lg in ("en", "ko", "ja", "zh_Hans"):
            self.assertIn(f"font for {lg} missing", out)


if __name__ == "__main__":
    unittest.main()
