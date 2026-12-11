"""The retro pack committed under art/retro is the nearest-neighbour game set.

PNG sizes are read from the IHDR chunk so this test stays on the stdlib
(CI installs fontTools only).
"""

import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RETRO = ROOT / "art" / "retro"


def png_size(path: Path) -> tuple[int, int]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise AssertionError(f"{path} is not a PNG")
    length, kind = struct.unpack(">I4s", data[8:16])
    if kind != b"IHDR" or length < 8:
        raise AssertionError(f"{path} has no IHDR")
    width, height = struct.unpack(">II", data[16:24])
    return width, height


class RetroPackTests(unittest.TestCase):
    def test_manifest_lists_78_pngs_without_shields(self) -> None:
        manifest = json.loads((RETRO / "manifest.json").read_text())
        files = manifest["files"]
        self.assertEqual(len(files), 78)
        self.assertEqual(manifest["filter"], "nearest")
        for stem, rel in files.items():
            self.assertNotIn("shield", stem)
            self.assertNotIn("shield", rel)
            path = RETRO / rel
            self.assertTrue(path.is_file(), rel)
            width, height = png_size(path)
            self.assertGreater(width, 0)
            self.assertGreater(height, 0)

    def test_game_sizes_stay_chunky(self) -> None:
        manifest = json.loads((RETRO / "manifest.json").read_text())
        files = manifest["files"]

        def size(stem: str) -> tuple[int, int]:
            return png_size(RETRO / files[stem])

        self.assertEqual(size("floor_deck"), (16, 16))
        self.assertEqual(size("wall_north"), (16, 16))
        self.assertEqual(size("wall_side"), (16, 16))
        self.assertEqual(size("door_airlock_closed"), (16, 16))
        self.assertEqual(size("captain_idle")[1], 28)
        self.assertEqual(size("raider_fire")[1], 28)
        self.assertEqual(size("portrait_captain"), (32, 32))
        self.assertEqual(size("bg_frontier_relay"), (640, 360))
        self.assertEqual(size("ship_allied_escort")[0], 220)
        self.assertEqual(size("ship_salvage_dreadnought")[0], 220)
        self.assertEqual(len(manifest["right_hulls"]), 3)
        self.assertEqual(len(manifest["left_hulls"]), 3)


if __name__ == "__main__":
    unittest.main()
