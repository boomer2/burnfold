#!/usr/bin/env python3
"""Art-03b: rebuild the 8-direction soldier sheet from the EVA assault trooper concepts.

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
PREVIEW = Path("/tmp/a03b-preview")
BOX = Path("/workspace/art-dir/a03b")
REPO = ROOT / "docs/art-direction/a03b"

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


def grade(im: Image.Image) -> Image.Image:
    """Lift the concepts toward a bone-white suit read on dark decks.

    The paintings are lit mid-grey; at 38px on a dark floor they read as khaki.
    Lift mids (1-(1-x)^1.7), keep blacks, and push saturation so the red arm
    bands survive quantization.
    """
    a = np.array(im).astype(np.float32)
    rgb = a[..., :3] / 255.0
    lum = rgb.mean(axis=2, keepdims=True)
    sat = 1.35
    rgb = np.clip(lum + (rgb - lum) * sat, 0, 1)
    rgb = 1.0 - (1.0 - rgb) ** 1.7
    a[..., :3] = rgb * 255.0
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


def main() -> None:
    cuts = {d: load(f"eva_dir_{d}") for d in ("S", "SE", "E", "NE", "N", "NW")}
    walk_e = load("eva_act_walkE")
    fire_e_raw = load("eva_act_fireE")
    fire_e, _flash = e.strip_flash(fire_e_raw)
    reload_e = load("eva_act_reloadE")
    downed = load("eva_act_downed")

    # Idle, raw (unquantized) 48x40 frames.
    idle_raw: list[Image.Image] = [None] * 8  # type: ignore[list-item]
    for d in ("S", "SE", "E", "NE", "N", "NW"):
        idle_raw[DIRS.index(d)] = frame_from(fit_height(cuts[d], STAND_H))
    idle_raw[6] = g.mirror(idle_raw[2])
    idle_raw[7] = g.mirror(idle_raw[1])
    e_scale = STAND_H / cuts["E"].height
    stride_e = frame_from(e.reduce(walk_e, STAND_H / walk_e.height))
    aim_e = frame_from(e.reduce(fire_e, ACTION_H / fire_e.height))
    reload_pose_e = frame_from(e.reduce(reload_e, ACTION_H / reload_e.height))
    down_scale = e_scale * 1.0

    # Shared palette from all key poses plus fixed signal colours.
    idle_raw = [grade(f) for f in idle_raw]
    stride_e, aim_e, reload_pose_e = grade(stride_e), grade(aim_e), grade(reload_pose_e)
    keys = idle_raw + [stride_e, aim_e, reload_pose_e, grade(downed_for(downed, 2, down_scale))]
    pal = e.build_palette(keys, 30)
    pal = np.vstack([pal, np.array([e.OUTLINE, BAND_RED, DISTRESS_ON, DISTRESS_DIM, DISTRESS_CORE], np.uint8)])

    idle = [finish(f, pal) for f in idle_raw]
    stride_q = finish(stride_e, pal)
    aim_e_q = finish(aim_e, pal)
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
    aim = list(idle)
    aim[2] = aim_e_q
    aim[6] = g.mirror(aim_e_q)
    rows.append(aim)
    # Fire: 3 frames, k = 3, 2, 1 px kick.
    fire = [[recoil_frame(aim[c], c, k) for c in range(8)] for k in (3, 2, 1)]
    rows.extend(fire)
    # Reload: 6 frames.
    for i in range(6):
        row = []
        for c in range(8):
            if c in (2, 6):
                base = aim_e_q
                rp = reload_q
                seq = [shifted(base, 0, 1), rp, shifted(rp, 0, 1), shifted(rp, 0, 1), rp, shifted(base, -1 if c == 2 else 1, 0)]
                fr = seq[i]
                if c == 6 and i < 5:
                    fr = g.mirror(fr)
                elif c == 6:
                    fr = g.mirror(seq[i])
                row.append(fr)
            else:
                b = idle[c]
                seq = [shifted(b, 0, 1), crouch(b, 0.9), crouch(b, 0.85), crouch(b, 0.85), crouch(b, 0.9), b]
                row.append(seq[i])
        rows.append(row)
    rows.append([flinch_frame(aim[c], c, 3) for c in range(8)])
    rows.append([flinch_frame(aim[c], c, 1) for c in range(8)])
    rows.append([crouch(idle[c], 0.8) for c in range(8)])
    rows.append([crouch(idle[c], 0.55) for c in range(8)])
    lying = [finish(grade(downed_for(downed, c, down_scale)), pal) for c in range(8)]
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
        "art/source_ai/eva_act_reloadE.jpg", "art/source_ai/eva_act_downed.jpg",
    ]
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
                           (21, "sheet-downed-8dir-4x.png", "downed 8 dirs (lamp on)"),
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
