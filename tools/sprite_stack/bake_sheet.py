"""Slice strip (ground slice left, roof right; nose pointing down in each slice) -> a 16-direction
sheet. Frame i heads (i * 22.5) degrees clockwise from east (screen right). Slices are rotated about
the ground centre, squashed by `squash` (camera pitch), lifted `zk` px per slice and stacked, then
given a 1px ink outline. Nearest-neighbour everywhere, so every pixel stays crisp."""
import json
import math

import numpy as np
from PIL import Image

INK = (12, 14, 19, 255)
DIRS = 16


def bake(strip_path, n_slices, squash, zk, out_png, out_json, asset_id):
    strip = np.array(Image.open(strip_path).convert("RGBA"))
    sh, sw = strip.shape[:2]
    w = sw // n_slices
    slices = [strip[:, i * w:(i + 1) * w] for i in range(n_slices)]
    diag = int(math.ceil(math.hypot(w, sh))) + 2
    lift_total = int(math.ceil((n_slices - 1) * zk))
    fw = diag + 2
    fh = int(math.ceil(diag * squash)) + lift_total + 4
    cx = fw / 2.0
    cy = fh - 2 - math.ceil(diag * squash) / 2.0   # ground centre inside the frame
    sheet = np.zeros((fh, fw * DIRS, 4), np.uint8)
    for d in range(DIRS):
        ang = math.radians(d * 360.0 / DIRS - 90.0)       # nose is "down" (= 90 deg) in a slice
        ca, sa = math.cos(-ang), math.sin(-ang)
        frame = np.zeros((fh, fw, 4), np.uint8)
        ys, xs = np.mgrid[0:fh, 0:fw]
        for z, sl in enumerate(slices):
            oy = int(round(z * zk))
            # screen pixel (xs, ys) -> ground offset (u, v) before squash, lifted back down by oy
            u = xs + 0.5 - cx
            v = (ys + 0.5 + oy - cy) / squash
            sx = ca * u - sa * v + w / 2.0
            sy = sa * u + ca * v + sh / 2.0
            ix = np.floor(sx).astype(int)
            iy = np.floor(sy).astype(int)
            ok = (ix >= 0) & (ix < w) & (iy >= 0) & (iy < sh)
            px = np.zeros((fh, fw, 4), np.uint8)
            px[ok] = sl[iy[ok], ix[ok]]
            m = px[..., 3] > 0
            frame[m] = px[m]
        # 1px outline
        a = frame[..., 3] > 0
        edge = np.zeros_like(a)
        edge[1:, :] |= a[:-1, :]
        edge[:-1, :] |= a[1:, :]
        edge[:, 1:] |= a[:, :-1]
        edge[:, :-1] |= a[:, 1:]
        edge &= ~a
        frame[edge] = INK
        sheet[:, d * fw:(d + 1) * fw] = frame
    Image.fromarray(sheet).save(out_png)
    meta = {"id": asset_id, "frames": DIRS, "fw": fw, "fh": fh, "anchor": [int(cx), int(round(cy))],
            "squash": squash, "zk": zk, "slices": n_slices}
    with open(out_json, "w") as f:
        json.dump(meta, f, indent=1)
        f.write("\n")
    return meta
