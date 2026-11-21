"""A-06 stack sheets: manifest and IHDR sizes (no Pillow; CI data job)."""
from __future__ import annotations

import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STACK = ROOT / "art/stack"
MANIFEST = STACK / "manifest.json"

A06 = [
    ("door_closed_1", 32, 16, 48),
    ("door_open_1", 32, 16, 48),
    ("hatch_closed", 32, 32, 10),
    ("hatch_open", 32, 32, 16),
    ("hull_edge", 32, 16, 36),
    ("prop_bridge", 64, 32, 24),
    ("prop_railgun", 96, 32, 20),
    ("prop_reactor", 48, 48, 28),
    ("icon_bridge", 32, 32, 12),
]


def png_size(path: Path) -> tuple[int, int]:
    """Width, height from the IHDR chunk (CI has no Pillow in the data-job venv)."""
    with path.open("rb") as f:
        sig = f.read(8)
        if sig != b"\x89PNG\r\n\x1a\n":
            raise AssertionError(f"{path} is not a PNG")
        _length, typ = struct.unpack(">I4s", f.read(8))
        if typ != b"IHDR":
            raise AssertionError(f"{path} missing IHDR")
        w, h = struct.unpack(">II", f.read(8))
        return w, h


class TestA06Rooms(unittest.TestCase):
    def test_manifest_and_png_sizes(self) -> None:
        data = json.loads(MANIFEST.read_text())
        sheets = data["sheets"]
        for name, sw, sh, sl in A06:
            self.assertIn(name, sheets, name)
            meta = sheets[name]
            self.assertEqual(int(meta["slice_w"]), sw, name)
            self.assertEqual(int(meta["slice_h"]), sh, name)
            self.assertEqual(int(meta["slices"]), sl, name)
            self.assertTrue((STACK / f"{name}.png").is_file(), name)
            w, h = png_size(STACK / f"{name}.png")
            self.assertEqual(w, sw * sl, name)
            self.assertEqual(h, sh, name)
            self.assertIn("squash", meta, name)


if __name__ == "__main__":
    unittest.main()
