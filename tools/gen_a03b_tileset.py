#!/usr/bin/env python3
"""A-03b warship retone of the CQB tileset (Expanse/BSG used-future navy).

Same sheet ids, footprints, slice counts and squash as A-02 (the engine and
tests depend on them), new materials: gunmetal/olive riveted bulkheads,
hazard yellow/black kick plates and wheel-lock pressure hatches, deck grating,
hand-painted stencils, and a CRT console prop. Red battle-stations light and
green CRT glow are Godot 2D lights in the scene, not baked.

North-wall seam fix: wall_straight no longer has ivory posts at both ends.
Its cap, rail, seams and stripes are continuous and phase-locked to x, so a
run of segments reads as one wall; finished posts live only on wall_end.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gen_concept_stacks import Volume, composite_stack, merge_manifest, slice_sheet, write_png  # noqa: E402
import gen_a02_tileset as a02  # noqa: E402

OUT = ROOT / "art/stack"
PREVIEW = Path("/tmp/a03c-tiles")
BOX = Path("/workspace/art-dir/a03c")
REPO = ROOT / "docs/art-direction/a03c"
SRC = "art/source_ai/env_v3_warship.jpg"

WALL_SLICES = 48
WALL_SQUASH = 0.85
PROP_SQUASH = 0.5
HIGH_COVER_SLICES = 36
HIGH_COVER_SQUASH = 0.75

# Warship palette (A-03b). Signal colours stay cyan / amber / emergency red.
GUN = (74, 78, 80)
GUN_HI = (104, 108, 108)
GUN_LO = (48, 51, 54)
OLIVE = (78, 80, 64)
OLIVE_LO = (56, 58, 46)
INK = (18, 19, 21)
RIVET = (132, 134, 128)
HAZ = (212, 168, 42)
HAZ_DK = (150, 114, 26)
STENCIL = (196, 192, 176)
CRT = (96, 210, 92)
CRT_DK = (34, 84, 38)
RED = (206, 44, 36)
AMBER = (232, 156, 48)
CYAN = (70, 200, 214)
DECK = (44, 46, 48)
DECK_HI = (56, 58, 60)
DECK_LO = (32, 33, 35)
GRATE = (24, 25, 27)
PAD = (92, 88, 72)
PAD_LO = (70, 66, 54)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def stripe(x: int, z: int, period: int = 8) -> tuple[int, int, int]:
    """Diagonal hazard stripe, phase-locked to x so segments tile seamlessly."""
    return HAZ if ((x + z) // (period // 2)) % 2 == 0 else INK


def bulkhead_run(v: Volume, x0: int, x1: int, y0: int, y1: int, H: int, face_y: int) -> None:
    """A continuous east-west bulkhead between x0..x1 with its camera face at face_y."""
    v.box(x0, y0, 0, x1, y1, H - 1, GUN, bevel_top=0)
    for x in range(x0, x1):
        # kick plate hazard band (z 1..5)
        for z in range(1, 6):
            v.set(x, face_y, z, stripe(x, z))
        v.set(x, face_y, 0, INK)
        # plate seams at z 16, 32 (grooves) with rivets every 4px either side
        for zs in (16, 32):
            v.set(x, face_y, zs, GUN_LO)
            if x % 4 == 1:
                v.set(x, face_y, zs - 2, RIVET)
                v.set(x, face_y, zs + 2, RIVET)
        # continuous pipe rail at z 26-27
        v.set(x, face_y, 26, GUN_HI)
        v.set(x, face_y, 27, GUN_LO)
        # lower olive padded band z 7..14 (Expanse padding)
        for z in range(7, 15):
            v.set(x, face_y, z, PAD if (z % 3) else PAD_LO)
        # upper plate tone
        for z in range(33, H - 3):
            if v.get(x, face_y, z) == GUN:
                v.set(x, face_y, z, OLIVE if (x // 16) % 2 == 0 else mix(OLIVE, GUN, 0.4))
        # cap: continuous dark plate with a lit edge on the camera side
        for y in range(y0, y1):
            v.set(x, y, H - 1, OLIVE_LO)
            v.set(x, y, H - 2, GUN_LO)
        v.set(x, face_y, H - 1, GUN_HI)
        if x % 4 == 2:
            v.set(x, (y0 + y1) // 2, H - 1, RIVET)
    # vertical plate seams every 16px (grooves, never posts)
    for xs in range(x0, x1):
        if xs % 16 == 0:
            for z in range(6, H - 2):
                if z not in (26, 27):
                    v.set(xs, face_y, z, GUN_LO)


def handhold(v: Volume, x: int, face_y: int, z: int) -> None:
    for dx in range(0, 5):
        v.set(x + dx, face_y + 1, z, GUN_HI)
    v.set(x, face_y + 1, z - 1, GUN_HI)
    v.set(x + 4, face_y + 1, z - 1, GUN_HI)


def stencil04(v: Volume, x: int, y: int, z: int) -> None:
    # '0' and '4' in a 3x5 hand-painted font, painted on the face (y = face).
    zero = ["111", "101", "101", "101", "111"]
    four = ["101", "101", "111", "001", "001"]
    for gi, glyph in enumerate((zero, four)):
        for row, bits in enumerate(glyph):
            for col, b in enumerate(bits):
                if b == "1":
                    v.set(x + gi * 4 + col, y, z - row, STENCIL)


def make_wall_straight() -> Volume:
    W, D, H = 32, 16, WALL_SLICES
    v = Volume(W, D, H)
    bulkhead_run(v, 0, W, 2, 14, H, 13)
    handhold(v, 6, 13, 22)
    v.set(28, 14, 38, RED)
    v.set(28, 14, 39, RED)
    return v


def make_wall_end() -> Volume:
    W, D, H = 16, 16, WALL_SLICES
    v = Volume(W, D, H)
    bulkhead_run(v, 0, W, 2, 14, H, 13)
    # finished post only here
    v.box(0, 1, 0, 4, 15, H, GUN_HI, bevel_top=1)
    v.box(W - 4, 1, 0, W, 15, H, GUN_HI, bevel_top=1)
    for z in range(4, H - 2, 6):
        v.set(1, 14, z, RIVET)
        v.set(W - 2, 14, z, RIVET)
    v.set(8, 14, 36, AMBER)
    return v


def make_wall_corner() -> Volume:
    """L corner: E-W run on the south half, N-S arm going north on the east half.

    A-03c: no full-height highlight post at the joint any more (it read as a pillar);
    the arm shares the run's cap, so the corner reads as one bent bulkhead.
    """
    W, D, H = 32, 32, WALL_SLICES
    v = Volume(W, D, H)
    bulkhead_run(v, 0, W - 2, 18, 30, H, 29)
    v.box(18, 0, 0, 30, 18, H - 1, GUN)
    for y in range(0, 18):
        for x in range(18, 30):
            v.set(x, y, H - 1, OLIVE_LO)
            v.set(x, y, H - 2, GUN_LO)
        v.set(18, y, H - 1, GUN_HI)  # lit west edge of the arm cap
        if y % 4 == 2:
            v.set(24, y, H - 1, RIVET)
    # the run's lit cap edge stops where the arm joins, so the cap reads continuous
    for x in range(18, 30):
        v.set(x, 18, H - 1, OLIVE_LO)
    return v


def make_wall_t() -> Volume:
    W, D, H = 32, 32, WALL_SLICES
    v = Volume(W, D, H)
    bulkhead_run(v, 0, W, 18, 30, H, 29)
    v.box(8, 0, 0, 24, 18, H - 1, GUN)
    for y in range(0, 18):
        for x in range(8, 24):
            v.set(x, y, H - 1, OLIVE_LO)
            v.set(x, y, H - 2, GUN_LO)
        if y % 4 == 2:
            v.set(16, y, H - 1, RIVET)
    v.box(8, 17, 0, 24, 20, H, GUN_HI, bevel_top=1)
    return v


def _hatch_frame(v: Volume, W: int, D: int, H: int) -> None:
    face = D - 2
    v.box(0, 1, 0, 8, D - 1, H, GUN, bevel_top=1)
    v.box(W - 8, 1, 0, W, D - 1, H, GUN, bevel_top=1)
    v.box(8, 2, H - 6, W - 8, D - 2, H, GUN, bevel_top=1)
    v.box(8, 2, 0, W - 8, D - 2, 2, GUN_LO)
    # hazard-striped jambs and lintel
    for z in range(0, H):
        for x in list(range(1, 8)) + list(range(W - 8, W - 1)):
            v.set(x, face + 1 if face + 1 < D else face, z, stripe(x, z, 6))
    for x in range(8, W - 8):
        for z in range(H - 6, H - 1):
            v.set(x, face + 1 if face + 1 < D else face, z, stripe(x, z, 6))
    # red status lamp + stencil above
    v.set(W // 2 - 1, D - 1, H - 3, RED)
    v.set(W // 2, D - 1, H - 3, RED)
    stencil04(v, W // 2 - 4, D - 1, H - 8) if False else None


def make_door_closed() -> Volume:
    W, D, H = 64, 16, WALL_SLICES
    v = Volume(W, D, H)
    _hatch_frame(v, W, D, H)
    v.box(8, 3, 2, W - 8, 13, H - 6, GUN_LO, bevel_top=1)
    face = 12
    # dogged plate rim
    for x in range(9, W - 9):
        v.set(x, face, 3, GUN_HI)
        v.set(x, face, H - 8, GUN_HI)
    # wheel lock: ring radius 7 centred, spokes
    cx, cz, r = W // 2, (H - 6) // 2 + 1, 8
    for x in range(cx - r - 1, cx + r + 2):
        for z in range(cz - r - 1, cz + r + 2):
            d2 = (x - cx) ** 2 + (z - cz) ** 2
            if (r - 1) ** 2 <= d2 <= r ** 2 + 2:
                v.set(x, face, z, HAZ)
            elif d2 <= 2:
                v.set(x, face, z, GUN_HI)
    for t in range(-r + 1, r):
        v.set(cx + t, face, cz, GUN_HI)
        v.set(cx, face, cz + t, GUN_HI)
    # dog levers at the edges
    for z in (10, H - 16):
        v.fill(9, face, z, 13, face + 1, z + 2, HAZ_DK)
        v.fill(W - 13, face, z, W - 9, face + 1, z + 2, HAZ_DK)
    return v


def make_door_open() -> Volume:
    W, D, H = 64, 16, WALL_SLICES
    v = Volume(W, D, H)
    _hatch_frame(v, W, D, H)
    # hatch leaf swung open against the right jamb (thin, edge-on)
    v.box(W - 12, 3, 2, W - 8, 13, H - 6, GUN_LO)
    for z in range(4, H - 8, 3):
        v.set(W - 12, 12, z, HAZ)
    v.fill(8, 11, 1, W - 8, 13, 2, INK)
    return v


def make_floor_base() -> Volume:
    v = Volume(32, 32, 3)
    v.fill(0, 0, 0, 32, 32, 2, DECK_LO)
    v.fill(0, 0, 2, 32, 32, 3, DECK)
    for i in range(32):
        v.set(i, 0, 2, DECK_LO)
        v.set(0, i, 2, DECK_LO)
        v.set(i, 16, 2, DECK_LO)
        v.set(16, i, 2, DECK_LO)
    v.fill(17, 17, 2, 32, 32, 3, mix(DECK, DECK_HI, 0.45))
    for x, y in ((2, 2), (14, 2), (2, 14), (14, 14), (18, 18), (30, 18), (18, 30), (30, 30),
                 (18, 2), (30, 2), (2, 18), (2, 30)):
        v.set(x, y, 2, (70, 72, 72))
    return v


def make_floor_wear() -> Volume:
    v = make_floor_base()
    # deck grating patch (only on the worn variant so the field does not read busy)
    for y in range(20, 29, 2):
        for x in range(3, 13):
            v.set(x, y, 2, GRATE)
    for x, y in ((5, 6), (6, 6), (9, 8), (22, 5), (23, 6), (25, 10), (20, 25), (27, 27), (8, 30)):
        v.set(x, y, 2, (62, 58, 50))
    for x, y in ((11, 4), (28, 21), (4, 27)):
        v.set(x, y, 2, (70, 50, 40))
    return v


def make_floor_plate() -> Volume:
    """A-03c: one big plate with a single seam, to break the 16px checker repetition."""
    v = Volume(32, 32, 3)
    v.fill(0, 0, 0, 32, 32, 2, DECK_LO)
    v.fill(0, 0, 2, 32, 32, 3, mix(DECK, DECK_LO, 0.25))
    for i in range(32):
        v.set(i, 0, 2, DECK_LO)
        v.set(0, i, 2, DECK_LO)
    for x in range(3, 29, 6):
        v.set(x, 3, 2, (70, 72, 72))
        v.set(x, 28, 2, (70, 72, 72))
    for x in range(6, 26):
        v.set(x, 15, 2, mix(DECK, DECK_HI, 0.3))
    return v


def make_floor_hazard() -> Volume:
    v = make_floor_base()
    for x in range(32):
        for y in (14, 15, 17, 18):
            v.set(x, y, 2, stripe(x, y, 6))
    return v


def make_cover_crate() -> Volume:
    W, D, H = 32, 24, 16
    v = Volume(W, D, H)
    v.box(1, 1, 0, W - 1, D - 1, H - 1, OLIVE, r=1, bevel_top=1)
    v.fill(1, 1, 0, W - 1, D - 1, 1, OLIVE_LO)
    for x0, y0 in ((1, 1), (1, D - 4), (W - 4, 1), (W - 4, D - 4)):
        v.box(x0, y0, 0, x0 + 3, y0 + 3, H - 1, HAZ_DK)
    # lid seam and stencil
    v.fill(2, D // 2, H - 1, W - 2, D // 2 + 1, H, OLIVE_LO)
    stencil04(v, 6, D - 2, H - 4)
    for x in range(16, 27):
        v.set(x, D - 2, H - 6, STENCIL if x % 2 else OLIVE)
    for x in range(4, W - 4, 4):
        v.set(x, 3, H - 1, RIVET)
    return v


def make_cover_barrier() -> Volume:
    W, D, H = 32, 12, 14
    v = Volume(W, D, H)
    v.box(0, 2, 0, W, 10, H - 1, GUN, bevel_top=1)
    for x in range(W):
        for z in range(3, H - 3):
            v.set(x, 9, z, stripe(x, z, 6))
    v.box(0, 2, H - 2, W, 10, H, GUN_HI, bevel_top=1)
    for x in range(2, W, 5):
        v.set(x, 6, H - 1, RIVET)
    return v


def make_cover_high() -> Volume:
    """Gear locker with a corded handset on the side."""
    W, D, H = 20, 16, HIGH_COVER_SLICES
    v = Volume(W, D, H)
    v.box(1, 2, 0, W - 1, D - 2, H - 1, GUN, bevel_top=1)
    v.fill(W // 2 - 1, D - 3, 4, W // 2, D - 2, H - 4, INK)
    for z in (H - 10, H - 8, H - 6):
        v.fill(4, D - 3, z, W - 4, D - 2, z + 1, INK)
    stencil04(v, 3, D - 2, H - 14)
    # handset + coiled cord
    v.fill(W - 4, D - 2, H // 2, W - 2, D - 1, H // 2 + 4, INK)
    for z in range(6, H // 2):
        v.set(W - 3 + (z % 2), D - 1, z, INK)
    v.set(3, D - 2, H - 4, AMBER)
    v.box(1, 2, H - 2, W - 1, D - 2, H, GUN_HI, bevel_top=1)
    return v


def make_console_crt() -> Volume:
    """Analog CRT console, waist-to-chest high, green phosphor screen facing the camera."""
    W, D, H = 32, 16, 22
    v = Volume(W, D, H)
    v.box(1, 2, 0, W - 1, D - 1, 12, GUN, bevel_top=0)
    v.box(1, 2, 12, W - 1, 9, H, GUN, bevel_top=1)
    # slanted desk with switches
    for y in range(9, D - 1):
        z = 12 + (D - 1 - y) // 2
        for x in range(2, W - 2):
            v.set(x, y, z, GUN_LO)
            if (x + y) % 5 == 0:
                v.set(x, y, z, AMBER if x % 3 else RED)
    # CRT bezel and screen on the camera face of the upper block
    v.fill(4, 8, 13, W - 4, 9, H - 2, INK)
    v.fill(6, 8, 14, W - 6, 9, H - 3, CRT_DK)
    for z in range(15, H - 3, 2):
        v.fill(7, 8, z, W - 7, 9, z + 1, CRT)
    v.set(W - 5, 8, H - 2, RED)
    stencil04(v, 3, D - 1, 9)
    return v


MODELS = [
    ("floor_base", make_floor_base, PROP_SQUASH),
    ("floor_wear", make_floor_wear, PROP_SQUASH),
    ("floor_plate", make_floor_plate, PROP_SQUASH),
    ("floor_hazard", make_floor_hazard, PROP_SQUASH),
    ("wall_straight", make_wall_straight, WALL_SQUASH),
    ("wall_end", make_wall_end, WALL_SQUASH),
    ("wall_corner", make_wall_corner, WALL_SQUASH),
    ("wall_t", make_wall_t, WALL_SQUASH),
    ("door_closed", make_door_closed, WALL_SQUASH),
    ("door_open", make_door_open, WALL_SQUASH),
    ("cover_crate", make_cover_crate, PROP_SQUASH),
    ("cover_barrier", make_cover_barrier, PROP_SQUASH),
    ("cover_high", make_cover_high, HIGH_COVER_SQUASH),
    ("console_crt", make_console_crt, PROP_SQUASH),
]


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    metas = []
    packed = {}
    for name, fn, squash in MODELS:
        vol = fn()
        img, meta = slice_sheet(vol, name)
        meta["squash"] = squash
        meta["source"] = SRC
        meta["style"] = "warship_a03b"
        write_png(img, OUT / f"{name}.png")
        packed[name] = (img, meta)
        metas.append(meta)
        print(f"  {name}: {vol.w}x{vol.h}x{vol.d} squash={squash}")
    merge_manifest(metas)
    # Preview: a run of 5 straight walls (seam check) + each piece.
    bg = (12, 13, 15, 255)
    sheet = Image.new("RGBA", (640, 360), bg)
    d = ImageDraw.Draw(sheet)
    a02._label(d, (8, 4), "A-03c warship tileset  (wall run = 5 x wall_straight + 2 ends)")
    def st(name: str) -> Image.Image:
        img, m = packed[name]
        return composite_stack(img, m["slice_w"], m["slice_h"], m["slices"], 0, squash=m["squash"], pad=0)
    x = 20
    run_y = 20
    ims = [st("wall_end")] + [st("wall_straight")] * 5 + [st("wall_end")]
    for im in ims:
        sheet.alpha_composite(im, (x, run_y))
        x += im.width
    x, y = 20, 110
    for name in ("door_closed", "door_open", "cover_crate", "cover_barrier", "cover_high", "console_crt",
                 "wall_corner", "wall_t"):
        im = st(name)
        if x + im.width > 630:
            x, y = 20, y + 90
        sheet.alpha_composite(im, (x, y))
        a02._label(d, (x, y + im.height + 2), name.replace("_", " "))
        x += im.width + 14
    x, y = 20, 300
    for name in ("floor_base", "floor_wear", "floor_plate", "floor_hazard"):
        im = st(name)
        sheet.alpha_composite(im, (x, y))
        x += im.width + 10
    write_png(sheet, PREVIEW / "tileset-warship-640.png")
    write_png(sheet.resize((1280, 720), Image.Resampling.NEAREST), PREVIEW / "tileset-warship-1280.png")
    for dest in (BOX, REPO):
        dest.mkdir(parents=True, exist_ok=True)
        for p in PREVIEW.glob("*.png"):
            (dest / p.name).write_bytes(p.read_bytes())
    print("done")


if __name__ == "__main__":
    main()
