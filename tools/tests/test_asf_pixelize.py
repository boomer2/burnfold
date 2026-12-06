"""ASF v0.7 pixelize pipeline: majority cell, palette lock, closed 1px outline."""
import sys
import tempfile
import unittest
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # CI validate-data has no Pillow; skip these tests there.
    Image = None

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
if Image is not None:
    import asf_pixelize  # noqa: E402
    from asf_captain_source import paint_captain  # noqa: E402
    PAL = asf_pixelize.load_palette(ROOT / "art" / "portraits" / "palette.json", look="captain")
else:
    asf_pixelize = None
    paint_captain = None
    PAL = None


@unittest.skipUnless(Image is not None, "Pillow is required for the ASF pipeline tests")
class MajorityAndLock(unittest.TestCase):
    def test_majority_of_a_solid_cell(self):
        src = Image.new("RGB", (16, 16), (10, 20, 30))
        src.putpixel((0, 0), (1, 2, 3))  # one outlier
        out = asf_pixelize.majority_readback(src, 1)
        self.assertEqual(out.size, (1, 1))
        self.assertEqual(out.getpixel((0, 0)), (10, 20, 30))

    def test_majority_tie_uses_colour_nearest_the_mean(self):
        # 2 red, 2 blue; mean is purple, red is as far as blue — pick deterministically
        # by nearest to mean. Equal distance: min() uses the first in the tied list,
        # which follows Counter encounter order.
        src = Image.new("RGB", (2, 2))
        src.putpixel((0, 0), (10, 0, 0))
        src.putpixel((1, 0), (10, 0, 0))
        src.putpixel((0, 1), (0, 0, 10))
        src.putpixel((1, 1), (0, 0, 10))
        out = asf_pixelize.majority_readback(src, 1)
        self.assertIn(out.getpixel((0, 0)), ((10, 0, 0), (0, 0, 10)))

    def test_palette_lock_snaps_to_nearest(self):
        img = Image.new("RGB", (1, 1), (200, 148, 120))  # near captain skin
        locked = asf_pixelize.lock_palette(img, PAL["list"])
        self.assertEqual(locked.getpixel((0, 0)), PAL["colors"]["skin"])


@unittest.skipUnless(Image is not None, "Pillow is required for the ASF pipeline tests")
class Outline(unittest.TestCase):
    def test_outline_is_closed_and_one_pixel_thick(self):
        bg, ink, fg = PAL["bg"], PAL["ink"], PAL["colors"]["suit"]
        img = Image.new("RGB", (12, 12), bg)
        for y in range(4, 8):
            for x in range(4, 8):
                img.putpixel((x, y), fg)
        out = asf_pixelize.close_outline(img, bg, ink)
        # Every fg pixel's 4-neighbours are fg or ink (no raw bg leak).
        leaks = 0
        interior_ink = 0
        ink_n = 0
        for y in range(12):
            for x in range(12):
                c = out.getpixel((x, y))
                if c == ink:
                    ink_n += 1
                    n4 = []
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < 12 and 0 <= ny < 12:
                            n4.append(out.getpixel((nx, ny)))
                    if bg not in n4 and not (x in (0, 11) or y in (0, 11)):
                        interior_ink += 1
                if c == fg:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < 12 and 0 <= ny < 12 and out.getpixel((nx, ny)) == bg:
                            leaks += 1
        self.assertEqual(leaks, 0)
        self.assertEqual(interior_ink, 0)
        self.assertGreaterEqual(ink_n, 12)

    def test_gap_in_a_straight_edge_is_closed(self):
        bg, ink, fg = PAL["bg"], PAL["ink"], PAL["colors"]["suit"]
        img = Image.new("RGB", (8, 8), bg)
        for y in range(2, 6):
            for x in range(2, 6):
                img.putpixel((x, y), fg)
        # Already outlined, then poke a 1px hole in the top stroke.
        outlined = asf_pixelize.close_outline(img, bg, ink)
        # Find a top ink pixel and clear it.
        hole = None
        for x in range(8):
            if outlined.getpixel((x, 1)) == ink:
                hole = (x, 1)
                break
        self.assertIsNotNone(hole)
        outlined.putpixel(hole, bg)
        closed = asf_pixelize.close_outline(outlined, bg, ink)
        self.assertEqual(closed.getpixel(hole), ink)


@unittest.skipUnless(Image is not None, "Pillow is required for the ASF pipeline tests")
class CaptainPipeline(unittest.TestCase):
    def test_captain_pipeline_is_32_on_swatch_and_has_face_parts(self):
        stages = asf_pixelize.pixelize(paint_captain(), 32, PAL)
        final = stages["outline"]
        self.assertEqual(final.size, (32, 32))
        allowed = set(PAL["list"])
        counts = {}
        off = []
        for y in range(32):
            for x in range(32):
                c = final.getpixel((x, y))
                if c not in allowed:
                    off.append((x, y, c))
                counts[c] = counts.get(c, 0) + 1
        self.assertEqual(off, [])
        self.assertGreater(counts.get(PAL["colors"]["band"], 0) + counts.get(PAL["colors"]["band_hi"], 0), 20)
        self.assertGreater(counts.get(PAL["colors"]["skin"], 0) + counts.get(PAL["colors"]["skin_lo"], 0), 10)
        self.assertGreater(counts.get(PAL["ink"], 0), 20)
        self.assertGreater(counts.get(PAL["colors"]["eyes"], 0) + counts.get(PAL["colors"]["sclera"], 0), 2)
        # The 3x5 "1" stencil on the right chest leaves collar pixels there.
        collar = PAL["colors"]["collar"]
        chest = sum(1 for y in range(24, 29) for x in range(18, 21) if final.getpixel((x, y)) == collar)
        self.assertGreaterEqual(chest, 5)

    def test_committed_png_matches_a_fresh_run(self):
        committed = Image.open(ROOT / "art" / "portraits" / "crew_captain.png").convert("RGB")
        fresh = asf_pixelize.pixelize(paint_captain(), 32, PAL)["outline"]
        self.assertEqual(committed.tobytes(), fresh.tobytes())

    def test_stages_strip_writes(self):
        stages = asf_pixelize.pixelize(paint_captain(), 32, PAL)
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "stages.png"
            canvas = asf_pixelize.write_stages(stages, path)
            self.assertTrue(path.is_file())
            self.assertGreaterEqual(canvas.size[0], 800)
            self.assertEqual(len(stages), 4)


if __name__ == "__main__":
    unittest.main()
