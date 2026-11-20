#!/usr/bin/env python3
"""A-05 preview: draw each ship's decks top-down from data/ships/*.json.

Rooms are x,y,w,h cells (32px). Doors (same deck) are gold, hatches (between decks) are
cyan rings, the other decks show as faint outlines (confirmed rule 3, A-06 will do this in game).
Usage: tools/render_ship_plan.py [out_dir ...]   (default /workspace/art-dir/a05 and docs/art-direction/a05)
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
CELL = 32
SYS = {"bridge": "command", "railgun_mount": "weapon", "pdc": "defense", "reactor": "power", "radiators": "power",
       "main_drive": "propulsion", "fold_drive": "propulsion", "life_support": "support", "brig": "support",
       "escape_pod": "support"}
CAT = {  # system family -> fill
    "command": (70, 90, 120), "weapon": (120, 70, 70), "defense": (110, 90, 60), "power": (150, 110, 50),
    "propulsion": (60, 110, 110), "support": (70, 110, 80), "other": (90, 90, 100),
}


def anchor(a, b):
    ra = (a["x"], a["y"], a["x"] + a["w"], a["y"] + a["h"])
    rb = (b["x"], b["y"], b["x"] + b["w"], b["y"] + b["h"])
    if a["deck"] == b["deck"]:
        if ra[2] == rb[0] or rb[2] == ra[0]:
            y0, y1 = max(ra[1], rb[1]), min(ra[3], rb[3])
            return ("door", ra[2] - 1 if ra[2] == rb[0] else ra[0], rb[0] if ra[2] == rb[0] else rb[2] - 1, y0 + (y1 - y0 - 1) // 2, None)
        x0, x1 = max(ra[0], rb[0]), min(ra[2], rb[2])
        return ("doorv", x0 + (x1 - x0 - 1) // 2, ra[3] - 1 if ra[3] == rb[1] else ra[1], rb[1] if ra[3] == rb[1] else rb[3] - 1, None)
    x0, x1 = max(ra[0], rb[0]), min(ra[2], rb[2])
    y0, y1 = max(ra[1], rb[1]), min(ra[3], rb[3])
    return ("hatch", x0 + (x1 - x0 - 1) // 2, y0 + (y1 - y0 - 1) // 2, None, None)


def render(ship, categories, font):
    gw, gh = ship["grid"]["w"], ship["grid"]["h"]
    rooms = ship["rooms"]
    by_id = {r["id"]: r for r in rooms}
    decks = sorted({r["deck"] for r in rooms}, reverse=True)
    pad, head = 16, 28
    W = len(decks) * (gw * CELL + pad) + pad
    H = gh * CELL + head + pad * 2
    im = Image.new("RGB", (W, H), (22, 25, 31))
    d = ImageDraw.Draw(im)
    for i, deck in enumerate(decks):
        ox, oy = pad + i * (gw * CELL + pad), head + pad
        d.text((ox, oy - 22), f"{ship['id']}  deck {deck}", fill=(210, 215, 225), font=font)
        for x in range(gw + 1):
            d.line([(ox + x * CELL, oy), (ox + x * CELL, oy + gh * CELL)], fill=(36, 40, 48))
        for y in range(gh + 1):
            d.line([(ox, oy + y * CELL), (ox + gw * CELL, oy + y * CELL)], fill=(36, 40, 48))
        for r in rooms:  # other decks: faint outline only
            if r["deck"] != deck:
                d.rectangle([ox + r["x"] * CELL, oy + r["y"] * CELL, ox + (r["x"] + r["w"]) * CELL - 1, oy + (r["y"] + r["h"]) * CELL - 1],
                            outline=(52, 58, 70))
        for r in rooms:
            if r["deck"] != deck:
                continue
            col = CAT.get(categories.get(r.get("system"), "other"), CAT["other"])
            box = [ox + r["x"] * CELL, oy + r["y"] * CELL, ox + (r["x"] + r["w"]) * CELL - 1, oy + (r["y"] + r["h"]) * CELL - 1]
            d.rectangle(box, fill=col, outline=(200, 205, 215), width=2)
            d.text((box[0] + 5, box[1] + 4), r["id"], fill=(240, 242, 245), font=font)
            d.text((box[0] + 5, box[1] + 16), f"{r['w']}x{r['h']}", fill=(180, 186, 198), font=font)
        for r in rooms:
            for lid in r["links"]:
                if r["id"] > lid:
                    continue
                b = by_id[lid]
                kind, p, q, s, _ = anchor(r, b)
                if kind == "hatch":
                    if deck in (r["deck"], b["deck"]):
                        cx, cy = ox + p * CELL + CELL // 2, oy + q * CELL + CELL // 2
                        d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], outline=(80, 220, 235), width=3)
                elif r["deck"] == deck:
                    if kind == "door":  # p = a cell x, q = b cell x, s = y
                        x = ox + q * CELL if q > p else ox + p * CELL
                        d.rectangle([x - 3, oy + s * CELL + 6, x + 3, oy + s * CELL + CELL - 7], fill=(235, 190, 60))
                    else:  # p = x, q = a cell y, s = b cell y
                        y = oy + s * CELL if s > q else oy + q * CELL
                        d.rectangle([ox + p * CELL + 6, y - 3, ox + p * CELL + CELL - 7, y + 3], fill=(235, 190, 60))
    return im


def main():
    outs = [Path(a) for a in sys.argv[1:]] or [Path("/workspace/art-dir/a05"), ROOT / "docs/art-direction/a05"]
    cats = SYS
    try:
        font = ImageFont.load_default(size=11)
    except TypeError:
        font = ImageFont.load_default()
    for out in outs:
        out.mkdir(parents=True, exist_ok=True)
        for f in sorted((ROOT / "data/ships").glob("*.json")):
            ship = json.loads(f.read_text())
            render(ship, cats, font).save(out / f"plan-{ship['id']}.png")
            print("wrote", out / f"plan-{ship['id']}.png")


if __name__ == "__main__":
    main()
