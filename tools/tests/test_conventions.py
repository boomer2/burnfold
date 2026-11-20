"""M0-15 guards for the work conventions: templates exist and agree with CONTRIBUTING and the CI check names.
Run: python3 -m unittest discover -s tools/tests"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTRIB = (ROOT / "docs/CONTRIBUTING.md").read_text(encoding="utf-8")
PR = (ROOT / ".github/pull_request_template.md").read_text(encoding="utf-8")
TASK = (ROOT / "docs/tasks/_template.md").read_text(encoding="utf-8")
CI = (ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
FORMS = ROOT / ".github/ISSUE_TEMPLATE"


def branch_regex():
    return re.compile(re.search(r"Branch regex: `([^`]+)`", CONTRIB).group(1))


class ConventionTests(unittest.TestCase):
    def test_branch_names(self):
        rx = branch_regex()
        for ok in ["m1-03-ship-power", "m0-99-ci-smoke", "fix-42-heat-warning-cutoff", "m12-01-x"]:
            self.assertRegex(ok, rx)
        for bad in ["main", "M1-03-ship", "m1-3-ship", "feature/ship", "m1-03-", "m1-03-Ship_Power", "fix-x-y"]:
            self.assertNotRegex(bad, rx)

    def test_examples_in_docs_follow_the_branch_rule(self):
        rx = branch_regex()
        for text in (CONTRIB, PR, TASK, (ROOT / "docs/UPLOAD_GUIDE.md").read_text(encoding="utf-8")):
            for b in re.findall(r"git (?:switch -c|checkout -b) (\S+)", text):
                self.assertRegex(b, rx)

    def test_squash_merge_and_approval_rule_is_written(self):
        self.assertIn("squash merge", CONTRIB)
        self.assertIn("CI 초록이면 에이전트가 squash merge", CONTRIB)
        self.assertIn("에이전트가 squash merge", PR)
        self.assertIn("--force-with-lease", CONTRIB)

    def test_pr_template_names_the_real_ci_checks(self):
        jobs = re.findall(r"^  ([a-z-]+):\n    name: \1$", CI.split("\njobs:\n", 1)[1], re.M)
        self.assertEqual(jobs, ["validate-data", "godot-tests"])
        for j in jobs:
            self.assertIn(f"ci / {j}", PR)
            self.assertIn(f"ci / {j}", CONTRIB)

    def test_task_template_links_the_rules(self):
        self.assertIn("../CONTRIBUTING.md", TASK)
        self.assertIn("../STYLE_GDSCRIPT.md", TASK)
        self.assertIn("docs/tasks/_template.md", CONTRIB)
        for cmd in ["validate_data.py --strict", "unittest discover", "run_tests.sh", "sim.sh short"]:
            self.assertIn(cmd, TASK)
            self.assertIn(cmd, CONTRIB)

    def test_commit_format_matches_history_style(self):
        rx = re.compile(r"^(M\d+-\d{2}|Fix #\d+): \S")
        for example in re.findall(r"`((?:M\d+-\d{2}|Fix #\d+): [^`]+)`", CONTRIB):
            self.assertRegex(example, rx)

    def test_issue_forms(self):
        names = sorted(p.name for p in FORMS.glob("*.yml"))
        self.assertEqual(names, ["bug_report.yml", "config.yml", "task.yml", "translation.yml"])
        self.assertIn("blank_issues_enabled: false", (FORMS / "config.yml").read_text(encoding="utf-8"))
        for n in ["bug_report.yml", "task.yml", "translation.yml"]:
            text = (FORMS / n).read_text(encoding="utf-8")
            for key in ["name:", "description:", "body:"]:
                self.assertRegex(text, rf"(?m)^{key}", n)
            ids = re.findall(r"(?m)^    id: (\S+)$", text)
            self.assertEqual(len(ids), len(set(ids)), n + " duplicate ids")

    def test_codeowners_is_stefan(self):
        self.assertRegex((ROOT / ".github/CODEOWNERS").read_text(encoding="utf-8"), r"(?m)^\*\s+@boomer2$")


if __name__ == "__main__":
    unittest.main()
