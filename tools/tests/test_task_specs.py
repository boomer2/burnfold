"""Guards for per-task specs in docs/tasks/: every milestone task listed in docs/M<N>_spec.md has a spec file,
and each spec names a branch and PR title that follow CONTRIBUTING. Run: python3 -m unittest discover -s tools/tests"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TASKS = ROOT / "docs/tasks"
CONTRIB = (ROOT / "docs/CONTRIBUTING.md").read_text(encoding="utf-8")
BRANCH_RX = re.compile(re.search(r"Branch regex: `([^`]+)`", CONTRIB).group(1))
TITLE_RX = re.compile(r"^M\d+-\d{2}: [a-z]\S*( \S+)*$")
SPECS = sorted(p for p in TASKS.glob("M*-*.md"))


def field(text, name):
    m = re.search(r"^\| " + re.escape(name) + r" \| (.+) \|$", text, re.M)
    return m.group(1).strip() if m else None


class TaskSpecTests(unittest.TestCase):
    def test_every_milestone_task_in_the_spec_has_a_file(self):
        for n, minimum in ((1, 10), (2, 10)):
            path = ROOT / f"docs/M{n}_spec.md"
            spec = path.read_text(encoding="utf-8")
            ids = sorted(set(re.findall(rf"^\| (M{n}-\d{{2}}) \|", spec, re.M)))
            with self.subTest(milestone=n):
                self.assertGreaterEqual(len(ids), minimum, ids)
                for tid in ids:
                    self.assertTrue((TASKS / f"{tid}.md").is_file(), tid)
                self.assertEqual(sorted(p.stem for p in SPECS if p.stem.startswith(f"M{n}-")), ids)

    def test_spec_fields_follow_the_conventions(self):
        self.assertTrue(SPECS)
        for p in SPECS:
            text = p.read_text(encoding="utf-8")
            with self.subTest(spec=p.name):
                self.assertEqual(field(text, "작업 id / Task id"), p.stem)
                branch = field(text, "브랜치 / Branch").strip("`")
                self.assertRegex(branch, BRANCH_RX)
                self.assertTrue(branch.startswith(p.stem.lower() + "-"))
                title = field(text, "PR 제목 / PR title").strip("`")
                self.assertTrue(title.startswith(p.stem + ": "), title)
                self.assertRegex(title, TITLE_RX)
                self.assertTrue(field(text, "추정 / Estimate"))
                for cmd in ["validate_data.py --strict", "unittest discover", "run_tests.sh", "sim.sh short"]:
                    self.assertIn(cmd, text)
                self.assertIn("../CONTRIBUTING.md", text)

    def test_dependencies_point_at_known_or_earlier_tasks(self):
        known = {p.stem for p in SPECS}
        for p in SPECS:
            deps = field(p.read_text(encoding="utf-8"), "선행 작업 / Depends on")
            for d in re.findall(r"M\d+-\d{2}", deps):
                with self.subTest(spec=p.name, dep=d):
                    self.assertTrue(d in known or d.startswith("M0-"), d)
                    self.assertNotEqual(d, p.stem)


if __name__ == "__main__":
    unittest.main()
