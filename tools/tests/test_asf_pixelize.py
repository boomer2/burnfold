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
    import asf_crew_source  # noqa: E402
    PAL_PATH = ROOT / "art" / "portraits" / "palette.json"
    PAL = asf_pixelize.load_palette(PAL_PATH, look="captain")
else:
    asf_pixelize = None
    asf_crew_source = None
    PAL_PATH = None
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
class CrewPipeline(unittest.TestCase):
    LOOKS = ("captain", "deckhand", "human", "turgan")

    def _doc(self):
        import json
        return json.loads(PAL_PATH.read_text(encoding="utf-8"))

    def _run(self, look):
        pal = asf_pixelize.load_palette(PAL_PATH, look=look)
        src = asf_crew_source.paint_look(look, asf_crew_source.swatch(self._doc(), look))
        return pal, asf_pixelize.pixelize(src, 32, pal)

    def test_palette_is_per_look(self):
        skins = {}
        for look in self.LOOKS:
            pal = asf_pixelize.load_palette(PAL_PATH, look=look)
            skins[look] = pal["colors"]["skin"]
            # No other look's skin can be a snap target for this look.
            for other in self.LOOKS:
                if other != look:
                    self.assertNotIn(tuple(self._doc()["looks"][other]["skin"]), pal["list"], f"{look} sees {other} skin")
        self.assertEqual(len(set(skins.values())), len(self.LOOKS))
        with self.assertRaises(SystemExit):
            asf_pixelize.load_palette(PAL_PATH, look="nobody")

    def test_every_look_is_32_on_its_swatch_with_face_parts_and_outline(self):
        for look in self.LOOKS:
            pal, stages = self._run(look)
            final = stages["outline"]
            self.assertEqual(final.size, (32, 32), look)
            allowed = set(pal["list"])
            counts = {}
            for y in range(32):
                for x in range(32):
                    c = final.getpixel((x, y))
                    self.assertIn(c, allowed, f"{look} off swatch at {x},{y}")
                    counts[c] = counts.get(c, 0) + 1
            col = pal["colors"]
            self.assertGreater(counts.get(col["band"], 0) + counts.get(col["band_hi"], 0), 20, look)
            self.assertGreater(counts.get(col["skin"], 0) + counts.get(col["skin_lo"], 0), 30, look)
            self.assertGreater(counts.get(pal["ink"], 0), 20, look)
            self.assertGreaterEqual(counts.get(col["eyes"], 0), 1, f"{look} eyes survive the vote")
            self.assertGreaterEqual(counts.get(col["mouth"], 0), 2, f"{look} mouth survives the vote")
            self.assertEqual(final.getpixel((0, 0)), pal["bg"], "corner stays background")

    def test_looks_are_distinct(self):
        data = {look: self._run(look)[1]["outline"].tobytes() for look in self.LOOKS}
        self.assertEqual(len(set(data.values())), len(self.LOOKS))

    def test_no_baked_chest_number(self):
        # The HUD stamps the roster number at runtime, so the cells it uses stay suit-coloured.
        for look in self.LOOKS:
            pal, stages = self._run(look)
            collar = pal["colors"]["collar"]
            hits = sum(1 for y in range(24, 29) for x in range(18, 21) if stages["outline"].getpixel((x, y)) == collar)
            self.assertEqual(hits, 0, look)

    def test_committed_pngs_match_a_fresh_run(self):
        for look in self.LOOKS:
            committed = Image.open(ROOT / "art" / "portraits" / f"crew_{look}.png").convert("RGB")
            fresh = self._run(look)[1]["outline"]
            self.assertEqual(committed.tobytes(), fresh.tobytes(), look)

    def test_human_scar_is_a_thin_legible_staircase(self):
        scar = tuple(self._doc()["looks"]["human"]["scar"])
        final = self._run("human")[1]["outline"]
        cells = [(x, y) for y in range(32) for x in range(32) if final.getpixel((x, y)) == scar]
        self.assertGreaterEqual(len(cells), 2, "scar survives the vote")
        self.assertLessEqual(len(cells), 8, "but stays a thin line, not a smudge")
        self.assertTrue(all(18 <= x <= 20 for x, _ in cells))

    def test_stages_strip_and_sheet_write(self):
        pal, stages = self._run("turgan")
        with tempfile.TemporaryDirectory() as d:
            canvas = asf_pixelize.write_stages(stages, Path(d) / "stages.png")
            self.assertTrue((Path(d) / "stages.png").is_file())
            self.assertGreaterEqual(canvas.size[0], 800)
            self.assertEqual(len(stages), 4)
            sheet = asf_pixelize.write_sheet([("turgan", stages["source"], stages["outline"])], Path(d) / "sheet.png")
            self.assertTrue((Path(d) / "sheet.png").is_file())
            self.assertGreater(sheet.size[1], 500)


@unittest.skipUnless(Image is not None, "Pillow is required for the ASF pipeline tests")
class FoePipeline(unittest.TestCase):
    """Hostile and bounty-target busts (asf_foe_source.py) go through the same pipeline."""

    def setUp(self):
        import json
        import asf_foe_source
        self.src = asf_foe_source
        self.doc = json.loads(PAL_PATH.read_text(encoding="utf-8"))

    def _run(self, look):
        pal = asf_pixelize.load_palette(PAL_PATH, look=look)
        return pal, asf_pixelize.pixelize(self.src.paint_foe(look, self.src.swatch(self.doc, look)), 32, pal)

    def test_thirteen_looks_in_four_families(self):
        self.assertEqual(len(self.src.THUG_LOOKS), 4)
        self.assertEqual(len(self.src.GUARD_LOOKS), 3)
        self.assertEqual(len(self.src.BRUTE_LOOKS), 3)
        self.assertEqual(len(self.src.WANTED_LOOKS), 3)
        self.assertEqual(len(self.src.FOE_LOOKS), 13)

    def test_every_foe_is_32_on_its_swatch_with_an_outline(self):
        for look in self.src.FOE_LOOKS:
            pal, stages = self._run(look)
            final = stages["outline"]
            self.assertEqual(final.size, (32, 32), look)
            allowed = set(pal["list"])
            ink = 0
            for y in range(32):
                for x in range(32):
                    c = final.getpixel((x, y))
                    self.assertIn(c, allowed, f"{look} off swatch at {x},{y}")
                    ink += c == pal["ink"]
            self.assertGreater(ink, 40, f"{look}: closed outline")
            self.assertEqual(final.getpixel((0, 0)), pal["bg"], look)
            self.assertGreater(len({final.getpixel((x, y)) for y in range(32) for x in range(32)}), 6, f"{look}: not a flat blob")

    def test_enemies_differ_by_more_than_colour(self):
        # Compare silhouettes (non-background mask) inside each family: shape, not palette, tells them apart.
        for fam in (self.src.THUG_LOOKS, self.src.GUARD_LOOKS, self.src.BRUTE_LOOKS, self.src.WANTED_LOOKS):
            masks = {}
            for look in fam:
                pal, stages = self._run(look)
                bg = pal["bg"]
                masks[look] = tuple(stages["outline"].getpixel((x, y)) != bg for y in range(32) for x in range(32))
            self.assertEqual(len(set(masks.values())), len(fam), f"{fam}: silhouettes repeat")

    def test_wanted_looks_carry_gold_epaulets_and_distinct_coats(self):
        coats = set()
        for look in self.src.WANTED_LOOKS:
            pal, stages = self._run(look)
            gold = tuple(self.doc["families"]["wanted_" + {"wanted_0": "corp", "wanted_1": "pirate", "wanted_2": "colony"}[look]]["gold"])
            n = sum(1 for y in range(32) for x in range(32) if stages["outline"].getpixel((x, y)) == gold)
            self.assertGreaterEqual(n, 2, look)
            coats.add(tuple(self.doc["families"][self.doc["looks"][look]["family"]]["suit"]))
        self.assertEqual(len(coats), 3)

    def test_committed_foe_pngs_match_a_fresh_run(self):
        for look in self.src.FOE_LOOKS:
            committed = Image.open(ROOT / "art" / "portraits" / f"{look}.png").convert("RGB")
            self.assertEqual(committed.tobytes(), self._run(look)[1]["outline"].tobytes(), look)


if __name__ == "__main__":
    unittest.main()
