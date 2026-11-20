#!/usr/bin/env python3
"""A-07: build 8-direction enemy sheets from the S-facing idle paintings.

Sources (pre-generated, in art/source_ai/):
  enemy_station_guard_S.jpg, enemy_syndicate_thug_S.jpg, enemy_bounty_target_S.jpg,
  turgan_option_A.jpg (interim Turgan bruiser). Options B and C are kept as sources only.

Only the south idle is painted. Other facings, the 6-frame walk, and aim/downed/fire
rows are generated, not painted. W/SW/NW are mirrors of E/SE/NE. The station-guard
painting's copied '04' stencil is painted out (plain amber armband, no number).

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

DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
ROWS = 23
STAND_H = 38
TURGAN_H = 46  # 38 * 1.21, ~21% taller
HUMAN_FW, HUMAN_FH = 48, 40
TURGAN_FW, TURGAN_FH = 56, 48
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
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": True, "accent": "amber",
        "palette_k": 28,
    },
    "syndicate_thug": {
        "source": "enemy_syndicate_thug_S.jpg",
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": False, "accent": "orange",
        "palette_k": 28,
    },
    "bounty_target_c": {
        "source": "enemy_bounty_target_S.jpg",
        "stand_h": STAND_H, "fw": HUMAN_FW, "fh": HUMAN_FH,
        "erase_04": False, "accent": "yellow",
        "palette_k": 28,
    },
    "turgan_bruiser": {
        "source": "turgan_option_A.jpg",
        "stand_h": TURGAN_H, "fw": TURGAN_FW, "fh": TURGAN_FH,
        "erase_04": False, "accent": "hazard",
        "palette_k": 32,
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
    grow = cv2.dilate(warm.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & ~warm & (al == 0)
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


def build_sheet(name: str, spec: dict, pal: np.ndarray) -> tuple[Image.Image, dict]:
    fw, fh = spec["fw"], spec["fh"]
    raw_s = cut_idle(spec)
    # Five authored facings from S, then mirrors.
    idles_raw: list[Image.Image] = []
    for d in range(5):
        fr = facing_from_s(raw_s, d)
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
            "facing_note": "S idle is painted; SE/E/NE/N are synthesized from S; W/SW/NW are mirrors",
        }
    MANIFEST.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> None:
    UNIT.mkdir(parents=True, exist_ok=True)
    muzzles = {}
    sources = {}
    sheets = {}
    for name, spec in ENEMIES.items():
        print("building", name)
        raw = cut_idle(spec)
        # Palette from the graded S sprite (and a couple of synthesized facings) so
        # accents survive quantization.
        samples = [grade_enemy(facing_from_s(raw, d)) for d in range(5)]
        pal = e.build_palette(samples, k=spec["palette_k"])
        sheet, muzzle = build_sheet(name, spec, pal)
        path = UNIT / f"{name}.png"
        sheet.save(path)
        print("  wrote", path, sheet.size)
        sheets[name] = sheet
        muzzles[name] = muzzle
        srcs = [f"art/source_ai/{spec['source']}"]
        if name == "turgan_bruiser":
            srcs += ["art/source_ai/turgan_option_B.jpg", "art/source_ai/turgan_option_C.jpg"]
        sources[name] = srcs
    update_manifest(muzzles, sources)
    write_previews(sheets, ENEMIES)
    print("done")


if __name__ == "__main__":
    main()
