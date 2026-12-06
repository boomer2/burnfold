#!/usr/bin/env python3
"""Contact sheet: the 16 directions of each given asset, one row per asset, scaled up."""
import json
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "..", "..", "art", "stack")


def main(out, scale, ids):
    rows = []
    for a in ids:
        meta = json.load(open(os.path.join(ART, a + ".json")))
        rows.append((Image.open(os.path.join(ART, a + "_sheet.png")).convert("RGBA"), meta))
    W = max(r[0].width for r in rows)
    H = sum(r[0].height for r in rows) + 4 * (len(rows) + 1)
    img = Image.new("RGBA", (W + 8, H), (20, 24, 32, 255))
    y = 4
    for sh, _ in rows:
        img.alpha_composite(sh, (4, y))
        y += sh.height + 4
    img.resize((img.width * scale, img.height * scale), Image.NEAREST).save(out)


if __name__ == "__main__":
    main(sys.argv[1], int(sys.argv[2]), sys.argv[3:])
