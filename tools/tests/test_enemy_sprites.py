"""A-07: enemy source paintings, sheets and sha256 stay in the repo."""
import hashlib
import json
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UNIT = ROOT / "art/units"
SRC = ROOT / "art/source_ai"
MANIFEST = json.loads((UNIT / "manifest.json").read_text(encoding="utf-8"))

SHA = {
    "enemy_station_guard_S.jpg": "71bd78c8981304e2797e4e30b5ea4084702082d7d88b7135c93e0df50e38bb53",
    "enemy_station_guard_E.jpg": "a3c539f3fbb6759a984ef5cf74ff426775bb947e2dba2318491e68e4497252a8",
    "enemy_station_guard_N.jpg": "aac2dd2d6c697fd554140c744a15f285863df16dc0d60ba23e7db5411a81f390",
    "enemy_syndicate_thug_S.jpg": "8c333dc9b0cafc6335be1ff32cebb87a8821181a51bd2e4557ef4a7817d3bc33",
    "enemy_syndicate_thug_E.jpg": "236729c040705703f41129c2f23242eba519e99185fdefe99882d472beecfc04",
    "enemy_syndicate_thug_N.jpg": "447ee2067aa05171a0d5c2e60742866092293ae28a4ef54b50881d8d49bcde27",
    "enemy_bounty_target_S.jpg": "29274473e2b0f43a04e133acb93981f55cc6c176272053fbf9f85bd3f38289eb",
    "enemy_bounty_target_E.jpg": "0cc3931ffc60560e6c219c697f75f99c060b6b4e9c7b7fd2e4d1ee6d5ab2d6e8",
    "enemy_bounty_target_N.jpg": "0991988193fcf3fcb6e055b717b3b33af7956048327bf7e6a7b52b2ce2780480",
    "turgan_option_A.jpg": "2c09dc012a0e3be89121a84fac3321aaf28cee60c3542aa0a32acc26217eb137",
    "turgan_option_B.jpg": "969f5c0cd53b676db625040fd9d96fa41a51b07441ecda1da082f3fc97914369",
    "turgan_option_C.jpg": "c4306ceced2f8b3db8b38f93a99c8c3af66c477e194da5985ce6a219b6fe5fbb",
}
ENEMIES = ["station_guard", "syndicate_thug", "bounty_target_c", "turgan_bruiser"]


class TestEnemySprites(unittest.TestCase):
    def test_source_hashes(self) -> None:
        for name, want in SHA.items():
            path = SRC / name
            self.assertTrue(path.is_file(), name)
            got = hashlib.sha256(path.read_bytes()).hexdigest()
            self.assertEqual(got, want, name)

    def test_sheets_and_manifest(self) -> None:
        sheets = MANIFEST["sheets"]
        for name in ENEMIES:
            self.assertIn(name, sheets)
            meta = sheets[name]
            path = UNIT / meta["path"]
            self.assertTrue(path.is_file(), path)
            self.assertEqual(png_size(path), (int(meta["frame_w"]) * 8, int(meta["frame_h"]) * 23))
            self.assertEqual(int(meta["animations"]["walk"]["frames"]), 6)

    def test_turgan_is_the_larger_frame(self) -> None:
        t = MANIFEST["sheets"]["turgan_bruiser"]
        g = MANIFEST["sheets"]["station_guard"]
        self.assertGreater(int(t["frame_h"]), int(g["frame_h"]))
        self.assertEqual((int(t["frame_w"]), int(t["frame_h"])), (56, 48))

    def test_live_enemy_defs_point_at_the_sheets(self) -> None:
        items = json.loads((ROOT / "data/cqb_enemies.json").read_text(encoding="utf-8"))["items"]
        by_id = {e["id"]: e for e in items}
        for name in ENEMIES:
            self.assertEqual(by_id[name]["sheet"], name)

    def test_frozen_sim_data_did_not_gain_the_sheet_field(self) -> None:
        # Sim numbers stay frozen; the visual field is live-data only.
        frozen = json.loads((ROOT / "tests/fixtures/sim_golden/data/cqb_enemies.json").read_text(encoding="utf-8"))
        for e in frozen["items"]:
            self.assertNotIn("sheet", e)

    def test_human_sheets_use_painted_e_and_n(self) -> None:
        for name in ("station_guard", "syndicate_thug", "bounty_target_c"):
            meta = MANIFEST["sheets"][name]
            srcs = meta["sources"]
            self.assertTrue(any(s.endswith("_E.jpg") for s in srcs), name)
            self.assertTrue(any(s.endswith("_N.jpg") for s in srcs), name)
            note = str(meta.get("facing_note", ""))
            self.assertIn("constructed", note, name)
        turgan = MANIFEST["sheets"]["turgan_bruiser"]
        self.assertIn("synthesized", str(turgan.get("facing_note", "")))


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


if __name__ == "__main__":
    unittest.main()
