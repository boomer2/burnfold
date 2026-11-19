"""M0-14 guards for the CI files (text checks, no YAML library needed; actionlint checks syntax).
Keeps the promises the PR template and the budget rely on. Run: python3 -m unittest discover -s tools/tests"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CI = (ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
NIGHTLY = (ROOT / ".github/workflows/nightly.yml").read_text(encoding="utf-8")
INSTALL = (ROOT / "tools/install_godot.sh").read_text(encoding="utf-8")
BOOT = (ROOT / "game/scenes/boot/boot.gd").read_text(encoding="utf-8")


def jobs(text):
    block = text.split("\njobs:\n", 1)[1]
    return re.findall(r"^  ([a-z0-9-]+):\n    name: ([a-z0-9-]+)$", block, re.M)


class WorkflowTests(unittest.TestCase):
    def test_check_names_stay_stable(self):
        self.assertEqual(jobs(CI), [("validate-data", "validate-data"), ("godot-tests", "godot-tests")])
        self.assertIn("name: ci\n", CI)
        self.assertEqual(jobs(NIGHTLY), [("long-sim", "long-sim")])

    def test_godot_version_is_pinned_everywhere(self):
        pin = re.search(r'ENGINE_PIN: String = "([\d.]+)"', BOOT).group(1)
        for name, text in [("ci", CI), ("nightly", NIGHTLY)]:
            self.assertIn(f'GODOT_VERSION: "{pin}"', text, name)
        self.assertIn(f'GODOT_VERSION="${{GODOT_VERSION:-{pin}}}"', INSTALL)
        self.assertRegex(INSTALL, r'GODOT_SHA512="\$\{GODOT_SHA512:-[0-9a-f]{128}\}"')
        self.assertIn("sha512sum -c", INSTALL)

    def test_minute_savers(self):
        self.assertIn("cancel-in-progress: true", CI)
        self.assertIn("needs: validate-data", CI, "godot job skipped when data is broken")
        self.assertNotRegex(CI, r"(?m)^  push:", "no second run after merge (nightly covers main)")
        for text in (CI, NIGHTLY):
            self.assertIn("uses: actions/cache@", text)
            self.assertIn("key: godot-${{ env.GODOT_VERSION }}-linux-x86_64", text)
            for t in re.findall(r"timeout-minutes: (\d+)", text):
                self.assertLessEqual(int(t), 20)
            self.assertIn("permissions:\n  contents: read", text)

    def test_ci_runs_the_promised_steps(self):
        for step in ["tools/validate_data.py --strict", "unittest discover -s tools/tests", "tools/install_godot.sh",
                     "tools/import.sh", "--headless --path . --quit", "tools/run_tests.sh", "tools/sim.sh short"]:
            self.assertIn(step, CI)
        self.assertIn("retention-days: 7", CI)

    def test_nightly_schedule_and_skip(self):
        self.assertIn('cron: "0 18 * * *"', NIGHTLY, "03:00 Asia/Tokyo")
        self.assertIn("workflow_dispatch:", NIGHTLY)
        self.assertIn("tools/sim.sh long", NIGHTLY)
        self.assertIn("no new commits - skipping", NIGHTLY)
        self.assertIn("retention-days: 7", NIGHTLY)

    def test_no_untrusted_expressions_inside_run_scripts(self):
        # inputs/event data reach scripts through env:, never pasted into run: (script injection).
        for text in (CI, NIGHTLY):
            for block in re.findall(r"run: \|\n((?:          .*\n)+)", text) + re.findall(r"run: (.*)", text):
                self.assertNotRegex(block, r"\$\{\{\s*(inputs|github\.event)\.")


if __name__ == "__main__":
    unittest.main()
