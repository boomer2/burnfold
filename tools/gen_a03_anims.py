#!/usr/bin/env python3
"""Art-03: fire, reload, flinch, kneel, and downed frames for the 8-dir soldier.

E is painted from soldier_actions_E.jpg and soldier_reload_E.jpg (rifle composited
onto reload poses 2-3). W is mirrored. Other facings are derived from existing
aim/idle frames. Extends art/units/soldier.png; does not rewrite idle/walk rows.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import gen_unit_sprites as g  # noqa: E402

SOURCE_ACT = ROOT / "art/source_ai/soldier_actions_E.jpg"
SOURCE_REL = ROOT / "art/source_ai/soldier_reload_E.jpg"
SHEET_PATH = ROOT / "art/units/soldier.png"
MANIFEST = ROOT / "art/units/manifest.json"
FX_DIR = ROOT / "art/fx"
PREVIEW = Path("/tmp/a03-preview")
BOX = Path("/workspace/art-dir/a03")
REPO = ROOT / "docs/art-direction/a03"

FRAME_W, FRAME_H = g.FRAME_W, g.FRAME_H
DIRS = g.DIRS
# Recoil is opposite the muzzle in image space (+x east, +y south/down).
RECOIL = [
    (0, -1),   # S
    (-1, -1),  # SE
    (-1, 0),   # E
    (-1, 1),   # NE
    (0, 1),    # N
    (1, 1),    # NW
    (1, 0),    # W
    (1, -1),   # SW
]


def _soldiers(path: Path, min_h: int = 160) -> list[Image.Image]:
    views = g.extract_views(path)
    body = [v for v in views if v.height >= min_h]
    body.sort(key=lambda im: _minx(im) if False else 0)
    # extract_views already sorts left-to-right.
    return body


def _minx(im: Image.Image) -> int:
    return 0


def drop_loose(im: Image.Image, min_size: int = 80) -> Image.Image:
    """Keep the largest connected component; drop stray mag/spark blobs."""
    w, h = im.size
    px = im.load()
    seen = [[False] * h for _ in range(w)]
    best: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0 or seen[x][y]:
                continue
            stack = [(x, y)]
            seen[x][y] = True
            comp: list[tuple[int, int]] = []
            while stack:
                cx, cy = stack.pop()
                comp.append((cx, cy))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny] and px[nx, ny][3] > 0:
                        seen[nx][ny] = True
                        stack.append((nx, ny))
            if len(comp) > len(best):
                best = comp
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    op = out.load()
    if len(best) < min_size:
        return im
    for x, y in best:
        op[x, y] = px[x, y]
    return g.tight(out)


def is_flash(rgb: tuple[int, int, int]) -> bool:
    r, gv, b = rgb
    return r >= 180 and gv >= 70 and b <= 90 and r >= gv and (r - b) >= 80


def strip_flash(im: Image.Image) -> tuple[Image.Image, Image.Image]:
    """Return (body without muzzle flash, isolated flash sprite)."""
    w, h = im.size
    px = im.load()
    body = im.copy()
    bp = body.load()
    flash = Image.new("RGBA", im.size, (0, 0, 0, 0))
    fp = flash.load()
    marked: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            r, gv, b, a = px[x, y]
            if a == 0:
                continue
            if is_flash((r, gv, b)):
                marked.append((x, y))
    # Dilate 1px so the glow halo goes with the flash.
    extra: set[tuple[int, int]] = set(marked)
    for x, y in marked:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] > 0:
                    extra.add((nx, ny))
    for x, y in extra:
        fp[x, y] = px[x, y]
        bp[x, y] = (0, 0, 0, 0)
    return drop_loose(body), g.tight(flash)


def extract_rifle(pose: Image.Image) -> Image.Image:
    """Gunmetal/black rifle in the front (right) of an E side pose."""
    w, h = pose.size
    px = pose.load()
    # Search the right 55% and middle 70% (not boots, not helmet).
    x0, x1 = int(w * 0.35), w
    y0, y1 = int(h * 0.28), int(h * 0.78)
    mask = Image.new("L", pose.size, 0)
    mp = mask.load()
    for y in range(y0, y1):
        for x in range(x0, x1):
            r, gv, b, a = px[x, y]
            if a == 0:
                continue
            if g._is_visor((r, gv, b)) or g._is_amber((r, gv, b)):
                continue
            lu = g._luma((r, gv, b))
            # Gunmetal: dark-mid, low saturation, not warm leather/ivory.
            sat = max(r, gv, b) - min(r, gv, b)
            if lu <= 130 and sat <= 40 and b >= r - 8:
                mp[x, y] = 255
    # Keep the largest blob in that mask.
    tmp = Image.new("RGBA", pose.size, (0, 0, 0, 0))
    tp = tmp.load()
    for y in range(h):
        for x in range(w):
            if mp[x, y]:
                tp[x, y] = px[x, y]
    rifle = drop_loose(tmp, min_size=40)
    return rifle


def paste_rifle(body: Image.Image, rifle: Image.Image, anchor: Image.Image) -> Image.Image:
    """Paste rifle so its bbox sits at the same relative place as on `anchor`."""
    out = body.copy()
    # Align rifle by the relative offset it had on the grab pose, scaled to this body.
    ab = g._bbox(anchor)
    rb = g._bbox(rifle)
    # rifle was extracted from anchor, so its pixels already sit in anchor space
    # if rifle is a tight crop, we need the original offset. We keep rifle in
    # tight form and place it using a heuristic: mid-thigh, in front of the body.
    bw, bh = body.size
    rw, rh = rifle.size
    # Place so the rifle's left sits near body cx and vertically around mid-torso.
    cx = g._body_cx(body, int(bh * 0.3), int(bh * 0.7))
    x = max(0, min(bw - rw, cx - 2))
    y = max(0, min(bh - rh, int(bh * 0.38)))
    # If the grab pose and this body are similar height, copy exact offset from anchor.
    if abs(anchor.height - body.height) <= 8 and rb:
        # When rifle is tight, estimate offset from how extract_rifle used anchor coords.
        pass
    out.alpha_composite(rifle, (x, y))
    return out


def rifle_on_body(body: Image.Image, rifle_full: Image.Image, from_pose: Image.Image) -> Image.Image:
    """rifle_full is a tight crop; place it using from_pose's rifle location, remapped."""
    # Find rifle position on from_pose by matching the tight rifle back into it.
    fw, fh = from_pose.size
    rw, rh = rifle_full.size
    # Re-scan from_pose for the tight rifle's top-left by using extract offsets:
    # We stored rifle as tight, so re-extract from from_pose before tight...
    # Instead, search for a good blit Y by overlapping gunmetal.
    bw, bh = body.size
    # Scale offset: map from_pose coords into body coords.
    sx = bw / max(1, fw)
    sy = bh / max(1, fh)
    # Locate tight rifle inside from_pose (top-left of first opaque match window).
    loc = _find_subimage(from_pose, rifle_full)
    if loc is None:
        cx = g._body_cx(body, int(bh * 0.3), int(bh * 0.7))
        x = max(0, cx - 2)
        y = int(bh * 0.38)
    else:
        x = int(loc[0] * sx)
        y = int(loc[1] * sy)
    out = body.copy()
    # If the body is a different size, also scale the rifle slightly.
    if abs(sx - 1) > 0.08 or abs(sy - 1) > 0.08:
        nw = max(1, int(rw * sx))
        nh = max(1, int(rh * sy))
        rifle = rifle_full.resize((nw, nh), Image.Resampling.NEAREST)
    else:
        rifle = rifle_full
    out.alpha_composite(rifle, (x, y))
    return drop_loose(out, min_size=50)


def _find_subimage(hay: Image.Image, needle: Image.Image) -> tuple[int, int] | None:
    """Locate needle (tight) inside hay by first opaque pixel alignment of silhouette."""
    # Use bounding-box of gunmetal in the same region as extract_rifle would.
    w, h = hay.size
    px = hay.load()
    xs, ys = [], []
    for y in range(int(h * 0.28), int(h * 0.78)):
        for x in range(int(w * 0.35), w):
            r, gv, b, a = px[x, y]
            if a == 0:
                continue
            if g._is_visor((r, gv, b)) or g._is_amber((r, gv, b)):
                continue
            lu = g._luma((r, gv, b))
            sat = max(r, gv, b) - min(r, gv, b)
            if lu <= 130 and sat <= 40 and b >= r - 8:
                xs.append(x)
                ys.append(y)
    if not xs:
        return None
    return (min(xs), min(ys))


def shift(im: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.alpha_composite(im, (dx, dy))
    return out


def lerp(a: Image.Image, b: Image.Image, t: float) -> Image.Image:
    if a.size != b.size:
        b = _fit(b, a.size)
    return g._lerp_im(a, b, t)


def _fit(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    canv = Image.new("RGBA", size, (0, 0, 0, 0))
    x = (size[0] - im.width) // 2
    y = size[1] - im.height - 1
    if y < 0:
        im = im.crop((0, -y, im.width, im.height))
        y = 0
    canv.alpha_composite(im, (max(0, x), y))
    return canv


def reduce_side(src: Image.Image) -> Image.Image:
    return g.reduce_to_target(src, "side")


def reduce_lying(src: Image.Image) -> Image.Image:
    """Lying pose is short and wide; target height ~18px so it fits the 40px frame."""
    hi = g.downscale_to_height(src, 36)
    hi = g.quantize_image(hi)
    hi = g.drop_specks(hi)
    lo = hi.resize((max(1, hi.width // 2), 18), Image.Resampling.BOX)
    lo = g.quantize_image(lo)
    lo = g.drop_specks(lo)
    return g.tight(lo)


def reduce_kneel(src: Image.Image) -> Image.Image:
    # Kneeling is shorter than standing; aim for ~30px body height.
    hi = g.downscale_to_height(src, 60)
    hi = g.quantize_image(hi)
    hi = g.drop_specks(hi)
    lo = hi.resize((max(1, hi.width // 2), 30), Image.Resampling.BOX)
    lo = g.quantize_image(lo)
    lo = g.drop_specks(lo)
    return g.tight(lo)


def pad(im: Image.Image) -> Image.Image:
    return g.pad_frame(im)


def sheet_frame(sheet: Image.Image, row: int, col: int) -> Image.Image:
    return sheet.crop((col * FRAME_W, row * FRAME_H, (col + 1) * FRAME_W, (row + 1) * FRAME_H))


def breathe(im: Image.Image) -> Image.Image:
    """Nudge the upper torso/pack 1px up for a lying breath frame."""
    w, h = im.size
    out = im.copy()
    # Lift a mid-upper band.
    y0, y1 = max(0, h // 6), max(1, h * 3 // 5)
    band = im.crop((0, y0, w, y1))
    # Clear the band and paste one pixel up.
    px = out.load()
    for y in range(y0, y1):
        for x in range(w):
            px[x, y] = (0, 0, 0, 0)
    out.alpha_composite(band, (0, y0 - 1))
    return out


def derive_fire(aim: Image.Image, facing: int) -> list[Image.Image]:
    dx, dy = RECOIL[facing]
    f0 = shift(aim, dx, dy)
    f1 = shift(aim, dx * 2, dy * 2)
    f2 = shift(aim, dx, dy)
    return [f0, f1, f2]


def derive_flinch(aim: Image.Image, facing: int) -> list[Image.Image]:
    dx, dy = RECOIL[facing]
    return [shift(aim, dx * 2, dy * 2 + 1), shift(aim, dx, dy)]


def derive_reload(idle: Image.Image, aim: Image.Image, facing: int, mag: Image.Image) -> list[Image.Image]:
    """Weaker non-profile reload: lower the rifle, dip a hand, show a tiny mag."""
    dx, dy = RECOIL[facing]  # unused except to pick a "front" side
    # "Front" is muzzle direction, opposite recoil.
    fx, fy = -dx, -dy
    r0 = shift(aim if _opaque(aim) else idle, 0, 1)
    r1 = shift(r0, 0, 1)
    r2 = r1.copy()
    r3 = r1.copy()
    r4 = r1.copy()
    r5 = shift(aim, 0, 0)
    tiny = mag.resize((max(2, mag.width * 6 // max(1, mag.width)), max(3, 7)), Image.Resampling.NEAREST) if mag.width > 8 else mag
    # Place mag near the front hip.
    w, h = r2.size
    mx = max(0, min(w - tiny.width, w // 2 + fx * 8))
    my = max(0, min(h - tiny.height, int(h * 0.55) + fy * 2))
    r2.alpha_composite(tiny, (mx, my + 3))
    r3.alpha_composite(tiny, (mx - fx * 2, int(h * 0.42)))
    r4.alpha_composite(tiny, (mx - fx, int(h * 0.48)))
    r5 = shift(aim, 0, -1)
    return [r0, r1, r2, r3, r4, r5]


def derive_kneel(idle: Image.Image) -> list[Image.Image]:
    """Squash the lower half and drop the torso."""
    w, h = idle.size
    mid = int(h * 0.55)
    top = idle.crop((0, 0, w, mid))
    legs = idle.crop((0, mid, w, h))
    legs_s = legs.resize((w, max(2, legs.height * 5 // 8)), Image.Resampling.NEAREST)
    stagger = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    drop = 3
    stagger.alpha_composite(top, (0, drop))
    stagger.alpha_composite(legs_s, (0, mid + drop))
    kneel = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    drop2 = 6
    legs2 = legs.resize((w, max(2, legs.height // 2)), Image.Resampling.NEAREST)
    kneel.alpha_composite(top, (0, drop2))
    kneel.alpha_composite(legs2, (0, mid + drop2 + 2))
    return [stagger, kneel]


def derive_downed(idle: Image.Image, facing: int, e_lie: Image.Image) -> list[Image.Image]:
    """Painted side-lying body. East-facing dirs use E; west-facing dirs use the mirror.

    A unique 8-dir lying painting is not available; a squashed standing sprite
    read as a tiny soldier, so we reuse the painted profile on purpose.
    """
    if facing in (5, 6, 7):  # NW W SW
        m = g.mirror(e_lie)
        return [m, breathe(m)]
    return [e_lie, breathe(e_lie)]


def _opaque(im: Image.Image) -> bool:
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            if px[x, y][3] > 0:
                return True
    return False


def build_flash_sheet(flash_hi: Image.Image | None = None) -> tuple[Image.Image, Image.Image]:
    """16x16 x 3 frames, hand-painted star. Downscaling the concept flash vanished."""
    cell = 16
    white = (236, 232, 220, 255)
    amber = (232, 176, 64, 255)
    orange = (196, 92, 36, 255)
    spark = (255, 220, 120, 255)

    def paint(coords: dict[tuple[int, int], tuple[int, int, int, int]]) -> Image.Image:
        im = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
        px = im.load()
        for (x, y), col in coords.items():
            if 0 <= x < cell and 0 <= y < cell:
                px[x, y] = col
        return im

    cx, cy = 8, 8
    # Frame 0: plus + diagonal arms
    f0 = {}
    f0[(cx, cy)] = white
    for d in range(1, 5):
        col = white if d == 1 else (amber if d <= 3 else orange)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            f0[(cx + dx * d, cy + dy * d)] = col
        if d <= 3:
            col2 = amber if d <= 2 else orange
            for dx, dy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
                f0[(cx + dx * d, cy + dy * d)] = col2
    f0[(cx + 1, cy)] = spark
    # Frame 1: shorter arms
    f1 = {(cx, cy): white}
    for d in range(1, 3):
        col = white if d == 1 else amber
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            f1[(cx + dx * d, cy + dy * d)] = col
        if d == 1:
            for dx, dy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
                f1[(cx + dx * d, cy + dy * d)] = amber
    # Frame 2: core spark only
    f2 = {
        (cx, cy): white,
        (cx + 1, cy): amber,
        (cx - 1, cy): orange,
        (cx, cy - 1): spark,
    }
    sheet = Image.new("RGBA", (cell * 3, cell), (0, 0, 0, 0))
    frames = [paint(f0), paint(f1), paint(f2)]
    for i, fr in enumerate(frames):
        sheet.alpha_composite(fr, (i * cell, 0))
    return sheet, frames[0]


def compose_sheet(old: Image.Image, new_rows: list[list[Image.Image]]) -> Image.Image:
    """old is the 8x8 idle/walk/aim sheet; append new_rows (each 8 frames).

    If the file already has A-03 rows from a previous run, keep only the first 8.
    """
    if old.height > FRAME_H * 8:
        old = old.crop((0, 0, old.width, FRAME_H * 8))
    old_rows = old.height // FRAME_H
    total = old_rows + len(new_rows)
    sheet = Image.new("RGBA", (FRAME_W * 8, FRAME_H * total), (0, 0, 0, 0))
    sheet.alpha_composite(old, (0, 0))
    for r, row in enumerate(new_rows):
        for c, fr in enumerate(row):
            sheet.alpha_composite(fr, (c * FRAME_W, (old_rows + r) * FRAME_H))
    return sheet


def write_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    g.write_png(im, path)


def four(im: Image.Image) -> Image.Image:
    return im.resize((im.width * 4, im.height * 4), Image.Resampling.NEAREST)


def make_previews(sheet: Image.Image, old_rows: int, flashes: Image.Image) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    bg = g.PALETTE["void"] + (255,)

    def strip(title: str, rows: list[int], col: int, labels: list[str], name: str) -> None:
        n = len(rows)
        im = Image.new("RGBA", (16 + n * FRAME_W * 4, FRAME_H * 4 + 36), bg)
        d = ImageDraw.Draw(im)
        font = g._font()
        g._label(d, (8, 2), title)
        for i, r in enumerate(rows):
            fr = sheet_frame(sheet, r, col)
            im.alpha_composite(four(fr), (8 + i * FRAME_W * 4, 16))
            g._label(d, (8 + i * FRAME_W * 4, FRAME_H * 4 + 18), labels[i])
        write_png(im, PREVIEW / name)

    # E is column 2.
    strip("E fire  aim + 3 recoil (flash is a separate FX)", [7, 8, 9, 10], 2,
          ["aim", "f0", "f1", "f2"], "anim-fire-E-4x.png")
    strip("E reload  6 frames, rifle stays", list(range(11, 17)), 2,
          [f"r{i}" for i in range(6)], "anim-reload-E-4x.png")
    strip("E flinch + kneel + downed", [17, 18, 19, 20, 21, 22], 2,
          ["fl0", "fl1", "kn0", "kn1", "dn0", "dn1"], "anim-downed-E-4x.png")
    # 8-dir fire0
    im = Image.new("RGBA", (16 + 8 * FRAME_W * 4, FRAME_H * 4 + 36), bg)
    d = ImageDraw.Draw(im)
    g._label(d, (8, 2), "fire0  8 directions")
    for c, name in enumerate(DIRS):
        fr = sheet_frame(sheet, 8, c)
        im.alpha_composite(four(fr), (8 + c * FRAME_W * 4, 16))
        g._label(d, (8 + c * FRAME_W * 4, FRAME_H * 4 + 18), name)
    write_png(im, PREVIEW / "sheet-fire0-8dir-4x.png")
    im = Image.new("RGBA", (16 + 8 * FRAME_W * 4, FRAME_H * 4 + 36), bg)
    d = ImageDraw.Draw(im)
    g._label(d, (8, 2), "downed0  8 directions")
    for c, name in enumerate(DIRS):
        fr = sheet_frame(sheet, 21, c)
        im.alpha_composite(four(fr), (8 + c * FRAME_W * 4, 16))
        g._label(d, (8 + c * FRAME_W * 4, FRAME_H * 4 + 18), name)
    write_png(im, PREVIEW / "sheet-downed-8dir-4x.png")
    im = Image.new("RGBA", (16 + 8 * FRAME_W * 4, FRAME_H * 4 + 36), bg)
    d = ImageDraw.Draw(im)
    g._label(d, (8, 2), "reload0  8 directions")
    for c, name in enumerate(DIRS):
        fr = sheet_frame(sheet, 11, c)
        im.alpha_composite(four(fr), (8 + c * FRAME_W * 4, 16))
        g._label(d, (8 + c * FRAME_W * 4, FRAME_H * 4 + 18), name)
    write_png(im, PREVIEW / "sheet-reload0-8dir-4x.png")
    write_png(four(flashes), PREVIEW / "muzzle-flash-4x.png")
    # 1x and 2x of the new rows only
    new_h = sheet.height - old_rows * FRAME_H
    crop = sheet.crop((0, old_rows * FRAME_H, sheet.width, sheet.height))
    write_png(crop, PREVIEW / "sheet-actions-1x.png")
    write_png(crop.resize((crop.width * 2, crop.height * 2), Image.Resampling.NEAREST), PREVIEW / "sheet-actions-2x.png")


def update_manifest(old_rows: int) -> None:
    data = json.loads(MANIFEST.read_text())
    soldier = data["sheets"]["soldier"]
    soldier["animations"] = {
        "idle": {"row": 0, "frames": 1, "fps": 8, "loop": True},
        "walk": {"row": 1, "frames": 6, "fps": 8, "loop": True},
        "aim": {"row": 7, "frames": 1, "fps": 8, "loop": True},
        "fire": {"row": old_rows + 0, "frames": 3, "fps": 12, "loop": False},
        "reload": {"row": old_rows + 3, "frames": 6, "fps": 8, "loop": False},
        "flinch": {"row": old_rows + 9, "frames": 2, "fps": 12, "loop": False},
        "kneel": {"row": old_rows + 11, "frames": 2, "fps": 8, "loop": False},
        "downed": {"row": old_rows + 13, "frames": 2, "fps": 3, "loop": True},
    }
    srcs = list(soldier.get("sources", []))
    for s in ("art/source_ai/soldier_actions_E.jpg", "art/source_ai/soldier_reload_E.jpg"):
        if s not in srcs:
            srcs.append(s)
    soldier["sources"] = srcs
    # Per-facing muzzle offsets in pixels from the feet origin, measured on fire0.
    soldier["muzzle"] = measure_muzzles()
    MANIFEST.write_text(json.dumps(data, indent=2) + "\n")


# Filled after the sheet is built; update_manifest calls measure which reads the file.
_MUZZLE: dict[str, list[int]] = {}


def measure_muzzles() -> dict[str, list[int]]:
    return _MUZZLE


def compute_muzzle(fire0: Image.Image, facing: int) -> list[int]:
    """Rightmost (along muzzle) opaque pixel relative to feet at (fw/2, fh-1)."""
    w, h = fire0.size
    px = fire0.load()
    dx, dy = RECOIL[facing]
    mx, my = -dx, -dy  # muzzle direction
    best = None
    best_dot = -10**9
    origin = (w / 2.0, float(h - 1))
    boot_y = h - 8  # ignore boots; they sit past the muzzle on south facings
    for y in range(boot_y):
        for x in range(w):
            r, gv, b, a = px[x, y]
            if a == 0:
                continue
            rgb = (r, gv, b)
            if g._is_visor(rgb) or g._is_amber(rgb):
                continue
            lu = g._luma(rgb)
            sat = max(rgb) - min(rgb)
            if not (lu <= 150 and sat <= 55):
                continue  # gunmetal only
            vx, vy = x - origin[0], y - origin[1]
            dot = vx * mx + vy * my
            if dot > best_dot:
                best_dot = dot
                best = (x, y)
    if best is None:
        return [int(8 * mx), int(-18 + 8 * my)]
    # Local feet origin → world offset (x right, y up in engine is negative image y).
    return [int(best[0] - origin[0]), int(best[1] - origin[1])]


def main() -> None:
    global _MUZZLE
    assert SOURCE_ACT.is_file() and SOURCE_REL.is_file()
    acts = _soldiers(SOURCE_ACT, min_h=70)
    print("action views", len(acts), [v.size for v in acts])
    assert len(acts) >= 6, acts
    aim_e_src, fire_e_src, _ign3, _ign4, kneel_src, lie_src = acts[:6]

    rels = _soldiers(SOURCE_REL, min_h=200)
    print("reload soldiers", len(rels), [v.size for v in rels])
    assert len(rels) >= 4, rels
    grab_src, pouch_src, magup_src, charge_src = rels[:4]
    # Falling magazine: the short wide-ish leftover.
    mag_src = None
    for v in g.extract_views(SOURCE_REL):
        if 40 <= v.width <= 90 and 40 <= v.height <= 100:
            mag_src = v
            break
    if mag_src is None:
        mag_src = Image.new("RGBA", (8, 12), (0, 0, 0, 0))

    fire_body_src, flash_src = strip_flash(fire_e_src)
    fire_body_src = drop_loose(fire_body_src)
    print("flash source", flash_src.size, "mag", mag_src.size)

    aim_e = pad(reduce_side(aim_e_src))
    fire0_e = pad(reduce_side(fire_body_src))
    kneel_e = pad(reduce_kneel(drop_loose(kneel_src)))
    lie_e = pad(reduce_lying(lie_src))
    grab = pad(reduce_side(drop_loose(grab_src)))
    pouch = pad(reduce_side(drop_loose(pouch_src)))
    magup = pad(reduce_side(drop_loose(magup_src)))
    charge = pad(reduce_side(drop_loose(charge_src)))

    def _metal(rgb: tuple[int, int, int]) -> bool:
        if g._is_visor(rgb) or g._is_amber(rgb):
            return False
        lu = g._luma(rgb)
        sat = max(rgb) - min(rgb)
        return lu <= 140 and sat <= 50

    def paste_rifle_38(body: Image.Image, donor: Image.Image, xmin_frac: float = 0.48) -> Image.Image:
        """Copy the front-side gunmetal of the grab pose onto a no-rifle body."""
        out = body.copy()
        dp, op = donor.load(), out.load()
        w, h = donor.size
        xmin = int(w * xmin_frac)
        for y in range(h):
            for x in range(xmin, w):
                r, gv, b, a = dp[x, y]
                if a == 0 or not _metal((r, gv, b)):
                    continue
                br, bgc, bb, ba = op[x, y]
                if ba == 0 or not _metal((br, bgc, bb)) or x > int(w * 0.70):
                    op[x, y] = (r, gv, b, 255)
        return out

    pouch_gun = paste_rifle_38(pouch, grab)
    magup_gun = paste_rifle_38(magup, grab)

    mag_lo = g.tight(mag_src)
    if mag_lo.height > 10:
        nh = 8
        mag_lo = mag_lo.resize((max(2, mag_lo.width * nh // mag_lo.height), nh), Image.Resampling.BOX)
        mag_lo = g.quantize_image(mag_lo)
    r0 = grab
    r1 = pad(g.tight(lerp(g.tight(grab), g.tight(pouch_gun), 0.45)))
    r2 = pouch_gun.copy()
    r2.alpha_composite(mag_lo, (28, 24))
    r3 = magup_gun
    r4 = magup_gun.copy()
    r4.alpha_composite(mag_lo, (22, 20))
    r5 = charge
    reload_e = [r0, r1, r2, r3, r4, r5]

    # Fire E: painted recoil, extra kick, half-recover toward aim.
    fire1_e = shift(fire0_e, -1, 0)
    fire2_e = pad(g.tight(lerp(g.tight(fire0_e), g.tight(aim_e), 0.55)))
    fire_e = [fire0_e, fire1_e, fire2_e]
    flinch_e = [shift(aim_e, -2, 1), shift(aim_e, -1, 0)]
    # Kneel: a short stagger from aim, then the painted kneel.
    kn0_e = pad(g.tight(lerp(g.tight(aim_e), g.tight(kneel_e), 0.4)))
    kneel_row_e = [kn0_e, kneel_e]
    downed_e = [lie_e, breathe(lie_e)]

    # Load existing sheet (idle/walk/aim). Crop any previous A-03 rows.
    old = Image.open(SHEET_PATH).convert("RGBA")
    assert old.width == FRAME_W * 8
    BASE_ROWS = 8
    if old.height > FRAME_H * BASE_ROWS:
        old = old.crop((0, 0, old.width, FRAME_H * BASE_ROWS))
    old_rows = BASE_ROWS
    idle = [sheet_frame(old, 0, c) for c in range(8)]
    aim = [sheet_frame(old, 7, c) for c in range(8)]
    # Upgrade E/W aim from the new painting.
    aim[2] = aim_e
    aim[6] = g.mirror(aim_e)

    fire = [derive_fire(aim[c], c) for c in range(8)]
    fire[2] = fire_e
    fire[6] = [g.mirror(fr) for fr in fire_e]
    reload = [derive_reload(idle[c], aim[c], c, mag_lo) for c in range(8)]
    reload[2] = reload_e
    reload[6] = [g.mirror(fr) for fr in reload_e]
    flinch = [derive_flinch(aim[c], c) for c in range(8)]
    flinch[2] = flinch_e
    flinch[6] = [g.mirror(fr) for fr in flinch_e]
    kneel = [derive_kneel(idle[c]) for c in range(8)]
    kneel[2] = kneel_row_e
    kneel[6] = [g.mirror(fr) for fr in kneel_row_e]
    downed = [derive_downed(idle[c], c, lie_e) for c in range(8)]
    downed[2] = downed_e
    downed[6] = [g.mirror(fr) for fr in downed_e]

    new_rows: list[list[Image.Image]] = []
    for seq in (fire, reload, flinch, kneel, downed):
        n = len(seq[0])
        for fi in range(n):
            new_rows.append([seq[c][fi] for c in range(8)])

    # Also write upgraded aim back into the old aim row before composing.
    for c in range(8):
        old.paste(aim[c], (c * FRAME_W, 7 * FRAME_H))

    sheet = compose_sheet(old, new_rows)
    write_png(sheet, SHEET_PATH)
    print("wrote", SHEET_PATH, sheet.size)

    flash_sheet, flash_mid = build_flash_sheet(flash_src)
    FX_DIR.mkdir(parents=True, exist_ok=True)
    write_png(flash_sheet, FX_DIR / "muzzle_flash.png")
    print("wrote flash", flash_sheet.size)

    _MUZZLE = {DIRS[c]: compute_muzzle(fire[c][0], c) for c in range(8)}
    print("muzzle offsets", _MUZZLE)
    update_manifest(old_rows)

    make_previews(sheet, old_rows, flash_sheet)
    # Isolated 4x of key E frames
    write_png(four(aim_e), PREVIEW / "idle-aim-E-4x.png")
    write_png(four(fire0_e), PREVIEW / "fire0-E-4x.png")
    write_png(four(lie_e), PREVIEW / "downed-E-4x.png")
    write_png(four(grab), PREVIEW / "reload0-E-4x.png")
    for dest in (BOX, REPO, PREVIEW):
        dest.mkdir(parents=True, exist_ok=True)
    for dest in (BOX, REPO):
        for pth in PREVIEW.glob("*.png"):
            (dest / pth.name).write_bytes(pth.read_bytes())
    print("previews ->", BOX, REPO)


if __name__ == "__main__":
    main()
