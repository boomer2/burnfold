#!/usr/bin/env python3
"""Nearest-neighbour downscale of the retro pixel pack into art/retro/.

Source PNGs are oversized (about 400–1300 px) with soft edges. This writes
game-ready sizes: 16 px CQB cells, 28 px actors, 32 px portraits, 220 px
hulls, and 640×360 backdrops. Every sample step is Image.Resampling.NEAREST
and alpha is snapped to 0 or 255 so the pixels stay chunky.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "art" / "retro"

# id -> (folder, max box or exact size, mode)
# mode "cell" stretches to an exact cell. "fit" keeps aspect inside the box
# after an alpha crop. "cover" centre-crops to an exact size. "height" /
# "width" scale one axis and keep aspect.
ACTOR_H = 28
PORTRAIT = 32
SHIP_W = 220
BACKDROP = (640, 360)


def _binary_alpha(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            px[x, y] = (r, g, b, 255 if a > 127 else 0)
    return im


def _crop_alpha(im: Image.Image) -> Image.Image:
    bb = im.getbbox()
    return im.crop(bb) if bb else im


def _nearest(im: Image.Image, w: int, h: int) -> Image.Image:
    w = max(1, int(w))
    h = max(1, int(h))
    return im.resize((w, h), Image.Resampling.NEAREST)


def cell(im: Image.Image, w: int, h: int) -> Image.Image:
    return _binary_alpha(_nearest(im.convert("RGBA"), w, h))


def fit(im: Image.Image, max_w: int, max_h: int) -> Image.Image:
    im = _crop_alpha(_binary_alpha(im))
    if im.width < 1 or im.height < 1:
        return im
    scale = min(max_w / im.width, max_h / im.height)
    return _crop_alpha(_binary_alpha(_nearest(im, round(im.width * scale), round(im.height * scale))))


def by_height(im: Image.Image, height: int, max_w: int) -> Image.Image:
    im = _crop_alpha(_binary_alpha(im))
    if im.height < 1:
        return im
    w = max(1, round(im.width * (height / im.height)))
    if w > max_w:
        w = max_w
        height = max(1, round(im.height * (w / im.width)))
    return _crop_alpha(_binary_alpha(_nearest(im, w, height)))


def by_width(im: Image.Image, width: int) -> Image.Image:
    im = _crop_alpha(_binary_alpha(im))
    if im.width < 1:
        return im
    h = max(1, round(im.height * (width / im.width)))
    return _crop_alpha(_binary_alpha(_nearest(im, width, h)))


def cover(im: Image.Image, w: int, h: int) -> Image.Image:
    im = im.convert("RGBA")
    scale = max(w / im.width, h / im.height)
    nw = max(w, round(im.width * scale))
    nh = max(h, round(im.height * scale))
    im = _nearest(im, nw, nh)
    left = max(0, (im.width - w) // 2)
    top = max(0, (im.height - h) // 2)
    im = im.crop((left, top, left + w, top + h))
    # Space plates are opaque; keep them that way so the sector fills the window.
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, _a = px[x, y]
            px[x, y] = (r, g, b, 255)
    return im


def main() -> None:
    src = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/retro")
    if not (src / "manifest.json").is_file():
        sys.exit(f"missing manifest in {src}")
    raw = json.loads((src / "manifest.json").read_text())
    files: dict[str, str] = {}
    for group, items in raw.items():
        for item in items:
            rel = item["file"]
            stem = Path(rel).stem
            folder = Path(rel).parent.name
            im = Image.open(src / rel)
            out_im = _convert(folder, stem, im)
            dest_rel = f"{folder}/{stem}.png"
            dest = OUT / dest_rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            out_im.save(dest, optimize=True)
            files[stem] = dest_rel
            print(f"{dest_rel:48} {im.size} -> {out_im.size}")
    manifest = {
        "filter": "nearest",
        "files": files,
        "right_hulls": [
            "ship_allied_haulcraft",
            "ship_allied_escort",
            "ship_raider_barge",
        ],
        "left_hulls": [
            "ship_pirate_transport",
            "ship_corp_frigate",
            "ship_salvage_dreadnought",
        ],
        "portrait_size": PORTRAIT,
        "actor_height": ACTOR_H,
        "cell": 16,
        "backdrop": list(BACKDROP),
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"{len(files)} files")


def _convert(folder: str, stem: str, im: Image.Image) -> Image.Image:
    if folder == "backdrops":
        return cover(im, *BACKDROP)
    if folder == "portraits":
        return cell(im, PORTRAIT, PORTRAIT)
    if folder == "ships":
        return by_width(im, SHIP_W)
    if folder == "turrets":
        return by_height(im, 22, 40)
    if folder in ("crew", "enemies"):
        return by_height(im, ACTOR_H, 44)
    if folder == "fx":
        heights = {
            "fx_pdc_tracer": 8,
            "fx_thruster_plume": 26,
            "fx_railgun_flash": 22,
            "fx_impact_sparks": 18,
            "fx_explosion_small": 26,
            "fx_explosion_large": 40,
            "fx_debris_smoke": 22,
            "fx_breach_spark": 16,
        }
        return by_height(im, heights.get(stem, 20), 64)
    # tiles
    if stem.startswith("floor_") or stem.startswith("wall_") or stem.startswith("door_"):
        return cell(im, 16, 16)
    boxes = {
        "prop_crate_olive": (16, 14),
        "prop_crate_steel": (16, 14),
        "prop_barrel": (14, 22),
        "prop_console": (16, 14),
        "prop_locker": (14, 22),
        "hazard_fire": (14, 18),
    }
    mw, mh = boxes.get(stem, (16, 16))
    return fit(im, mw, mh)


if __name__ == "__main__":
    main()
