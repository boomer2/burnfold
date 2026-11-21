#!/usr/bin/env python3
"""A-07: build 8-direction enemy sheets from idle paintings.

Sources (pre-generated, in art/source_ai/):
  enemy_station_guard_{S,E,N}.jpg, enemy_syndicate_thug_{S,E,N}.jpg,
  enemy_bounty_target_{S,E,N}.jpg, turgan_option_A.jpg (interim Turgan bruiser).
  Options B and C are kept as sources only.

Human enemies have painted S, E and N idles. SE is constructed from S+E and NE
from E+N (not painted, not a squash of S). W/SW/NW are mirrors of E/SE/NE.
The Turgan still invents SE/E/NE/N from option A. Walk, aim, fire and downed
rows are generated from each facing's idle. The station-guard painting's copied
'04' stencil is painted out (plain amber armband, no number).

Sheet rows match the soldier so CharacterSprite animations stay the same:
  0 idle | 1-6 walk | 7 aim | 8-10 fire | 11-16 reload | 17-18 flinch |
  19-20 kneel | 21-22 downed
Humans use 48x40 frames (figure 38px). The Turgan uses 56x48 (figure 46px, ~21% larger).
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import eva_cut as e  # noqa: E402
import gen_eva_sprites as eva  # noqa: E402
import gen_unit_sprites as g  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art/source_ai"
UNIT = ROOT / "art/units"
MANIFEST = UNIT / "manifest.json"
BOX = Path("/workspace/art-dir/a07")
REPO = ROOT / "docs/art-direction/a07"
BEFORE = Path("/tmp/a07-before")  # previous synthesized human sheets, for a before/after board

DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
ROWS = 23
STAND_H = 38
TURGAN_H = 46  # 38 * 1.21, ~21% taller
HUMAN_FW, HUMAN_FH = 48, 40
TURGAN_FW, TURGAN_FH = 56, 48
DIAG_T = 0.42  # how much of the E facing to mix into constructed SE / NE
# Recoil is opposite the muzzle, image space (+x east, +y down).
RECOIL = [(0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1)]
FACING_DEG = [90, 45, 0, -45, -90, -135, 180, 135]

# Do not use the trooper's saturated red. Accents are amber / orange / yellow.
BAND_RED = np.array((218, 40, 32), np.float32)
ACCENT_AMBER = (232, 168, 48)
ACCENT_YELLOW = (228, 204, 64)
ACCENT_ORANGE = (196, 92, 40)

ENEMIES = {
    "station_guard": {
        "source": "enemy_station_guard_S.jpg",
        "facings": {
            "S": "enemy_station_guard_S.jpg",
            "E": "enemy_station_guard_E.jpg",
            "N": "enemy_station_guard_N.jpg",
        },
        "painted_facings": True,
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": True, "accent": "amber",
        "palette_k": 28,
        "carbine_edge": True,
        "left_arm_band": True,
    },
    "syndicate_thug": {
        "source": "enemy_syndicate_thug_S.jpg",
        "facings": {
            "S": "enemy_syndicate_thug_S.jpg",
            "E": "enemy_syndicate_thug_E.jpg",
            "N": "enemy_syndicate_thug_N.jpg",
        },
        "painted_facings": True,
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": False, "accent": "orange",
        "palette_k": 28,
        "drop_pack_e": True,
    },
    "bounty_target_c": {
        "source": "enemy_bounty_target_S.jpg",
        "facings": {
            "S": "enemy_bounty_target_S.jpg",
            "E": "enemy_bounty_target_E.jpg",
            "N": "enemy_bounty_target_N.jpg",
        },
        "painted_facings": True,
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": False, "accent": "yellow",
        "palette_k": 28,
        "pack_from_n_on_e": True,
    },
    "turgan_bruiser": {
        "source": "turgan_option_A.jpg",
        "stand_h": TURGAN_H, "fw": TURGAN_FW, "fh": TURGAN_FH,
        "erase_04": False, "accent": "hazard",
        "palette_k": 32,
        "painted_facings": False,
    },
}


def blank(fw: int, fh: int) -> Image.Image:
    return Image.new("RGBA", (fw, fh), (0, 0, 0, 0))


def pad_frame(im: Image.Image, fw: int, fh: int) -> Image.Image:
    """Center the body in fw x fh with feet 1px above the bottom."""
    im = im.copy()
    box = im.getbbox()
    if box:
        im = im.crop(box)
    frame = blank(fw, fh)
    y = fh - im.height - 1
    x = (fw - im.width) // 2
    if y < 0:
        im = im.crop((0, -y, im.width, im.height))
        y = 0
    if im.width > fw:
        overflow = im.width - fw
        im = im.crop((overflow // 2, 0, overflow // 2 + fw, im.height))
        x = 0
    if x < 0:
        x = 0
    frame.alpha_composite(im, (x, max(0, y)))
    return frame


def shifted(im: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.alpha_composite(im, (dx, dy) if dx >= 0 and dy >= 0 else (0, 0))
    if dx < 0 or dy < 0:
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        out.paste(im, (dx, dy))
    return out


# ----------------------------------------------------------------- '04' removal
def _components(mask: np.ndarray, lo: int, hi: int, min_h: int, max_h: int, min_w: int, max_w: int) -> np.ndarray:
    n, lab, stats, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8))
    keep = np.zeros(mask.shape, np.uint8)
    for i in range(1, n):
        area, bw, bh = int(stats[i, cv2.CC_STAT_AREA]), int(stats[i, 2]), int(stats[i, 3])
        if lo < area < hi and min_h <= bh <= max_h and min_w <= bw <= max_w:
            keep[lab == i] = 255
    return keep


def erase_04(im: Image.Image) -> Image.Image:
    """Paint out the copied trooper '04' on the chest plate and the amber armband."""
    a = np.array(im)
    h, w = a.shape[:2]
    r, g, b, al = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int), a[..., 3]
    lum = 0.3 * r + 0.59 * g + 0.11 * b
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    mask = np.zeros((h, w), np.uint8)

    # Chest plate, upper-centre of the figure.
    cx0, cx1, cy0, cy1 = int(w * 0.32), int(w * 0.58), int(h * 0.24), int(h * 0.38)
    region = np.zeros((h, w), bool)
    region[cy0:cy1, cx0:cx1] = True
    plate = region & (al > 0) & (sat < 30) & (lum > 80) & (lum < 170)
    if plate.any():
        med = float(np.median(lum[plate]))
        digits = region & (al > 0) & (lum < med - 35) & (sat < 50)
        mask |= _components(digits, 80, 800, 20, 50, 6, 40)

    # Amber armband on the figure's left arm (right side of the image).
    amber = (al > 0) & (r > 130) & (r > g + 25) & (r > b + 40) & (g > 70) & (b < 150)
    amber[:, : int(w * 0.55)] = False
    amber[: int(h * 0.25)] = False
    amber[int(h * 0.50):] = False
    if amber.any():
        ys, xs = np.where(amber)
        x0, x1 = max(0, int(xs.min()) - 4), min(w, int(xs.max()) + 5)
        y0, y1 = max(0, int(ys.min()) - 4), min(h, int(ys.max()) + 5)
        box = np.zeros((h, w), bool)
        box[y0:y1, x0:x1] = True
        med = float(np.median(lum[amber]))
        dark = box & (al > 0) & (lum < med - 25)
        mask |= _components(dark, 40, 400, 12, 40, 4, 24)
        # After inpaint, flatten the band interior so no ghost of the digits remains.
        band_fill = True
    else:
        band_fill = False

    if mask.any():
        mask = cv2.dilate(mask, np.ones((3, 3), np.uint8))
        bgr = cv2.cvtColor(a[..., :3], cv2.COLOR_RGB2BGR)
        out = cv2.inpaint(bgr, mask, 4, cv2.INPAINT_TELEA)
        a[..., :3] = cv2.cvtColor(out, cv2.COLOR_BGR2RGB)
        if band_fill and amber.any():
            # Solid amber, no number: replace remaining dark marks in the band with the
            # median amber colour, keeping a 1px darker rim.
            ys, xs = np.where(amber)
            x0, x1 = max(0, int(xs.min())), min(w, int(xs.max()) + 1)
            y0, y1 = max(0, int(ys.min())), min(h, int(ys.max()) + 1)
            col = np.median(a[amber, :3], axis=0).astype(np.uint8)
            shade = (np.clip(col.astype(int) - 40, 0, 255)).astype(np.uint8)
            interior = np.zeros((h, w), bool)
            interior[y0 + 2:y1 - 2, x0 + 2:x1 - 2] = True
            interior &= (a[..., 3] > 0)
            # Only recolour pixels that are still darker than the band (ghost ink).
            ghost = interior & ((0.3 * a[..., 0] + 0.59 * a[..., 1] + 0.11 * a[..., 2]) < med - 10)
            a[ghost, :3] = col
    return Image.fromarray(a)


# -------------------------------------------------------------- colour / finish
def grade_enemy(im: Image.Image) -> Image.Image:
    """Darken mid values a little so enemies read darker than the cool-white trooper,
    keep amber/orange/yellow accents, and snap any saturated red away from the trooper band."""
    a = np.array(im).astype(np.float32)
    rgb = a[..., :3] / 255.0
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    r, g_, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    lum = 0.299 * r + 0.587 * g_ + 0.114 * b
    op = a[..., 3] > 0
    # Gentle mid drop (do not crush accents).
    out = rgb.copy()
    mid = op & (sat < 0.35) & (lum > 0.45)
    out[mid] *= 0.92
    # Accents: yellow / amber / orange stay, slightly lifted.
    warm = op & (sat > 0.28) & (r > g_) & (r > b) & (g_ > b * 0.8)
    out[warm] = np.clip(out[warm] * 1.06, 0, 1)
    # Saturated red (trooper-band territory) -> muted amber-rust.
    red = op & (sat > 0.42) & (r > g_ * 1.6) & (r > b * 1.6) & (r > 0.30)
    rust = np.array((0.72, 0.38, 0.18), np.float32)
    shade = np.clip(lum / 0.5, 0.55, 1.15)
    out[red] = np.clip(rust * shade[red, None], 0, 1)
    a[..., :3] = np.clip(out * 255, 0, 255)
    return Image.fromarray(a.astype(np.uint8))


def finish(im: Image.Image, pal: np.ndarray) -> Image.Image:
    im = e.quantize(im, pal)
    im = e.drop_small(im, 3)
    return e.outline(im)


def strengthen_accents(im: Image.Image) -> Image.Image:
    """If a warm accent is only 1px, grow it by 1px so it reads at 1x."""
    a = np.array(im)
    r, g, b, al = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int), a[..., 3]
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    warm = (al > 0) & (sat > 50) & (r > g + 10) & (r > b + 20) & (g > 40)
    if not warm.any():
        return im
    # Do not grow tiny slivers (e.g. a 1px far-arm band on E) into a 2px blob.
    n, lab, stats, _ = cv2.connectedComponentsWithStats(warm.astype(np.uint8))
    warm_big = np.zeros_like(warm)
    for i in range(1, n):
        if int(stats[i, cv2.CC_STAT_AREA]) >= 5:
            warm_big |= lab == i
    grow = cv2.dilate(warm_big.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & ~warm & (al == 0)
    # Only grow into outline-adjacent empty pixels that already touch the figure.
    op = al > 0
    ring = cv2.dilate(op.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & ~op
    grow &= ring
    if grow.any():
        # Copy the nearest warm pixel.
        ys, xs = np.where(warm)
        gy, gx = np.where(grow)
        for y, x in zip(gy, gx):
            d = (ys - y) ** 2 + (xs - x) ** 2
            i = int(np.argmin(d))
            if d[i] <= 4:
                a[y, x] = a[ys[i], xs[i]]
    return Image.fromarray(a)


# ------------------------------------------------- painted E/N and constructed SE/NE
def _crop(im: Image.Image) -> Image.Image:
    box = im.getbbox()
    return im.crop(box) if box else im


def _match_h(im: Image.Image, h: int) -> Image.Image:
    if im.height == h:
        return im
    w = max(1, int(round(im.width * h / im.height)))
    resample = Image.Resampling.BILINEAR if h > 80 else Image.Resampling.NEAREST
    return im.resize((w, h), resample)


def drop_left_bulge(
    im: Image.Image,
    pack_y0: float = 0.14,
    pack_y1: float = 0.48,
    head_band: tuple[float, float] = (0.04, 0.16),
    waist_band: tuple[float, float] = (0.50, 0.62),
    slack: int = 6,
) -> Image.Image:
    """Erase a left-side pack or bag in a right-facing (E) cut, then leave the back contour."""
    a = np.array(im)
    h, w = a.shape[:2]
    op = a[..., 3] > 0

    def band_left(y0f: float, y1f: float) -> int:
        lefts = []
        for y in range(int(h * y0f), max(int(h * y0f) + 1, int(h * y1f))):
            xs = np.where(op[y])[0]
            if xs.size:
                lefts.append(int(xs[0]))
        return int(np.median(lefts)) if lefts else 0

    head_left = band_left(*head_band)
    waist_left = band_left(*waist_band)
    y0, y1 = int(h * pack_y0), int(h * pack_y1)
    mask = np.zeros((h, w), np.uint8)
    for y in range(y0, y1):
        t = (y - y0) / max(1, y1 - y0)
        body = int(round(head_left * (1 - t) + waist_left * t))
        cutx = max(0, body - slack)
        xs = np.where(op[y])[0]
        if xs.size and xs[0] < cutx:
            mask[y, xs[0]:cutx] = 255
    if not mask.any():
        return im
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8))
    mask &= (a[..., 3] > 0)
    a[mask > 0, 3] = 0
    return Image.fromarray(a)


def add_side_pack(
    e_im: Image.Image,
    n_im: Image.Image,
    pack_y0: float = 0.26,
    pack_y1: float = 0.54,
    depth_frac: float = 0.18,
) -> Image.Image:
    """Stamp a small backpack silhouette on the left of E, using colours sampled from N."""
    e_a = np.array(e_im)
    n_a = np.array(n_im)
    eh, ew = e_a.shape[:2]
    nh, nw = n_a.shape[:2]
    region = n_a[int(nh * 0.28):int(nh * 0.58), int(nw * 0.25):int(nw * 0.75)]
    cols = region[region[..., 3] > 0]
    if cols.size == 0:
        return e_im
    median = np.median(cols[:, :3], axis=0).astype(np.uint8)
    shade = np.clip(median.astype(int) - 32, 0, 255).astype(np.uint8)
    lite = np.clip(median.astype(int) + 18, 0, 255).astype(np.uint8)
    midc = np.clip(median.astype(int) - 10, 0, 255).astype(np.uint8)
    ey0, ey1 = int(eh * pack_y0), int(eh * pack_y1)
    midy = (ey0 + ey1) // 2
    xs = np.where(e_a[midy, :, 3] > 0)[0]
    body_w = int(xs[-1] - xs[0] + 1) if xs.size else ew
    depth = max(14, int(body_w * depth_frac))
    out = e_a.copy()
    for y in range(ey0, ey1):
        xs = np.where(out[y, :, 3] > 0)[0]
        if not xs.size:
            continue
        left = int(xs[0])
        t = (y - ey0) / max(1, ey1 - ey0)
        rad = min(1.0, float(np.sin(t * np.pi)) / 0.85)
        d = int(round(depth * (0.62 + 0.38 * rad)))
        x0 = max(0, left - d + 3)
        is_div = abs(y - midy) <= max(2, (ey1 - ey0) // 40)
        for x in range(x0, left + 1):
            if x >= ew:
                continue
            if x <= x0 + 1 or is_div or y <= ey0 + 2 or y >= ey1 - 3:
                col = shade
            elif x >= left - 1:
                col = lite
            elif t < 0.48:
                col = lite if (x - x0) < d * 0.45 else median
            else:
                col = midc
            if x < left or out[y, x, 3] == 0:
                out[y, x, :3] = col
                out[y, x, 3] = 255
    return Image.fromarray(out)


def highlight_carbine(im: Image.Image) -> Image.Image:
    """1px lighter gunmetal on the top and leading edge of a mid-torso right-hand weapon."""
    a = np.array(im)
    h, w = a.shape[:2]
    op = a[..., 3] > 0
    ys = np.where(op.any(axis=1))[0]
    if ys.size == 0:
        return im
    y0, y1 = int(ys[0]), int(ys[-1])
    hh = y1 - y0 + 1
    gy0, gy1 = y0 + int(hh * 0.28), y0 + int(hh * 0.68)
    chest_rights = []
    for y in range(y0 + int(hh * 0.18), y0 + int(hh * 0.32)):
        row = np.where(op[y])[0]
        if row.size:
            chest_rights.append(int(row[-1]))
    chest_r = int(np.median(chest_rights)) if chest_rights else w // 2
    gun = np.zeros((h, w), bool)
    for y in range(gy0, gy1):
        row = np.where(op[y])[0]
        if row.size and row[-1] > chest_r + 1:
            gun[y, chest_r:row[-1] + 1] = op[y, chest_r:row[-1] + 1]
    if not gun.any():
        return im
    hi = np.zeros((h, w), bool)
    for x in range(w):
        col = np.where(gun[:, x])[0]
        if col.size:
            hi[int(col[0]), x] = True
    for y in range(h):
        row = np.where(gun[y])[0]
        if row.size:
            hi[y, int(row[-1])] = True
    rgb = a[..., :3].astype(np.int16)
    rgb[hi] = np.clip(np.minimum(rgb[hi] + 52, 180), 0, 255)
    a[..., :3] = rgb.astype(np.uint8)
    return Image.fromarray(a)


# Palette-locked amber from the painted S idle (after quantize it snaps to these).
BAND_AMBER = (166, 87, 41)
BAND_SHADE = (119, 64, 31)


def _band_rows(a: np.ndarray, y0f: float = 0.28, height: int = 2) -> tuple[int, int]:
    op = a[..., 3] > 16
    ys = np.where(op.any(axis=1))[0]
    if ys.size == 0:
        return 0, 0
    y0, y1 = int(ys[0]), int(ys[-1])
    hh = y1 - y0 + 1
    by0 = y0 + int(round(hh * y0f))
    return by0, min(y1, by0 + height)


def paint_arm_band(
    im: Image.Image,
    side: str,
    width: int,
    height: int = 2,
    sliver: bool = False,
) -> Image.Image:
    """Paint an amber ID band on the left or right opaque edge at upper-arm height."""
    a = np.array(im).copy()
    op = a[..., 3] > 16
    by0, by1 = _band_rows(a, height=height)
    h, w = a.shape[:2]
    for y in range(by0, by1):
        xs = np.where(op[y])[0]
        if xs.size < 3:
            continue
        if side == "left":
            edge = int(xs[0])
            span = 1 if sliver else min(width, max(1, xs.size // 3))
            for i in range(span):
                x = edge + i
                if x > xs[-1]:
                    break
                a[y, x, :3] = BAND_AMBER if sliver or i > 0 else BAND_SHADE
                a[y, x, 3] = 255
        else:
            edge = int(xs[-1])
            span = 1 if sliver else min(width, max(1, xs.size // 3))
            for i in range(span):
                x = edge - i
                if x < xs[0]:
                    break
                a[y, x, :3] = BAND_AMBER if sliver or i > 0 else BAND_SHADE
                a[y, x, 3] = 255
    return Image.fromarray(a)


def apply_left_arm_band(raws: list[Image.Image]) -> list[Image.Image]:
    """Canonical band = character's left arm: S/SE stay on the viewer's right;
    E is a 1px sliver on the far/back edge; N/NE sit on the viewer's left."""
    s, se, e_im, ne, n_im = raws
    e_im = paint_arm_band(e_im, "left", 1, height=2, sliver=True)
    ne = paint_arm_band(ne, "left", 2, height=2)
    n_im = paint_arm_band(n_im, "left", 3, height=2)
    return [s, se, e_im, ne, n_im]


def drop_left_weapon_ghost(
    im: Image.Image,
    y0f: float = 0.48,
    y1f: float = 0.78,
    max_stub: int = 2,
) -> Image.Image:
    """Erase a thin detached left protrusion (a pistol ghost from the front)."""
    a = np.array(im).copy()
    op = a[..., 3] > 16
    ys = np.where(op.any(axis=1))[0]
    if ys.size == 0:
        return im
    top, bot = int(ys[0]), int(ys[-1])
    hh = bot - top + 1
    chest_lefts = []
    for y in range(top + int(hh * 0.30), top + int(hh * 0.48)):
        xs = np.where(op[y])[0]
        if xs.size:
            chest_lefts.append(int(xs[0]))
    if not chest_lefts:
        return im
    ref = int(np.median(chest_lefts))
    gy0, gy1 = top + int(hh * y0f), top + int(hh * y1f)
    h, w = a.shape[:2]
    for y in range(gy0, gy1):
        xs = np.where(op[y])[0]
        if xs.size == 0:
            continue
        left = int(xs[0])
        run_end = left
        while run_end + 1 < w and op[y, run_end + 1]:
            run_end += 1
        has_gap = run_end < xs[-1] and not op[y, run_end + 1] and (run_end - left + 1) <= max_stub
        if has_gap or (left < ref - 1 and (run_end - left + 1) <= max_stub and left < int(np.median(xs)) - 4):
            a[y, left:run_end + 1, 3] = 0
    return Image.fromarray(a)


def widen_side_profile(im: Image.Image, y0f: float = 0.18, y1f: float = 0.52) -> Image.Image:
    """Add ~1px of back/shoulder mass on a thin right-facing (E) profile."""
    a = np.array(im)
    h, w = a.shape[:2]
    op = a[..., 3] > 16
    if not op.any():
        return im
    # One new column on the left so the bounding width can reach +1px.
    out = np.zeros((h, w + 1, 4), np.uint8)
    out[:, 1:] = a
    op = out[..., 3] > 16
    ys = np.where(op.any(axis=1))[0]
    top, bot = int(ys[0]), int(ys[-1])
    hh = bot - top + 1
    gy0, gy1 = top + int(hh * y0f), top + int(hh * y1f)
    for y in range(gy0, gy1):
        xs = np.where(op[y])[0]
        if xs.size == 0:
            continue
        left = int(xs[0])
        t = (y - gy0) / max(1, gy1 - gy0)
        rad = float(np.sin(t * np.pi))
        if rad < 0.25 or left <= 0:
            continue
        # Always add 1px of mass on this row, copying the current back edge.
        out[y, left - 1] = out[y, left]
        # At the thickest part, reach the new global-left column so width grows.
        if rad > 0.55 and left - 1 > 0:
            out[y, left - 2] = out[y, left]
    return Image.fromarray(out)


def _head_band(arr: np.ndarray) -> tuple[int, int, int]:
    """Helmet / hair span only, not the shoulders. Returns (y1, head_left, head_right)."""
    op = arr[..., 3] > 12
    ys = np.where(op.any(axis=1))[0]
    if ys.size == 0:
        return 0, 0, arr.shape[1] - 1
    y0 = int(ys[0])
    hh = int(ys[-1]) - y0 + 1
    ref_y = y0 + max(1, int(hh * 0.08))
    xs = np.where(op[min(ref_y, arr.shape[0] - 1)])[0]
    ref_w = int(xs[-1] - xs[0] + 1) if xs.size else arr.shape[1]
    y1 = y0 + int(hh * 0.18)
    for y in range(y0 + int(hh * 0.10), y0 + int(hh * 0.30)):
        xs = np.where(op[y])[0]
        if xs.size and (int(xs[-1] - xs[0] + 1) > ref_w * 1.45):
            y1 = y
            break
    cols = np.where(op[y0:y1].any(axis=0))[0]
    if cols.size == 0:
        return y1, 0, arr.shape[1] - 1
    return y1, int(cols[0]), int(cols[-1])


def construct_diag(front: Image.Image, side: Image.Image, t: float = DIAG_T) -> Image.Image:
    """Build a 3/4 view from a painted front (or back) and a painted E side.

    The front/back is the body; the side is right-aligned so the weapon and
    leading edge come from E. The head stays inside the front helmet's x-span
    so a second cap is not stamped on. SE/NE are constructed, not painted.
    """
    front, side = _crop(front), _crop(side)
    h = min(front.height, side.height)
    front, side = _match_h(front, h), _match_h(side, h)
    lerp_w = max(1, int(round((1 - t) * front.width + t * side.width)))
    w = max(lerp_w, side.width)
    resample = Image.Resampling.BILINEAR if h > 80 else Image.Resampling.NEAREST
    if front.width > w:
        base = front.resize((w, h), resample)
    else:
        base = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        base.alpha_composite(front, ((w - front.width) // 2, 0))
    c0 = np.array(base, dtype=np.float32)
    side_c = np.zeros((h, w, 4), dtype=np.float32)
    xoff = w - side.width
    side_c[:, xoff:xoff + side.width] = np.array(side, dtype=np.float32)
    a0 = c0[..., 3]
    a1 = side_c[..., 3]
    xs = np.arange(w, dtype=np.float32)[None, :]
    ys = np.arange(h, dtype=np.float32)[:, None]
    nx = xs / max(1, w - 1)
    nxs = np.zeros((h, w), dtype=np.float32)
    if side.width > 1:
        nxs[:, xoff:xoff + side.width] = np.linspace(0.0, 1.0, side.width, dtype=np.float32)[None, :]
    w_side = np.clip(t * 0.20 + nx * (0.55 + t * 0.35), 0.0, 1.0)
    w_side = np.broadcast_to(w_side, (h, w)).copy()
    w_side = np.where(nxs > 0.78, np.maximum(w_side, 0.80), w_side)
    y1, head_l, head_r = _head_band(c0)
    overhang = max(1, int(round(w * 0.04)))
    is_head = ys < y1
    w_head = np.where(nxs < 0.55, 0.0, 0.30 + 0.45 * (nxs - 0.55) / 0.45)
    w_side = np.where(is_head, w_head, w_side)
    head_out = is_head & ((xs < head_l) | (xs > head_r + overhang))
    use_side = (a1 > 12) & ~head_out
    use_side &= ~((a0 <= 12) & is_head & (nxs < 0.45))
    ws = w_side[..., None]
    result = c0.copy()
    only1 = use_side & (a0 <= 12)
    both = use_side & (a0 > 12)
    result[only1] = side_c[only1]
    result[both] = c0[both] * (1.0 - ws[both]) + side_c[both] * ws[both]
    result[both, 3] = np.maximum(a0[both], a1[both])
    return _crop(Image.fromarray(np.clip(result, 0, 255).astype(np.uint8)))


def cut_painted_idles(spec: dict) -> list[Image.Image]:
    """S, SE, E, NE, N at stand_h. S/E/N are painted; SE/NE are constructed."""
    facings = spec["facings"]
    s = e.cutout(str(SRC / facings["S"]))
    if spec.get("erase_04"):
        s = erase_04(s)
    e_im = e.cutout(str(SRC / facings["E"]))
    n_im = e.cutout(str(SRC / facings["N"]))
    if spec.get("drop_pack_e"):
        e_im = drop_left_bulge(e_im, pack_y0=0.14, pack_y1=0.48, slack=4)
    if spec.get("pack_from_n_on_e"):
        e_im = drop_left_bulge(
            e_im, pack_y0=0.24, pack_y1=0.56,
            head_band=(0.06, 0.18), waist_band=(0.56, 0.68), slack=8,
        )
        e_im = add_side_pack(e_im, n_im)
    se = construct_diag(s, e_im, t=DIAG_T)
    ne = construct_diag(n_im, e_im, t=DIAG_T)

    def to_stand(im: Image.Image) -> Image.Image:
        im = _crop(im)
        pix = e.reduce(im, spec["stand_h"] / im.height).copy()
        pix = e.drop_small(pix, 3)
        return _crop(pix)

    s38, se38, e38, ne38, n38 = (to_stand(im) for im in (s, se, e_im, ne, n_im))
    if spec.get("carbine_edge"):
        e38 = highlight_carbine(e38)
        se38 = highlight_carbine(se38)
        ne38 = highlight_carbine(ne38)
    if spec.get("left_arm_band"):
        s38, se38, e38, ne38, n38 = apply_left_arm_band([s38, se38, e38, ne38, n38])
    if spec.get("drop_pack_e"):
        e38 = widen_side_profile(e38)
    if spec.get("pack_from_n_on_e"):
        se38 = drop_left_weapon_ghost(se38)
    return [s38, se38, e38, ne38, n38]


# -------------------------------------------------------------- facing from S
def _affine(im: Image.Image, sx: float, shear: float) -> Image.Image:
    """Horizontal scale around centre, then a small X shear (right side recedes when shear>0)."""
    a = np.array(im)
    h, w = a.shape[:2]
    cx, cy = w / 2.0, h / 2.0
    # PIL AFFINE: dest <- src via (a, b, c, d, e, f)
    # x' = a*x + b*y + c  (we invert)
    inv_sx = 1.0 / max(0.15, sx)
    # shear in dest: x += shear * (y - cy) after scale
    # invert: x_src = (x_dest - shear*(y-cy) - cx) * inv_sx + cx
    bcoef = -shear * inv_sx
    a_c = inv_sx
    c = cx - cx * inv_sx - bcoef * cy
    return im.transform((w, h), Image.Transform.AFFINE, (a_c, bcoef, c, 0.0, 1.0, 0.0),
                        resample=Image.Resampling.NEAREST)


def back_approx(im: Image.Image) -> Image.Image:
    """Cheap back view: keep the silhouette, paint the face band with helmet/hair colour."""
    a = np.array(im)
    h, w = a.shape[:2]
    op = a[..., 3] > 0
    ys = np.where(op.any(axis=1))[0]
    if ys.size == 0:
        return im
    y0, y1 = int(ys.min()), int(ys.max())
    hh = y1 - y0 + 1
    # Helmet / hair: top 18% of the figure. Face: 18–40%.
    helm = op.copy()
    helm[: y0 + int(hh * 0.02), :] = False
    helm[y0 + int(hh * 0.12):, :] = False
    if not helm.any():
        return im
    col = np.median(a[helm, :3], axis=0).astype(np.uint8)
    shade = np.clip(col.astype(int) - 14, 0, 255).astype(np.uint8)
    # Only the visor / face oval in the head, never the chest, scarf or weapon.
    face = op.copy()
    face[: y0 + int(hh * 0.10), :] = False
    face[y0 + int(hh * 0.26):, :] = False
    xs = np.where(op.any(axis=0))[0]
    if xs.size:
        x0, x1 = int(xs.min()), int(xs.max())
        mid = 0.5 * (x0 + x1)
        half = max(2.0, (x1 - x0) * 0.22)
        for x in range(w):
            if abs(x - mid) > half:
                face[:, x] = False
    a[face, :3] = shade
    return Image.fromarray(a)


def facing_from_s(im: Image.Image, facing: int) -> Image.Image:
    """Invent SE/E/NE/N from the painted S idle. W/SW/NW are mirrors, applied later."""
    if facing == 0:  # S
        return im
    if facing == 1:  # SE
        return _affine(im, 0.90, 0.08)
    if facing == 2:  # E
        return _affine(im, 0.70, 0.12)
    if facing == 3:  # NE
        return back_approx(_affine(im, 0.86, 0.08))
    if facing == 4:  # N
        return back_approx(_affine(im, 0.92, 0.0))
    raise ValueError(facing)


# ---------------------------------------------------------------- walk / actions
def walk_frames(idle: Image.Image, facing: int, fw: int, fh: int) -> list[Image.Image]:
    """6-frame walk from the facing's idle, using the soldier walk_lift + torso lock."""
    # Temporarily point the eva helpers at this frame size.
    old = (eva.FW, eva.FH)
    eva.FW, eva.FH = fw, fh
    try:
        raw = [eva.walk_lift(idle, i, facing) for i in range(6)]
        locked = eva.lock_walk_cycle(raw, idle)
        return [pad_frame(fr, fw, fh) for fr in locked]
    finally:
        eva.FW, eva.FH = old


def derive_aim(idle: Image.Image, facing: int) -> Image.Image:
    """Modest aim: 1px lean toward the facing, weapon side held a little higher. Not painted."""
    dx, dy = {0: (0, 0), 1: (0, 0), 2: (0, 0), 3: (0, 0), 4: (0, 0)}.get(facing % 8, (0, 0))
    # A 1px downward plant is already used for recoil; aim stays on the idle baseline
    # and just nudges the figure 1px along the facing's screen x (read as a lean).
    fx = int(np.sign(round(math.cos(math.radians(FACING_DEG[facing])), 3)))
    return shifted(idle, fx, 0) if fx else idle.copy()


def derive_downed(idle: Image.Image, fw: int, fh: int, frame: int) -> Image.Image:
    """Lay the idle on its side. Frame 1 is a 1px breathe. Not painted."""
    laid = idle.rotate(-90, expand=True, resample=Image.Resampling.NEAREST)
    # Shrink slightly so a 38px-tall figure fits the frame width comfortably.
    if laid.width > fw - 4:
        s = (fw - 4) / laid.width
        laid = laid.resize((max(1, int(laid.width * s)), max(1, int(laid.height * s))), Image.Resampling.NEAREST)
    out = pad_frame(laid, fw, fh)
    if frame:
        out = shifted(out, 0, -1)
        out = pad_frame(out, fw, fh) if False else out
    return out


def derive_kneel(idle: Image.Image, fw: int, fh: int, frame: int) -> Image.Image:
    """Drop the figure 3px (kneeling). Not painted."""
    return pad_frame(shifted(idle, 0, 3 + frame), fw, fh)


def derive_flinch(idle: Image.Image, facing: int, frame: int) -> Image.Image:
    rx, ry = RECOIL[facing]
    return shifted(idle, rx * (1 + frame), ry * (1 + frame))


def derive_fire(aim: Image.Image, facing: int, frame: int) -> Image.Image:
    rx, ry = RECOIL[facing]
    return shifted(aim, rx * (frame + 1), ry * (frame + 1))


def muzzle_offset(aim: Image.Image, facing: int, fw: int, fh: int) -> list[int]:
    a = np.array(aim)
    ox, oy = fw / 2.0, float(fh - 1)
    if facing in (0, 4):
        return [0, -15 if facing == 0 else -(fh - 2)]
    # Furthest opaque pixel along the facing.
    mx = int(round(math.cos(math.radians(FACING_DEG[facing]))))
    my = int(round(math.sin(math.radians(FACING_DEG[facing]))))
    best, bd = (int(ox), int(oy) - 16), -1e9
    op = a[..., 3] > 0
    ys, xs = np.where(op)
    for y, x in zip(ys, xs):
        s = (x - ox) * mx + (y - oy) * my
        if s > bd:
            bd, best = s, (int(x), int(y))
    return [int(best[0] - ox), int(best[1] - oy)]


# ----------------------------------------------------------------- build one
def cut_idle(spec: dict) -> Image.Image:
    im = e.cutout(str(SRC / spec["source"]))
    if spec.get("erase_04"):
        im = erase_04(im)
    pix = e.reduce(im, spec["stand_h"] / im.height)
    pix = g.drop_specks(pix, min_size=3) if hasattr(g, "drop_specks") else e.drop_small(pix, 3)
    return pix


def idles_raw_for(spec: dict) -> list[Image.Image]:
    """Five unpadded idles: S, SE, E, NE, N. Painted+constructed for humans."""
    if spec.get("painted_facings"):
        return cut_painted_idles(spec)
    raw_s = cut_idle(spec)
    return [facing_from_s(raw_s, d) for d in range(5)]


def build_sheet(name: str, spec: dict, pal: np.ndarray, raws: list[Image.Image] | None = None) -> tuple[Image.Image, dict]:
    fw, fh = spec["fw"], spec["fh"]
    if raws is None:
        raws = idles_raw_for(spec)
    # Five authored facings, then mirrors.
    idles_raw: list[Image.Image] = []
    for fr in raws:
        fr = grade_enemy(fr)
        fr = strengthen_accents(fr)
        fr = finish(fr, pal)
        fr = pad_frame(fr, fw, fh)
        idles_raw.append(fr)
    # W = mirror E, NW = mirror NE, SW = mirror SE
    def mirror(im: Image.Image) -> Image.Image:
        return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)

    idles = [
        idles_raw[0], idles_raw[1], idles_raw[2], idles_raw[3], idles_raw[4],
        mirror(idles_raw[3]), mirror(idles_raw[2]), mirror(idles_raw[1]),
    ]
    walks: list[list[Image.Image]] = []
    aims: list[Image.Image] = []
    for d in range(8):
        wlk = walk_frames(idles[d], d if d < 5 else (8 - d), fw, fh)
        # Re-finish walk frames so newly exposed pixels stay in palette / outlined.
        wlk = [finish(grade_enemy(fr), pal) if False else pad_frame(fr, fw, fh) for fr in wlk]
        walks.append(wlk)
        aims.append(pad_frame(derive_aim(idles[d], d), fw, fh))

    sheet = Image.new("RGBA", (fw * 8, fh * ROWS), (0, 0, 0, 0))
    muzzle = {}
    for d, name_d in enumerate(DIRS):
        frames = [idles[d]] + walks[d] + [aims[d]]
        # fire 3, reload 6 (gap: reuse aim / idle), flinch 2, kneel 2, downed 2
        frames += [derive_fire(aims[d], d, i) for i in range(3)]
        frames += [aims[d] if i < 3 else idles[d] for i in range(6)]
        frames += [derive_flinch(idles[d], d, i) for i in range(2)]
        frames += [derive_kneel(idles[d], fw, fh, i) for i in range(2)]
        frames += [derive_downed(idles[d], fw, fh, i) for i in range(2)]
        assert len(frames) == ROWS, len(frames)
        for r, fr in enumerate(frames):
            if fr.size != (fw, fh):
                fr = pad_frame(fr, fw, fh)
            sheet.alpha_composite(fr, (d * fw, r * fh))
        muzzle[name_d] = muzzle_offset(aims[d], d, fw, fh)
        # Mirrors should flip the X offset.
        if d >= 5:
            muzzle[name_d] = [-muzzle[DIRS[8 - d]][0] if DIRS[8 - d] in muzzle else muzzle[name_d][0],
                              muzzle[name_d][1]]
    return sheet, muzzle


# ----------------------------------------------------------------- previews
def _font(size: int = 11):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def preview_idle_sheet(sheet: Image.Image, fw: int, fh: int, scale: int = 4) -> Image.Image:
    row = sheet.crop((0, 0, fw * 8, fh)).resize((fw * 8 * scale, fh * scale), Image.Resampling.NEAREST)
    bg = Image.new("RGBA", (row.width + 16, row.height + 16), (22, 25, 31, 255))
    bg.alpha_composite(row, (8, 8))
    return bg


def preview_lineup(sheets: dict[str, Image.Image], metas: dict, scale: int = 4) -> Image.Image:
    order = ["soldier", "station_guard", "syndicate_thug", "bounty_target_c", "turgan_bruiser"]
    frames = []
    for name in order:
        im = sheets[name]
        fw, fh = metas[name]
        fr = im.crop((0, 0, fw, fh))  # S idle
        frames.append((name, fr.resize((fw * scale, fh * scale), Image.Resampling.NEAREST)))
    gap, pad = 16, 24
    W = pad * 2 + sum(fr.width for _, fr in frames) + gap * (len(frames) - 1)
    H = pad * 2 + max(fr.height for _, fr in frames) + 18
    out = Image.new("RGBA", (W, H), (22, 25, 31, 255))
    d = ImageDraw.Draw(out)
    font = _font(11)
    x = pad
    base = pad + max(fr.height for _, fr in frames)
    for name, fr in frames:
        out.alpha_composite(fr, (x, base - fr.height))
        d.text((x, base + 2), name.replace("_", " "), fill=(210, 215, 225), font=font)
        x += fr.width + gap
    return out


def preview_turgan_options() -> Image.Image:
    labels = [("A (interim)", "turgan_option_A.jpg"),
              ("B", "turgan_option_B.jpg"),
              ("C", "turgan_option_C.jpg")]
    cols = []
    target_h = 420
    for label, fn in labels:
        im = Image.open(SRC / fn).convert("RGB")
        im.thumbnail((320, target_h))
        cols.append((label, im))
    gap, head, pad = 16, 28, 16
    W = pad * 2 + sum(im.width for _, im in cols) + gap * 2
    H = pad * 2 + head + max(im.height for _, im in cols)
    out = Image.new("RGB", (W, H), (22, 25, 31))
    d = ImageDraw.Draw(out)
    font = _font(14)
    x = pad
    for label, im in cols:
        d.text((x, pad), f"Turgan option {label}", fill=(230, 220, 80) if "interim" in label else (210, 215, 225), font=font)
        out.paste(im, (x, pad + head))
        x += im.width + gap
    return out


def preview_sen_before_after(sheets: dict[str, Image.Image], specs: dict, scale: int = 4) -> Image.Image | None:
    """Old synthesized vs new painted/constructed SE, E, NE, N for the three humans."""
    humans = ["station_guard", "syndicate_thug", "bounty_target_c"]
    dir_i = [1, 2, 3, 4]  # SE, E, NE, N
    dir_l = ["SE", "E", "NE", "N"]
    if not all((BEFORE / f"{name}.png").is_file() for name in humans):
        print("skip before/after: missing", BEFORE)
        return None
    fw, fh = HUMAN_FW, HUMAN_FH
    cell_w, cell_h = fw * scale, fh * scale
    gap, pad, name_w = 10, 18, 88
    group_w = 4 * cell_w + 3 * gap
    gutter = 36
    title_h, lab_h, row_gap = 16, 14, 12
    W = pad * 2 + name_w + group_w + gutter + group_w
    H = pad * 2 + title_h + lab_h + 3 * (cell_h + row_gap)
    out = Image.new("RGBA", (W, H), (22, 25, 31, 255))
    d = ImageDraw.Draw(out)
    font = _font(11)
    old_x = pad + name_w
    new_x = old_x + group_w + gutter
    d.text((old_x, pad), "old synthesized", fill=(160, 170, 185), font=font)
    d.text((new_x, pad), "new painted / constructed", fill=(230, 220, 80), font=font)
    for gx0 in (old_x, new_x):
        for c, dl in enumerate(dir_l):
            d.text((gx0 + c * (cell_w + gap) + 4, pad + title_h), dl, fill=(140, 148, 160), font=font)
    for i, name in enumerate(humans):
        old = Image.open(BEFORE / f"{name}.png").convert("RGBA")
        new_s = sheets[name]
        y = pad + title_h + lab_h + i * (cell_h + row_gap)
        d.text((pad, y + cell_h // 2 - 6), name.replace("_", " "), fill=(210, 215, 225), font=font)
        for gx0, sheet in ((old_x, old), (new_x, new_s)):
            for c, di in enumerate(dir_i):
                fr = sheet.crop((di * fw, 0, (di + 1) * fw, fh))
                fr = fr.resize((cell_w, cell_h), Image.Resampling.NEAREST)
                out.alpha_composite(fr, (gx0 + c * (cell_w + gap), y))
    return out


def write_previews(sheets: dict[str, Image.Image], specs: dict) -> None:
    for dest in (BOX, REPO):
        dest.mkdir(parents=True, exist_ok=True)
    soldier = Image.open(UNIT / "soldier.png").convert("RGBA")
    all_sheets = {"soldier": soldier, **sheets}
    all_meta = {"soldier": (HUMAN_FW, HUMAN_FH)}
    for name, spec in specs.items():
        all_meta[name] = (spec["fw"], spec["fh"])
        img = preview_idle_sheet(sheets[name], spec["fw"], spec["fh"], 4)
        for dest in (BOX, REPO):
            img.save(dest / f"idle-8dir-{name}-4x.png")
    lineup = preview_lineup(all_sheets, all_meta, 4)
    for dest in (BOX, REPO):
        lineup.save(dest / "lineup-trooper-enemies-4x.png")
    board = preview_turgan_options()
    for dest in (BOX, REPO):
        board.save(dest / "turgan-options-board.png")
    before_after = preview_sen_before_after(sheets, specs, 4)
    if before_after is not None:
        for dest in (BOX, REPO):
            before_after.save(dest / "humans-SEN-before-after-4x.png")
    print("previews ->", BOX, REPO)


# ----------------------------------------------------------------- manifest
SOLDIER_ANIMS = {
    "idle": {"row": 0, "frames": 1, "fps": 8, "loop": True},
    "walk": {"row": 1, "frames": 6, "fps": 8, "loop": True},
    "aim": {"row": 7, "frames": 1, "fps": 8, "loop": True},
    "fire": {"row": 8, "frames": 3, "fps": 12, "loop": False},
    "reload": {"row": 11, "frames": 6, "fps": 8, "loop": False},
    "flinch": {"row": 17, "frames": 2, "fps": 12, "loop": False},
    "kneel": {"row": 19, "frames": 2, "fps": 8, "loop": False},
    "downed": {"row": 21, "frames": 2, "fps": 3, "loop": True},
}


def update_manifest(muzzles: dict[str, dict], sources: dict[str, list[str]]) -> None:
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    sheets = data["sheets"]
    for name, spec in ENEMIES.items():
        sheets[name] = {
            "id": name,
            "path": f"{name}.png",
            "frame_w": spec["fw"],
            "frame_h": spec["fh"],
            "dirs": DIRS,
            "dir0": "S",
            "yaw0_deg": 0,
            "animations": SOLDIER_ANIMS,
            "anchor": "feet",
            "sources": sources[name],
            "muzzle": muzzles[name],
            "design": name,
            "distress_lamp": False,
            "kind": "enemy",
            "facing_note": (
                "S, E and N idles are painted; SE is constructed from S+E, NE from E+N; W/SW/NW are mirrors"
                if spec.get("painted_facings")
                else "S idle is painted; SE/E/NE/N are synthesized from S; W/SW/NW are mirrors"
            ),
        }
    MANIFEST.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> None:
    UNIT.mkdir(parents=True, exist_ok=True)
    muzzles = {}
    sources = {}
    sheets = {}
    for name, spec in ENEMIES.items():
        print("building", name)
        raws = idles_raw_for(spec)
        # Palette from the graded facings so painted accents survive quantization.
        samples = [grade_enemy(fr) for fr in raws]
        pal = e.build_palette(samples, k=spec["palette_k"])
        sheet, muzzle = build_sheet(name, spec, pal, raws)
        path = UNIT / f"{name}.png"
        sheet.save(path)
        print("  wrote", path, sheet.size)
        sheets[name] = sheet
        muzzles[name] = muzzle
        if spec.get("painted_facings"):
            srcs = [f"art/source_ai/{spec['facings'][d]}" for d in ("S", "E", "N")]
        else:
            srcs = [f"art/source_ai/{spec['source']}"]
            if name == "turgan_bruiser":
                srcs += ["art/source_ai/turgan_option_B.jpg", "art/source_ai/turgan_option_C.jpg"]
        sources[name] = srcs
    update_manifest(muzzles, sources)
    write_previews(sheets, ENEMIES)
    print("done")


if __name__ == "__main__":
    main()
