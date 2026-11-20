#!/usr/bin/env python3
"""Art-03b/03c: rebuild the 8-direction soldier sheet from the EVA assault trooper concepts.

A-03c (2026-11-20): cool-white suit ramp (never skin-toned under red light), per-direction
aim paintings (S, SE, E, NE, N; W/SW/NW mirror), per-direction downed paintings.

Expanse/BSG used-future navy direction (2026-11-20). Sources are pre-generated AI
concept paintings in art/source_ai/eva_*.jpg; nothing is generated at runtime.

Sheet layout (48x40 frames, 8 columns S SE E NE N NW W SW, figure ~38px, feet
1px above the frame bottom), same rows as Art-03 so the engine API is unchanged:
  0 idle | 1-6 walk | 7 aim | 8-10 fire | 11-16 reload | 17-18 flinch |
  19-20 kneel | 21-22 downed (lying, breathing + distress lamp blink)
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import eva_cut as e  # noqa: E402
import gen_unit_sprites as g  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art/source_ai"
SHEET_PATH = ROOT / "art/units/soldier.png"
MANIFEST = ROOT / "art/units/manifest.json"
PREVIEW = Path("/tmp/a03f-preview")
BOX = Path("/workspace/art-dir/a03f")
REPO = ROOT / "docs/art-direction/a03f"
BEFORE = Path("/tmp/soldier_before_a03f.png")  # A-03e sheet, pre torso-lock / diagonal walk

FW, FH = 48, 40
DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
STAND_H = 38
ACTION_H = 37
# Recoil is opposite the muzzle, image space (+x east, +y down).
RECOIL = [(0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1)]
# Screen angle (deg, 0 = east, +90 = down) each facing points at.
FACING_DEG = [90, 45, 0, -45, -90, -135, 180, 135]
KIND = ["front", "oblique", "side", "oblique", "front", "oblique", "side", "oblique"]

DISTRESS_ON = (255, 52, 40)
DISTRESS_DIM = (128, 26, 22)
DISTRESS_CORE = (255, 196, 170)


# ---------------------------------------------------------------- frame helpers
def blank() -> Image.Image:
    return Image.new("RGBA", (FW, FH), (0, 0, 0, 0))


def fit_height(cut: Image.Image, h: int) -> Image.Image:
    return e.reduce(cut, h / cut.height)


def frame_from(sprite: Image.Image) -> Image.Image:
    return g.pad_frame(sprite)


def bbox(im: Image.Image) -> tuple[int, int, int, int]:
    b = im.getbbox()
    return b if b else (0, 0, im.width, im.height)


def split_hip(im: Image.Image, frac: float = 0.55) -> tuple[Image.Image, Image.Image, int]:
    x0, y0, x1, y1 = bbox(im)
    hip = y0 + int((y1 - y0) * frac)
    upper = im.copy()
    lower = im.copy()
    up, lp = upper.load(), lower.load()
    for y in range(im.height):
        for x in range(im.width):
            if y >= hip:
                up[x, y] = (0, 0, 0, 0)
            else:
                lp[x, y] = (0, 0, 0, 0)
    return upper, lower, hip


def shifted(im: Image.Image, dx: int, dy: int) -> Image.Image:
    out = blank()
    out.alpha_composite(im, (0, 0)) if (dx, dy) == (0, 0) else out.paste(im, (dx, dy), im)
    return out


def recoil_frame(aim: Image.Image, facing: int, k: int) -> Image.Image:
    """Upper body kicks back k px opposite the muzzle; shoulders compress; muzzle rises.

    Legs stay planted so the kick reads as a body recoil, not a slide.
    """
    dx, dy = RECOIL[facing]
    upper, lower, hip = split_hip(aim)
    ux = dx * k
    uy = dy * max(1, k - 1)
    # Shoulder compression: on the hardest kick the torso drops 1px into the hips.
    if k >= 3:
        uy += 1
    out = lower.copy()
    up_s = shifted(upper, ux, uy)
    # Muzzle rise: the front half of the upper body (rifle side) lifts 1px more on k>=2.
    if k >= 2 and dx != 0:
        x0, y0, x1, y1 = bbox(up_s)
        cx = (x0 + x1) // 2
        front = up_s.copy()
        back = up_s.copy()
        fp, bp = front.load(), back.load()
        for y in range(FH):
            for x in range(FW):
                is_front = (x > cx + 2) if dx < 0 else (x < cx - 2)
                if is_front:
                    bp[x, y] = (0, 0, 0, 0)
                else:
                    fp[x, y] = (0, 0, 0, 0)
        up_s = back
        up_s.alpha_composite(shifted(front, 0, -1))
    # Fill any gap between torso and hips by repeating the lowest torso row.
    if uy < 0:
        ub = bbox(up_s)
        row = up_s.crop((0, ub[3] - 1, FW, ub[3]))
        for gy in range(ub[3], min(FH, hip)):
            out.alpha_composite(row, (0, gy))
    out.alpha_composite(up_s)
    return out


def flinch_frame(aim: Image.Image, facing: int, k: int) -> Image.Image:
    dx, dy = RECOIL[facing]
    upper, lower, _hip = split_hip(aim, 0.5)
    out = lower.copy()
    out.alpha_composite(shifted(upper, dx * k, 1))
    return out


def crouch(im: Image.Image, leg_scale: float) -> Image.Image:
    """Bend the legs: squash everything below the hip, keep the feet on the baseline."""
    upper, lower, hip = split_hip(im, 0.52)
    lb = bbox(lower)
    legs = lower.crop(lb)
    nh = max(2, int(round(legs.height * leg_scale)))
    legs = legs.resize((legs.width + (1 if leg_scale < 0.7 else 0), nh), Image.Resampling.NEAREST)
    out = blank()
    feet_y = lb[3]
    out.alpha_composite(legs, (lb[0], feet_y - nh))
    drop = (lb[3] - lb[1]) - nh
    out.alpha_composite(shifted(upper, 0, drop))
    return out


def breathe(im: Image.Image) -> Image.Image:
    """Lift the middle band of a lying body by 1px (chest rise)."""
    x0, y0, x1, y1 = bbox(im)
    out = im.copy()
    w = x1 - x0
    band = im.crop((x0 + w // 3, 0, x0 + 2 * w // 3, FH))
    clear = Image.new("RGBA", band.size, (0, 0, 0, 0))
    out.paste(clear, (x0 + w // 3, 0))
    out.alpha_composite(band, (x0 + w // 3, -1))
    # refill the 1px gap at the bottom edge from the original
    base = im.copy()
    base.alpha_composite(out)
    return base


def lamp(im: Image.Image, on: bool) -> Image.Image:
    """Red distress lamp on the backpack: brightest red pixel cluster, or top of the body."""
    a = np.array(im).astype(int)
    m = a[..., 3] > 0
    r, gg, b = a[..., 0], a[..., 1], a[..., 2]
    redness = np.where(m, r - (gg + b) // 2, -999)
    y, x = np.unravel_index(np.argmax(redness), redness.shape)
    if redness[y, x] < 40:
        ys, xs = np.nonzero(m)
        y, x = int(ys.min()) + 2, int(xs.mean())
    out = im.copy()
    px = out.load()
    col = DISTRESS_ON if on else DISTRESS_DIM
    for ddx, ddy in ((0, 0), (1, 0), (0, 1), (1, 1)):
        xx, yy = x + ddx, y + ddy
        if 0 <= xx < FW and 0 <= yy < FH:
            px[xx, yy] = (*col, 255)
    if on and 0 <= x < FW and 0 <= y < FH:
        px[x, y] = (*DISTRESS_CORE, 255)
    return out


BAND_RED = (178, 44, 38)
# A-03d: arm bands are the squad's one saturated mark; at 1x they need >= 2px of a
# strong red, with a darker shade underneath so they still read as a band.
BAND_STRONG = (218, 40, 32)
BAND_SHADE = (150, 26, 22)
GUNMETAL_LUM = (0.10, 0.36)  # backpack luminance band before grading (dark gunmetal)

# Backpack boxes per painting, as fractions of the cut-out bbox (x0, y0, x1, y1). The
# concepts paint the pack brown-grey (E), white (NE, N) or navy (walk passing); every
# box is re-lit to the same gunmetal before grading. Authored by eye on a 5% grid.
PACK_RECTS = {
    "eva_idle_S": [(0.86, 0.03, 1.00, 0.24)],
    "eva_idle_SE": [(0.00, 0.04, 0.24, 0.31)],
    "eva_idle_E": [(0.00, 0.04, 0.30, 0.40)],
    "eva_idle_NE": [(0.56, 0.12, 1.00, 0.47)],
    "eva_idle_N": [(0.21, 0.17, 0.79, 0.60)],
    "eva_walkE_contact": [(0.10, 0.07, 0.42, 0.42)],
    "eva_walkE_passing": [(0.07, 0.07, 0.33, 0.42)],
    # A-03e: S pack peeks out beside the helmet; N pack includes the light 04 plate.
    "eva_walkS_contact": [(0.02, 0.00, 0.28, 0.18), (0.70, 0.00, 0.99, 0.22)],
    "eva_walkS_passing": [(0.02, 0.00, 0.22, 0.16), (0.62, 0.00, 0.98, 0.24)],
    "eva_walkN_contact": [(0.20, 0.10, 0.82, 0.56)],
    "eva_walkN_passing": [(0.20, 0.10, 0.82, 0.54)],
    # A-03f: SE pack sits behind the left shoulder; NE contact is more side-on
    # (pack left of the spine); NE passing matches idle NE (pack on the right).
    "eva_walkSE_contact": [(0.00, 0.02, 0.28, 0.38)],
    "eva_walkSE_passing": [(0.00, 0.02, 0.26, 0.38)],
    "eva_walkNE_contact": [(0.16, 0.08, 0.62, 0.48)],
    "eva_walkNE_passing": [(0.50, 0.10, 1.00, 0.54)],
    # A-03c action paintings: same gunmetal pack so idle, walk and aim match.
    "eva_aim_SE": [(0.00, 0.02, 0.22, 0.40), (0.08, 0.00, 0.30, 0.12)],
    "eva_act_fireE": [(0.00, 0.00, 0.22, 0.42)],
    "eva_aim_NE": [(0.00, 0.13, 0.42, 0.53)],
    "eva_aim_N": [(0.24, 0.44, 0.76, 0.79)],
    "eva_act_reloadE": [(0.00, 0.04, 0.25, 0.45)],
}


# Paintings whose arm bands are seen face-on (or nearly): thicken only to 1 output px.
FRONT_SOURCES = {
    "eva_idle_S", "eva_idle_SE", "eva_idle_NE", "eva_idle_N",
    "eva_walkS_contact", "eva_walkS_passing", "eva_walkN_contact", "eva_walkN_passing",
    "eva_walkSE_contact", "eva_walkSE_passing", "eva_walkNE_contact", "eva_walkNE_passing",
    "eva_aim_S", "eva_aim_SE", "eva_aim_NE", "eva_aim_N",
}


def band_min_px(name: str) -> float:
    return 1.0 if name in FRONT_SOURCES else 2.4


def gunmetal_pack(cut: Image.Image, rects: list[tuple[float, float, float, float]]) -> Image.Image:
    """Re-light the backpack boxes to one dark gunmetal grey (keeps the painted detail)."""
    a = np.array(cut).astype(np.float32)
    h, w = a.shape[:2]
    for x0, y0, x1, y1 in rects:
        xs, xe, ys, ye = int(x0 * w), int(x1 * w), int(y0 * h), int(y1 * h)
        blk = a[ys:ye, xs:xe]
        op = blk[..., 3] > 0
        if not op.any():
            continue
        lum = (0.299 * blk[..., 0] + 0.587 * blk[..., 1] + 0.114 * blk[..., 2]) / 255.0
        lo_, hi_ = np.percentile(lum[op], 3), np.percentile(lum[op], 97)
        t = np.clip((lum - lo_) / max(1e-3, hi_ - lo_), 0, 1)
        r = blk[..., 0] / 255.0
        red = (r > 1.6 * blk[..., 1] / 255.0) & (r > 1.6 * blk[..., 2] / 255.0) & (r > 0.30)
        nl = (GUNMETAL_LUM[0] + t * (GUNMETAL_LUM[1] - GUNMETAL_LUM[0])) * 255.0
        keep = ~op | red  # never touch transparent pixels or a red band overlapping the box
        for ch, tint in enumerate((0.96, 1.0, 1.08)):
            blk[..., ch] = np.where(keep, blk[..., ch], np.clip(nl * tint, 0, 255))
        a[ys:ye, xs:xe] = blk
    return Image.fromarray(a.astype(np.uint8))


def band_boost(cut: Image.Image, out_h: int, min_px: float = 2.4) -> Image.Image:
    """Thicken the painted arm bands at full resolution so they survive the 38px reduce
    as >= 2 rows of saturated red (painted bands are ~1 output px and blur to pink)."""
    import cv2
    a = np.array(cut)
    rgb = a[..., :3].astype(np.float32) / 255.0
    r, gg, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    red = (a[..., 3] > 0) & (sat > 0.35) & (r > gg * 1.5) & (r > b * 1.5) & (r > 0.30)
    scale = out_h / cut.height
    target = int(math.ceil(min_px / scale))
    n, lab, stats, _ = cv2.connectedComponentsWithStats(red.astype(np.uint8), connectivity=8)
    min_area = (0.6 / scale) ** 2
    h = a.shape[0]
    for k in range(1, n):
        if stats[k, cv2.CC_STAT_AREA] < min_area:
            continue
        ys, xs = np.nonzero(lab == k)
        for x in np.unique(xs):
            col = ys[xs == x]
            y0, y1 = int(col.min()), int(col.max())
            if y1 - y0 + 1 < target:
                cy = (y0 + y1) // 2
                y0, y1 = max(0, cy - target // 2), min(h - 1, cy + target // 2)
            rows = np.arange(y0, y1 + 1)
            rows = rows[a[rows, x, 3] > 0]
            a[rows, x, :3] = BAND_STRONG
    return Image.fromarray(a)


def strengthen_bands(fr: Image.Image, kind: str = "side") -> Image.Image:
    """Snap arm-band reds to BAND_STRONG.

    Side views (E/W) keep the A-03d rule: at least 2px tall and wide, with a
    darker shade under a 1px strip. Front and oblique views (S, N, SE, SW, NE,
    NW) are thinned to a 1px-tall wrap (at least 2px wide) so the band does
    not read as a red dot on a narrow arm.
    """
    import cv2
    a = np.array(fr)
    r, gg, b, al = (a[..., i].astype(int) for i in range(4))
    distress = np.zeros(al.shape, bool)
    for col in (DISTRESS_ON, DISTRESS_DIM, DISTRESS_CORE):
        distress |= (r == col[0]) & (gg == col[1]) & (b == col[2])
    red = (al > 0) & (r > 90) & (r > gg * 1.8) & (r > b * 1.8) & ~distress
    if not red.any():
        return fr
    a[red, :3] = BAND_STRONG
    lum = 0.299 * r + 0.587 * gg + 0.114 * b
    body = (al > 0) & (lum > 40) & ~red & ~distress  # opaque, not outline
    n, lab, stats, _ = cv2.connectedComponentsWithStats(red.astype(np.uint8), connectivity=8)
    h, w = red.shape
    if kind == "side":
        for k in range(1, n):
            ys, xs = np.nonzero(lab == k)
            if stats[k, cv2.CC_STAT_HEIGHT] < 2:
                for y, x in zip(ys, xs):
                    for ny in (y + 1, y - 1):
                        if 0 <= ny < h and body[ny, x]:
                            a[ny, x, :3] = BAND_SHADE if ny > y else BAND_STRONG
                            body[ny, x] = False
                            break
            if stats[k, cv2.CC_STAT_WIDTH] < 2:
                for y, x in zip(ys, xs):
                    for nx in (x + 1, x - 1):
                        if 0 <= nx < w and body[y, nx]:
                            a[y, nx, :3] = BAND_STRONG
                            body[y, nx] = False
                            break
        return Image.fromarray(a)

    # Front / oblique: keep one horizontal row per component, at least 2px wide.
    orig = np.array(fr)
    for k in range(1, n):
        ys, xs = np.nonzero(lab == k)
        rows, counts = np.unique(ys, return_counts=True)
        keep_y = int(rows[int(np.argmax(counts))])
        # Restore extra rows to neighbouring body colour so the band is 1px tall.
        for y, x in zip(ys, xs):
            if y == keep_y:
                a[y, x, :3] = BAND_STRONG
                continue
            src = None
            for ny in (y + 1, y - 1, y + 2, y - 2):
                if 0 <= ny < h and orig[ny, x, 3] > 0 and not red[ny, x] and not distress[ny, x]:
                    src = orig[ny, x]
                    break
            if src is not None:
                a[y, x] = src
        xs_keep = xs[ys == keep_y]
        if xs_keep.size and xs_keep.max() - xs_keep.min() + 1 < 2:
            x = int(xs_keep[0])
            for nx in (x + 1, x - 1):
                if 0 <= nx < w and (body[keep_y, nx] or a[keep_y, nx, 3] > 0) and not distress[keep_y, nx]:
                    a[keep_y, nx, :3] = BAND_SHADE
                    break
        elif xs_keep.size >= 2:
            # Darker wrap on the outer pixel so a 2-wide strip still reads as a band, not a blob.
            xo = int(xs_keep[np.argmax(np.abs(xs_keep - xs_keep.mean()))])
            a[keep_y, xo, :3] = BAND_SHADE
    return Image.fromarray(a)



# Cool suit ramp (A-03c). Luminance -> cool white / blue-grey / gunmetal. Warm mids are
# what read as skin under the red battle-stations light, so no ramp stop is warm.
SUIT_RAMP = [
    (0.00, (14, 16, 22)),
    (0.18, (34, 39, 49)),     # gunmetal joints / gaps
    (0.34, (58, 68, 84)),
    (0.50, (96, 110, 132)),   # blue-grey panel shade
    (0.66, (146, 162, 184)),
    (0.80, (196, 208, 224)),
    (0.92, (228, 236, 246)),  # cool white
    (1.00, (246, 250, 255)),
]


def _ramp(lv: np.ndarray) -> np.ndarray:
    xs = np.array([s for s, _ in SUIT_RAMP])
    out = np.zeros(lv.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(lv, xs, np.array([c[ch] for _, c in SUIT_RAMP], np.float32))
    return out


def grade(im: Image.Image) -> Image.Image:
    """Map the painting onto the cool suit ramp; keep only true reds (arm bands, lamp).

    The paintings are lit mid-grey with warm pouches and a visible face; at 38px under a
    red point light those warm mids read as flesh. Everything that is not a saturated red
    goes through SUIT_RAMP (lifted mids, kept blacks); reds snap toward BAND_RED.
    """
    a = np.array(im).astype(np.float32)
    rgb = a[..., :3] / 255.0
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    r, g_, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    lum = 0.299 * r + 0.587 * g_ + 0.114 * b
    # Normalise each painting's lighting (the older eva_dir/act paintings are mid-grey,
    # the A-03c ones near white): figure p6 -> 0.10, p94 -> 0.97, then lift mids.
    op = a[..., 3] > 0
    if op.any():
        lo_, hi_ = np.percentile(lum[op], 6), np.percentile(lum[op], 94)
    else:
        lo_, hi_ = 0.06, 0.86
    lv = np.clip(0.10 + (lum - lo_) / max(1e-3, hi_ - lo_) * 0.87, 0, 1)
    # Per-image gamma so the figure's median lands near 0.58: the older, gear-heavy
    # paintings get a strong lift; the A-03c near-white ones are barely touched.
    med = float(np.median(lv[op])) if op.any() else 0.5
    gam = float(np.clip(np.log(0.58) / np.log(max(1e-3, min(0.99, med))), 0.45, 1.0))
    lv = lv ** gam
    out = _ramp(lv)
    red = (sat > 0.42) & (r > g_ * 1.6) & (r > b * 1.6) & (r > 0.30)
    band = np.array(BAND_RED, np.float32)
    shade = np.clip(lum / 0.45, 0.55, 1.15)[..., None]
    out = np.where(red[..., None], np.clip(band * shade, 0, 255), out)
    a[..., :3] = out
    return Image.fromarray(a.astype(np.uint8))


def finish(im: Image.Image, pal: np.ndarray) -> Image.Image:
    im = e.quantize(im, pal)
    im = e.drop_small(im, 3)
    return e.outline(im)


# --------------------------------------------------------------- muzzle offsets
def muzzle_offset(aim: Image.Image, facing: int) -> list[int]:
    a = np.array(aim).astype(int)
    mx, my = -RECOIL[facing][0], -RECOIL[facing][1]
    ox, oy = FW / 2.0, float(FH - 1)
    if facing == 0:
        # A-03d: S fires straight at the camera. The painted barrel runs down between the
        # legs, so its "tip" reads as a flash beside the shins. Put the flash on the
        # barrel's centre line at hip height, in front of the body.
        xs = [x for y in range(FH - 17, FH - 1) for x in range(FW)
              if a[y, x, 3] and abs(x - ox) <= 4 and (0.299 * a[y, x, 0] + 0.587 * a[y, x, 1] + 0.114 * a[y, x, 2]) <= 95]
        cxm = int(round(float(np.median(xs)))) if xs else int(ox)
        return [int(cxm - ox), -15]
    best, bd = None, -1e9
    # A-03d: SE/SW aim toward the camera, so the furthest dark pixel is the low rifle
    # tip beside the legs. Search above the knees only so the flash sits at the barrel.
    ylim = FH - 1 - 17 if facing in (1, 7) else FH - 9
    for y in range(ylim):
        for x in range(FW):
            r, gg, b, al = a[y, x]
            if al == 0:
                continue
            lu = 0.299 * r + 0.587 * gg + 0.114 * b
            if lu > 95:
                continue
            d = (x - ox) * mx + (y - oy) * my
            if d > bd:
                bd, best = d, (x, y)
    if best is None:
        return [int(8 * mx), int(-20 + 8 * my)]
    return [int(best[0] - ox), int(best[1] - oy)]


# ------------------------------------------------------------------- downed pose
def downed_for(cut: Image.Image, facing: int, scale: float) -> Image.Image:
    """Rotate the painted lying body so the head points the way the trooper faced.

    The concept's head points up-right (about -35 deg). West-half facings mirror
    first so the key light stays top-left-ish. The high-angle camera foreshortens
    ground depth, so the result is squashed to 0.8 in Y.
    """
    head = -35.0
    target = FACING_DEG[facing]
    src = cut
    if math.cos(math.radians(target)) < -0.01 or (abs(math.cos(math.radians(target))) <= 0.01 and False):
        src = cut.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        head = 180.0 - head
    rot = target - head
    rot = (rot + 180) % 360 - 180
    hi = src.rotate(-rot, resample=Image.Resampling.BICUBIC, expand=True)
    hi = hi.crop(hi.getbbox())
    lo = e.reduce(hi, scale)
    lo = lo.resize((lo.width, max(1, int(round(lo.height * 0.8)))), Image.Resampling.NEAREST)
    # Keep inside the frame with room for the outline.
    if lo.width > FW - 2 or lo.height > FH - 4:
        f = min((FW - 2) / lo.width, (FH - 4) / lo.height)
        lo = lo.resize((max(1, int(lo.width * f)), max(1, int(lo.height * f))), Image.Resampling.NEAREST)
    fr = blank()
    fr.alpha_composite(lo, ((FW - lo.width) // 2, FH - lo.height - 2))
    return fr


# ------------------------------------------------------------------------- walk
def swap_legs(im: Image.Image, split: float = 0.68) -> Image.Image:
    """Other-foot key: mirror the lower legs about the midpoint of the footprint (not the
    torso centre) so the stride stays under the body."""
    a = np.array(im)
    op = a[..., 3] > 0
    ys, xs = np.nonzero(op)
    y0, y1 = ys.min(), ys.max()
    cut = y0 + int((y1 - y0 + 1) * split)
    feet = np.nonzero(op[max(cut, y1 - 4):y1 + 1].any(axis=0))[0]
    axis = (feet.min() + feet.max()) / 2.0
    out = a.copy()
    out[cut:] = 0
    for y in range(cut, a.shape[0]):
        for x in range(a.shape[1]):
            if not op[y, x]:
                continue
            nx = int(round(2 * axis - x))
            if not (feet.min() - 2 <= x <= feet.max() + 2):
                out[y, x] = a[y, x]  # rifle tip / pouch outside the footprint stays put
                continue
            if 0 <= nx < a.shape[1] and out[y, nx, 3] == 0:
                out[y, nx] = a[y, x]
    # Fill 1px seams left by rounding with the pixel to the left.
    for y in range(cut, a.shape[0]):
        for x in range(1, a.shape[1] - 1):
            if out[y, x, 3] == 0 and out[y, x - 1, 3] and out[y, x + 1, 3]:
                out[y, x] = out[y, x - 1]
    return g.drop_specks(Image.fromarray(out).copy(), min_size=6)


# Lift-step table for directions without a painted stride:
# (lift left, lift right, upper-body drop). Frames 2 and 5 are the passing pose.
LIFT_STEPS = [(2, 0, 0), (1, 0, 1), (0, 0, 0), (0, 2, 0), (0, 1, 1), (0, 0, 0)]


def walk_lift(idle: Image.Image, frame: int, facing: int, split: float = 0.70) -> Image.Image:
    """Walk over a direction's own idle: the stepping shin lifts (and moves 1px along the
    facing's screen x), the torso dips 1px on the recoil frames. Replaces the A-03c
    shin-offset in-betweens, which tore the oblique legs into hollow hooks."""
    a = np.array(idle)
    op = a[..., 3] > 0
    ys, _xs = np.nonzero(op)
    y0, y1 = ys.min(), ys.max()
    cut = y0 + int((y1 - y0 + 1) * split)
    # Split between the legs: the emptiest column of the leg band (ties -> centre).
    cols = op[cut:y1 + 1].sum(axis=0)
    span = np.nonzero(cols)[0]
    lo_, hi_ = span.min() + 2, span.max() - 2
    mid = (span.min() + span.max()) / 2.0
    cx = min(range(lo_, hi_ + 1), key=lambda x: (cols[x], abs(x - mid))) if hi_ > lo_ else int(mid)
    fx = int(np.sign(round(math.cos(math.radians(FACING_DEG[facing])), 3)))
    ll, rl, drop = LIFT_STEPS[frame % 6]
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    legs = a[cut:].copy()
    for lift, x0, x1 in ((ll, 0, cx), (rl, cx, w)):
        dx = fx if lift == 2 else 0
        part = np.zeros_like(legs)
        part[:, x0:x1] = legs[:, x0:x1]
        for y in range(part.shape[0]):
            ty = cut + y - lift
            for x in range(x0, x1):
                if part[y, x, 3] == 0:
                    continue
                tx = x + dx
                if 0 <= ty < h and 0 <= tx < w:
                    out[ty, tx] = part[y, x]
    upper = a[:cut]
    for y in range(cut):
        ty = y + drop
        row = upper[y]
        m = row[:, 3] > 0
        out[ty, m] = row[m]
    return g.drop_specks(Image.fromarray(out).copy(), min_size=3)


def walk_cycle(contact: Image.Image, passing: Image.Image) -> list[Image.Image]:
    """6-frame walk from painted contact and passing keys (E, S or N).

    0 contact A | 1 recoil A | 2 passing A (1px up) | 3 contact B | 4 recoil B | 5 passing B.
    B frames swap the legs (lower legs mirrored about the hip), so each painted key
    serves both feet.
    """
    contact_b = swap_legs(contact)
    passing_b = swap_legs(passing)

    def recoil(c: Image.Image, lead_left: bool) -> Image.Image:
        left, right, thigh, _cx = g._shin_halves(c)
        if lead_left:
            return g._replant(c, left, right, thigh, 1, -1, 1, 0, -1)
        return g._replant(c, left, right, thigh, -1, 1, 0, 1, -1)

    return [contact, recoil(contact, True), shifted(passing, 0, -1),
            contact_b, recoil(contact_b, False), shifted(passing_b, 0, -1)]


# Helmet + chest region used to lock a walk cycle to that facing's idle.
TORSO_HIP = 0.58


def torso_metrics(im: Image.Image, hip_frac: float = TORSO_HIP) -> dict:
    """Helmet+chest width and anchors. Width is the max x-span in the mid-torso
    band (35–85% of the upper 58%). helmet_cx is the midpoint of the top 45%."""
    a = np.array(im)
    op = a[..., 3] > 0
    ys, xs = np.nonzero(op)
    if ys.size == 0:
        return {"width": 0, "cx": FW / 2.0, "helmet_cx": FW / 2.0, "y0": 0, "hip": 0, "y1": 0}
    y0, y1 = int(ys.min()), int(ys.max())
    hip = y0 + int((y1 - y0 + 1) * hip_frac)
    h_reg = max(1, hip - y0)
    mid0 = y0 + int(h_reg * 0.35)
    mid1 = max(mid0 + 1, y0 + int(h_reg * 0.85))
    cols = np.nonzero(op[mid0:mid1].any(axis=0))[0]
    if cols.size:
        width = int(cols.max() - cols.min() + 1)
        cx = 0.5 * (float(cols.min()) + float(cols.max()))
    else:
        width, cx = 0, FW / 2.0
    helm = op[y0:max(y0 + 1, y0 + int(h_reg * 0.45))]
    hcols = np.nonzero(helm.any(axis=0))[0]
    helmet_cx = 0.5 * (float(hcols.min()) + float(hcols.max())) if hcols.size else cx
    return {"width": width, "cx": cx, "helmet_cx": helmet_cx, "y0": y0, "hip": hip, "y1": y1}


def _adjust_width_columns(im: Image.Image, at: int, n: int) -> Image.Image:
    """n>0 duplicates column `at` n times (right half shifts right, then cropped).
    n<0 deletes |n| columns starting at `at` (right half shifts left, then padded)."""
    a = np.array(im)
    h, w, _ = a.shape
    at = max(0, min(w - 1, at))
    if n > 0:
        col = a[:, at:at + 1]
        mid = np.repeat(col, n, axis=1)
        a2 = np.concatenate([a[:, :at + 1], mid, a[:, at + 1:]], axis=1)
        a2 = a2[:, :w]
        return Image.fromarray(a2)
    if n < 0:
        drop = min(-n, w - 1)
        keep = np.ones(w, dtype=bool)
        for i in range(drop):
            keep[min(at + i, w - 1)] = False
        a2 = a[:, keep]
        pad = w - a2.shape[1]
        if pad > 0:
            a2 = np.concatenate([a2, np.zeros((h, pad, 4), dtype=a2.dtype)], axis=1)
        return Image.fromarray(a2)
    return im


def normalize_torso_width(im: Image.Image, target_w: int) -> Image.Image:
    st = torso_metrics(im)
    if st["width"] == 0 or st["width"] == target_w:
        return im
    diff = target_w - st["width"]
    at = int(round(st["cx"]))
    if abs(diff) == 1:
        return _adjust_width_columns(im, at, diff)
    # 2px+ (E/W contact vs idle): X-only nearest scale around the torso centre.
    scale = target_w / st["width"]
    cx = st["cx"]
    inv = (1.0 / scale, 0.0, cx - cx / scale, 0.0, 1.0, 0.0)
    return im.transform((FW, FH), Image.Transform.AFFINE, inv, resample=Image.Resampling.NEAREST)


def iround(x: float) -> int:
    """Half-up (avoid Python banker's rounding of 0.5 to 0)."""
    return int(np.floor(x + 0.5)) if x >= 0 else int(np.ceil(x - 0.5))


def _extend_helmet(im: Image.Image, toward: float) -> Image.Image:
    """Add 1px on one helmet edge so helmet_cx can land on a half-pixel target."""
    st = torso_metrics(im)
    a = np.array(im)
    y0, hip = st["y0"], st["hip"]
    h_reg = max(1, hip - y0)
    y1h = max(y0 + 1, y0 + int(h_reg * 0.35))
    cols = np.nonzero(a[y0:y1h, :, 3].any(axis=0))[0]
    if cols.size == 0:
        return im
    if toward > 0:
        x = int(cols.max())
        if x + 1 < FW:
            for y in range(y0, y1h):
                if a[y, x, 3] > 0 and a[y, x + 1, 3] == 0:
                    a[y, x + 1] = a[y, x]
    else:
        x = int(cols.min())
        if x - 1 >= 0:
            for y in range(y0, y1h):
                if a[y, x, 3] > 0 and a[y, x - 1, 3] == 0:
                    a[y, x - 1] = a[y, x]
    return Image.fromarray(a)


def lock_torso(im: Image.Image, ref: Image.Image, bob: int = 0) -> Image.Image:
    """Match helmet+chest width and helmet X/Y to the reference (usually idle).

    Recoil bob is a +1px downward shift of the whole figure. A 1px sole may
    clip the frame bottom; that is preferred to dropping the bob.
    """
    rst = torso_metrics(ref)
    out = normalize_torso_width(im, rst["width"])
    st = torso_metrics(out)
    dx = iround(rst["helmet_cx"] - st["helmet_cx"])
    if dx:
        out = shifted(out, dx, 0)
        st = torso_metrics(out)
    err = rst["helmet_cx"] - st["helmet_cx"]
    if abs(err) >= 0.4:
        out = _extend_helmet(out, err)
        st = torso_metrics(out)
        dx2 = iround(rst["helmet_cx"] - st["helmet_cx"])
        if dx2:
            out = shifted(out, dx2, 0)
            st = torso_metrics(out)
    dy = iround((rst["y0"] + bob) - st["y0"])
    if st["y0"] + dy < 0:
        dy = -st["y0"]
    if dy:
        out = shifted(out, 0, dy)
    out = g.drop_specks(out, min_size=3)
    st = torso_metrics(out)
    if rst["width"] > 0 and st["width"] != rst["width"]:
        out = normalize_torso_width(out, rst["width"])
        st = torso_metrics(out)
        dx3 = iround(rst["helmet_cx"] - st["helmet_cx"])
        if dx3:
            out = shifted(out, dx3, 0)
        out = g.drop_specks(out, min_size=3)
    return lock_chest(out, ref)


def lock_chest(im: Image.Image, ref: Image.Image) -> Image.Image:
    """A-05 leftover: the helmet is locked, but a frame can still lean its chest 1px off the
    reference (S recoil: chest cx 24 vs 23). Shift the chest band (35% of the upper body down
    to the hip) by that whole pixel. The helmet and the legs stay, so the lean is a 1px step
    at each end of the band."""
    rst = torso_metrics(ref)
    st = torso_metrics(im)
    dx = iround(rst["cx"] - st["cx"])
    if dx == 0 or abs(rst["cx"] - st["cx"]) < 1.0:
        return im
    a = np.array(im)
    h_reg = max(1, st["hip"] - st["y0"])
    top = st["y0"] + int(h_reg * 0.35)
    out = a.copy()
    for y in range(top, st["hip"]):
        row = np.zeros_like(a[y])
        for x in range(FW):
            if a[y, x, 3] and 0 <= x + dx < FW:
                row[x + dx] = a[y, x]
        out[y] = row
    res = Image.fromarray(out)
    st2 = torso_metrics(res)
    if st2["width"] != rst["width"] or abs(rst["helmet_cx"] - st2["helmet_cx"]) > 0.51:
        return im
    return res


def knee_orphans(im: Image.Image, split: float = 0.68) -> int:
    """Opaque pixels in the knee band (leg cut +-2 rows) with nothing opaque above them."""
    a = np.array(im)[..., 3] > 0
    ys = np.nonzero(a.any(axis=1))[0]
    if ys.size == 0:
        return 0
    y0, y1 = int(ys.min()), int(ys.max())
    cut = y0 + int((y1 - y0 + 1) * split)
    n = 0
    for y in range(max(1, cut - 2), min(FH, cut + 3)):
        for x in range(1, FW - 1):
            if a[y, x] and not a[y - 1, x - 1:x + 2].any():
                n += 1
    return n


def stitch_knee(im: Image.Image, split: float = 0.68) -> Image.Image:
    """A-05 leftover: swapped or replanted lower legs can start one row away from the thigh,
    leaving a 1px gap (knee seam). Copy the orphan pixel up one row when the row above that
    touches the thigh, so the leg reads as one piece."""
    a = np.array(im)
    ys = np.nonzero((a[..., 3] > 0).any(axis=1))[0]
    if ys.size == 0:
        return im
    y0, y1 = int(ys.min()), int(ys.max())
    cut = y0 + int((y1 - y0 + 1) * split)
    for _ in range(3):  # a gap can be 2-3 rows deep; each pass closes one row
        op = a[..., 3] > 0
        out = a.copy()
        changed = False
        for y in range(max(2, cut - 2), min(FH, cut + 3)):
            for x in range(1, FW - 1):
                if op[y, x] and not op[y - 1, x - 1:x + 2].any() and op[y - 2, x - 1:x + 2].any():
                    out[y - 1, x] = a[y, x]
                    changed = True
        a = out
        if not changed:
            break
    return Image.fromarray(a)


def lock_walk_cycle(frames: list[Image.Image], idle: Image.Image) -> list[Image.Image]:
    """Lock all 6 walk frames to idle; recoil frames (1, 4) may bob 1px down. Knee seams
    are stitched last, so the torso lock never moves them."""
    return [stitch_knee(lock_torso(fr, idle, bob=1 if i in (1, 4) else 0))
            for i, fr in enumerate(frames)]


def widen_stance(im: Image.Image, px: int = 1, split: float = 0.68) -> Image.Image:
    """Push the left foot left and the right foot right by `px` (lower legs only)."""
    a = np.array(im)
    op = a[..., 3] > 0
    ys = np.nonzero(op)[0]
    if ys.size == 0:
        return im
    y0, y1 = int(ys.min()), int(ys.max())
    cut = y0 + int((y1 - y0 + 1) * split)
    legs = op[cut:]
    cols = np.nonzero(legs.any(axis=0))[0]
    if cols.size < 2:
        return im
    mid = range(int(cols.min()) + 1, int(cols.max()))
    if not mid:
        return im
    splitx = min(mid, key=lambda x: int(legs[:, x].sum()))
    out = a.copy()
    left = out[cut:, :splitx].copy()
    right = out[cut:, splitx:].copy()
    out[cut:] = 0
    h, w = out.shape[:2]

    def paste(band: np.ndarray, xoff: int) -> None:
        bh, bw = band.shape[:2]
        for y in range(bh):
            yy = cut + y
            if not (0 <= yy < h):
                continue
            for x in range(bw):
                if band[y, x, 3] == 0:
                    continue
                xx = x + xoff
                if 0 <= xx < w:
                    out[yy, xx] = band[y, x]

    paste(left, -px)
    paste(right, splitx + px)
    return Image.fromarray(out)


def report_torso(label: str, idle: Image.Image, frames: list[Image.Image]) -> dict:
    """Print width / helmet_cx / y0 per walk frame vs idle; return the numbers."""
    iref = torso_metrics(idle)
    rows = []
    for i, fr in enumerate(frames):
        st = torso_metrics(fr)
        rows.append(st)
        print(f"  {label} walk{i}: w={st['width']} cx={st['cx']:.1f} "
              f"hcx={st['helmet_cx']:.1f} y0={st['y0']} "
              f"(idle w={iref['width']} hcx={iref['helmet_cx']:.1f} y0={iref['y0']})")
    widths = [r["width"] for r in rows]
    hcx = [r["helmet_cx"] for r in rows]
    y0s = [r["y0"] for r in rows]
    rec = [r["y0"] for i, r in enumerate(rows) if i in (1, 4)]
    plant = [r["y0"] for i, r in enumerate(rows) if i not in (1, 4)]
    print(f"  {label} SPAN width={max(widths)-min(widths)} "
          f"hcx={max(hcx)-min(hcx):.1f} y0={max(y0s)-min(y0s)} "
          f"(plant y0={plant} recoil y0={rec})")
    return {"idle": iref, "frames": rows,
            "width_span": max(widths) - min(widths),
            "hcx_span": max(hcx) - min(hcx),
            "y0_span": max(y0s) - min(y0s)}


# ------------------------------------------------------------------------- main

def exaggerate_pass(contact: Image.Image, passing: Image.Image, px: int = 1) -> Image.Image:
    """If the passing pose's feet are almost on top of the contact pose, push
    the lifted foot 1px further from the planted one so the stride reads at 1x.
    """
    ca, pa = np.array(contact), np.array(passing)
    h, w = pa.shape[:2]
    y0 = int(h * 0.68)

    def feet(a):
        op = a[y0:, :, 3] > 0
        cols = np.nonzero(op.any(axis=0))[0]
        if cols.size < 2:
            return None
        # Split at the emptiest column between the first and last foot pixel.
        mid = range(int(cols.min()) + 1, int(cols.max()))
        if not mid:
            return None
        split = min(mid, key=lambda x: int(op[:, x].sum()))
        left, right = cols[cols < split], cols[cols >= split]
        if left.size == 0 or right.size == 0:
            return None
        return int(left.min()), int(left.max()), int(right.min()), int(right.max())

    cf, pf = feet(ca), feet(pa)
    if cf is None or pf is None:
        return passing
    cgap = min(cf[2] - cf[1], cf[3] - cf[0])
    pgap = min(pf[2] - pf[1], pf[3] - pf[0])
    # Also compare the height of the higher foot (lifted).
    def lift(a, box):
        # box is l0,l1,r0,r1; return (side, min_y_of_that_foot)
        ly = np.nonzero(a[y0:, box[0]:box[1] + 1, 3].any(axis=1))[0]
        ry = np.nonzero(a[y0:, box[2]:box[3] + 1, 3].any(axis=1))[0]
        if ly.size == 0 or ry.size == 0:
            return "l", 0
        return ("l", int(ly.min())) if ly.min() < ry.min() else ("r", int(ry.min()))

    side, plift = lift(pa, pf)
    _cs, clift = lift(ca, cf)
    # Exaggeration is only needed when the passing gap/lift is tiny.
    if pgap >= cgap + 2 and plift + 1 < clift:
        return passing
    out = pa.copy()
    # Shift the lifted foot 1px outward and, if it is already off the baseline, 1px down (more lift).
    if side == "l":
        x0, x1 = pf[0], pf[1]
        dx = -px
    else:
        x0, x1 = pf[2], pf[3]
        dx = px
    foot = out[y0:, x0:x1 + 1].copy()
    out[y0:, x0:x1 + 1] = 0
    dest_x = max(0, min(w - foot.shape[1], x0 + dx))
    dest_y = y0  # keep contact with the cut; lift is already in the painting
    # If the foot sits on the same row as the planted foot, drop the sliver 1px (visual lift
    # at 1x is a lower, more separated shoe, not a raised knee).
    planted_bottom = h - 1
    # Move outward only.
    out[y0:, dest_x:dest_x + foot.shape[1]] = np.where(
        foot[..., 3:4] > 0, foot, out[y0:, dest_x:dest_x + foot.shape[1]]
    )
    return Image.fromarray(out)


def load(name: str) -> Image.Image:
    return e.cutout(str(SRC / f"{name}.jpg"))


def largest_only(cut: Image.Image) -> Image.Image:
    """Keep the biggest opaque blob (drop the rifle lying beside a downed body)."""
    import cv2
    a = np.array(cut)
    m = (a[..., 3] > 0).astype(np.uint8)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m, connectivity=8)
    if n <= 2:
        return cut
    big = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    a[lab != big, 3] = 0
    im = Image.fromarray(a)
    return im.crop(im.getbbox())


# Facing -> (downed painting, extra rotation deg (clockwise on screen), mirror).
# Rule 3 (PR #31): the head points the way the trooper faced. Separate paintings for
# S/N/E/NE; SE is headE turned 45 deg clockwise (smallest turn); west half mirrors.
DOWNED_MAP = {
    "S": ("headS", 0.0, False),
    "SE": ("headE", 45.0, False),
    "E": ("headE", 0.0, False),
    "NE": ("headNE", 0.0, False),
    "N": ("headN", 0.0, False),
    "NW": ("headNE", 0.0, True),
    "W": ("headE", 0.0, True),
    "SW": ("headE", 45.0, True),
}
DOWN_LONG = 36  # longest side of a lying body, px (standing figure is 38)


def downed_from(cut: Image.Image, rot: float, mirror: bool) -> Image.Image:
    src = cut
    if rot:
        src = src.rotate(-rot, resample=Image.Resampling.BICUBIC, expand=True)
        src = src.crop(src.getbbox())
    lo = e.reduce(src, DOWN_LONG / max(src.width, src.height))
    if lo.width > FW - 2 or lo.height > FH - 3:
        f = min((FW - 2) / lo.width, (FH - 3) / lo.height)
        lo = e.reduce(src, f * DOWN_LONG / max(src.width, src.height))
    fr = blank()
    fr.alpha_composite(lo, ((FW - lo.width) // 2, FH - lo.height - 2))
    return g.mirror(fr) if mirror else fr


def main() -> None:
    # A-03d: idle and walk come from the new concepts; packs re-lit to gunmetal.
    def load_pack(name: str) -> Image.Image:
        return band_boost(gunmetal_pack(load(name), PACK_RECTS[name]), STAND_H, band_min_px(name))

    cuts = {d: load_pack(f"eva_idle_{d}") for d in ("S", "SE", "E", "NE", "N")}
    walk_c = load_pack("eva_walkE_contact")
    walk_p = load_pack("eva_walkE_passing")
    walk_s_c = load_pack("eva_walkS_contact")
    walk_s_p = load_pack("eva_walkS_passing")
    walk_n_c = load_pack("eva_walkN_contact")
    walk_n_p = load_pack("eva_walkN_passing")
    walk_se_c = load_pack("eva_walkSE_contact")
    walk_se_p = load_pack("eva_walkSE_passing")
    walk_ne_c = load_pack("eva_walkNE_contact")
    # The NE contact painting is turned more toward east (rifle on the right).
    # Flip it so the rifle and pack sit on the same side as idle NE and the
    # passing painting; torso lock then matches idle NE.
    walk_ne_c = walk_ne_c.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    walk_ne_p = load_pack("eva_walkNE_passing")
    reload_e = band_boost(gunmetal_pack(load("eva_act_reloadE"), PACK_RECTS["eva_act_reloadE"]), ACTION_H, band_min_px("eva_act_reloadE"))
    # Per-direction aim paintings (A-03c). E is the fire painting. Flashes are stripped.
    def prep(name: str, cut: Image.Image, h: int) -> Image.Image:
        return band_boost(gunmetal_pack(cut, PACK_RECTS.get(name, [])), h, band_min_px(name))

    aim_cut = {
        "S": prep("eva_aim_S", load("eva_aim_S"), ACTION_H),
        "SE": prep("eva_aim_SE", e.strip_flash(load("eva_aim_SE"))[0], ACTION_H),
        "E": prep("eva_act_fireE", e.strip_flash(load("eva_act_fireE"))[0], ACTION_H),
        "NE": prep("eva_aim_NE", load("eva_aim_NE"), ACTION_H),
        "N": prep("eva_aim_N", load("eva_aim_N"), ACTION_H),
    }
    down_cut = {k: largest_only(load(f"eva_downed_{k}")) for k in ("headS", "headN", "headE", "headNE")}

    # Idle, raw (unquantized) 48x40 frames.
    idle_raw: list[Image.Image] = [None] * 8  # type: ignore[list-item]
    for d in ("S", "SE", "E", "NE", "N"):
        idle_raw[DIRS.index(d)] = frame_from(fit_height(cuts[d], STAND_H))
    idle_raw[5] = g.mirror(idle_raw[3])  # NW <- NE
    idle_raw[6] = g.mirror(idle_raw[2])  # W <- E
    idle_raw[7] = g.mirror(idle_raw[1])  # SW <- SE
    stride_e = frame_from(fit_height(walk_c, STAND_H))
    passing_e = frame_from(fit_height(walk_p, STAND_H))
    stride_s = frame_from(fit_height(walk_s_c, STAND_H))
    passing_s = frame_from(fit_height(walk_s_p, STAND_H))
    passing_s = exaggerate_pass(stride_s, passing_s)
    stride_n = frame_from(fit_height(walk_n_c, STAND_H))
    passing_n = frame_from(fit_height(walk_n_p, STAND_H))
    stride_se = frame_from(fit_height(walk_se_c, STAND_H))
    passing_se = frame_from(fit_height(walk_se_p, STAND_H))
    stride_ne = frame_from(fit_height(walk_ne_c, STAND_H))
    passing_ne = frame_from(fit_height(walk_ne_p, STAND_H))
    reload_pose_e = frame_from(e.reduce(reload_e, ACTION_H / reload_e.height))
    aim_raw: list[Image.Image] = [None] * 8  # type: ignore[list-item]
    for d, cut in aim_cut.items():
        aim_raw[DIRS.index(d)] = frame_from(fit_height(cut, ACTION_H))
    aim_raw[5] = g.mirror(aim_raw[3])  # NW <- NE
    aim_raw[6] = g.mirror(aim_raw[2])  # W <- E
    aim_raw[7] = g.mirror(aim_raw[1])  # SW <- SE
    down_raw = [downed_from(down_cut[DOWNED_MAP[d][0]], DOWNED_MAP[d][1], DOWNED_MAP[d][2]) for d in DIRS]

    # Cool grade everything, then one shared palette plus fixed signal colours.
    idle_raw = [grade(f) for f in idle_raw]
    aim_raw = [grade(f) for f in aim_raw]
    down_raw = [grade(f) for f in down_raw]
    stride_e, passing_e, reload_pose_e = grade(stride_e), grade(passing_e), grade(reload_pose_e)
    stride_s, passing_s = grade(stride_s), grade(passing_s)
    stride_n, passing_n = grade(stride_n), grade(passing_n)
    stride_se, passing_se = grade(stride_se), grade(passing_se)
    stride_ne, passing_ne = grade(stride_ne), grade(passing_ne)
    keys = idle_raw + aim_raw + down_raw + [
        stride_e, passing_e, stride_s, passing_s, stride_n, passing_n,
        stride_se, passing_se, stride_ne, passing_ne, reload_pose_e,
    ]
    pal = e.build_palette(keys, 24)
    ramp_fixed = np.array([c for _, c in SUIT_RAMP], np.uint8)
    pal = np.vstack([pal, ramp_fixed,
                     np.array([e.OUTLINE, BAND_RED, BAND_STRONG, BAND_SHADE, DISTRESS_ON, DISTRESS_DIM, DISTRESS_CORE], np.uint8)])

    idle = [finish(f, pal) for f in idle_raw]
    aim = [finish(f, pal) for f in aim_raw]
    stride_q = finish(stride_e, pal)
    passing_q = finish(passing_e, pal)
    stride_sq, passing_sq = finish(stride_s, pal), finish(passing_s, pal)
    stride_nq, passing_nq = finish(stride_n, pal), finish(passing_n, pal)
    stride_seq, passing_seq = finish(stride_se, pal), finish(passing_se, pal)
    stride_neq, passing_neq = finish(stride_ne, pal), finish(passing_ne, pal)
    reload_q = finish(reload_pose_e, pal)
    # A-03f: lengthen the short S contact stride by 1px before building the cycle.
    stride_sq = widen_stance(stride_sq, 1)

    rows: list[list[Image.Image]] = []
    rows.append(idle)
    # Walk: painted 6-frame cycles for S, SE, E, NE, N; W/SW/NW are mirrors.
    # Each cycle is torso-locked to that facing's idle (1px bob on recoil).
    walk_e = lock_walk_cycle(walk_cycle(stride_q, passing_q), idle[2])
    walk_s = lock_walk_cycle(walk_cycle(stride_sq, passing_sq), idle[0])
    walk_n = lock_walk_cycle(walk_cycle(stride_nq, passing_nq), idle[4])
    walk_se = lock_walk_cycle(walk_cycle(stride_seq, passing_seq), idle[1])
    walk_ne = lock_walk_cycle(walk_cycle(stride_neq, passing_neq), idle[3])
    print("torso lock AFTER:")
    report_torso("S", idle[0], walk_s)
    report_torso("SE", idle[1], walk_se)
    report_torso("E", idle[2], walk_e)
    report_torso("NE", idle[3], walk_ne)
    report_torso("N", idle[4], walk_n)
    for i in range(6):
        row = []
        for c in range(8):
            if c == 0:
                row.append(walk_s[i])
            elif c == 1:
                row.append(walk_se[i])
            elif c == 2:
                row.append(walk_e[i])
            elif c == 3:
                row.append(walk_ne[i])
            elif c == 4:
                row.append(walk_n[i])
            elif c == 5:
                row.append(g.mirror(walk_ne[i]))
            elif c == 6:
                row.append(g.mirror(walk_e[i]))
            else:
                row.append(g.mirror(walk_se[i]))
        rows.append(row)
    rows.append(aim)
    # Fire: 3 frames, k = 3, 2, 1 px kick, from each direction's own aim painting.
    fire = [[recoil_frame(aim[c], c, k) for c in range(8)] for k in (3, 2, 1)]
    rows.extend(fire)
    # Reload: 6 frames. E/W use the reload painting; others crouch over their aim pose
    # (rifle stays in the hands instead of the idle carry).
    for i in range(6):
        row = []
        for c in range(8):
            if c in (2, 6):
                base = aim[2]
                rp = reload_q
                seq = [shifted(base, 0, 1), rp, shifted(rp, 0, 1), shifted(rp, 0, 1), rp, shifted(base, -1, 0)]
                fr = seq[i]
                row.append(g.mirror(fr) if c == 6 else fr)
            else:
                b = aim[c]
                seq = [shifted(b, 0, 1), crouch(b, 0.9), crouch(b, 0.85), shifted(crouch(b, 0.85), 0, 1),
                       crouch(b, 0.9), b]
                row.append(seq[i])
        rows.append(row)
    rows.append([flinch_frame(aim[c], c, 3) for c in range(8)])
    rows.append([flinch_frame(aim[c], c, 1) for c in range(8)])
    # Kneel: wounded crouch over the aim pose.
    rows.append([crouch(aim[c], 0.8) for c in range(8)])
    rows.append([crouch(aim[c], 0.55) for c in range(8)])
    lying = [finish(f, pal) for f in down_raw]
    rows.append([lamp(f, True) for f in lying])
    rows.append([lamp(breathe(f), False) for f in lying])

    # Arm bands: side views stay 2px tall; front/oblique views are a 1px wrap.
    for r in range(len(rows) - 2):
        rows[r] = [strengthen_bands(f, KIND[c]) for c, f in enumerate(rows[r])]

    sheet = Image.new("RGBA", (FW * 8, FH * len(rows)), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for c, fr in enumerate(row):
            sheet.alpha_composite(fr, (c * FW, r * FH))
    SHEET_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHEET_PATH)
    print("wrote", SHEET_PATH, sheet.size)

    muzzle = {DIRS[c]: muzzle_offset(aim[c], c) for c in range(8)}
    data = json.loads(MANIFEST.read_text())
    s = data["sheets"]["soldier"]
    s["sources"] = [
        "art/source_ai/eva_idle_S.jpg", "art/source_ai/eva_idle_SE.jpg", "art/source_ai/eva_idle_E.jpg",
        "art/source_ai/eva_idle_NE.jpg", "art/source_ai/eva_idle_N.jpg",
        "art/source_ai/eva_walkE_contact.jpg", "art/source_ai/eva_walkE_passing.jpg",
        "art/source_ai/eva_walkS_contact.jpg", "art/source_ai/eva_walkS_passing.jpg",
        "art/source_ai/eva_walkN_contact.jpg", "art/source_ai/eva_walkN_passing.jpg",
        "art/source_ai/eva_walkSE_contact.jpg", "art/source_ai/eva_walkSE_passing.jpg",
        "art/source_ai/eva_walkNE_contact.jpg", "art/source_ai/eva_walkNE_passing.jpg",
        "art/source_ai/eva_act_fireE.jpg",
        "art/source_ai/eva_act_reloadE.jpg",
        "art/source_ai/eva_aim_S.jpg", "art/source_ai/eva_aim_SE.jpg",
        "art/source_ai/eva_aim_NE.jpg", "art/source_ai/eva_aim_N.jpg",
        "art/source_ai/eva_downed_headS.jpg", "art/source_ai/eva_downed_headN.jpg",
        "art/source_ai/eva_downed_headE.jpg", "art/source_ai/eva_downed_headNE.jpg",
    ]
    s["suit"] = "cool_white_a03f"
    s["backpack"] = "gunmetal"
    s["design"] = "eva_assault_trooper"
    s["muzzle"] = muzzle
    s["distress_lamp"] = True
    MANIFEST.write_text(json.dumps(data, indent=2) + "\n")
    print("muzzle", muzzle)
    previews(sheet)


def four(im: Image.Image, k: int = 4) -> Image.Image:
    return im.resize((im.width * k, im.height * k), Image.Resampling.NEAREST)


def previews(sheet: Image.Image) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    bg = (24, 26, 30, 255)
    labels = ["idle"] + [f"walk{i}" for i in range(6)] + ["aim", "fire0", "fire1", "fire2"] + \
        [f"reload{i}" for i in range(6)] + ["flinch0", "flinch1", "kneel0", "kneel1", "down0", "down1"]
    # Contact sheet 2x with labels.
    k = 2
    cs = Image.new("RGBA", (90 + sheet.width * k, 20 + sheet.height * k), bg)
    d = ImageDraw.Draw(cs)
    for c, n in enumerate(DIRS):
        g._label(d, (90 + c * FW * k + 4, 4), n)
    for r, n in enumerate(labels):
        g._label(d, (4, 20 + r * FH * k + FH * k // 2 - 6), n)
    cs.alpha_composite(four(sheet, k), (90, 20))
    cs.save(PREVIEW / "contact-sheet-2x.png")

    def strip(rows: list[int], col: int, name: str, title: str) -> None:
        im = Image.new("RGBA", (8 + len(rows) * FW * 4, FH * 4 + 24), bg)
        dd = ImageDraw.Draw(im)
        g._label(dd, (8, 2), title)
        for i, r in enumerate(rows):
            im.alpha_composite(four(sheet.crop((col * FW, r * FH, (col + 1) * FW, (r + 1) * FH))), (4 + i * FW * 4, 20))
        im.save(PREVIEW / name)

    strip([7, 8, 9, 10], 2, "anim-fire-E-4x.png", "E aim + fire 0-2 (3/2/1 px kick)")
    strip([7, 8, 9, 10], 1, "anim-fire-SE-4x.png", "SE aim + fire 0-2")
    strip(list(range(11, 17)), 2, "anim-reload-E-4x.png", "E reload 0-5")
    strip([17, 18, 19, 20, 21, 22], 2, "anim-downed-E-4x.png", "E flinch, kneel, downed")
    for r, name, title in ((0, "sheet-idle-8dir-4x.png", "idle 8 dirs"),
                           (21, "sheet-downed-8dir-4x.png", "downed 8 dirs (own paintings, lamp on)"),
                           (7, "sheet-aim-8dir-4x.png", "aim 8 dirs (own paintings S SE E NE N; W SW NW mirror)"),
                           (8, "sheet-fire0-8dir-4x.png", "fire0 8 dirs")):
        im = Image.new("RGBA", (8 + 8 * FW * 4, FH * 4 + 24), bg)
        dd = ImageDraw.Draw(im)
        g._label(dd, (8, 2), title)
        for c in range(8):
            im.alpha_composite(four(sheet.crop((c * FW, r * FH, (c + 1) * FW, (r + 1) * FH))), (4 + c * FW * 4, 20))
        im.save(PREVIEW / name)
    # Walk 8 dirs x 6 frames, 4x.
    wk = Image.new("RGBA", (90 + 8 * FW * 4, 24 + 6 * FH * 4), bg)
    dd = ImageDraw.Draw(wk)
    for c, n in enumerate(DIRS):
        g._label(dd, (90 + c * FW * 4 + 8, 4), n)
    for i in range(6):
        g._label(dd, (4, 24 + i * FH * 4 + FH * 2 - 6), f"walk{i}")
        for c in range(8):
            wk.alpha_composite(four(sheet.crop((c * FW, (1 + i) * FH, (c + 1) * FW, (2 + i) * FH))),
                               (90 + c * FW * 4, 24 + i * FH * 4))
    wk.save(PREVIEW / "sheet-walk-8dir-4x.png")
    # Before / after: idle + walk rows of the previous sheet next to the new one, 2x.
    if BEFORE.exists():
        old = Image.open(BEFORE).convert("RGBA")
        k = 2
        pw, ph = 8 * FW * k, 7 * FH * k
        ba = Image.new("RGBA", (70 + 2 * pw + 24, 24 + ph), bg)
        dd = ImageDraw.Draw(ba)
        g._label(dd, (74, 4), "BEFORE (A-03e idle + walk)")
        g._label(dd, (70 + pw + 28, 4), "AFTER (A-03f idle + walk)")
        for r, n in enumerate(["idle"] + [f"walk{i}" for i in range(6)]):
            g._label(dd, (4, 24 + r * FH * k + FH - 6), n)
        ba.alpha_composite(four(old.crop((0, 0, 8 * FW, 7 * FH)), k), (70, 24))
        ba.alpha_composite(four(sheet.crop((0, 0, 8 * FW, 7 * FH)), k), (70 + pw + 24, 24))
        ba.save(PREVIEW / "before-after-idle-walk-2x.png")
    # S and N walk cycles at 4x (the new painted directions).
    sn = Image.new("RGBA", (90 + 6 * FW * 4, 24 + 2 * FH * 4), bg)
    dd = ImageDraw.Draw(sn)
    g._label(dd, (8, 2), "S / N walk 0-5")
    for i, title in enumerate(("S", "N")):
        g._label(dd, (4, 24 + i * FH * 4 + FH * 2 - 6), title)
        col = 0 if title == "S" else 4
        for f in range(6):
            sn.alpha_composite(four(sheet.crop((col * FW, (1 + f) * FH, (col + 1) * FW, (2 + f) * FH))),
                               (90 + f * FW * 4, 24 + i * FH * 4))
    sn.save(PREVIEW / "sheet-walk-SN-4x.png")

    def frame_of(src: Image.Image, r: int, c: int) -> Image.Image:
        return src.crop((c * FW, r * FH, (c + 1) * FW, (r + 1) * FH))

    def onion(src: Image.Image, col: int, scale: int = 8) -> Image.Image:
        """Overlay walk 0-5: contact red, recoil grey, passing cyan."""
        acc = np.zeros((FH, FW, 3), np.float32)
        wsum = np.zeros((FH, FW), np.float32)
        colors = [(255, 60, 60), (180, 180, 180), (40, 200, 255)] * 2
        for i, colr in enumerate(colors):
            a = np.array(frame_of(src, 1 + i, col))
            m = a[..., 3] / 255.0
            for ch in range(3):
                acc[..., ch] += m * colr[ch]
            wsum += m
        out = np.zeros((FH, FW, 4), np.uint8)
        for ch in range(3):
            out[..., ch] = np.clip(acc[..., ch] / np.maximum(wsum, 0.001), 0, 255).astype(np.uint8)
        out[..., 3] = np.clip(wsum * 255.0, 0, 255).astype(np.uint8)
        return Image.fromarray(out).resize((FW * scale, FH * scale), Image.Resampling.NEAREST)

    # S walk before/after at 8x, plus onion-skin of torso stability.
    if BEFORE.exists():
        olds = Image.open(BEFORE).convert("RGBA")
        k = 8
        ba = Image.new("RGBA", (16 + 6 * (FW * k + 8), 36 + 2 * (FH * k + 24)), bg)
        dd = ImageDraw.Draw(ba)
        g._label(dd, (8, 2), "S walk 0-5 BEFORE (A-03e)")
        g._label(dd, (8, 20 + FH * k + 16), "S walk 0-5 AFTER (A-03f, torso locked)")
        for i in range(6):
            ba.alpha_composite(four(frame_of(olds, 1 + i, 0), k), (8 + i * (FW * k + 8), 18))
            ba.alpha_composite(four(frame_of(sheet, 1 + i, 0), k), (8 + i * (FW * k + 8), 36 + FH * k + 16))
        ba.save(PREVIEW / "s-walk-before-after-8x.png")
        on = Image.new("RGBA", (24 + 2 * (FW * 8 + 24), 24 + FH * 8), bg)
        dd = ImageDraw.Draw(on)
        g._label(dd, (8, 2), "S onion BEFORE")
        g._label(dd, (24 + FW * 8 + 16, 2), "S onion AFTER (contact=red passing=cyan)")
        on.alpha_composite(onion(olds, 0), (8, 20))
        on.alpha_composite(onion(sheet, 0), (24 + FW * 8 + 16, 20))
        on.save(PREVIEW / "s-walk-onion-before-after-8x.png")

        def cycle_gif(path: Path, cols: list[int], titles: list[str]) -> None:
            k = 6
            frames = []
            for i in range(6):
                w = 16 + len(cols) * 2 * (FW * k + 8) + 40
                fr = Image.new("RGBA", (w, 28 + FH * k), bg)
                dd = ImageDraw.Draw(fr)
                g._label(dd, (8, 2), f"walk {i}   left=BEFORE (A-03e)   right=AFTER (A-03f)")
                x = 8
                for c, title in zip(cols, titles):
                    g._label(dd, (x, 14), f"{title} B")
                    fr.alpha_composite(four(frame_of(olds, 1 + i, c), k), (x, 26))
                    x += FW * k + 8
                    g._label(dd, (x, 14), f"{title} A")
                    fr.alpha_composite(four(frame_of(sheet, 1 + i, c), k), (x, 26))
                    x += FW * k + 16
                frames.append(fr.convert("P", palette=Image.ADAPTIVE, colors=64))
            frames[0].save(path, save_all=True, append_images=frames[1:],
                           duration=140, loop=0, disposal=2)
        cycle_gif(PREVIEW / "walk-S-SE-NE-before-after.gif", [0, 1, 3], ["S", "SE", "NE"])

    for dest in (BOX, REPO):
        dest.mkdir(parents=True, exist_ok=True)
        for pth in list(PREVIEW.glob("*.png")) + list(PREVIEW.glob("*.gif")):
            (dest / pth.name).write_bytes(pth.read_bytes())
    print("previews ->", BOX, REPO)


if __name__ == "__main__":
    main()
