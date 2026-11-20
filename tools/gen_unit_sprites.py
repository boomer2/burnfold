#!/usr/bin/env python3
"""Build 8-direction 2D soldier sprites from AI concept paintings.

S and N come from the turnaround (front / back). SE and NE come from the
diagonal painting (left = 3/4 front SE, right = 3/4 back NE). E is a true
side profile derived from the mid-stride walk painting; SW / NW / W are
mirrors. Walk cycles use the E mid-stride as the key contact pose and
limb offsets, not a simple idle shift. Output is a quantized, cleaned
pixel sheet — not the raw AI image.
"""
from __future__ import annotations

import json
import math
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art/source_ai/soldier_turnaround.jpg"
SOURCE_DIAG = ROOT / "art/source_ai/soldier_diag_SE_NE.jpg"
SOURCE_EAST = ROOT / "art/source_ai/soldier_east_walk.jpg"
OUT_DIR = ROOT / "art/units"
PREVIEW = Path("/tmp/a02-preview")
BOX_PREVIEW = Path("/workspace/art-dir/a02")
REPO_PREVIEW = ROOT / "docs/art-direction/a02"

# Keep in sync with tools/gen_concept_stacks.py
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
INK = PALETTE["ink"]
TEAL = PALETTE["teal"]
TEAL_LT = PALETTE["teal_lt"]
TEAL_DK = PALETTE["teal_dk"]
AMBER = PALETTE["amber"]
AMBER_DK = PALETTE["amber_dk"]

FRAME_W = 48
FRAME_H = 40
TARGET_H = 38  # 1px pad top/bottom inside the 40px frame
WALK_FRAMES = 6
DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
# S = yaw 0 (camera / south), then 45° clockwise.


def _luma(c: tuple[int, int, int]) -> int:
    return (299 * c[0] + 587 * c[1] + 114 * c[2]) // 1000


def _dist(a: tuple[int, int, int], b: tuple[int, int, int]) -> int:
    return abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])


def _mix(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return (
        int(a[0] + (b[0] - a[0]) * t),
        int(a[1] + (b[1] - a[1]) * t),
        int(a[2] + (b[2] - a[2]) * t),
    )


def quantize(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    best, bd = PAL_LIST[0], 10**9
    for p in PAL_LIST:
        d = _dist(rgb, p)
        if d < bd:
            best, bd = p, d
    return best


def extract_views(path: Path) -> list[Image.Image]:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    px = im.load()
    bg = px[0, 0]
    visited = [[False] * h for _ in range(w)]
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        q.append((x, 0))
        q.append((x, h - 1))
    for y in range(h):
        q.append((0, y))
        q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        if x < 0 or y < 0 or x >= w or y >= h or visited[x][y]:
            continue
        if _dist(px[x, y], bg) > 30:
            continue
        visited[x][y] = True
        q.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))

    # Solid body: luma above a shadow threshold, then dilate 2px so ink outlines stay.
    solid = [[False] * h for _ in range(w)]
    for y in range(h):
        for x in range(w):
            if visited[x][y]:
                continue
            if _luma(px[x, y]) > 36:
                solid[x][y] = True
    dil = [row[:] for row in solid]
    for y in range(h):
        for x in range(w):
            if not solid[x][y]:
                continue
            for dy in (-2, -1, 0, 1, 2):
                for dx in (-2, -1, 0, 1, 2):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and not visited[nx][ny]:
                        dil[nx][ny] = True

    seen = [[False] * h for _ in range(w)]
    boxes: list[tuple[int, int, int, int, int]] = []
    for y in range(h):
        for x in range(w):
            if not dil[x][y] or seen[x][y]:
                continue
            q = deque([(x, y)])
            seen[x][y] = True
            minx = maxx = x
            miny = maxy = y
            n = 0
            while q:
                cx, cy = q.popleft()
                n += 1
                minx = min(minx, cx)
                maxx = max(maxx, cx)
                miny = min(miny, cy)
                maxy = max(maxy, cy)
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny] and dil[nx][ny]:
                        seen[nx][ny] = True
                        q.append((nx, ny))
            if n > 800:
                boxes.append((minx, miny, maxx + 1, maxy + 1, n))
    boxes.sort(key=lambda b: b[0])
    views: list[Image.Image] = []
    for minx, miny, maxx, maxy, _n in boxes:
        crop = Image.new("RGBA", (maxx - minx, maxy - miny), (0, 0, 0, 0))
        cp = crop.load()
        for y in range(miny, maxy):
            for x in range(minx, maxx):
                if dil[x][y]:
                    r, g, b = px[x, y]
                    cp[x - minx, y - miny] = (r, g, b, 255)
        views.append(crop)
    return views


def tight(im: Image.Image) -> Image.Image:
    px = im.load()
    xs, ys = [], []
    for y in range(im.height):
        for x in range(im.width):
            if px[x, y][3] > 0:
                xs.append(x)
                ys.append(y)
    if not xs:
        return im
    return im.crop((min(xs), min(ys), max(xs) + 1, max(ys) + 1))


def downscale_to_height(im: Image.Image, height: int) -> Image.Image:
    im = tight(im)
    w = max(1, round(im.width * height / im.height))
    # BOX (area average) keeps silhouettes stabler than Lanczos at ~10× downscale.
    return im.resize((w, height), Image.Resampling.BOX)


HI_RES = 76  # work at 2x, then box-down to TARGET_H so 38px keeps helmet/visor


def reduce_to_target(src: Image.Image, kind: str) -> Image.Image:
    """Quantize at 2x, then box-down. A heavy ink outline at 38px eats the helmet."""
    hi = downscale_to_height(src, HI_RES)
    hi = quantize_image(hi)
    hi = drop_specks(hi)
    hi = reinforce_features(hi, kind)
    w = max(1, hi.width // 2)
    lo = hi.resize((w, TARGET_H), Image.Resampling.BOX)
    lo = quantize_image(lo)
    lo = drop_specks(lo)
    lo = reinforce_features(lo, kind)
    # Very light silhouette only: darken true transparent-adjacent midtones a little,
    # never ivory / visor / amber.
    w, h = lo.size
    px = lo.load()
    edges: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0:
                continue
            r, g, b, _a = px[x, y]
            if _is_visor((r, g, b)) or _is_amber((r, g, b)):
                continue
            if _luma((r, g, b)) > 160:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < w and 0 <= ny < h) or px[nx, ny][3] == 0:
                    edges.append((x, y))
                    break
    for x, y in edges:
        r, g, b, _a = px[x, y]
        px[x, y] = (*_mix((r, g, b), INK, 0.45), 255)
    return lo


def quantize_image(im: Image.Image) -> Image.Image:
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    sp, dp = im.load(), out.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = sp[x, y]
            if a < 80:
                continue
            # Keep faint edge pixels if almost opaque
            rgb = (r, g, b)
            if a < 200:
                rgb = _mix(rgb, INK, 0.35)
            dp[x, y] = (*quantize(rgb), 255)
    return out


def drop_specks(im: Image.Image, min_size: int = 2) -> Image.Image:
    """Remove isolated 1-pixel islands that aren't ink outline."""
    w, h = im.size
    px = im.load()
    seen = [[False] * h for _ in range(w)]
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0 or seen[x][y]:
                continue
            q: deque[tuple[int, int]] = deque([(x, y)])
            seen[x][y] = True
            cells = [(x, y)]
            while q:
                cx, cy = q.popleft()
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny] and px[nx, ny][3] > 0:
                        seen[nx][ny] = True
                        q.append((nx, ny))
                        cells.append((nx, ny))
            if len(cells) <= min_size:
                for cx, cy in cells:
                    # keep if it's a visor/amber highlight
                    r, g, b, _a = px[cx, cy]
                    if (b > r + 20 and b > 80) or (r > 180 and 80 < g < 200 and b < 110):
                        continue
                    px[cx, cy] = (0, 0, 0, 0)
    return im


def ink_outline(im: Image.Image) -> Image.Image:
    w, h = im.size
    px = im.load()
    opaque = [[px[x, y][3] > 0 for x in range(w)] for y in range(h)]
    edges: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            if not opaque[y][x]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < w and 0 <= ny < h) or not opaque[ny][nx]:
                    edges.append((x, y))
                    break
    for x, y in edges:
        r, g, b, _a = px[x, y]
        # Don't crush visor or amber into ink
        if b > r + 20 and g > 80:
            continue
        if r > 180 and 80 < g < 200 and b < 110:
            continue
        # Darken existing edge toward ink, or paint ink if the edge is mid-grey
        if _luma((r, g, b)) > 40:
            px[x, y] = (*_mix((r, g, b), INK, 0.7), 255)
        else:
            px[x, y] = (*INK, 255)
    return im


def _is_visor(rgb: tuple[int, int, int]) -> bool:
    r, g, b = rgb
    # True cyan glass, not just cool-grey steel (steel can have b slightly above r).
    return b >= 140 and g >= 100 and b > r + 40 and g + 20 > r


def _is_amber(rgb: tuple[int, int, int]) -> bool:
    r, g, b = rgb
    return r >= 160 and 80 <= g <= 200 and b <= 110 and r > b + 50


def reinforce_features(im: Image.Image, kind: str) -> Image.Image:
    """Snap visor / amber / rifle pixels to the palette. Do not flood the body."""
    w, h = im.size
    px = im.load()
    visor: list[tuple[int, int]] = []
    amber: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if _is_visor((r, g, b)):
                visor.append((x, y))
            elif _is_amber((r, g, b)):
                amber.append((x, y))

    # Recolor only the detected visor pixels, plus 1px gaps inside the cluster.
    visor_set = set(visor)
    if visor_set:
        ys = [p[1] for p in visor]
        miny, maxy = min(ys), max(ys)
        for x, y in list(visor_set):
            t = (y - miny) / max(1, maxy - miny)
            col = TEAL_LT if t < 0.35 else (TEAL if t < 0.75 else TEAL_DK)
            px[x, y] = (*col, 255)
        # Fill a 1px hole if both horizontal or vertical neighbours are visor.
        for y in range(h):
            for x in range(w):
                if px[x, y][3] == 0:
                    continue
                if (x, y) in visor_set:
                    continue
                horiz = (x - 1, y) in visor_set and (x + 1, y) in visor_set
                vert = (x, y - 1) in visor_set and (x, y + 1) in visor_set
                if horiz or vert:
                    t = (y - miny) / max(1, maxy - miny)
                    col = TEAL_LT if t < 0.35 else TEAL
                    px[x, y] = (*col, 255)

    for x, y in amber:
        px[x, y] = (*AMBER, 255)

    # Rifle: close 1px transparent gaps in a gun cluster, never overwriting armour.
    if kind in ("front", "side", "oblique"):
        gun_pts = []
        for y in range(int(h * 0.28), int(h * 0.78)):
            for x in range(int(w * 0.40), w):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                if _is_visor((r, g, b)) or _is_amber((r, g, b)):
                    continue
                if (
                    _dist((r, g, b), PALETTE["gun"]) < 36
                    or _dist((r, g, b), PALETTE["gun_lo"]) < 30
                    or _dist((r, g, b), PALETTE["gun_hi"]) < 30
                    or _dist((r, g, b), INK) < 20
                ):
                    gun_pts.append((x, y))
        if len(gun_pts) >= 4:
            s = set(gun_pts)
            for x, y in list(s):
                for dx, dy in ((1, 0), (1, 1), (1, -1)):
                    nx, ny = x + dx, y + dy
                    if (nx + dx, ny + dy) in s and (nx, ny) not in s:
                        if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 0:
                            px[nx, ny] = (*PALETTE["gun"], 255)
    return im


def cleanup(im: Image.Image, kind: str) -> Image.Image:
    im = quantize_image(im)
    im = drop_specks(im)
    im = reinforce_features(im, kind)
    im = ink_outline(im)
    return im


def pad_frame(im: Image.Image) -> Image.Image:
    """Center the body in FRAME_W x FRAME_H with feet on a shared baseline."""
    im = tight(im)
    frame = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))
    # Feet 1px above the bottom.
    y = FRAME_H - im.height - 1
    x = (FRAME_W - im.width) // 2
    if y < 0:
        im = im.crop((0, -y, im.width, im.height))
        y = 0
    if x < 0:
        im = im.crop((-x, 0, im.width + x if False else im.width, im.height))
        # crop equally
        overflow = im.width - FRAME_W
        im = im.crop((overflow // 2, 0, overflow // 2 + FRAME_W, im.height))
        x = 0
    frame.alpha_composite(im, (x, y))
    return frame


def mirror(im: Image.Image) -> Image.Image:
    return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)



def add_rifle_to_back(back: Image.Image, side: Image.Image) -> Image.Image:
    """Back facing with a short rifle on the right, used for NE."""
    out = back.copy()
    sw, sh = side.size
    # Take the muzzle half, keep only dark gun pixels.
    rifle = Image.new("RGBA", side.size, (0, 0, 0, 0))
    sp, rp = side.load(), rifle.load()
    for y in range(int(sh * 0.30), int(sh * 0.72)):
        for x in range(int(sw * 0.52), sw):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            if _luma((r, g, b)) <= 120 or _dist((r, g, b), PALETTE["gun"]) < 40 or _dist((r, g, b), INK) < 24:
                rp[x, y] = (r, g, b, a)
    rifle = tight(rifle)
    if rifle.width < 2:
        return out
    bw, bh = out.size
    dest = (min(bw - rifle.width + 1, int(bw * 0.62)), int(bh * 0.34))
    # Paste only onto empty space or the outer right so the backpack stays clean.
    tmp = Image.new("RGBA", out.size, (0, 0, 0, 0))
    tmp.alpha_composite(rifle, dest)
    op, tp = out.load(), tmp.load()
    for y in range(bh):
        for x in range(bw):
            if tp[x, y][3] == 0:
                continue
            if op[x, y][3] == 0 or x >= int(bw * 0.72):
                op[x, y] = tp[x, y]
    return ink_outline(out)

def make_three_quarter_back(back: Image.Image, side: Image.Image) -> Image.Image:
    """Back view plus a slim rifle on the right, for the NE facing."""
    base = tight(back).copy()
    sw, sh = side.size
    # Keep only dark/gun pixels from the muzzle half of the side view.
    crop = side.crop((int(sw * 0.50), int(sh * 0.30), sw, int(sh * 0.70)))
    cp = crop.load()
    for y in range(crop.height):
        for x in range(crop.width):
            r, g, b, a = cp[x, y]
            if a == 0:
                continue
            if _luma((r, g, b)) > 130 and not (r > 150 and b < 120):
                cp[x, y] = (0, 0, 0, 0)
    rifle = tight(crop)
    if rifle.width < 2 or rifle.height < 2:
        return base
    bw, bh = base.size
    # Hang the rifle off the right shoulder, mid-torso, slightly overlapping the arm.
    dest_x = min(bw - 2, max(int(bw * 0.62), bw - rifle.width + 2))
    dest_y = int(bh * 0.34)
    tmp = Image.new("RGBA", base.size, (0, 0, 0, 0))
    tmp.alpha_composite(rifle, (dest_x, dest_y))
    bp, tp = base.load(), tmp.load()
    for y in range(bh):
        for x in range(bw):
            if tp[x, y][3] == 0:
                continue
            if bp[x, y][3] == 0 or x >= int(bw * 0.70):
                bp[x, y] = tp[x, y]
    return base


def blit(dst: Image.Image, src: Image.Image, ox: int, oy: int) -> None:
    sp, dp = src.load(), dst.load()
    for y in range(src.height):
        for x in range(src.width):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            dx, dy = x + ox, y + oy
            if 0 <= dx < dst.width and 0 <= dy < dst.height:
                dp[dx, dy] = (r, g, b, a)


def _bbox(im: Image.Image) -> tuple[int, int, int, int]:
    px = im.load()
    xs, ys = [], []
    for y in range(im.height):
        for x in range(im.width):
            if px[x, y][3] > 0:
                xs.append(x)
                ys.append(y)
    return min(xs), min(ys), max(xs), max(ys)


def _body_cx(im: Image.Image, y0: int, y1: int) -> int:
    px = im.load()
    xs = []
    for y in range(y0, y1):
        for x in range(im.width):
            if px[x, y][3] > 0:
                xs.append(x)
    return (min(xs) + max(xs)) // 2 if xs else im.width // 2



def _shin_halves(im: Image.Image) -> tuple[Image.Image, Image.Image, int, int]:
    """Split the lower legs at the body centre. Returns (left, right, thigh_y, cx)."""
    x0, y0, x1, y1 = _bbox(im)
    h = y1 - y0 + 1
    thigh = y0 + int(h * 0.60)
    cx = _body_cx(im, max(y0, thigh - 4), min(im.height, thigh + 4))
    left = Image.new("RGBA", im.size, (0, 0, 0, 0))
    right = Image.new("RGBA", im.size, (0, 0, 0, 0))
    px, lp, rp = im.load(), left.load(), right.load()
    for y in range(thigh, im.height):
        for x in range(im.width):
            if px[x, y][3] == 0:
                continue
            if x <= cx:
                lp[x, y] = px[x, y]
            else:
                rp[x, y] = px[x, y]
    return left, right, thigh, cx


def _replant(base: Image.Image, left: Image.Image, right: Image.Image, thigh: int, ldx: int, rdx: int, ldrop: int, rdrop: int, bob: int) -> Image.Image:
    out = Image.new("RGBA", base.size, (0, 0, 0, 0))
    blit(out, base, 0, bob)
    op = out.load()
    y0 = max(0, thigh + min(0, bob, ldrop, rdrop))
    for y in range(y0, out.height):
        for x in range(out.width):
            op[x, y] = (0, 0, 0, 0)
    blit(out, left, ldx, bob + ldrop)
    blit(out, right, rdx, bob + rdrop)
    return drop_specks(out, min_size=2)


def upright_from_stride(stride: Image.Image) -> Image.Image:
    """Close a mid-stride stance by compressing the legs toward the body centre."""
    x0, y0, x1, y1 = _bbox(stride)
    thigh = y0 + int((y1 - y0 + 1) * 0.58)
    cx = _body_cx(stride, max(0, thigh - 4), min(stride.height, thigh + 4))
    out = stride.copy()
    legs = Image.new("RGBA", stride.size, (0, 0, 0, 0))
    sp, lp, op = stride.load(), legs.load(), out.load()
    for y in range(thigh, stride.height):
        for x in range(stride.width):
            op[x, y] = (0, 0, 0, 0)
            if sp[x, y][3] == 0:
                continue
            nx = cx + int(round((x - cx) * 0.45))
            if 0 <= nx < stride.width and lp[nx, y][3] == 0:
                lp[nx, y] = sp[x, y]
    out.alpha_composite(legs)
    return drop_specks(out, min_size=2)


def opposite_stride(stride: Image.Image) -> Image.Image:
    """Flip the lower legs around the body centre for the other contact pose."""
    x0, y0, x1, y1 = _bbox(stride)
    thigh = y0 + int((y1 - y0 + 1) * 0.58)
    cx = _body_cx(stride, max(0, thigh - 4), min(stride.height, thigh + 4))
    out = stride.copy()
    legs = Image.new("RGBA", stride.size, (0, 0, 0, 0))
    sp, lp, op = stride.load(), legs.load(), out.load()
    for y in range(thigh, stride.height):
        for x in range(stride.width):
            op[x, y] = (0, 0, 0, 0)
            if sp[x, y][3] == 0:
                continue
            nx = 2 * cx - x
            if 0 <= nx < stride.width:
                lp[nx, y] = sp[x, y]
    out.alpha_composite(legs)
    return drop_specks(out, min_size=2)


def _lerp_im(a: Image.Image, b: Image.Image, t: float) -> Image.Image:
    """Nearest-neighbour blend: take b's pixels when t>=0.5, else a, but prefer opaque union for limbs."""
    # For in-betweens we don't cross-dissolve (that would smear pixels). Callers pass already-offset frames.
    return b if t >= 0.5 else a


def walk_frame(
    idle: Image.Image,
    frame: int,
    kind: str,
    stride: Image.Image | None = None,
    amp: int = 3,
) -> Image.Image:
    """6-frame walk. When a painted mid-stride is given, use it as the contact key
    (frame 0) and the swapped-legs pose as the opposite contact (frame 3). Other
    frames are limb-offset in-betweens, not a 1px idle nudge.
    """
    # Phase: 0 contact A, 1 recoil, 2 passing, 3 contact B, 4 recoil, 5 passing.
    bob_table = [0, -1, -2, 0, -1, -2]
    bob = bob_table[frame % 6]
    if stride is not None:
        contact_a = stride
        contact_b = opposite_stride(stride)
        passing = idle
        if frame % 6 == 0:
            src = contact_a
            extra_bob = 0
        elif frame % 6 == 3:
            src = contact_b
            extra_bob = 0
        elif frame % 6 in (2, 5):
            src = passing
            extra_bob = bob
        elif frame % 6 == 1:
            # Recoil: contact A with a slightly closed step and downward bob.
            left, right, thigh, _cx = _shin_halves(contact_a)
            src = _replant(contact_a, left, right, thigh, 1 if kind != "front" else 0, -1 if kind != "front" else 0, 1, 0, bob)
            return src
        else:  # frame 4
            left, right, thigh, _cx = _shin_halves(contact_b)
            src = _replant(contact_b, left, right, thigh, -1 if kind != "front" else 0, 1 if kind != "front" else 0, 0, 1, bob)
            return src
        if extra_bob == 0 and frame % 6 in (0, 3):
            return src
        out = Image.new("RGBA", src.size, (0, 0, 0, 0))
        blit(out, src, 0, extra_bob)
        return drop_specks(out, min_size=2)

    # No painted stride: hand-offset the idle shins with a real step amplitude.
    step = amp if kind in ("side", "oblique") else max(2, amp - 1)
    # (ldx, rdx, ldrop, rdrop) per frame. Contact puts one foot forward and down.
    table = [
        (step, -step, 1, -1),
        (step - 1, 1 - step, 1, 0),
        (0, 0, 0, 0),
        (-step, step, -1, 1),
        (1 - step, step - 1, 0, 1),
        (0, 0, 0, 0),
    ]
    ldx, rdx, ldrop, rdrop = table[frame % 6]
    left, right, thigh, _cx = _shin_halves(idle)
    return _replant(idle, left, right, thigh, ldx, rdx, ldrop, rdrop, bob)


def aim_pose(idle: Image.Image, kind: str) -> Image.Image:
    """Raise the rifle slightly for a shouldered aim."""
    out = idle.copy()
    if kind not in ("front", "side", "oblique"):
        return out
    x0, y0, x1, y1 = _bbox(idle)
    h = y1 - y0 + 1
    waist = y0 + int(h * 0.58)
    shoulder = y0 + int(h * 0.28)
    cx = _body_cx(idle, y0 + int(h * 0.35), waist)
    px = idle.load()
    rifle = Image.new("RGBA", idle.size, (0, 0, 0, 0))
    rp = rifle.load()
    for y in range(shoulder, waist + 3):
        for x in range(cx - 1, idle.width):
            if px[x, y][3] == 0:
                continue
            r, g, b, a = px[x, y]
            if _luma((r, g, b)) < 140 or _dist((r, g, b), PALETTE["leather"]) < 55:
                rp[x, y] = (r, g, b, a)
                # clear original rifle pixels so we don't ghost
                out.putpixel((x, y), (0, 0, 0, 0))
    # Raise 2px and shift 1px forward (right for side/front-right).
    blit(out, rifle, 1 if kind != "front" else 0, -2)
    # Restore holes in the chest from the clear: if a cleared pixel had neighbours that were ivory, leave gap or refill from idle chest
    op = out.load()
    ip = idle.load()
    for y in range(shoulder, waist):
        for x in range(cx - 1, min(idle.width, cx + 8)):
            if op[x, y][3] == 0 and ip[x, y][3] > 0:
                r, g, b, a = ip[x, y]
                if _luma((r, g, b)) >= 140 and _dist((r, g, b), PALETTE["leather"]) >= 55:
                    op[x, y] = (r, g, b, a)
    return out


def compose_sheet(rows: dict[str, list[Image.Image]]) -> Image.Image:
    # rows in order: idle, walk0..walk5, aim
    names = ["idle"] + [f"walk{i}" for i in range(WALK_FRAMES)] + ["aim"]
    sheet = Image.new("RGBA", (FRAME_W * 8, FRAME_H * len(names)), (0, 0, 0, 0))
    for r, name in enumerate(names):
        frames = rows[name]
        for d, fr in enumerate(frames):
            sheet.alpha_composite(fr, (d * FRAME_W, r * FRAME_H))
    return sheet


def _font() -> ImageFont.ImageFont:
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ):
        if Path(p).exists():
            return ImageFont.truetype(p, 10)
    return ImageFont.load_default()


def _label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str) -> None:
    draw.text(xy, text, fill=(200, 210, 220, 255), font=_font())


def write_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)
    print(f"wrote {path} ({im.width}x{im.height})")


def make_previews(rows: dict[str, list[Image.Image]], refs: dict[str, Image.Image]) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    BOX_PREVIEW.mkdir(parents=True, exist_ok=True)
    REPO_PREVIEW.mkdir(parents=True, exist_ok=True)
    font = _font()
    # 8-dir idle sheet on void, 4x
    idle = rows["idle"]
    strip = Image.new("RGBA", (8 * FRAME_W * 4 + 16, FRAME_H * 4 + 24), PALETTE["void"] + (255,))
    d = ImageDraw.Draw(strip)
    for i, fr in enumerate(idle):
        big = fr.resize((FRAME_W * 4, FRAME_H * 4), Image.Resampling.NEAREST)
        strip.alpha_composite(big, (8 + i * FRAME_W * 4, 16))
        _label(d, (8 + i * FRAME_W * 4, 2), DIRS[i])
    write_png(strip, PREVIEW / "sheet-idle-8dir-4x.png")

    # Compare concept downscale vs cleaned sprite (front, side, back)
    def four(im: Image.Image) -> Image.Image:
        return im.resize((im.width * 4, im.height * 4), Image.Resampling.NEAREST)

    for key, label, idx in (("front", "S front", 0), ("side", "SE 3-4 front", 1), ("east", "E profile stride", 2), ("ne", "NE 3-4 back", 3), ("back", "N back", 4)):
        if key not in refs:
            continue
        ref = refs[key]
        spr = idle[idx]
        ref4, spr4 = four(ref), four(spr)
        pad = 8
        cmpi = Image.new("RGBA", (ref4.width + spr4.width + pad * 3, max(ref4.height, spr4.height) + 20), PALETTE["void"] + (255,))
        dc = ImageDraw.Draw(cmpi)
        cmpi.alpha_composite(ref4, (pad, 16))
        cmpi.alpha_composite(spr4, (pad * 2 + ref4.width, 16))
        _label(dc, (pad, 2), f"concept {label} @ {FRAME_H}px")
        _label(dc, (pad * 2 + ref4.width, 2), "cleaned sprite")
        write_png(cmpi, PREVIEW / f"compare-{key}.png")

    # Walk strip for S and SE at 4x
    for idx, tag in ((0, "S"), (1, "SE"), (2, "E"), (3, "NE")):
        frames = rows["idle"][idx:idx + 1] + [rows[f"walk{i}"][idx] for i in range(WALK_FRAMES)] + [rows["aim"][idx]]
        strip = Image.new("RGBA", (len(frames) * FRAME_W * 4 + 16, FRAME_H * 4 + 24), PALETTE["void"] + (255,))
        dc = ImageDraw.Draw(strip)
        names = ["idle"] + [f"w{i}" for i in range(WALK_FRAMES)] + ["aim"]
        for i, fr in enumerate(frames):
            strip.alpha_composite(four(fr), (8 + i * FRAME_W * 4, 16))
            _label(dc, (8 + i * FRAME_W * 4, 2), f"{tag} {names[i]}")
        write_png(strip, PREVIEW / f"anim-{tag}-4x.png")

    # 1x sheet preview
    names = ["idle"] + [f"walk{i}" for i in range(WALK_FRAMES)] + ["aim"]
    raw = Image.new("RGBA", (FRAME_W * 8 + 8, FRAME_H * len(names) + 8), PALETTE["void"] + (255,))
    for r, name in enumerate(names):
        for c, fr in enumerate(rows[name]):
            raw.alpha_composite(fr, (4 + c * FRAME_W, 4 + r * FRAME_H))
    write_png(raw, PREVIEW / "sheet-1x.png")
    write_png(raw.resize((raw.width * 2, raw.height * 2), Image.Resampling.NEAREST), PREVIEW / "sheet-2x.png")


def update_unit_manifest(path: str, frame_w: int, frame_h: int) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    man_path = OUT_DIR / "manifest.json"
    data = {"sheets": {}}
    if man_path.exists():
        data = json.loads(man_path.read_text())
    data.setdefault("sheets", {})
    data["sheets"]["soldier"] = {
        "id": "soldier",
        "path": path,
        "frame_w": frame_w,
        "frame_h": frame_h,
        "dirs": DIRS,
        "dir0": "S",
        "yaw0_deg": 0,
        "animations": {
            "idle": {"row": 0, "frames": 1},
            "walk": {"row": 1, "frames": WALK_FRAMES},
            "aim": {"row": 1 + WALK_FRAMES, "frames": 1},
        },
        "anchor": "feet",
        "source": "art/source_ai/soldier_turnaround.jpg",
        "sources": [
            "art/source_ai/soldier_turnaround.jpg",
            "art/source_ai/soldier_diag_SE_NE.jpg",
            "art/source_ai/soldier_east_walk.jpg",
        ],
    }
    man_path.write_text(json.dumps(data, indent=2) + "\n")
    print("updated", man_path)


def main() -> None:
    turn = extract_views(SOURCE)
    standing = [v for v in turn if v.height >= v.width]
    if len(standing) < 3:
        raise SystemExit(f"expected >=3 standing turnaround views, got {len(standing)} (sizes {[v.size for v in turn]})")
    print("turnaround", [(v.size, "stand" if v.height >= v.width else "top") for v in turn])
    front_hi = standing[0]
    _old_side_hi = standing[1]  # kept only as a fallback; E now has a true profile
    back_hi = standing[2]

    diag = extract_views(SOURCE_DIAG)
    diag_stand = [v for v in diag if v.height >= v.width]
    if len(diag_stand) < 2:
        raise SystemExit(f"expected 2 diagonal views, got {len(diag_stand)}")
    se_hi, ne_hi = diag_stand[0], diag_stand[1]
    print("diag", [v.size for v in diag_stand])

    east_views = extract_views(SOURCE_EAST)
    east_stand = [v for v in east_views if v.height >= v.width]
    if not east_stand:
        raise SystemExit(f"expected a standing east-walk view, got {[(v.size) for v in east_views]}")
    east_stand.sort(key=lambda im: im.width * im.height, reverse=True)
    east_stride_hi = east_stand[0]
    print("east-walk", east_stride_hi.size)

    front = reduce_to_target(front_hi, "front")
    back = reduce_to_target(back_hi, "back")
    se = reduce_to_target(se_hi, "side")
    ne = reduce_to_target(ne_hi, "oblique")
    east_stride = reduce_to_target(east_stride_hi, "side")
    east_idle = upright_from_stride(east_stride)

    refs = {
        "front": pad_frame(quantize_image(downscale_to_height(front_hi, TARGET_H))),
        "side": pad_frame(quantize_image(downscale_to_height(se_hi, TARGET_H))),
        "back": pad_frame(quantize_image(downscale_to_height(back_hi, TARGET_H))),
        "east": pad_frame(quantize_image(downscale_to_height(east_stride_hi, TARGET_H))),
        "ne": pad_frame(quantize_image(downscale_to_height(ne_hi, TARGET_H))),
    }

    # 8 idle directions. Mirrors of SE / E / NE become SW / W / NW.
    idle_src = {
        "S": ("front", front),
        "SE": ("side", se),
        "E": ("side", east_idle),
        "NE": ("oblique", ne),
        "N": ("back", back),
        "NW": ("oblique", mirror(ne)),
        "W": ("side", mirror(east_idle)),
        "SW": ("side", mirror(se)),
    }
    stride_src = {
        "S": None,
        "SE": None,  # no painted SE stride; use idle + measured E amplitude
        "E": east_stride,
        "NE": None,
        "N": None,
        "NW": None,
        "W": mirror(east_stride),
        "SW": None,
    }
    # Amplitude: how far the E lead foot sits from the idle stance, in pixels.
    def _foot_span(im: Image.Image) -> int:
        x0, y0, x1, y1 = _bbox(im)
        thigh = y0 + int((y1 - y0 + 1) * 0.60)
        px = im.load()
        xs = [x for y in range(thigh, im.height) for x in range(im.width) if px[x, y][3] > 0]
        return (max(xs) - min(xs)) if xs else 0
    amp = max(3, min(6, abs(_foot_span(east_stride) - _foot_span(east_idle)) // 2))
    print(f"walk amplitude {amp}px")

    idle = [pad_frame(im) for _k, im in (idle_src[d] for d in DIRS)]
    kinds = [idle_src[d][0] for d in DIRS]

    rows: dict[str, list[Image.Image]] = {"idle": idle}
    for i in range(WALK_FRAMES):
        rows[f"walk{i}"] = [
            pad_frame(walk_frame(
                idle_src[d][1],
                i,
                kinds[di],
                stride_src[d],
                amp if stride_src[d] is not None else 3,
            ))
            for di, d in enumerate(DIRS)
        ]
    rows["aim"] = [pad_frame(aim_pose(idle_src[d][1], kinds[di])) for di, d in enumerate(DIRS)]

    sheet = compose_sheet(rows)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    write_png(sheet, OUT_DIR / "soldier.png")
    update_unit_manifest("soldier.png", FRAME_W, FRAME_H)
    make_previews(rows, refs)
    for i, d in enumerate(DIRS):
        write_png(idle[i].resize((FRAME_W * 4, FRAME_H * 4), Image.Resampling.NEAREST), PREVIEW / f"idle-{d}-4x.png")
    # Also dump the painted E stride vs derived idle for review.
    write_png(pad_frame(east_stride).resize((FRAME_W * 4, FRAME_H * 4), Image.Resampling.NEAREST), PREVIEW / "stride-E-4x.png")
    for dest in (BOX_PREVIEW, REPO_PREVIEW):
        dest.mkdir(parents=True, exist_ok=True)
        for pth in PREVIEW.glob("*.png"):
            (dest / pth.name).write_bytes(pth.read_bytes())
    print("done")


if __name__ == "__main__":
    main()
