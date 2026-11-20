"""Cut EVA trooper concepts from flat backgrounds and reduce them to pixel sprites."""
from __future__ import annotations

import cv2
import numpy as np
from PIL import Image


def cutout(path: str, min_area: int = 1500, tol: int = 3) -> Image.Image:
    """RGBA cutout by flood-filling the smooth backdrop from the borders.

    The concepts sit on a flat dark-grey backdrop with a soft floor shadow. Dark
    gear is close in colour to the backdrop, so a colour threshold eats it; a
    neighbour-relative flood fill stops at the painted edges instead.
    """
    img = cv2.imread(path)
    h, w = img.shape[:2]
    sm = cv2.bilateralFilter(img, 7, 20, 7)
    ffmask = np.zeros((h + 2, w + 2), np.uint8)
    flags = 8 | (255 << 8) | cv2.FLOODFILL_MASK_ONLY
    seeds = [(x, 0) for x in range(0, w, 16)] + [(x, h - 1) for x in range(0, w, 16)]
    seeds += [(0, y) for y in range(0, h, 16)] + [(w - 1, y) for y in range(0, h, 16)]
    for sx, sy in seeds:
        if ffmask[sy + 1, sx + 1] == 0:
            cv2.floodFill(sm, ffmask, (sx, sy), 0, (tol,) * 3, (tol,) * 3, flags)
    bgm = ffmask[1:-1, 1:-1] > 0
    keep = (~bgm).astype(np.uint8)
    keep = cv2.morphologyEx(keep, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, lab2, stats, _ = cv2.connectedComponentsWithStats(keep)
    out = np.zeros_like(keep)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] >= min_area:
            out[lab2 == i] = 1
    rgba = cv2.cvtColor(img, cv2.COLOR_BGR2RGBA)
    rgba[..., 3] = out * 255
    im = Image.fromarray(rgba)
    return im.crop(im.getbbox())


def strip_flash(im: Image.Image) -> tuple[Image.Image, Image.Image]:
    """Remove bright orange/yellow muzzle-flash pixels on the right side."""
    a = np.array(im)
    r, g, b, al = [a[..., i].astype(int) for i in range(4)]
    flash = (al > 0) & (r > 170) & (g > 90) & (b < 120) & (r - b > 90)
    h, w = flash.shape
    flash[:, : int(w * 0.7)] = False
    fl = a.copy()
    fl[..., 3] = np.where(flash, 255, 0)
    body = a.copy()
    body[..., 3] = np.where(flash, 0, body[..., 3])
    # drop the thin spark trail too: anything right of the first flash column
    cols = np.where(flash.any(axis=0))[0]
    if cols.size:
        body[:, cols.min():, 3] = 0
    bi = Image.fromarray(body)
    return bi.crop(bi.getbbox()), Image.fromarray(fl)


def reduce(im: Image.Image, scale: float, sharpen: bool = True) -> Image.Image:
    """Area-downscale with premultiplied alpha, threshold alpha, return RGBA."""
    a = np.array(im).astype(np.float32) / 255.0
    rgb = a[..., :3] * a[..., 3:4]
    if sharpen:
        blur = cv2.GaussianBlur(rgb, (0, 0), 2.0)
        rgb = np.clip(rgb + 0.6 * (rgb - blur), 0, 1) * (a[..., 3:4] > 0)
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    rs = cv2.resize(rgb, (nw, nh), interpolation=cv2.INTER_AREA)
    al = cv2.resize(a[..., 3], (nw, nh), interpolation=cv2.INTER_AREA)
    out = np.zeros((nh, nw, 4), np.uint8)
    safe = np.maximum(al, 1e-4)[..., None]
    out[..., :3] = np.clip(rs / safe * 255, 0, 255).astype(np.uint8)
    out[..., 3] = np.where(al >= 0.45, 255, 0).astype(np.uint8)
    return Image.fromarray(out)


def build_palette(images: list[Image.Image], k: int = 28) -> np.ndarray:
    px = np.concatenate([np.array(i)[..., :3][np.array(i)[..., 3] > 0] for i in images]).astype(np.float32)
    lab = cv2.cvtColor(px.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_RGB2LAB).reshape(-1, 3).astype(np.float32)
    crit = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 40, 0.5)
    cv2.setRNGSeed(7)
    _, labels, centers = cv2.kmeans(lab, k, None, crit, 3, cv2.KMEANS_PP_CENTERS)
    rgb = cv2.cvtColor(centers.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_LAB2RGB).reshape(-1, 3)
    return rgb


def quantize(im: Image.Image, pal: np.ndarray) -> Image.Image:
    a = np.array(im)
    m = a[..., 3] > 0
    if not m.any():
        return im
    lab_p = cv2.cvtColor(pal.reshape(-1, 1, 3).astype(np.uint8), cv2.COLOR_RGB2LAB).reshape(-1, 3).astype(np.float32)
    px = a[..., :3][m]
    lab = cv2.cvtColor(px.reshape(-1, 1, 3), cv2.COLOR_RGB2LAB).reshape(-1, 3).astype(np.float32)
    idx = np.argmin(((lab[:, None, :] - lab_p[None, :, :]) ** 2).sum(-1), axis=1)
    a[..., :3][m] = pal[idx]
    return Image.fromarray(a)


OUTLINE = (14, 15, 18)


def outline(im: Image.Image, color: tuple[int, int, int] = OUTLINE) -> Image.Image:
    """1px dark outline around the silhouette (4-neighbour)."""
    a = np.array(im)
    m = a[..., 3] > 0
    pad = np.pad(m, 1)
    ring = (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]) & ~m
    a[ring] = (*color, 255)
    return Image.fromarray(a)


def drop_small(im: Image.Image, min_px: int = 3) -> Image.Image:
    a = np.array(im)
    m = (a[..., 3] > 0).astype(np.uint8)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m, connectivity=8)
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] < min_px:
            a[lab == i, 3] = 0
    return Image.fromarray(a)
