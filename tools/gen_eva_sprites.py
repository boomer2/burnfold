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
PREVIEW = Path("/tmp/a03c-preview")
BOX = Path("/workspace/art-dir/a03c")
REPO = ROOT / "docs/art-direction/a03c"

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
    best, bd = None, -1e9
    for y in range(FH - 9):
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


# ------------------------------------------------------------------------- main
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
    cuts = {d: load(f"eva_dir_{d}") for d in ("S", "SE", "E", "NE", "N", "NW")}
    walk_e = load("eva_act_walkE")
    reload_e = load("eva_act_reloadE")
    # Per-direction aim paintings (A-03c). E is the fire painting. Flashes are stripped.
    aim_cut = {
        "S": load("eva_aim_S"),
        "SE": e.strip_flash(load("eva_aim_SE"))[0],
        "E": e.strip_flash(load("eva_act_fireE"))[0],
        "NE": load("eva_aim_NE"),
        "N": load("eva_aim_N"),
    }
    down_cut = {k: largest_only(load(f"eva_downed_{k}")) for k in ("headS", "headN", "headE", "headNE")}

    # Idle, raw (unquantized) 48x40 frames.
    idle_raw: list[Image.Image] = [None] * 8  # type: ignore[list-item]
    for d in ("S", "SE", "E", "NE", "N", "NW"):
        idle_raw[DIRS.index(d)] = frame_from(fit_height(cuts[d], STAND_H))
    idle_raw[6] = g.mirror(idle_raw[2])
    idle_raw[7] = g.mirror(idle_raw[1])
    stride_e = frame_from(e.reduce(walk_e, STAND_H / walk_e.height))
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
    stride_e, reload_pose_e = grade(stride_e), grade(reload_pose_e)
    keys = idle_raw + aim_raw + down_raw + [stride_e, reload_pose_e]
    pal = e.build_palette(keys, 24)
    ramp_fixed = np.array([c for _, c in SUIT_RAMP], np.uint8)
    pal = np.vstack([pal, ramp_fixed,
                     np.array([e.OUTLINE, BAND_RED, DISTRESS_ON, DISTRESS_DIM, DISTRESS_CORE], np.uint8)])

    idle = [finish(f, pal) for f in idle_raw]
    aim = [finish(f, pal) for f in aim_raw]
    stride_q = finish(stride_e, pal)
    reload_q = finish(reload_pose_e, pal)

    rows: list[list[Image.Image]] = []
    rows.append(idle)
    # Walk: painted stride for E/W, limb offsets elsewhere.
    for i in range(6):
        row = []
        for c in range(8):
            if c == 2:
                row.append(g.walk_frame(idle[2], i, "side", stride_q))
            elif c == 6:
                row.append(g.mirror(g.walk_frame(idle[2], i, "side", stride_q)))
            else:
                row.append(g.walk_frame(idle[c], i, KIND[c], None, amp=2))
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
        "art/source_ai/eva_dir_S.jpg", "art/source_ai/eva_dir_SE.jpg", "art/source_ai/eva_dir_E.jpg",
        "art/source_ai/eva_dir_NE.jpg", "art/source_ai/eva_dir_N.jpg", "art/source_ai/eva_dir_NW.jpg",
        "art/source_ai/eva_act_walkE.jpg", "art/source_ai/eva_act_fireE.jpg",
        "art/source_ai/eva_act_reloadE.jpg",
        "art/source_ai/eva_aim_S.jpg", "art/source_ai/eva_aim_SE.jpg",
        "art/source_ai/eva_aim_NE.jpg", "art/source_ai/eva_aim_N.jpg",
        "art/source_ai/eva_downed_headS.jpg", "art/source_ai/eva_downed_headN.jpg",
        "art/source_ai/eva_downed_headE.jpg", "art/source_ai/eva_downed_headNE.jpg",
    ]
    s["suit"] = "cool_white_a03c"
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
    for dest in (BOX, REPO):
        dest.mkdir(parents=True, exist_ok=True)
        for p in PREVIEW.glob("*.png"):
            (dest / p.name).write_bytes(p.read_bytes())
    print("previews ->", BOX, REPO)


if __name__ == "__main__":
    main()
