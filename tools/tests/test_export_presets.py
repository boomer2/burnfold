"""M1-12: export_presets.cfg lists Linux and Windows x86_64 and includes data + localization."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PRESETS = ROOT / "export_presets.cfg"
GITIGNORE = ROOT / ".gitignore"


class TestExportPresets(unittest.TestCase):
    def test_presets_exist_and_include_data(self) -> None:
        text = PRESETS.read_text()
        self.assertIn('name="Linux x86_64"', text)
        self.assertIn('name="Windows x86_64"', text)
        self.assertIn('platform="Linux"', text)
        self.assertIn('platform="Windows Desktop"', text)
        self.assertIn("data/*.json", text)
        self.assertIn("data/cqb_maps/*.json", text)
        self.assertIn("data/ships/*.json", text)
        self.assertIn("localization/*", text)
        self.assertIn("binary_format/architecture=\"x86_64\"", text)
        self.assertIn("binary_format/embed_pck=true", text)

    def test_presets_are_tracked_and_credentials_are_ignored(self) -> None:
        gi = GITIGNORE.read_text()
        self.assertNotIn("\nexport_presets.cfg\n", gi)
        self.assertIn("export_credentials.cfg", gi)


if __name__ == "__main__":
    unittest.main()
