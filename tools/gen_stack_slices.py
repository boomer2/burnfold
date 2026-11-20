#!/usr/bin/env python3
"""Generate hard-SF sprite-stack slice sheets for the Art-00 prototype.

Procedural voxel volumes sliced along Z (height). Not copied from other games.
Usage: python3 tools/gen_stack_slices.py
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art/stack"

# Cold Signal — Ash Deck adapted to hard SF (29 colours).
PALETTE: dict[str, tuple[int, int, int]] = {
    "void": (7, 8, 12),
    "panel": (14, 17, 22),
    "panel2": (21, 26, 34),
    "floor": (26, 31, 40),
    "floor_hi": (36, 42, 52),
    "floor_lo": (18, 22, 28),
    "wall": (58, 66, 76),
    "wall_hi": (90, 101, 112),
    "wall_lo": (37, 42, 50),
    "metal": (138, 148, 158),
    "steel": (106, 115, 128),
    "ink": (5, 6, 8),
    "cream": (214, 220, 228),
    "dim": (122, 132, 144),
    "teal": (58, 212, 224),
    "teal_dk": (26, 106, 116),
    "teal_lt": (154, 240, 244),
    "amber": (224, 160, 48),
    "amber_dk": (138, 96, 24),
    "signal_red": (192, 58, 58),
    "blood": (106, 32, 32),
    "fire": (224, 96, 40),
    "fire_core": (240, 200, 120),
    "life": (58, 138, 120),
    "cover": (42, 50, 56),
    "window": (74, 122, 154),
    "gold": (200, 176, 112),
    "gold_dk": (106, 90, 48),
    "rust": (90, 58, 50),
}


def _hex(rgb: tuple[int, int, int]) -> str:
    return f"#{rgb[0]:02X}{rgb[1]:02X}{rgb[2]:02X}"


def _shade(rgb: tuple[int, int, int], mul: float) -> tuple[int, int, int]:
    return (
        max(0, min(255, int(rgb[0] * mul))),
        max(0, min(255, int(rgb[1] * mul))),
        max(0, min(255, int(rgb[2] * mul))),
    )


class Volume:
    def __init__(self, w: int, h: int, d: int) -> None:
        self.w, self.h, self.d = w, h, d
        self.v = [0] * (w * h * d)

    def _i(self, x: int, y: int, z: int) -> int:
        return (z * self.h + y) * self.w + x

    def inb(self, x: int, y: int, z: int) -> bool:
        return 0 <= x < self.w and 0 <= y < self.h and 0 <= z < self.d

    def get(self, x: int, y: int, z: int) -> int:
        if not self.inb(x, y, z):
            return 0
        return self.v[self._i(x, y, z)]

    def set(self, x: int, y: int, z: int, mid: int) -> None:
        if self.inb(x, y, z):
            self.v[self._i(x, y, z)] = mid

    def fill(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, mid: int) -> None:
        for z in range(z0, z1):
            for y in range(y0, y1):
                for x in range(x0, x1):
                    self.set(x, y, z, mid)

    def box(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, mid: int, hollow: int = 0) -> None:
        self.fill(x0, y0, z0, x1, y1, z1, mid)
        if hollow > 0 and x1 - x0 > hollow * 2 and y1 - y0 > hollow * 2 and z1 - z0 > hollow:
            self.fill(x0 + hollow, y0 + hollow, z0, x1 - hollow, y1 - hollow, z1, 0)

    def cylinder(self, cx: int, cy: int, z0: int, z1: int, r: float, mid: int) -> None:
        r2 = r * r
        for z in range(z0, z1):
            for y in range(self.h):
                for x in range(self.w):
                    if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r2:
                        self.set(x, y, z, mid)


# material id -> palette key
MAT: list[str] = [
    "",
    "wall",
    "wall_hi",
    "wall_lo",
    "metal",
    "steel",
    "floor",
    "floor_hi",
    "floor_lo",
    "teal",
    "teal_dk",
    "teal_lt",
    "amber",
    "amber_dk",
    "ink",
    "cream",
    "dim",
    "signal_red",
    "window",
    "panel2",
    "cover",
    "gold",
    "life",
    "rust",
]
MAT_ID = {name: i for i, name in enumerate(MAT) if name}


def slice_sheet(vol: Volume, name: str) -> tuple[Image.Image, dict]:
    """Render each Z as a top-down 2D slice with baked neighbour shading."""
    w, h, d = vol.w, vol.h, vol.d
    sheet = Image.new("RGBA", (w * d, h), (0, 0, 0, 0))
    pix = sheet.load()
    for z in range(d):
        ox = z * w
        for y in range(h):
            for x in range(w):
                mid = vol.get(x, y, z)
                if mid == 0:
                    continue
                key = MAT[mid]
                rgb = PALETTE[key]
                # baked light: open +Y (north, screen-up) and +X are lit; -Y shaded
                n_open = vol.get(x, y - 1, z) == 0
                s_open = vol.get(x, y + 1, z) == 0
                e_open = vol.get(x + 1, y, z) == 0
                top_open = vol.get(x, y, z + 1) == 0
                mul = 1.0
                if n_open:
                    mul += 0.18
                if e_open:
                    mul += 0.08
                if s_open:
                    mul -= 0.22
                if top_open:
                    mul += 0.06
                # cheap AO
                solid_n = 0
                for dx, dy, dz in ((-1, 0, 0), (1, 0, 0), (0, -1, 0), (0, 1, 0), (0, 0, 1)):
                    if vol.get(x + dx, y + dy, z + dz):
                        solid_n += 1
                if solid_n >= 4:
                    mul -= 0.08
                rgb = _shade(rgb, mul)
                pix[ox + x, y] = (rgb[0], rgb[1], rgb[2], 255)
    meta = {
        "id": name,
        "path": f"{name}.png",
        "slice_w": w,
        "slice_h": h,
        "slices": d,
        "layout": "horizontal",
    }
    return sheet, meta


def make_floor() -> Volume:
    v = Volume(16, 16, 3)
    v.fill(0, 0, 0, 16, 16, 2, MAT_ID["floor_lo"])
    v.fill(1, 1, 1, 15, 15, 3, MAT_ID["floor"])
    for x in range(1, 15, 4):
        v.fill(x, 1, 2, x + 1, 15, 3, MAT_ID["floor_lo"])
    for y in range(1, 15, 4):
        v.fill(1, y, 2, 15, y + 1, 3, MAT_ID["floor_lo"])
    for x, y in ((2, 2), (13, 2), (2, 13), (13, 13), (8, 8)):
        v.set(x, y, 2, MAT_ID["steel"])
    return v


def make_floor_stripe() -> Volume:
    v = make_floor()
    v.fill(6, 1, 2, 10, 15, 3, MAT_ID["teal_dk"])
    v.fill(7, 1, 2, 9, 15, 3, MAT_ID["teal"])
    return v


def make_wall() -> Volume:
    v = Volume(16, 16, 20)
    v.fill(0, 0, 0, 16, 16, 20, MAT_ID["wall"])
    v.fill(1, 1, 0, 15, 15, 19, MAT_ID["wall_lo"])
    v.fill(2, 2, 0, 14, 14, 18, MAT_ID["wall"])
    # rivet columns
    for y in (2, 7, 13):
        for z in (2, 6, 10, 14, 17):
            v.set(2, y, z, MAT_ID["metal"])
            v.set(13, y, z, MAT_ID["metal"])
    # top cap
    v.fill(0, 0, 18, 16, 16, 20, MAT_ID["steel"])
    v.fill(1, 1, 19, 15, 15, 20, MAT_ID["metal"])
    return v


def make_wall_window() -> Volume:
    v = make_wall()
    # slit window with cyan glow
    v.fill(5, 0, 10, 11, 3, 15, MAT_ID["ink"])
    v.fill(6, 0, 11, 10, 2, 14, MAT_ID["window"])
    v.set(7, 0, 12, MAT_ID["teal_lt"])
    v.set(8, 0, 12, MAT_ID["teal"])
    return v


def make_crate() -> Volume:
    v = Volume(16, 16, 14)
    v.fill(2, 2, 0, 14, 14, 13, MAT_ID["cover"])
    v.fill(3, 3, 1, 13, 13, 12, MAT_ID["wall_lo"])
    # bands
    v.fill(2, 2, 3, 14, 14, 5, MAT_ID["steel"])
    v.fill(2, 2, 9, 14, 14, 11, MAT_ID["steel"])
    # stencil
    v.fill(6, 4, 11, 10, 12, 13, MAT_ID["amber_dk"])
    v.fill(7, 5, 12, 9, 11, 13, MAT_ID["amber"])
    # corners
    for x, y in ((2, 2), (13, 2), (2, 13), (13, 13)):
        v.fill(x, y, 0, x + 1, y + 1, 13, MAT_ID["metal"])
    v.fill(3, 3, 12, 13, 13, 14, MAT_ID["wall"])
    return v


def make_soldier() -> Volume:
    v = Volume(16, 16, 24)
    # boots
    v.fill(5, 6, 0, 8, 10, 2, MAT_ID["ink"])
    v.fill(8, 6, 0, 11, 10, 2, MAT_ID["ink"])
    # legs
    v.fill(6, 6, 2, 8, 10, 8, MAT_ID["wall_lo"])
    v.fill(8, 6, 2, 10, 10, 8, MAT_ID["wall"])
    # torso / armour
    v.fill(5, 5, 8, 11, 11, 16, MAT_ID["steel"])
    v.fill(6, 6, 9, 10, 10, 15, MAT_ID["wall_lo"])
    # chest lamp
    v.fill(7, 5, 12, 9, 6, 14, MAT_ID["teal"])
    v.set(8, 5, 13, MAT_ID["teal_lt"])
    # shoulders
    v.fill(4, 6, 14, 6, 10, 17, MAT_ID["metal"])
    v.fill(10, 6, 14, 12, 10, 17, MAT_ID["metal"])
    # helmet
    v.cylinder(8, 8, 16, 23, 3.6, MAT_ID["wall"])
    v.cylinder(8, 8, 17, 22, 2.6, MAT_ID["ink"])
    # visor facing +Y (north / screen-up when yaw=0)
    v.fill(6, 5, 18, 10, 7, 21, MAT_ID["teal_dk"])
    v.fill(7, 5, 19, 9, 6, 20, MAT_ID["teal_lt"])
    # rifle along +Y
    v.fill(9, 1, 11, 11, 8, 13, MAT_ID["ink"])
    v.fill(9, 0, 11, 11, 2, 13, MAT_ID["steel"])
    v.set(10, 0, 12, MAT_ID["amber"])
    return v


def make_crew() -> Volume:
    v = Volume(12, 12, 16)
    v.fill(4, 4, 0, 8, 8, 2, MAT_ID["ink"])
    v.fill(4, 4, 2, 8, 8, 9, MAT_ID["cover"])
    v.fill(3, 3, 8, 9, 9, 12, MAT_ID["steel"])
    v.cylinder(6, 6, 11, 16, 2.6, MAT_ID["wall"])
    v.fill(5, 3, 12, 7, 5, 14, MAT_ID["teal"])
    v.set(6, 3, 13, MAT_ID["teal_lt"])
    return v


def make_console() -> Volume:
    v = Volume(16, 16, 14)
    v.fill(3, 4, 0, 13, 13, 6, MAT_ID["wall_lo"])
    v.fill(4, 5, 5, 12, 12, 8, MAT_ID["steel"])
    # sloped panel facing +Y
    v.fill(4, 3, 8, 12, 8, 13, MAT_ID["panel2"])
    v.fill(5, 3, 9, 7, 5, 12, MAT_ID["teal"])
    v.fill(8, 3, 9, 11, 5, 11, MAT_ID["amber"])
    v.set(9, 3, 12, MAT_ID["teal_lt"])
    v.set(6, 3, 10, MAT_ID["teal_lt"])
    v.fill(4, 10, 0, 12, 13, 10, MAT_ID["wall"])
    return v


def make_railgun() -> Volume:
    v = Volume(32, 16, 18)
    # mount
    v.fill(8, 4, 0, 18, 12, 6, MAT_ID["wall_lo"])
    v.fill(9, 5, 5, 17, 11, 9, MAT_ID["steel"])
    # pivot
    v.cylinder(13, 8, 8, 14, 4.2, MAT_ID["metal"])
    v.cylinder(13, 8, 10, 13, 2.2, MAT_ID["teal_dk"])
    # barrel toward +Y (north)
    v.fill(11, 0, 10, 15, 10, 14, MAT_ID["ink"])
    v.fill(12, 0, 11, 14, 2, 13, MAT_ID["steel"])
    v.fill(12, 0, 11, 14, 1, 13, MAT_ID["teal"])
    # rear power block
    v.fill(18, 5, 6, 28, 11, 14, MAT_ID["wall"])
    v.fill(24, 6, 10, 27, 10, 13, MAT_ID["amber_dk"])
    v.set(25, 6, 12, MAT_ID["amber"])
    v.fill(19, 6, 12, 22, 8, 14, MAT_ID["teal"])
    return v


def make_ship_floor() -> Volume:
    v = Volume(16, 16, 3)
    v.fill(0, 0, 0, 16, 16, 3, MAT_ID["floor_lo"])
    v.fill(0, 0, 1, 16, 16, 3, MAT_ID["floor"])
    for i in range(0, 16, 2):
        v.fill(i, 0, 2, i + 1, 16, 3, MAT_ID["floor_hi"] if i % 4 == 0 else MAT_ID["floor"])
    return v


def make_ship_wall() -> Volume:
    # lower interior bulkhead so rooms stay readable (roofless)
    v = Volume(16, 16, 12)
    v.fill(0, 0, 0, 16, 16, 12, MAT_ID["wall"])
    v.fill(1, 1, 0, 15, 15, 11, MAT_ID["wall_lo"])
    v.fill(0, 0, 10, 16, 16, 12, MAT_ID["steel"])
    for y in (3, 8, 12):
        for z in (3, 7):
            v.set(1, y, z, MAT_ID["metal"])
            v.set(14, y, z, MAT_ID["metal"])
    return v


def make_hull_rim() -> Volume:
    v = Volume(16, 16, 16)
    v.fill(0, 0, 0, 16, 16, 16, MAT_ID["steel"])
    v.fill(2, 2, 0, 14, 14, 14, MAT_ID["wall_lo"])
    v.fill(0, 0, 14, 16, 16, 16, MAT_ID["metal"])
    for z in (2, 6, 10, 13):
        v.fill(0, 0, z, 16, 1, z + 1, MAT_ID["teal_dk"])
    return v


def make_door() -> Volume:
    v = Volume(16, 16, 18)
    v.fill(2, 6, 0, 14, 10, 17, MAT_ID["steel"])
    v.fill(3, 7, 1, 13, 9, 16, MAT_ID["wall_lo"])
    v.fill(7, 6, 6, 9, 7, 10, MAT_ID["teal"])
    v.set(8, 6, 8, MAT_ID["teal_lt"])
    v.fill(2, 6, 16, 14, 10, 18, MAT_ID["metal"])
    return v


def make_light_falloff() -> Image.Image:
    s = 128
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = im.load()
    c = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5 / c
            if d >= 1:
                continue
            a = int(255 * (1 - d) ** 2)
            px[x, y] = (255, 255, 255, a)
    return im


def make_palette_sheet() -> Image.Image:
    keys = list(PALETTE.keys())
    cell, cols = 16, 8
    rows = (len(keys) + cols - 1) // cols
    im = Image.new("RGB", (cols * cell, rows * cell + 4), PALETTE["void"])
    d = ImageDraw.Draw(im)
    for i, k in enumerate(keys):
        x, y = (i % cols) * cell, (i // cols) * cell
        d.rectangle((x, y, x + cell - 1, y + cell - 1), fill=PALETTE[k])
    return im


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    builders: list[tuple[str, callable]] = [
        ("floor", make_floor),
        ("floor_stripe", make_floor_stripe),
        ("wall", make_wall),
        ("wall_window", make_wall_window),
        ("crate", make_crate),
        ("soldier", make_soldier),
        ("crew", make_crew),
        ("console", make_console),
        ("railgun", make_railgun),
        ("ship_floor", make_ship_floor),
        ("ship_wall", make_ship_wall),
        ("hull_rim", make_hull_rim),
        ("door", make_door),
    ]
    sheets: dict[str, dict] = {}
    for name, fn in builders:
        img, meta = slice_sheet(fn(), name)
        img.save(OUT / meta["path"])
        sheets[name] = meta
        print(f"wrote {OUT / meta['path']}  {meta['slices']} slices {meta['slice_w']}x{meta['slice_h']}")
    make_light_falloff().save(OUT / "light_falloff.png")
    make_palette_sheet().save(OUT / "palette.png")
    pal2 = make_palette_sheet().resize((make_palette_sheet().width * 2, make_palette_sheet().height * 2), Image.Resampling.NEAREST)
    pal2.save(OUT / "palette-2x.png")
    manifest = {
        "palette_name": "cold_signal",
        "palette_name_ko": "찬 신호",
        "palette": {k: _hex(v) for k, v in PALETTE.items()},
        "sheets": sheets,
        "notes": "Procedural Art-00 prototype slices. Camera is fixed; object yaw is in the scene, not the camera.",
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print("wrote", OUT / "manifest.json")


if __name__ == "__main__":
    main()
