#!/usr/bin/env python3
"""A-10 ship-combat backdrop: two 640x360 pixel-art space plates.

space_far.png  — opaque: deep navy gradient, dim dust nebula (teal / rust,
                 low saturation, grounded), faint star field. Dithered, 1x pixels.
space_near.png — transparent: sparse brighter stars, a few with 1px cross glints.
Both tile horizontally so the screen can drift them at different speeds (parallax).
Original procedural art. Usage: python3 tools/gen_a10_space.py
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art/ship_bg"
W, H = 640, 360
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 + 1 / 32


def tile_noise(rng: np.random.Generator, cells_x: int, cells_y: int) -> np.ndarray:
    """Horizontally tileable smooth value noise in [0,1]."""
    g = rng.random((cells_y + 1, cells_x))
    g = np.concatenate([g, g[:, :1]], axis=1)  # wrap in x
    ys = np.linspace(0, cells_y, H, endpoint=False)
    xs = np.linspace(0, cells_x, W, endpoint=False)
    y0 = ys.astype(int)
    x0 = xs.astype(int)
    fy = ys - y0
    fx = xs - x0
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    a = g[y0][:, x0]
    b = g[y0][:, x0 + 1]
    c = g[y0 + 1][:, x0]
    d = g[y0 + 1][:, x0 + 1]
    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def fbm(rng: np.random.Generator, base: int, octaves: int = 5) -> np.ndarray:
    total = np.zeros((H, W))
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        cx = base * (2 ** o)
        total += amp * tile_noise(rng, cx, max(1, int(cx * H / W) + 1))
        norm += amp
        amp *= 0.5
    return total / norm


def quantise(img: np.ndarray, levels: int = 10) -> np.ndarray:
    """Ordered-dither each channel down to `levels` steps (pixel-art banding)."""
    yy, xx = np.mgrid[0:H, 0:W]
    th = BAYER[yy % 4, xx % 4][..., None]
    v = img * (levels - 1)
    return np.clip((np.floor(v) + (v - np.floor(v) > th)) / (levels - 1), 0, 1)


def far(rng: np.random.Generator) -> Image.Image:
    yy = np.linspace(0, 1, H)[:, None]
    base = np.zeros((H, W, 3))
    top = np.array([10, 13, 22]) / 255
    bot = np.array([6, 8, 13]) / 255
    base[:] = (top + (bot - top) * yy[..., None])
    n1 = fbm(rng, 3)
    n2 = fbm(rng, 5)
    dust = np.clip((n1 - 0.48) * 2.6, 0, 1) ** 1.6
    rust = np.clip((n2 - 0.55) * 2.8, 0, 1) ** 1.8
    teal = np.array([30, 70, 84]) / 255
    rust_c = np.array([84, 46, 36]) / 255
    base += dust[..., None] * teal * 0.85 + rust[..., None] * rust_c * 0.7
    # Dark lanes cut through the dust.
    lanes = np.clip((fbm(rng, 7, 4) - 0.6) * 4, 0, 1)
    base *= (1 - 0.5 * lanes[..., None])
    img = quantise(np.clip(base, 0, 1) * 1.0, 24)
    # Faint stars, more where the dust is.
    stars = rng.random((H, W))
    dens = 0.0025 + 0.004 * dust
    mask = stars < dens
    bright = rng.uniform(0.25, 0.55, (H, W))
    tint = np.where(rng.random((H, W))[..., None] < 0.2, np.array([1.0, 0.85, 0.7]), np.array([0.8, 0.9, 1.0]))
    img = np.where(mask[..., None], np.maximum(img, bright[..., None] * tint), img)
    return Image.fromarray((img * 255).astype(np.uint8), "RGB").convert("RGBA")


def near(rng: np.random.Generator) -> Image.Image:
    arr = np.zeros((H, W, 4), dtype=np.uint8)
    for _ in range(150):
        x, y = int(rng.integers(0, W)), int(rng.integers(0, H))
        b = rng.uniform(0.55, 1.0)
        warm = rng.random() < 0.25
        c = np.array([255, 226, 190] if warm else [210, 228, 255]) * b
        arr[y, x, :3] = c
        arr[y, x, 3] = 255
        if b > 0.9 and rng.random() < 0.5:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx, yy = (x + dx) % W, y + dy
                if 0 <= yy < H:
                    arr[yy, xx, :3] = c * 0.45
                    arr[yy, xx, 3] = 200
    return Image.fromarray(arr, "RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(1027)
    far(rng).save(OUT / "space_far.png", optimize=True)
    near(rng).save(OUT / "space_near.png", optimize=True)
    print("wrote", OUT / "space_far.png", OUT / "space_near.png")


if __name__ == "__main__":
    main()
