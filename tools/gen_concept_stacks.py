#!/usr/bin/env python3
"""Build Art-01 quality stacks from AI concept paintings.

Reads art/source_ai/*.jpg (pre-generated, not runtime), reconstructs a
voxel soldier from front / 3/4 / back / top silhouettes, and sculpts a
crate and door to match the prop sheet. Writes art/stack/*_c.png sheets
and preview contact images.

Usage: python3 tools/gen_concept_stacks.py
"""
from __future__ import annotations

import json
import math
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art/source_ai"
OUT = ROOT / "art/stack"
PREVIEW = Path("/tmp/quality2-preview")
BOX = Path("/workspace/art-dir/quality2")

# Cold Signal + concept-derived off-white / leather / beige (expanded).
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
    # expansion from the concept paintings
    "ivory": (208, 200, 188),
    "ivory_lo": (168, 160, 148),
    "ivory_dk": (120, 114, 104),
    "gun": (72, 76, 84),
    "gun_lo": (44, 46, 52),
    "gun_hi": (110, 114, 122),
    "leather": (92, 66, 44),
    "leather_lo": (58, 40, 28),
    "leather_hi": (126, 94, 62),
    "beige": (196, 188, 174),
    "stripe": (210, 168, 52),
}

PAL_LIST = list(PALETTE.values())
PAL_NAMES = list(PALETTE.keys())

# Light: south-east-up so the camera-facing side is lit.
_LX, _LY, _LZ = 0.36, 0.48, 0.80
_LL = math.sqrt(_LX * _LX + _LY * _LY + _LZ * _LZ)
LIGHT = (_LX / _LL, _LY / _LL, _LZ / _LL)

SQUASH = 0.5  # preview / recommended in-engine squash (ryu demo uses ~0.45)


def _lerp(a: int, b: int, t: float) -> int:
    return max(0, min(255, int(a + (b - a) * t + 0.5)))


def _mix(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (_lerp(a[0], b[0], t), _lerp(a[1], b[1], t), _lerp(a[2], b[2], t))


def _luma(c: tuple[int, int, int]) -> float:
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def quantize(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    best, bd = PAL_LIST[0], 1e9
    for p in PAL_LIST:
        d = (p[0] - rgb[0]) ** 2 + (p[1] - rgb[1]) ** 2 + (p[2] - rgb[2]) ** 2
        if d < bd:
            best, bd = p, d
    return best


def nearest_name(rgb: tuple[int, int, int]) -> str:
    best, bd = "ink", 1e9
    for n, p in PALETTE.items():
        d = (p[0] - rgb[0]) ** 2 + (p[1] - rgb[1]) ** 2 + (p[2] - rgb[2]) ** 2
        if d < bd:
            best, bd = n, d
    return best


# ---------------------------------------------------------------------------
# Volume
# ---------------------------------------------------------------------------


class Volume:
    def __init__(self, w: int, h: int, d: int) -> None:
        self.w, self.h, self.d = w, h, d
        # stored colour or None (empty). Colours are quantized RGB tuples.
        self.v: list[tuple[int, int, int] | None] = [None] * (w * h * d)

    def _i(self, x: int, y: int, z: int) -> int:
        return (z * self.h + y) * self.w + x

    def inb(self, x: int, y: int, z: int) -> bool:
        return 0 <= x < self.w and 0 <= y < self.h and 0 <= z < self.d

    def get(self, x: int, y: int, z: int) -> tuple[int, int, int] | None:
        if not self.inb(x, y, z):
            return None
        return self.v[self._i(x, y, z)]

    def set(self, x: int, y: int, z: int, rgb: tuple[int, int, int] | None) -> None:
        if self.inb(x, y, z):
            self.v[self._i(x, y, z)] = None if rgb is None else quantize(rgb)

    def set_raw(self, x: int, y: int, z: int, rgb: tuple[int, int, int] | None) -> None:
        if self.inb(x, y, z):
            self.v[self._i(x, y, z)] = rgb

    def fill(self, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, rgb: tuple[int, int, int] | None) -> None:
        for z in range(z0, z1):
            for y in range(y0, y1):
                for x in range(x0, x1):
                    self.set(x, y, z, rgb)

    def box(
        self,
        x0: int, y0: int, z0: int, x1: int, y1: int, z1: int,
        rgb: tuple[int, int, int],
        r: int = 0, bevel_top: int = 0,
    ) -> None:
        for z in range(z0, z1):
            sh = (z - (z1 - bevel_top) + 1) if bevel_top and z >= z1 - bevel_top else 0
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if sh and (x < x0 + sh or x >= x1 - sh or y < y0 + sh or y >= y1 - sh):
                        continue
                    if r > 0:
                        dx, dy = min(x - x0, x1 - 1 - x), min(y - y0, y1 - 1 - y)
                        if dx < r and dy < r and (r - dx - 0.5) ** 2 + (r - dy - 0.5) ** 2 > r * r:
                            continue
                    self.set(x, y, z, rgb)


# ---------------------------------------------------------------------------
# Concept extraction
# ---------------------------------------------------------------------------


def _flood_mask(im: Image.Image, dist: int = 24) -> Image.Image:
    w, h = im.size
    px = im.load()
    samples = []
    for x, y in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (0, h // 2)):
        samples.append(px[x, y][:3])
    rs, gs, bs = zip(*samples)
    bg = (sorted(rs)[len(rs) // 2], sorted(gs)[len(gs) // 2], sorted(bs)[len(bs) // 2])
    d2 = dist * dist

    def close(c: tuple[int, int, int]) -> bool:
        return (c[0] - bg[0]) ** 2 + (c[1] - bg[1]) ** 2 + (c[2] - bg[2]) ** 2 <= d2

    is_bg = [[False] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            if close(px[x, y][:3]):
                is_bg[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if not is_bg[y][x] and close(px[x, y][:3]):
                is_bg[y][x] = True
                q.append((x, y))
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and not is_bg[ny][nx] and close(px[nx, ny][:3]):
                is_bg[ny][nx] = True
                q.append((nx, ny))
    mask = Image.new("L", (w, h), 0)
    m = mask.load()
    for y in range(h):
        for x in range(w):
            if not is_bg[y][x]:
                m[x, y] = 255
    return mask.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))


def _components(mask: Image.Image, min_area: int) -> list[tuple[int, int, int, int]]:
    w, h = mask.size
    m = mask.load()
    seen = [[False] * w for _ in range(h)]
    boxes: list[tuple[int, int, int, int, int]] = []
    for y in range(h):
        for x in range(w):
            if m[x, y] == 0 or seen[y][x]:
                continue
            stack = [(x, y)]
            seen[y][x] = True
            xs, ys = [x], [y]
            while stack:
                cx, cy = stack.pop()
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and m[nx, ny]:
                        seen[ny][nx] = True
                        stack.append((nx, ny))
                        xs.append(nx)
                        ys.append(ny)
            x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), max(ys) + 1
            if (x1 - x0) * (y1 - y0) >= min_area:
                boxes.append((x0, y0, x1, y1, len(xs)))
    boxes.sort(key=lambda b: (b[0], b[1]))
    return [(a, b, c, d) for a, b, c, d, _ in boxes]


def extract_rgba(path: Path, min_area: int) -> list[Image.Image]:
    im = Image.open(path).convert("RGB")
    mask = _flood_mask(im)
    out: list[Image.Image] = []
    for x0, y0, x1, y1 in _components(mask, min_area):
        crop = im.crop((x0, y0, x1, y1)).convert("RGBA")
        m = mask.crop((x0, y0, x1, y1))
        px, mp = crop.load(), m.load()
        assert px is not None and mp is not None
        for y in range(crop.size[1]):
            for x in range(crop.size[0]):
                if mp[x, y] == 0:
                    px[x, y] = (0, 0, 0, 0)
        out.append(crop)
    return out


def solid_mask(im: Image.Image) -> Image.Image:
    """Opaque core (luma > 36) dilated 1px so the painted outline stays."""
    w, h = im.size
    px = im.load()
    assert px is not None
    core = Image.new("L", (w, h), 0)
    c = core.load()
    assert c is not None
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a > 80 and (0.299 * r + 0.587 * g + 0.114 * b) > 36:
                c[x, y] = 255
    return core.filter(ImageFilter.MaxFilter(3))


def tight(im: Image.Image) -> Image.Image:
    m = solid_mask(im)
    bbox = m.getbbox()
    if not bbox:
        return im
    # keep a 1px pad
    x0, y0, x1, y1 = bbox
    x0, y0 = max(0, x0 - 1), max(0, y0 - 1)
    x1, y1 = min(im.size[0], x1 + 1), min(im.size[1], y1 + 1)
    return im.crop((x0, y0, x1, y1))


def resize_view(im: Image.Image, w: int, h: int, align: str = "feet") -> Image.Image:
    """Area-average to the grid, then keep alpha crisp."""
    src = tight(im)
    sw, sh = src.size
    scale = min(w / sw, h / sh)
    nw, nh = max(1, int(sw * scale + 0.5)), max(1, int(sh * scale + 0.5))
    mid = src.resize((nw, nh), Image.Resampling.BOX)
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ox = (w - nw) // 2
    oy = (h - nh) // 2 if align == "center" else (h - nh)
    canvas.paste(mid, (ox, oy))
    # harden alpha
    px = canvas.load()
    assert px is not None
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a >= 90 else 0)
    return canvas


# ---------------------------------------------------------------------------
# Soldier visual hull
# ---------------------------------------------------------------------------


def make_soldier(front: Image.Image, side: Image.Image, back: Image.Image, top: Image.Image) -> tuple[Volume, dict]:
    W, D, H = 24, 18, 32
    fr = resize_view(front, W, H, align="feet")
    sd = resize_view(side, D, H, align="feet")
    bk = resize_view(back, W, H, align="feet")
    tp = resize_view(top, W, D, align="center")

    def sil(im: Image.Image) -> list[list[bool]]:
        px = im.load()
        assert px is not None
        ww, hh = im.size
        return [[px[x, y][3] > 0 for x in range(ww)] for y in range(hh)]

    fs, ss, bs, ts = sil(fr), sil(sd), sil(bk), sil(tp)
    frp, sdp, bkp, tpp = fr.load(), sd.load(), bk.load(), tp.load()
    assert frp and sdp and bkp and tpp

    # Per-column height from the front and side views, but the XY shape
    # always follows the top view (what the in-game camera actually sees).
    def front_col(x: int) -> tuple[int, int] | None:
        zs = [H - 1 - zr for zr in range(H) if fs[zr][x]]
        return (min(zs), max(zs)) if zs else None

    def side_col(y: int) -> tuple[int, int] | None:
        zs = [H - 1 - zr for zr in range(H) if ss[zr][y]]
        return (min(zs), max(zs)) if zs else None

    vol = Volume(W, D, H)
    # precompute, for each z, which (x,y) are south/north/east/west edges of the top silhouette
    for z in range(H):
        zr = H - 1 - z
        for y in range(D):
            for x in range(W):
                if not ts[y][x]:
                    continue
                fc, sc = front_col(x), side_col(y)
                if fc and sc:
                    lo, hi = max(fc[0], sc[0]), min(fc[1], sc[1])
                    if lo > hi:
                        lo, hi = min(fc[0], sc[0]), max(fc[1], sc[1])
                elif fc:
                    lo, hi = fc
                elif sc:
                    lo, hi = sc
                else:
                    # Thin protrusions (the rifle) that the ortho views didn't line up:
                    lo, hi = 10, 20
                if not (lo <= z <= hi):
                    continue
                # Colour: top view wins on the crown of each column; facades use ortho views.
                south = (y + 1 >= D or not ts[y + 1][x])
                north = (y == 0 or not ts[y - 1][x])
                east = (x + 1 >= W or not ts[y][x + 1])
                west = (x == 0 or not ts[y][x - 1])
                # highest solid in this column?
                crown = z >= (fc[1] if fc else z) - 1
                if crown:
                    rgb = tpp[x, y][:3]
                elif south and fs[zr][x]:
                    rgb = frp[x, zr][:3]
                elif north and bs[zr][x]:
                    rgb = bkp[x, zr][:3]
                elif (east or west) and ss[zr][y]:
                    rgb = sdp[y, zr][:3]
                else:
                    rgb = tpp[x, y][:3]
                vol.set(x, y, z, rgb)

    # Cleanup: drop tiny islands, fill 1-voxel holes inside the body.
    _cleanup(vol)
    return vol, {"id": "soldier_c", "slice_w": W, "slice_h": D, "slices": H}


def _cleanup(vol: Volume) -> None:
    # Remove voxels with fewer than 2 orthogonal neighbours (dust).
    dust: list[tuple[int, int, int]] = []
    for z in range(vol.d):
        for y in range(vol.h):
            for x in range(vol.w):
                if vol.get(x, y, z) is None:
                    continue
                n = sum(
                    vol.get(x + dx, y + dy, z + dz) is not None
                    for dx, dy, dz in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))
                )
                if n <= 1:
                    dust.append((x, y, z))
    for x, y, z in dust:
        vol.set_raw(x, y, z, None)
    # Fill colour holes (empty with 4+ neighbours) using neighbour average.
    fill: list[tuple[int, int, int, tuple[int, int, int]]] = []
    for z in range(vol.d):
        for y in range(vol.h):
            for x in range(vol.w):
                if vol.get(x, y, z) is not None:
                    continue
                neigh = [
                    vol.get(x + dx, y + dy, z + dz)
                    for dx, dy, dz in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))
                ]
                cols = [c for c in neigh if c is not None]
                if len(cols) >= 4:
                    rgb = (
                        int(sum(c[0] for c in cols) / len(cols)),
                        int(sum(c[1] for c in cols) / len(cols)),
                        int(sum(c[2] for c in cols) / len(cols)),
                    )
                    fill.append((x, y, z, rgb))
    for x, y, z, rgb in fill:
        vol.set(x, y, z, rgb)


# ---------------------------------------------------------------------------
# Crate + door (sculpted to the concept, colours sampled from it)
# ---------------------------------------------------------------------------

# 3x5 caps for stencils
_FONT_3x5: dict[str, list[str]] = {
    "A": ["010", "101", "111", "101", "101"],
    "C": ["011", "100", "100", "100", "011"],
    "E": ["111", "100", "110", "100", "111"],
    "R": ["110", "101", "110", "101", "101"],
    "S": ["011", "100", "010", "001", "110"],
    "-": ["000", "000", "111", "000", "000"],
    "0": ["010", "101", "101", "101", "010"],
    "2": ["111", "001", "010", "100", "111"],
    "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
}


def _stamp(vol: Volume, x0: int, y: int, z0: int, text: str, rgb: tuple[int, int, int], face: str = "s") -> None:
    x = x0
    for ch in text:
        glyph = _FONT_3x5.get(ch)
        if not glyph:
            x += 4
            continue
        for row, line in enumerate(glyph):
            for col, bit in enumerate(line):
                if bit == "1":
                    if face == "s":
                        vol.set(x + col, y, z0 + (4 - row), rgb)
                    elif face == "n":
                        vol.set(x + col, y, z0 + (4 - row), rgb)
                    elif face == "top":
                        vol.set(x + col, y + (4 - row), z0, rgb)
        x += 4


def _sample_colors(im: Image.Image) -> dict[str, tuple[int, int, int]]:
    """Pick representative colours from a prop crop."""
    px = im.load()
    assert px is not None
    w, h = im.size
    bucks: dict[str, list[tuple[int, int, int]]] = {"lid": [], "side": [], "yellow": [], "amber": [], "cyan": [], "dark": []}
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 80:
                continue
            mx, mn = max(r, g, b), min(r, g, b)
            sat = mx - mn
            luma = _luma((r, g, b))
            if sat > 60 and r > 160 and g > 100 and b < 100:
                bucks["yellow"].append((r, g, b))
            elif sat > 50 and r > 160 and g > 90 and b < 80:
                bucks["amber"].append((r, g, b))
            elif sat > 40 and b > r + 20 and b > 140:
                bucks["cyan"].append((r, g, b))
            elif luma < 40:
                bucks["dark"].append((r, g, b))
            elif luma > 160 and sat < 40:
                bucks["lid"].append((r, g, b))
            elif 50 < luma < 150 and sat < 40:
                bucks["side"].append((r, g, b))

    def med(items: list[tuple[int, int, int]], fallback: tuple[int, int, int]) -> tuple[int, int, int]:
        if not items:
            return fallback
        items = sorted(items, key=_luma)
        return items[len(items) // 2]

    return {
        "lid": med(bucks["lid"], PALETTE["beige"]),
        "side": med(bucks["side"], PALETTE["steel"]),
        "yellow": med(bucks["yellow"], PALETTE["stripe"]),
        "amber": med(bucks["amber"], PALETTE["amber"]),
        "cyan": med(bucks["cyan"], PALETTE["teal"]),
        "dark": med(bucks["dark"], PALETTE["ink"]),
    }


def make_crate(concept: Image.Image) -> Volume:
    cols = _sample_colors(concept)
    lid, side, yel, amb, dark = cols["lid"], cols["side"], cols["yellow"], cols["amber"], cols["dark"]
    W, D, H = 32, 24, 16
    v = Volume(W, D, H)
    # Rubber / dark feet under the four corner posts
    for x, y in ((1, 1), (W - 3, 1), (1, D - 3), (W - 3, D - 3)):
        v.fill(x, y, 0, x + 2, y + 2, 1, dark)
    # Body
    v.box(1, 1, 1, W - 1, D - 1, H - 1, side, r=0, bevel_top=0)
    # Recessed side panels
    v.fill(4, D - 2, 2, W - 4, D - 1, H - 3, _mix(side, dark, 0.25))
    v.fill(4, 1, 2, W - 4, 2, H - 3, _mix(side, dark, 0.35))
    v.fill(1, 4, 2, 2, D - 4, H - 3, _mix(side, dark, 0.30))
    v.fill(W - 2, 4, 2, W - 1, D - 4, H - 3, _mix(side, dark, 0.20))
    # Corner posts
    post = PALETTE['metal']
    for x, y in ((1, 1), (W - 4, 1), (1, D - 4), (W - 4, D - 4)):
        v.box(x, y, 1, x + 3, y + 3, H, post)
        v.set(x + 1, y + 1, H - 2, amb)
        v.set(x + 1, y + 1, H - 1, amb)
    # Hazard stripes on the south and east faces, wrapping the posts
    def stripe_face(x0: int, x1: int, y: int, z0: int, z1: int) -> None:
        for z in range(z0, z1):
            for x in range(x0, x1):
                on = ((x + z) % 4) < 2
                v.set(x, y, z, yel if on else dark)

    # posts + mid panel edges on south
    stripe_face(1, 4, D - 2, 2, H - 3)
    stripe_face(W - 4, W - 1, D - 2, 2, H - 3)
    stripe_face(1, 4, D - 3, 2, H - 3)
    stripe_face(W - 4, W - 1, D - 3, 2, H - 3)
    # east face
    for z in range(2, H - 3):
        for y in range(1, 4):
            on = ((y + z) % 4) < 2
            v.set(W - 2, y, z, yel if on else dark)
            v.set(W - 3, y, z, yel if on else dark)
        for y in range(D - 4, D - 1):
            on = ((y + z) % 4) < 2
            v.set(W - 2, y, z, yel if on else dark)
            v.set(W - 3, y, z, yel if on else dark)
    # Lid sits a step below the corner posts so the posts read from above.
    v.box(3, 3, H - 3, W - 3, D - 3, H - 1, lid)
    v.fill(5, 5, H - 2, W - 5, D - 5, H - 1, _mix(lid, dark, 0.10))
    # lid seams
    v.fill(3, D // 2, H - 2, W - 3, D // 2 + 1, H - 1, _mix(lid, dark, 0.18))
    v.fill(W // 2, 3, H - 2, W // 2 + 1, D - 3, H - 1, _mix(lid, dark, 0.18))
    for x, y in ((6, 6), (W - 7, 6), (6, D - 7), (W - 7, D - 7), (W // 2, 6), (W // 2, D - 7), (6, D // 2), (W - 7, D // 2)):
        v.set(x, y, H - 2, post)
    # Latch on the south bottom
    v.fill(W // 2 - 3, D - 3, 1, W // 2 + 3, D, 3, post)
    v.fill(W // 2 - 2, D - 2, 1, W // 2 + 2, D - 1, 2, dark)
    # Stencil CR-8942 on south and east
    ink = _mix(dark, side, 0.3)
    _stamp(v, 8, D - 2, 6, "CR-8942", ink, "s")
    # east stencil: use z/y — stamp only supports s/n/top; paint manually
    # skip east text if cramped; south is the readable face
    # Wear
    v.set(5, D - 2, 2, PALETTE["rust"])
    v.set(W - 6, D - 3, 3, PALETTE["rust"])
    return v


def make_door(concept: Image.Image) -> Volume:
    cols = _sample_colors(concept)
    lid, side, amb, cyan, dark = cols["lid"], cols["side"], cols["amber"], cols["cyan"], cols["dark"]
    frame = _mix(lid, side, 0.25)
    W, D, H = 48, 16, 28
    v = Volume(W, D, H)
    # Main slab, sitting toward the north so the south face is the facade
    v.box(0, 2, 0, W, 14, H - 1, side, bevel_top=1)
    # Corner posts
    for x in (0, W - 5):
        v.box(x, 1, 0, x + 5, 15, H, frame, bevel_top=1)
        v.set(x + 2, 14, 3, amb)
        v.set(x + 2, 14, H - 4, amb)
        v.set(x + 2, 13, 3, amb)
        v.set(x + 2, 13, H - 4, amb)
    # Recessed mid body
    v.fill(6, 12, 3, W - 6, 14, H - 3, _mix(side, dark, 0.2))
    # Door frame (octagonal-ish)
    fx0, fx1 = 14, 34
    v.box(fx0, 4, 2, fx1, 15, H - 3, frame)
    v.fill(fx0 + 2, 6, 3, fx1 - 2, 14, H - 5, None)  # opening
    # Sliding leaves
    mid = (fx0 + fx1) // 2
    v.fill(fx0 + 2, 8, 3, mid, 14, H - 5, _mix(side, dark, 0.15))
    v.fill(mid, 8, 3, fx1 - 2, 14, H - 5, _mix(side, dark, 0.10))
    # inner door details (panels)
    v.fill(fx0 + 4, 13, 8, mid - 1, 14, H - 8, _mix(side, dark, 0.35))
    v.fill(mid + 1, 13, 8, fx1 - 4, 14, H - 8, _mix(side, dark, 0.30))
    # Handle block
    v.box(mid - 2, 12, 10, mid + 2, 15, 16, frame)
    # Cyan lamps: vertical on the door frame, bar above
    for z in range(8, H - 8):
        v.set(fx0 + 1, 14, z, cyan)
        v.set(fx1 - 2, 14, z, cyan)
        v.set(fx0 + 1, 13, z, cyan)
        v.set(fx1 - 2, 13, z, cyan)
    v.fill(mid - 4, 13, H - 5, mid + 4, 15, H - 3, cyan)
    # Amber ticks on the right lintel
    v.fill(fx1 + 2, 13, H - 8, fx1 + 6, 14, H - 6, amb)
    # SEC-77A on the upper left panel (south lip)
    _stamp(v, 6, 13, H - 9, "SEC-77A", _mix(dark, side, 0.2), "s")
    # Top cap around the door, opening stays visible from above.
    v.box(0, 2, H - 2, W, 14, H, frame, bevel_top=1)
    # Cut the doorway out of the cap so the leaves sit lower.
    v.fill(fx0 + 2, 6, H - 3, fx1 - 2, 14, H, None)
    # door-leaf tops, one step below the cap
    v.fill(fx0 + 2, 8, H - 4, mid, 14, H - 3, _mix(side, dark, 0.15))
    v.fill(mid, 8, H - 4, fx1 - 2, 14, H - 3, _mix(side, dark, 0.10))
    # Base
    v.fill(0, 2, 0, W, 15, 2, _mix(side, dark, 0.3))
    v.set(2, 14, 2, PALETTE["rust"])
    v.set(W - 3, 13, 3, PALETTE["rust"])
    return v


def make_wall() -> Volume:
    """One-cell bulkhead companion to the door, same language."""
    W, D, H = 32, 16, 28
    side, frame, dark = PALETTE["steel"], PALETTE["ivory_lo"], PALETTE["ink"]
    v = Volume(W, D, H)
    v.box(0, 2, 0, W, 14, H - 1, side, bevel_top=1)
    v.box(0, 1, 0, 4, 15, H, frame, bevel_top=1)
    v.box(W - 4, 1, 0, W, 15, H, frame, bevel_top=1)
    v.fill(5, 12, 4, W - 5, 14, H - 4, _mix(side, dark, 0.25))
    # two recessed panel bays
    v.fill(6, 13, 6, 14, 14, H - 6, _mix(side, dark, 0.4))
    v.fill(18, 13, 6, 26, 14, H - 6, _mix(side, dark, 0.4))
    v.set(2, 14, 4, PALETTE["amber"])
    v.set(2, 14, H - 5, PALETTE["amber"])
    v.set(W - 3, 14, 4, PALETTE["amber"])
    v.set(W - 3, 14, H - 5, PALETTE["amber"])
    v.box(0, 2, H - 2, W, 14, H, frame, bevel_top=1)
    # panel recesses visible from above
    v.fill(6, 5, H - 2, 14, 13, H, _mix(side, PALETTE["ink"], 0.35))
    v.fill(18, 5, H - 2, 26, 13, H, _mix(side, PALETTE["ink"], 0.35))
    v.fill(0, 2, 0, W, 15, 2, _mix(side, PALETTE["ink"], 0.3))
    return v


def make_floor() -> Volume:
    # Dark, low-contrast hard-SF deck. No bright ivory checker — units and props must pop.
    v = Volume(32, 32, 3)
    base = PALETTE["floor"]
    hi = PALETTE["floor_hi"]
    lo = PALETTE["floor_lo"]
    seam = PALETTE["panel"]
    rivet = PALETTE["wall_lo"]
    v.fill(0, 0, 0, 32, 32, 2, lo)
    v.fill(0, 0, 2, 32, 32, 3, base)
    # Subtle 16x16 plate seams, almost the same value as the plate.
    v.fill(0, 15, 2, 32, 17, 3, seam)
    v.fill(15, 0, 2, 17, 32, 3, seam)
    # A slightly worn plate, still within the dark range.
    v.fill(16, 16, 2, 32, 32, 3, hi)
    v.fill(16, 15, 2, 32, 17, 3, seam)
    v.fill(15, 16, 2, 17, 32, 3, seam)
    for x, y in ((2, 2), (13, 2), (2, 13), (13, 13), (18, 18), (29, 18), (18, 29), (29, 29)):
        v.set(x, y, 2, rivet)
    v.set(10, 22, 2, PALETTE["cover"])
    v.set(25, 8, 2, PALETTE["cover"])
    return v


# ---------------------------------------------------------------------------
# Slice + composite
# ---------------------------------------------------------------------------


def _light_term(vol: Volume, x: int, y: int, z: int) -> float:
    occ = 0
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == dy == dz == 0:
                    continue
                if vol.get(x + dx, y + dy, z + dz) is not None:
                    occ += 1
    ao = 1.0 - (occ / 26.0) * 0.36
    side_l = 0.0
    top_open = vol.get(x, y, z + 1) is None
    edge = any(vol.get(x + dx, y + dy, z) is None for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)))
    for n in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1)):
        if vol.get(x + n[0], y + n[1], z + n[2]) is None:
            ndot = n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2]
            if n[2] == 0:
                side_l = max(side_l, max(0.0, ndot))
    top_l = LIGHT[2] if top_open else 0.0
    if edge and top_open:
        direct = 0.55 * top_l + 0.50 * side_l
    elif edge:
        direct = 0.25 + 0.85 * side_l
    else:
        direct = 0.72 * top_l + 0.18
    height = z / max(1, vol.d - 1)
    return max(0.0, min(1.0, (0.22 + direct * 0.78 + (height - 0.4) * 0.08) * ao))


def slice_sheet(vol: Volume, name: str) -> tuple[Image.Image, dict]:
    w, h, d = vol.w, vol.h, vol.d
    sheet = Image.new("RGBA", (w * d, h), (0, 0, 0, 0))
    pix = sheet.load()
    assert pix is not None
    for z in range(d):
        ox = z * w
        for y in range(h):
            for x in range(w):
                rgb = vol.get(x, y, z)
                if rgb is None:
                    continue
                term = _light_term(vol, x, y, z)
                # Concepts are already lit; only apply mild AO / a slight key.
                mul = 0.82 + 0.28 * term
                shaded = (
                    max(0, min(255, int(rgb[0] * mul))),
                    max(0, min(255, int(rgb[1] * mul))),
                    max(0, min(255, int(rgb[2] * mul))),
                )
                # keep visor / amber / ivory close to the source
                if _luma(rgb) > 140 or rgb[2] > rgb[0] + 25 or (rgb[0] > 170 and rgb[1] > 110 and rgb[2] < 110):
                    shaded = _mix(shaded, rgb, 0.75)
                shaded = quantize(shaded)
                open_n = sum(
                    1 for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)) if vol.get(x + dx, y + dy, z) is None
                )
                if open_n >= 2 and _luma(rgb) < 180:
                    shaded = _mix(shaded, PALETTE["ink"], 0.28)
                elif open_n == 1 and _luma(rgb) < 180:
                    shaded = _mix(shaded, PALETTE["ink"], 0.10)
                pix[ox + x, y] = (shaded[0], shaded[1], shaded[2], 255)
    meta = {
        "id": name,
        "path": f"{name}.png",
        "slice_w": w,
        "slice_h": h,
        "slices": d,
        "layout": "horizontal",
        "quality": True,
        "source": "art/source_ai",
    }
    return sheet, meta


def composite_stack(
    sheet: Image.Image, w: int, h: int, d: int, yaw_deg: float,
    gap: float = 1.0, squash: float = SQUASH, shadow: bool = True, pad: int = 8,
) -> Image.Image:
    step = max(0.25, gap * squash)
    canvas_h = h + int(step * (d - 1) + 0.5) + pad * 2
    canvas_w = w + pad * 2
    out = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    cx, cy = pad + w / 2, pad + h / 2 + step * (d - 1)
    if shadow:
        sw, sh = max(6, int(w * 0.9)), max(4, int(h * 0.55))
        blob = Image.new("RGBA", (sw * 3, sh * 3), (0, 0, 0, 0))
        ImageDraw.Draw(blob).ellipse((sw, sh, sw * 2, sh * 2), fill=(0, 0, 0, 150))
        blob = blob.filter(ImageFilter.GaussianBlur(radius=max(1.2, min(sw, sh) * 0.16)))
        out.alpha_composite(blob, (int(cx - blob.width / 2), int(cy - blob.height / 2 + h * 0.08)))
    for i in range(d):
        sl = sheet.crop((i * w, 0, (i + 1) * w, h))
        if yaw_deg % 360 != 0:
            sl = sl.rotate(-yaw_deg, resample=Image.Resampling.NEAREST, expand=False)
        dest = (int(cx - w / 2), int(cy - h / 2 - i * step))
        out.alpha_composite(sl, dest)
    return out


def write_png(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "PNG")
    print(f"wrote {path} ({img.size[0]}x{img.size[1]})")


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


def _label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str) -> None:
    draw.text((xy[0] + 1, xy[1] + 1), text, fill=(5, 6, 8, 255))
    draw.text(xy, text, fill=(214, 220, 228, 255))


def make_preview(packed: dict[str, tuple[Image.Image, dict]], refs: dict[str, Image.Image]) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    BOX.mkdir(parents=True, exist_ok=True)
    bg = PALETTE["void"] + (255,)

    def stack(name: str, yaw: float) -> Image.Image:
        img, meta = packed[name]
        return composite_stack(img, meta["slice_w"], meta["slice_h"], meta["slices"], yaw)

    # 640x360 style sheet
    sheet = Image.new("RGBA", (640, 360), bg)
    d = ImageDraw.Draw(sheet)
    _label(d, (8, 4), "A-01  concept stacks  32px cell  squash 0.5")
    _label(d, (8, 18), "soldier 0/90/180   crate   wall/door")
    x = 8
    for name, yaw, cap in (
        ("soldier_c", 0, "sol 0"),
        ("soldier_c", 90, "sol 90"),
        ("soldier_c", 180, "sol 180"),
        ("crate_c", 0, "crate"),
        ("crate_c", 90, "crate 90"),
        ("wall_c", 0, "wall"),
        ("door_c", 0, "door"),
    ):
        im = stack(name, yaw)
        sheet.alpha_composite(im, (x, 36))
        _label(d, (x, 36 + im.height + 2), cap)
        x += im.width + 8
    write_png(sheet, PREVIEW / "c-sheet-640.png")
    write_png(sheet.resize((1280, 720), Image.Resampling.NEAREST), PREVIEW / "c-sheet-1280.png")

    # Isolated 4x
    for name, yaw, fname in (
        ("soldier_c", 0, "c-soldier-0"),
        ("soldier_c", 90, "c-soldier-90"),
        ("soldier_c", 180, "c-soldier-180"),
        ("crate_c", 0, "c-crate-0"),
        ("crate_c", 90, "c-crate-90"),
        ("wall_c", 0, "c-wall-0"),
        ("door_c", 0, "c-door-0"),
    ):
        im = stack(name, yaw)
        pad = Image.new("RGBA", (im.width, im.height), PALETTE["void"] + (255,))
        pad.alpha_composite(im)
        write_png(pad, PREVIEW / f"{fname}.png")
        write_png(pad.resize((pad.width * 4, pad.height * 4), Image.Resampling.NEAREST), PREVIEW / f"{fname}-4x.png")

    # Comparison: downscaled front vs stack yaw 0 (scaled to same height)
    if "front_ref" in refs:
        ref = refs["front_ref"]
        st = stack("soldier_c", 0)
        # scale both to 4x their native
        ref4 = ref.resize((ref.width * 4, ref.height * 4), Image.Resampling.NEAREST)
        st4 = st.resize((st.width * 4, st.height * 4), Image.Resampling.NEAREST)
        cmpi = Image.new("RGBA", (ref4.width + st4.width + 24, max(ref4.height, st4.height) + 24), PALETTE["void"] + (255,))
        dc = ImageDraw.Draw(cmpi)
        cmpi.alpha_composite(ref4, (8, 16))
        cmpi.alpha_composite(st4, (16 + ref4.width, 16))
        _label(dc, (8, 2), "concept front downscale")
        _label(dc, (16 + ref4.width, 2), "stack yaw 0")
        write_png(cmpi, PREVIEW / "c-compare-soldier.png")

    if "top_ref" in refs:
        ref = refs["top_ref"]
        st = stack("soldier_c", 0)
        ref4 = ref.resize((ref.width * 4, ref.height * 4), Image.Resampling.NEAREST)
        st4 = st.resize((st.width * 4, st.height * 4), Image.Resampling.NEAREST)
        cmpi = Image.new("RGBA", (ref4.width + st4.width + 24, max(ref4.height, st4.height) + 28), PALETTE["void"] + (255,))
        dc = ImageDraw.Draw(cmpi)
        cmpi.alpha_composite(ref4, (8, 20))
        cmpi.alpha_composite(st4, (16 + ref4.width, 20))
        _label(dc, (8, 2), "concept top downscale")
        _label(dc, (16 + ref4.width, 2), "stack yaw 0")
        write_png(cmpi, PREVIEW / "c-compare-top.png")

    for p in PREVIEW.glob("*.png"):
        (BOX / p.name).write_bytes(p.read_bytes())


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    soldier_views = extract_rgba(SRC / "soldier_turnaround.jpg", 4000)
    prop_views = extract_rgba(SRC / "props_crate_door.jpg", 4000)
    assert len(soldier_views) >= 5, f"expected 5 soldier views, got {len(soldier_views)}"
    assert len(prop_views) >= 2, f"expected 2 prop views, got {len(prop_views)}"
    front, side, back, _back2, top = soldier_views[:5]
    crate_img, door_img = prop_views[0], prop_views[1]

    # Save tight references
    PREVIEW.mkdir(parents=True, exist_ok=True)
    front_r = resize_view(front, 24, 32)
    write_png(front_r.resize((96, 128), Image.Resampling.NEAREST), PREVIEW / "ref-front-4x.png")
    write_png(resize_view(side, 18, 32).resize((72, 128), Image.Resampling.NEAREST), PREVIEW / "ref-side-4x.png")
    top_r = resize_view(top, 24, 18, align="center")
    write_png(top_r.resize((96, 72), Image.Resampling.NEAREST), PREVIEW / "ref-top-4x.png")

    models: list[tuple[str, Volume]] = [
        ("soldier_c", make_soldier(front, side, back, top)[0]),
        ("crate_c", make_crate(crate_img)),
        ("door_c", make_door(door_img)),
        ("wall_c", make_wall()),
        ("floor_c", make_floor()),
    ]
    packed: dict[str, tuple[Image.Image, dict]] = {}
    metas: list[dict] = []
    for name, vol in models:
        img, meta = slice_sheet(vol, name)
        write_png(img, OUT / f"{name}.png")
        packed[name] = (img, meta)
        metas.append(meta)
    merge_manifest(metas)
    make_preview(packed, {"front_ref": front_r, "top_ref": top_r})
    print("done")


if __name__ == "__main__":
    main()
