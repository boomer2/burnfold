"""Orthographic TOP / SIDE / FRONT / BACK sheet from a voxel model, on flat white (the input of
views_to_slices.py). TOP looks straight down with the nose pointing down; SIDE has the nose
pointing left; same scale in all four views."""
from PIL import Image

WHITE = (255, 255, 255, 255)
GAP = 6


def views_image(m):
    top = Image.new("RGBA", (m.w, m.l), WHITE)
    side = Image.new("RGBA", (m.l, m.h), WHITE)
    front = Image.new("RGBA", (m.w, m.h), WHITE)
    back = Image.new("RGBA", (m.w, m.h), WHITE)
    # nearest voxel per line of sight
    for (x, y, z), c in sorted(m.v.items(), key=lambda kv: kv[0][2]):
        top.putpixel((x, y), c + (255,))                       # highest z wins (sorted ascending)
    best = {}
    for (x, y, z), c in m.v.items():
        k = ("s", y, z)
        if k not in best or x > best[k][0]:
            best[k] = (x, c)
        k = ("f", x, z)
        if k not in best or y > best[k][0]:
            best[k] = (y, c)
        k = ("b", x, z)
        if k not in best or y < best[k][0]:
            best[k] = (y, c)
    for k, (_, c) in best.items():
        if k[0] == "s":
            side.putpixel((m.l - 1 - k[1], m.h - 1 - k[2]), c + (255,))
        elif k[0] == "f":
            front.putpixel((m.w - 1 - k[1], m.h - 1 - k[2]), c + (255,))
        else:
            back.putpixel((k[1], m.h - 1 - k[2]), c + (255,))
    parts = [top, side, front, back]
    H = max(p.height for p in parts)
    W = sum(p.width for p in parts) + GAP * (len(parts) + 1)
    out = Image.new("RGBA", (W, H + 2 * GAP), WHITE)
    x = GAP
    for p in parts:
        out.paste(p, (x, GAP + (H - p.height) // 2))
        x += p.width + GAP
    return out
