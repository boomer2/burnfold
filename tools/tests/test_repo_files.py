"""M0-02 repo hygiene: line endings, whitespace, GDScript indentation and typing settings, required files.
Mirrors .editorconfig, .gitattributes and docs/STYLE_GDSCRIPT.md. Run: python3 -m unittest discover -s tools/tests"""
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VENDORED = ("addons/", "fonts/")
TEXT_EXT = {".gd", ".py", ".sh", ".md", ".json", ".csv", ".yml", ".yaml", ".cfg", ".godot", ".tscn", ".tres",
            ".txt", ".gitignore", ".gitattributes", ".editorconfig", ""}
NO_TRAILING_WS = {".gd", ".py", ".sh", ".yml", ".json", ".godot", ".cfg", ".editorconfig", ".gitattributes"}


def tracked():
    out = subprocess.run(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, capture_output=True,
                         text=True, check=True).stdout.split("\n")
    files = []
    for f in out:
        p = ROOT / f
        if f and not f.startswith(VENDORED) and p.is_file() and (p.suffix in TEXT_EXT or p.name in TEXT_EXT):
            files.append(f)
    return files


class RepoFileTests(unittest.TestCase):
    def test_required_files_exist(self):
        for f in ["README.md", "LICENSE", ".editorconfig", ".gitattributes", ".gitignore", "docs/STYLE_GDSCRIPT.md",
                  "docs/CONTRIBUTING.md", ".github/CODEOWNERS", ".github/pull_request_template.md"]:
            self.assertTrue((ROOT / f).is_file(), f)

    def test_text_files_use_lf_and_end_with_newline(self):
        files = tracked()
        self.assertGreater(len(files), 50)
        for f in files:
            data = (ROOT / f).read_bytes()
            self.assertNotIn(b"\r", data, f + " has CR (must be LF only)")
            if data and not f.endswith(".csv"):
                self.assertTrue(data.endswith(b"\n"), f + " must end with a newline")

    def test_no_trailing_whitespace(self):
        for f in tracked():
            p = ROOT / f
            if p.suffix in NO_TRAILING_WS or p.name in NO_TRAILING_WS:
                for n, line in enumerate(p.read_text(encoding="utf-8").split("\n"), 1):
                    self.assertEqual(line, line.rstrip(" \t"), f"{f}:{n} trailing whitespace")

    def test_gdscript_indents_with_tabs(self):
        for f in tracked():
            if f.endswith(".gd"):
                text = (ROOT / f).read_text(encoding="utf-8")
                in_multiline = False
                for n, line in enumerate(text.split("\n"), 1):
                    if not in_multiline:
                        self.assertNotRegex(line, r"^ +\S", f"{f}:{n} indent with tabs, not spaces")
                    if line.count('"""') % 2 == 1:
                        in_multiline = not in_multiline

    def test_static_typing_is_an_error(self):
        godot = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("gdscript/warnings/untyped_declaration=2", godot, "untyped declarations must be errors")

    def test_autoloads_have_no_class_name(self):
        for p in (ROOT / "game/autoload").glob("*.gd"):
            self.assertNotRegex(p.read_text(encoding="utf-8"), r"(?m)^class_name ", p.name)

    def test_license_is_proprietary_placeholder_with_third_party_notes(self):
        text = (ROOT / "LICENSE").read_text(encoding="utf-8")
        self.assertIn("All rights reserved", text)
        self.assertIn("fonts/OFL.txt", text)
        self.assertIn("addons/gut/LICENSE.md", text)

    def test_readme_has_the_three_local_commands(self):
        text = (ROOT / "README.md").read_text(encoding="utf-8")
        for cmd in ["tools/validate_data.py", "tools/run_tests.sh", "tools/sim.sh"]:
            self.assertIn(cmd, text)

    def test_gitattributes_forces_lf(self):
        self.assertIn("* text=auto eol=lf", (ROOT / ".gitattributes").read_text(encoding="utf-8"))
        out = subprocess.run(["git", "ls-files", "--eol"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
        bad = [l for l in out.split("\n") if re.match(r"i/(crlf|mixed)", l)]
        self.assertEqual(bad, [], "files stored with CRLF in git (run: git add --renormalize .)")


if __name__ == "__main__":
    unittest.main()
