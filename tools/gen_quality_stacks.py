#!/usr/bin/env python3
"""Hand-authored hard-SF sprite-stack quality targets (Art-01).

Sculpted voxel models (not extruded boxes) with ramp shading, AO, panel
lines, rivets and rim light. Writes 16px game-scale sheets plus 32px hero
close-ups, and a preview contact sheet for review.

Usage: python3 tools/gen_quality_stacks.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art/stack"
PREVIEW = Path("/tmp/quality-preview")
BOX_PREVIEW = Path("/workspace/art-dir/quality")

# Cold Signal palette (official 29 colours). Ramps only mix these.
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

# Material -> ordered dark-to-light ramps, all from the official palette.
RAMPS: dict[str, list[tuple[int, int, int]]] = {
    "armor": [PALETTE[k] for k in ("ink", "panel", "wall_lo", "cover", "wall", "steel", "metal", "dim", "cream")],
    "plate": [PALETTE[k] for k in ("ink", "panel2", "wall_lo", "wall", "wall_hi", "steel", "metal", "cream")],
    "matte": [PALETTE[k] for k in ("ink", "panel", "panel2", "floor_lo", "cover", "wall_lo", "wall")],
    "boot": [PALETTE[k] for k in ("ink", "panel", "floor_lo", "cover", "rust", "wall_lo")],
    "helm": [PALETTE[k] for k in ("ink", "panel", "wall_lo", "wall", "steel", "metal", "cream")],
    "visor": [PALETTE[k] for k in ("ink", "panel", "teal_dk", "window", "teal", "teal_lt", "cream")],
    "glow": [PALETTE[k] for k in ("teal_dk", "teal", "teal_lt", "cream")],
    "warn": [PALETTE[k] for k in ("amber_dk", "gold_dk", "amber", "gold", "fire_core")],
    "crate": [PALETTE[k] for k in ("ink", "panel2", "cover", "wall_lo", "wall", "steel", "metal")],
    "band": [PALETTE[k] for k in ("panel", "wall_lo", "steel", "metal", "dim", "cream")],
    "floor": [PALETTE[k] for k in ("void", "floor_lo", "panel2", "floor", "floor_hi", "wall")],
    "rust": [PALETTE[k] for k in ("ink", "blood", "rust", "amber_dk", "gold_dk")],
    "glass": [PALETTE[k] for k in ("ink", "panel", "window", "teal_dk", "teal_lt")],
    "trim": [PALETTE[k] for k in ("ink", "gold_dk", "gold", "cream")],
}

# Light from north-east-up. +X east, +Y south (screen-down), +Z up.
_LX, _LY, _LZ = 0.42, 0.50, 0.76
_LLEN = math.sqrt(_LX * _LX + _LY * _LY + _LZ * _LZ)
LIGHT = (_LX / _LLEN, _LY / _LLEN, _LZ / _LLEN)


def _lerp(a: int, b: int, t: float) -> int:
    return max(0, min(255, int(a + (b - a) * t + 0.5)))


def _lerp_rgb(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (_lerp(a[0], b[0], t), _lerp(a[1], b[1], t), _lerp(a[2], b[2], t))


def _ramp(name: str, t: float) -> tuple[int, int, int]:
    stops = RAMPS[name]
    t = max(0.0, min(1.0, t))
    x = t * (len(stops) - 1)
    i = int(x)
    if i >= len(stops) - 1:
        return stops[-1]
    return _lerp_rgb(stops[i], stops[i + 1], x - i)


def _mix(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return _lerp_rgb(a, b, t)


class Volume:
    """Voxel volume. 0 is empty; other cells store a material name."""

    def __init__(self, w: int, h: int, d: int) -> None:
        self.w, self.h, self.d = w, h, d
        self.v: list[str | None] = [None] * (w * h * d)

    def _i(self, x: int, y: int, z: int) -> int:
        return (z * self.h + y) * self.w + x

    def inb(self, x: int, y: int, z: int) -> bool:
        return 0 <= x < self.w and 0 <= y < self.h and 0 <= z < self.d

    def get(self, x: int, y: int, z: int) -> str | None:
        if not self.inb(x, y, z):
            return None
        return self.v[self._i(x, y, z)]

    def set(self, x: int, y: int, z: int, mid: str | None) -> None:
        if self.inb(x, y, z):
            self.v[self._i(x, y, z)] = mid

    def fill(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, mid: str | None) -> None:
        for z in range(z0, z1):
            for y in range(y0, y1):
                for x in range(x0, x1):
                    self.set(x, y, z, mid)

    def box(
        self,
        x0: int,
        y0: int,
        z0: int,
        x1: int,
        y1: int,
        z1: int,
        mid: str,
        r: int = 0,
        bevel_top: int = 0,
        bevel_bot: int = 0,
    ) -> None:
        for z in range(z0, z1):
            shrink = 0
            if bevel_top and z >= z1 - bevel_top:
                shrink = (z - (z1 - bevel_top) + 1)
            if bevel_bot and z < z0 + bevel_bot:
                shrink = max(shrink, (z0 + bevel_bot - z))
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if shrink and (
                        x < x0 + shrink or x >= x1 - shrink or y < y0 + shrink or y >= y1 - shrink
                    ):
                        continue
                    if r > 0:
                        dx = min(x - x0, x1 - 1 - x)
                        dy = min(y - y0, y1 - 1 - y)
                        if dx < r and dy < r:
                            if (r - dx - 0.5) ** 2 + (r - dy - 0.5) ** 2 > r * r:
                                continue
                    self.set(x, y, z, mid)

    def cylinder(
        self,
        cx: float,
        cy: float,
        z0: int,
        z1: int,
        r: float,
        mid: str,
        r1: float | None = None,
    ) -> None:
        for z in range(z0, z1):
            t = 0.0 if z1 == z0 + 1 else (z - z0) / (z1 - z0 - 1)
            rr = r if r1 is None else r + (r1 - r) * t
            r2 = rr * rr
            lo_x = max(0, int(cx - rr - 1))
            hi_x = min(self.w, int(cx + rr + 2))
            lo_y = max(0, int(cy - rr - 1))
            hi_y = min(self.h, int(cy + rr + 2))
            for y in range(lo_y, hi_y):
                for x in range(lo_x, hi_x):
                    if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r2:
                        self.set(x, y, z, mid)

    def ellipsoid(self, cx: float, cy: float, cz: float, rx: float, ry: float, rz: float, mid: str) -> None:
        for z in range(max(0, int(cz - rz - 1)), min(self.d, int(cz + rz + 2))):
            for y in range(max(0, int(cy - ry - 1)), min(self.h, int(cy + ry + 2))):
                for x in range(max(0, int(cx - rx - 1)), min(self.w, int(cx + rx + 2))):
                    nx = (x + 0.5 - cx) / max(0.2, rx)
                    ny = (y + 0.5 - cy) / max(0.2, ry)
                    nz = (z + 0.5 - cz) / max(0.2, rz)
                    if nx * nx + ny * ny + nz * nz <= 1.0:
                        self.set(x, y, z, mid)

    def panel_cut(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, face: str, depth: int = 1, fill: str | None = "matte") -> None:
        """Carve an inset panel on one face. face is n/s/e/w (n=-Y)."""
        if face == "n":
            self.fill(x0, y0, z0, x1, y0 + depth, z1, fill)
        elif face == "s":
            self.fill(x0, y1 - depth, z0, x1, y1, z1, fill)
        elif face == "w":
            self.fill(x0, y0, z0, x0 + depth, y1, z1, fill)
        elif face == "e":
            self.fill(x1 - depth, y0, z0, x1, y1, z1, fill)

    def seam(self, points: list[tuple[int, int, int]], mid: str = "matte") -> None:
        for x, y, z in points:
            self.set(x, y, z, mid)

    def rivet(self, x: int, y: int, z: int, mid: str = "band") -> None:
        self.set(x, y, z, mid)


def _is_edge(vol: Volume, x: int, y: int, z: int) -> bool:
    return any(vol.get(x + dx, y + dy, z) is None for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)))


def _light_term(vol: Volume, x: int, y: int, z: int) -> float:
    occ = 0
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0 and dz == 0:
                    continue
                if vol.get(x + dx, y + dy, z + dz) is not None:
                    occ += 1
    ao = 1.0 - (occ / 26.0) * 0.38

    sides: list[tuple[tuple[int, int, int], float]] = []
    for n in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
        if vol.get(x + n[0], y + n[1], z + n[2]) is None:
            ndot = n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2]
            sides.append((n, max(0.0, ndot)))
    top_open = vol.get(x, y, z + 1) is None
    edge = _is_edge(vol, x, y, z)
    top_l = LIGHT[2] if top_open else 0.0
    side_l = max((s[1] for s in sides if s[0][2] == 0), default=0.0)
    if edge and top_open:
        direct = 0.58 * top_l + 0.50 * side_l
    elif edge:
        direct = 0.22 + 0.90 * side_l
    else:
        direct = 0.70 * top_l + 0.18
    height = z / max(1, vol.d - 1)
    # Cool rim on top-exposed, lightly occupied crowns.
    rim = 0.0
    if top_open and occ <= 9:
        rim = 0.10
    term = (0.22 + direct * 0.78 + (height - 0.40) * 0.10 + rim) * ao
    return max(0.0, min(1.0, term))


def slice_sheet(vol: Volume, name: str) -> tuple[Image.Image, dict]:
    w, h, d = vol.w, vol.h, vol.d
    sheet = Image.new("RGBA", (w * d, h), (0, 0, 0, 0))
    pix = sheet.load()
    assert pix is not None
    for z in range(d):
        ox = z * w
        for y in range(h):
            for x in range(w):
                mid = vol.get(x, y, z)
                if mid is None:
                    continue
                term = _light_term(vol, x, y, z)
                # Signal colours stay vivid; push them up the ramp a little.
                if mid in ("glow", "visor", "warn"):
                    term = max(term, 0.62)
                rgb = _ramp(mid, term)
                if mid not in ("glow", "visor", "warn"):
                    open_n = sum(
                        1
                        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))
                        if vol.get(x + dx, y + dy, z) is None
                    )
                    if open_n >= 2:
                        rgb = _mix(rgb, PALETTE["ink"], 0.22)
                    elif open_n == 1:
                        rgb = _mix(rgb, PALETTE["ink"], 0.10)
                pix[ox + x, y] = (rgb[0], rgb[1], rgb[2], 255)
    meta = {
        "id": name,
        "path": f"{name}.png",
        "slice_w": w,
        "slice_h": h,
        "slices": d,
        "layout": "horizontal",
        "quality": True,
    }
    return sheet, meta


def composite_stack(
    sheet: Image.Image,
    w: int,
    h: int,
    d: int,
    yaw_deg: float,
    gap: int = 1,
    shadow: bool = True,
    pad: int = 8,
) -> Image.Image:
    """Approximate the in-engine stack (slices offset screen-up, nearest rotate)."""
    canvas_w = w + pad * 2
    canvas_h = h + gap * (d - 1) + pad * 2
    out = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    cx, cy = pad + w / 2, pad + h / 2 + gap * (d - 1)
    if shadow:
        sw, sh = max(4, int(w * 0.86)), max(3, int(h * 0.52))
        blob = Image.new("RGBA", (sw * 3, sh * 3), (0, 0, 0, 0))
        bd = ImageDraw.Draw(blob)
        bd.ellipse((sw, sh, sw * 2, sh * 2), fill=(0, 0, 0, 170))
        blob = blob.filter(ImageFilter.GaussianBlur(radius=max(1.1, min(sw, sh) * 0.18)))
        # After blur, keep only mid-alpha so the umbra stays soft but present.
        out.alpha_composite(blob, (int(cx - blob.width / 2), int(cy - blob.height / 2 + h * 0.12)))
    for i in range(d):
        sl = sheet.crop((i * w, 0, (i + 1) * w, h))
        if yaw_deg % 360 != 0:
            sl = sl.rotate(-yaw_deg, resample=Image.Resampling.NEAREST, expand=False)
        dest = (int(cx - w / 2), int(cy - h / 2 - i * gap))
        out.alpha_composite(sl, dest)
    return out


# ---------------------------------------------------------------------------
# Models. Facing 0° looks toward -Y (screen-up).
# ---------------------------------------------------------------------------



def make_crate_16() -> Volume:
    """Short cargo crate. Facade / stencil on the south (+Y) face."""
    v = Volume(16, 16, 8)
    for x, y in ((4, 4), (11, 4), (4, 11), (11, 11)):
        v.set(x, y, 0, "boot")
    v.box(3, 3, 1, 13, 13, 7, "crate", r=1, bevel_top=1, bevel_bot=0)
    # Inset south facade
    v.panel_cut(4, 12, 2, 12, 13, 6, "s", 1, "matte")
    v.panel_cut(4, 3, 2, 12, 4, 6, "n", 1, "matte")
    # Single steel band
    v.box(3, 3, 3, 13, 13, 5, "band", r=1)
    # Corner irons
    for x, y in ((3, 3), (12, 3), (3, 12), (12, 12)):
        v.box(x, y, 1, x + 1, y + 1, 7, "band")
    # Lid recess + bar handle on top
    v.fill(5, 5, 6, 11, 11, 7, "matte")
    v.box(6, 7, 6, 10, 9, 8, "band")
    v.fill(7, 7, 7, 9, 9, 8, None)
    # South stencil chevron
    for dx, z in ((0, 5), (1, 4), (0, 4), (-1, 4), (1, 3), (-1, 3), (0, 3)):
        v.set(8 + dx, 12, z, "warn")
    for y in (4, 11):
        for x in (4, 8, 11):
            v.rivet(x, y, 4, "band")
    v.set(4, 12, 1, "rust")
    v.set(11, 12, 2, "rust")
    return v


def make_crate_32() -> Volume:
    v = Volume(32, 32, 12)
    for x, y in ((7, 7), (24, 7), (7, 24), (24, 24)):
        v.box(x, y, 0, x + 2, y + 2, 2, "boot")
    v.box(5, 5, 1, 27, 27, 11, "crate", r=2, bevel_top=1, bevel_bot=0)
    # Inset facades
    v.panel_cut(8, 25, 3, 24, 27, 9, "s", 2, "matte")
    v.panel_cut(8, 5, 3, 24, 7, 9, "n", 2, "matte")
    v.panel_cut(5, 8, 3, 7, 24, 9, "w", 2, "matte")
    v.panel_cut(25, 8, 3, 27, 24, 9, "e", 2, "matte")
    v.box(9, 25, 4, 23, 26, 8, "crate")
    # Two slim bands
    for z0, z1 in ((3, 5), (7, 9)):
        v.box(5, 5, z0, 27, 27, z1, "band", r=2)
    # Corner irons
    for x, y in ((5, 5), (25, 5), (5, 25), (25, 25)):
        v.box(x, y, 1, x + 2, y + 2, 11, "band")
    # Lid, handle, latch
    v.box(8, 8, 10, 24, 24, 12, "crate", r=1, bevel_top=1)
    v.fill(10, 10, 11, 22, 22, 12, "matte")
    v.box(13, 14, 11, 19, 18, 12, "band", r=1)
    v.fill(14, 15, 11, 18, 17, 12, None)
    v.box(21, 14, 10, 24, 18, 12, "plate")
    v.set(22, 16, 11, "glow")
    v.set(23, 16, 11, "glow")
    # South stencil: chevron + 07
    for i, z in enumerate((8, 7, 6, 5)):
        v.set(16, 26, z, "warn")
        if i:
            v.set(16 - i, 26, z, "warn")
            v.set(16 + i, 26, z, "warn")
    for x, z in (
        (10, 7), (10, 6), (10, 5), (11, 7), (11, 5), (12, 7), (12, 6), (12, 5),
        (19, 7), (19, 6), (19, 5), (20, 7), (20, 5), (21, 7), (21, 6), (21, 5),
    ):
        v.set(x, 26, z, "warn")
    for z in (4, 8):
        for y in (7, 16, 24):
            for x in (7, 16, 24):
                v.rivet(x, y, z, "band")
    for x, y, z in ((6, 25, 2), (6, 26, 2), (7, 26, 3), (25, 25, 2), (24, 26, 3)):
        v.set(x, y, z, "rust")
    return v


def _facade_stripe(v: Volume, x0: int, x1: int, y: int, z: int, a: str, b: str, step: int = 2) -> None:
    for x in range(x0, x1):
        v.set(x, y, z, a if ((x - x0) // 1) % step == 0 else b)


def make_wall_16() -> Volume:
    """Bulkhead with a readable top and a south (camera) facade."""
    v = Volume(16, 16, 20)
    # Slab in the north half; south face at y=7 is camera-front.
    v.box(0, 1, 0, 16, 8, 19, "plate", bevel_top=1)
    v.box(0, 1, 0, 16, 8, 2, "matte")
    # Hazard on the visible south lip
    _facade_stripe(v, 0, 16, 7, 2, "warn", "boot")
    _facade_stripe(v, 0, 16, 6, 2, "warn", "boot")
    # Recessed facade bays (carve the south 1-2 voxels)
    v.panel_cut(2, 6, 5, 7, 8, 15, "s", 1, "matte")
    v.panel_cut(9, 6, 5, 14, 8, 15, "s", 1, "matte")
    # Raised lip around the bays so the front catches light
    for x in list(range(2, 7)) + list(range(9, 14)):
        v.set(x, 7, 5, "band")
        v.set(x, 7, 14, "band")
    # Vertical conduit on the east bay, visible from above AND front
    v.cylinder(12.0, 5.5, 4, 17, 0.95, "band")
    v.set(12, 7, 8, "band")
    v.set(12, 7, 13, "band")
    # Rivets on the south lip and on the top cap
    for x in (1, 8, 14):
        for z in (4, 9, 13, 17):
            v.rivet(x, 7, z, "band")
            v.rivet(x, 2, z, "band")
    # Top cap + cable tray (readable from above)
    v.box(0, 1, 17, 16, 8, 20, "band", bevel_top=1)
    v.fill(1, 2, 18, 15, 7, 19, "plate")
    v.fill(2, 3, 19, 14, 6, 20, "matte")
    for x in (3, 8, 12):
        v.rivet(x, 4, 19, "band")
    v.set(8, 7, 16, "glow")
    v.set(7, 7, 16, "glow")
    v.set(2, 7, 3, "rust")
    v.set(14, 6, 4, "rust")
    return v


def make_wall_32() -> Volume:
    v = Volume(32, 16, 26)
    v.box(0, 2, 0, 32, 12, 24, "plate", bevel_top=1)
    v.box(0, 2, 0, 32, 12, 3, "matte")
    _facade_stripe(v, 0, 32, 11, 3, "warn", "boot")
    _facade_stripe(v, 0, 32, 10, 3, "warn", "boot")
    bays = ((2, 10), (12, 20), (22, 30))
    for x0, x1 in bays:
        v.panel_cut(x0, 10, 6, x1, 12, 20, "s", 2, "matte")
        v.box(x0 + 1, 10, 7, x1 - 1, 11, 19, "plate")
        for z in range(9, 19, 3):
            v.fill(x0 + 2, 11, z, x1 - 2, 12, z + 1, "matte")
        v.set(x0 + 1, 11, 6, "band")
        v.set(x1 - 2, 11, 6, "band")
        v.set(x0 + 1, 11, 19, "band")
        v.set(x1 - 2, 11, 19, "band")
    # Conduit along the top and down the east bay
    v.cylinder(26.0, 8.0, 5, 22, 1.35, "band")
    v.box(24, 6, 9, 28, 11, 11, "plate")
    v.box(24, 6, 17, 28, 11, 19, "plate")
    for x in (1, 11, 21, 30):
        for z in (5, 10, 15, 20):
            v.rivet(x, 11, z, "band")
            v.rivet(x, 3, z, "band")
    # Top cap / cable tray with seams
    v.box(0, 2, 22, 32, 12, 26, "band", bevel_top=1)
    v.fill(1, 3, 23, 31, 11, 25, "plate")
    v.fill(3, 4, 24, 29, 10, 26, "matte")
    for x in range(4, 29, 4):
        v.rivet(x, 6, 25, "band")
        v.fill(x, 4, 24, x + 1, 10, 25, "plate")  # tray ribs
    v.set(16, 11, 21, "glow")
    v.set(15, 11, 21, "glow")
    v.set(17, 11, 21, "glow")
    for p in ((1, 11, 4), (2, 11, 5), (30, 10, 5), (28, 11, 6)):
        v.set(*p, "rust")
    return v


def make_door_16() -> Volume:
    v = Volume(16, 16, 20)
    # Frame
    v.box(0, 1, 0, 16, 8, 20, "band", bevel_top=1)
    # Open the inside, then place a thinner slab toward the south
    v.fill(2, 2, 2, 14, 7, 18, None)
    v.box(2, 4, 2, 14, 7, 18, "plate")
    # Window cut all the way through at mid height (visible on front lip)
    v.fill(4, 4, 9, 12, 7, 16, None)
    v.fill(4, 6, 9, 12, 7, 16, "glass")
    v.fill(5, 6, 10, 11, 7, 15, "visor")
    v.fill(6, 6, 11, 10, 7, 14, "glow")
    # Handle + lock on the south lip
    v.box(10, 6, 6, 13, 8, 8, "band")
    v.set(11, 7, 7, "warn")
    # Threshold + lintel
    v.box(0, 1, 0, 16, 8, 2, "matte")
    v.box(1, 2, 1, 15, 8, 2, "plate")
    v.box(0, 1, 18, 16, 8, 20, "band", bevel_top=1)
    v.fill(6, 5, 18, 10, 7, 19, "glow")
    for z in (3, 8, 16):
        v.rivet(1, 7, z, "band")
        v.rivet(14, 7, z, "band")
    return v


def make_door_32() -> Volume:
    v = Volume(32, 16, 26)
    v.box(0, 1, 0, 32, 12, 26, "band", bevel_top=1)
    v.fill(3, 3, 3, 29, 11, 23, None)
    v.box(4, 6, 3, 28, 12, 23, "plate")
    # Two window openings through the slab
    v.fill(8, 6, 12, 15, 12, 19, None)
    v.fill(17, 6, 12, 24, 12, 19, None)
    v.fill(8, 10, 12, 15, 12, 19, "glass")
    v.fill(17, 10, 12, 24, 12, 19, "glass")
    v.fill(9, 11, 13, 14, 12, 18, "visor")
    v.fill(18, 11, 13, 23, 12, 18, "visor")
    v.set(11, 11, 15, "glow")
    v.set(20, 11, 15, "glow")
    # Muntin
    v.fill(15, 6, 12, 17, 12, 19, "band")
    v.fill(8, 10, 15, 24, 12, 16, "band")
    # Handle / keypad on south lip
    v.box(22, 10, 7, 27, 13, 12, "band")
    v.box(23, 11, 8, 26, 12, 11, "matte")
    v.set(25, 12, 9, "warn")
    v.set(24, 12, 9, "glow")
    v.box(0, 1, 0, 32, 12, 3, "matte")
    v.box(3, 2, 1, 29, 12, 3, "plate")
    v.box(0, 1, 23, 32, 12, 26, "band", bevel_top=1)
    v.fill(12, 8, 23, 20, 11, 25, "glow")
    for z in (4, 10, 20):
        v.rivet(1, 11, z, "band")
        v.rivet(30, 11, z, "band")
    v.set(2, 11, 3, "rust")
    v.set(29, 11, 4, "rust")
    return v


def _add_boot(v: Volume, cx: int, cy: int, z0: int, scale: int, toes_south: bool = True) -> None:
    rx, ry = (2, 3) if scale == 16 else (3, 5)
    v.box(cx - rx, cy - ry + 1, z0, cx + rx, cy + ry, z0 + (2 if scale == 16 else 3), "boot", r=1, bevel_bot=1)
    if toes_south:
        v.box(cx - rx + 1, cy + ry - 2, z0 + 1, cx + rx - 1, cy + ry, z0 + (2 if scale == 16 else 3), "boot")
    else:
        v.box(cx - rx + 1, cy - ry, z0 + 1, cx + rx - 1, cy - ry + 2, z0 + (2 if scale == 16 else 3), "boot")


def make_soldier_16() -> Volume:
    """Faces south (+Y, camera) at yaw 0 so the visor and rifle read."""
    v = Volume(16, 16, 24)
    _add_boot(v, 6, 8, 0, 16)
    _add_boot(v, 10, 8, 0, 16)
    v.cylinder(6.0, 8.0, 2, 8, 1.55, "armor")
    v.cylinder(10.0, 8.0, 2, 8, 1.55, "armor")
    v.box(5, 7, 5, 7, 10, 7, "plate")
    v.box(9, 7, 5, 11, 10, 7, "plate")
    v.box(5, 6, 8, 11, 11, 10, "plate", r=1)
    v.fill(7, 10, 8, 9, 11, 10, "band")
    v.set(8, 10, 9, "glow")
    v.box(4, 7, 8, 5, 10, 10, "matte")
    v.box(11, 7, 8, 12, 10, 10, "matte")
    # Torso, chest lamp on the south
    v.box(5, 6, 10, 11, 11, 16, "armor", r=1, bevel_top=1)
    v.panel_cut(6, 10, 11, 10, 11, 15, "s", 1, "matte")
    v.box(7, 10, 12, 9, 11, 14, "plate")
    v.set(8, 10, 13, "glow")
    # Backpack on the north
    v.box(6, 5, 11, 10, 7, 16, "matte", r=1)
    v.cylinder(7.0, 5.5, 12, 16, 0.8, "band")
    v.cylinder(9.0, 5.5, 12, 16, 0.8, "band")
    v.box(4, 6, 14, 6, 10, 17, "plate", r=1, bevel_top=1)
    v.box(10, 6, 14, 12, 10, 17, "plate", r=1, bevel_top=1)
    v.cylinder(4.5, 8.0, 10, 15, 1.15, "armor")
    v.cylinder(11.5, 8.0, 10, 15, 1.15, "armor")
    v.box(4, 7, 10, 6, 10, 11, "boot")
    v.box(10, 7, 10, 12, 10, 11, "boot")
    # Helmet + visor on the south
    v.ellipsoid(8.0, 8.0, 19.0, 3.3, 3.3, 3.6, "helm")
    v.cylinder(8.0, 8.0, 16, 19, 3.1, "helm")
    v.cylinder(8.0, 8.0, 16, 17, 2.0, "boot")
    v.fill(6, 9, 18, 10, 11, 21, "boot")
    v.fill(6, 10, 19, 10, 11, 20, "visor")
    v.fill(7, 10, 19, 9, 11, 20, "glow")
    v.set(5, 8, 19, "matte")
    v.set(10, 8, 19, "matte")
    # Rifle on the right, muzzle toward the camera (south)
    v.box(11, 7, 11, 13, 15, 13, "boot")
    v.box(11, 14, 11, 13, 16, 13, "band")
    v.set(12, 15, 12, "warn")
    v.box(11, 8, 12, 13, 10, 14, "plate")
    v.box(11, 6, 10, 13, 8, 13, "boot")
    return v


def make_soldier_32() -> Volume:
    """Faces south (+Y) at yaw 0."""
    v = Volume(32, 32, 40)
    for cx in (13, 19):
        v.box(cx - 3, 13, 0, cx + 3, 20, 3, "boot", r=1, bevel_bot=1)
        v.box(cx - 2, 18, 1, cx + 2, 21, 3, "boot", r=1)  # toe south
        v.fill(cx - 1, 19, 2, cx + 1, 20, 3, "band")
    v.cylinder(13.0, 16.5, 3, 13, 2.3, "armor", r1=2.0)
    v.cylinder(19.0, 16.5, 3, 13, 2.3, "armor", r1=2.0)
    # Clear leg gap: carve the centre column
    v.fill(15, 15, 3, 17, 18, 15, None)
    v.box(11, 15, 8, 15, 20, 12, "plate", r=1, bevel_top=1)
    v.box(17, 15, 8, 21, 20, 12, "plate", r=1, bevel_top=1)
    v.cylinder(13.0, 16.5, 11, 16, 2.5, "armor")
    v.cylinder(19.0, 16.5, 11, 16, 2.5, "armor")
    v.fill(15, 15, 11, 17, 18, 16, None)
    v.box(11, 13, 15, 21, 21, 18, "plate", r=1)
    v.box(12, 14, 16, 20, 20, 18, "armor")
    v.box(14, 19, 16, 18, 21, 18, "band")
    v.set(16, 20, 17, "glow")
    v.box(9, 15, 15, 12, 19, 18, "matte", r=1)
    v.box(20, 15, 15, 23, 19, 18, "matte", r=1)
    v.box(20, 18, 14, 23, 21, 18, "boot")
    # Cuirass, chest toward south
    v.box(11, 13, 17, 21, 21, 27, "armor", r=1, bevel_top=1)
    v.panel_cut(13, 19, 19, 19, 21, 25, "s", 1, "matte")
    v.box(14, 19, 20, 18, 21, 24, "plate")
    v.set(16, 20, 21, "glow")
    v.set(15, 20, 21, "glow")
    v.set(17, 20, 21, "glow")
    v.set(13, 20, 23, "band")
    v.set(19, 20, 23, "band")
    v.fill(13, 20, 22, 14, 21, 24, "matte")
    v.fill(18, 20, 22, 19, 21, 24, "matte")
    for x in range(13, 19):
        v.set(x, 20, 22, "matte")
    for z in range(19, 25):
        v.set(16, 19, z, "matte")
    v.cylinder(16.0, 16.5, 26, 28, 3.2, "boot")
    # Backpack on the north
    v.box(12, 9, 18, 20, 13, 27, "matte", r=1, bevel_top=1)
    v.cylinder(14.0, 10.5, 19, 27, 1.5, "band")
    v.cylinder(18.0, 10.5, 19, 27, 1.5, "band")
    v.box(15, 10, 26, 17, 12, 30, "boot")
    v.box(16, 10, 29, 17, 11, 35, "band")
    v.set(16, 10, 35, "glow")
    v.box(8, 13, 24, 12, 20, 28, "plate", r=1, bevel_top=1)
    v.box(20, 13, 24, 24, 20, 28, "plate", r=1, bevel_top=1)
    v.set(9, 19, 26, "warn")
    v.cylinder(9.0, 16.5, 17, 25, 2.0, "armor")
    v.cylinder(23.0, 16.5, 17, 25, 2.0, "armor")
    v.box(7, 14, 17, 11, 19, 20, "plate")
    v.box(21, 14, 17, 25, 19, 20, "plate")
    v.box(7, 14, 15, 11, 19, 18, "boot", r=1)
    v.box(21, 14, 15, 25, 19, 18, "boot", r=1)
    # Helmet, visor south
    v.ellipsoid(16.0, 16.5, 32.0, 5.2, 5.4, 5.6, "helm")
    v.cylinder(16.0, 16.5, 27, 32, 5.0, "helm")
    # Brow ridge and a thin visor slit in a dark frame.
    v.box(12, 18, 32, 20, 21, 34, "helm")
    v.fill(12, 19, 30, 20, 22, 34, "boot")  # frame
    v.fill(13, 20, 31, 19, 22, 33, "visor")
    v.fill(14, 21, 31, 18, 22, 32, "glow")
    v.box(10, 14, 30, 12, 18, 34, "matte")
    v.box(20, 14, 30, 22, 18, 34, "matte")
    v.set(10, 16, 32, "band")
    v.set(21, 16, 32, "band")
    v.box(13, 18, 34, 15, 20, 36, "band")
    v.set(14, 19, 35, "warn")
    # Rifle on the right, muzzle south
    v.box(22, 12, 17, 26, 18, 20, "boot")  # stock (northish)
    v.box(22, 16, 17, 26, 22, 21, "boot")  # receiver
    v.box(23, 21, 18, 25, 29, 20, "boot")  # barrel
    v.box(23, 28, 18, 25, 31, 20, "band")  # muzzle
    v.set(24, 30, 19, "warn")
    v.box(23, 19, 20, 25, 23, 23, "plate")  # optic
    v.set(24, 21, 22, "glass")
    v.box(23, 17, 15, 25, 21, 18, "matte")  # mag
    return v


def make_floor_16() -> Volume:
    v = Volume(16, 16, 3)
    v.fill(0, 0, 0, 16, 16, 1, "floor")
    v.fill(0, 0, 1, 16, 16, 3, "floor")
    # four plates
    for x0, y0 in ((0, 0), (8, 0), (0, 8), (8, 8)):
        v.box(x0 + 1, y0 + 1, 2, x0 + 8, y0 + 8, 3, "floor")
        # screw heads
        v.set(x0 + 2, y0 + 2, 2, "band")
        v.set(x0 + 6, y0 + 2, 2, "band")
        v.set(x0 + 2, y0 + 6, 2, "band")
        v.set(x0 + 6, y0 + 6, 2, "band")
    # grout
    v.fill(0, 7, 2, 16, 9, 3, "matte")
    v.fill(7, 0, 2, 9, 16, 3, "matte")
    v.set(3, 12, 2, "rust")
    v.set(13, 4, 2, "rust")
    return v


def write_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG")
    print(f"wrote {path} ({img.size[0]}x{img.size[1]})")


def _label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str) -> None:
    # Default bitmap font; Fusion Pixel may not be loaded in PIL.
    draw.text((xy[0] + 1, xy[1] + 1), text, fill=(5, 6, 8, 255))
    draw.text(xy, text, fill=(214, 220, 228, 255))


def build_contact(entries: list[tuple[str, Image.Image, dict]]) -> tuple[Image.Image, Image.Image]:
    """Build a 640x360 review sheet plus a 2x nearest copy."""
    bg = PALETTE["void"]
    sheet = Image.new("RGBA", (640, 360), bg + (255,))
    draw = ImageDraw.Draw(sheet)
    _label(draw, (8, 4), "Burnfold  A-01 quality target  Cold Signal")
    _label(draw, (8, 16), "16px game scale")
    # Place pre-composited stamps. entries already have name/yaw baked.
    # Layout planned by caller via a list of (x,y,image,caption)
    return sheet, sheet.resize((1280, 720), Image.Resampling.NEAREST)


def stamp(dest: Image.Image, src: Image.Image, x: int, y: int) -> None:
    dest.alpha_composite(src, (x, y))


def make_preview(sheets: dict[str, tuple[Image.Image, dict]]) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    BOX_PREVIEW.mkdir(parents=True, exist_ok=True)
    bg = PALETTE["void"] + (255,)

    def stack(name: str, yaw: float) -> Image.Image:
        img, meta = sheets[name]
        return composite_stack(img, meta["slice_w"], meta["slice_h"], meta["slices"], yaw)

    # --- 16px turnaround + props ---
    p16 = Image.new("RGBA", (640, 360), bg)
    d16 = ImageDraw.Draw(p16)
    _label(d16, (8, 4), "A-01  16px game scale  (640x360)")
    _label(d16, (8, 18), "wall / door / crate / soldier 0 90 180 270")
    x = 8
    for name, yaw, cap in (
        ("wall", 0, "wall"),
        ("door", 0, "door"),
        ("crate", 0, "crate 0"),
        ("crate", 90, "crate 90"),
        ("soldier", 0, "sol 0"),
        ("soldier", 90, "sol 90"),
        ("soldier", 180, "sol 180"),
        ("soldier", 270, "sol 270"),
    ):
        im = stack(name, yaw)
        stamp(p16, im, x, 40)
        _label(d16, (x, 40 + im.height + 2), cap)
        x += im.width + 6
    # diorama: a short corridor, wall on the far side, door, crate, soldier in front
    _label(d16, (8, 200), "diorama")
    floor, fmeta = sheets["floor"]
    fx0, fy0 = 36, 248
    for ix in range(6):
        for iy in range(3):
            fl = composite_stack(floor, 16, 16, fmeta["slices"], 0, shadow=False, pad=0)
            stamp(p16, fl, fx0 + ix * 16, fy0 + iy * 16)
    stamp(p16, stack("wall", 0), fx0 + 0, fy0 - 8)
    stamp(p16, stack("wall", 0), fx0 + 16, fy0 - 8)
    stamp(p16, stack("door", 0), fx0 + 48, fy0 - 8)
    stamp(p16, stack("wall", 0), fx0 + 80, fy0 - 8)
    stamp(p16, stack("crate", 0), fx0 + 14, fy0 + 20)
    stamp(p16, stack("soldier", 0), fx0 + 50, fy0 + 18)

    write_png(p16, PREVIEW / "q-16-640.png")
    write_png(p16.resize((1280, 720), Image.Resampling.NEAREST), PREVIEW / "q-16-1280.png")

    # --- 32px hero close-ups ---
    p32 = Image.new("RGBA", (640, 360), bg)
    d32 = ImageDraw.Draw(p32)
    _label(d32, (8, 4), "A-01  32px hero close-up  (640x360, style sheet)")
    _label(d32, (8, 18), "crate 0/90    soldier 0/45/90/180    wall / door")
    x = 4
    y = 34
    for name, yaw, cap in (
        ("crate_hero", 0, "crate 0"),
        ("crate_hero", 90, "crate 90"),
        ("soldier_hero", 0, "sol 0"),
        ("soldier_hero", 45, "sol 45"),
        ("soldier_hero", 90, "sol 90"),
        ("soldier_hero", 180, "sol 180"),
    ):
        im = stack(name, yaw)
        # hero stacks can be tall; clamp placement
        stamp(p32, im, x, y)
        _label(d32, (x, min(344, y + im.height + 1)), cap)
        x += im.width + 4
    # wall/door along the bottom if space, else right
    wx = 4
    stamp(p32, stack("wall_hero", 0), wx, 230)
    stamp(p32, stack("door_hero", 0), wx + 120, 230)
    _label(d32, (wx, 214), "wall hero / door hero")

    write_png(p32, PREVIEW / "q-32-640.png")
    write_png(p32.resize((1280, 720), Image.Resampling.NEAREST), PREVIEW / "q-32-1280.png")

    def on_pad(im: Image.Image) -> Image.Image:
        pad = Image.new("RGBA", (im.width, im.height), PALETTE["void"] + (255,))
        # mid-dark floor plate so the soft shadow reads
        plate = Image.new("RGBA", (im.width, im.height), (0, 0, 0, 0))
        pd = ImageDraw.Draw(plate)
        pw, ph = int(im.width * 0.72), int(im.height * 0.22)
        x0 = (im.width - pw) // 2
        y0 = im.height - ph - 6
        pd.ellipse((x0, y0, x0 + pw, y0 + ph), fill=PALETTE["floor"] + (255,))
        pad.alpha_composite(plate)
        pad.alpha_composite(im)
        return pad

    # Isolated hero soldier and crate at 2x for critique
    for name, yaw, fname in (
        ("soldier_hero", 0, "hero-soldier-0"),
        ("soldier_hero", 90, "hero-soldier-90"),
        ("crate_hero", 0, "hero-crate-0"),
        ("crate_hero", 90, "hero-crate-90"),
        ("wall_hero", 0, "hero-wall-0"),
        ("door_hero", 0, "hero-door-0"),
        ("soldier", 0, "sol16-0"),
        ("crate", 0, "crate16-0"),
    ):
        im = on_pad(stack(name, yaw))
        write_png(im, PREVIEW / f"{fname}.png")
        write_png(im.resize((im.width * 4, im.height * 4), Image.Resampling.NEAREST), PREVIEW / f"{fname}-4x.png")

    for p in PREVIEW.glob("*.png"):
        dest = BOX_PREVIEW / p.name
        dest.write_bytes(p.read_bytes())


def merge_manifest(new_sheets: list[dict]) -> None:
    path = OUT / "manifest.json"
    data = {"sheets": {}}
    if path.exists():
        data = json.loads(path.read_text())
    sheets = data.setdefault("sheets", {})
    for meta in new_sheets:
        sheets[meta["id"]] = meta
    path.write_text(json.dumps(data, indent=2) + "\n")
    print(f"updated {path} ({len(sheets)} sheets)")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    models = {
        "floor": make_floor_16,
        "crate": make_crate_16,
        "wall": make_wall_16,
        "door": make_door_16,
        "soldier": make_soldier_16,
        "crate_hero": make_crate_32,
        "wall_hero": make_wall_32,
        "door_hero": make_door_32,
        "soldier_hero": make_soldier_32,
    }
    packed: dict[str, tuple[Image.Image, dict]] = {}
    metas: list[dict] = []
    for name, fn in models.items():
        vol = fn()
        img, meta = slice_sheet(vol, name)
        write_png(img, OUT / f"{name}.png")
        packed[name] = (img, meta)
        metas.append(meta)
    merge_manifest(metas)
    make_preview(packed)
    print("done")


if __name__ == "__main__":
    main()
