#!/usr/bin/env python3
"""Top-down zone diagrams for the single-deck layout drafts (needs Pillow).

One board per ship: the three options side by side, each with the hull outline
(1-cell skin, chamfered corners, row-filled), zone-coloured rooms, Korean + English
labels, door ticks where linked rooms meet, engines / prow / cargo pods, and a caption
with cell size, room cells and the link changes against today's graph.

Usage: python3 tools/single_deck/render_diagrams.py OUT_DIR
"""
from __future__ import annotations

import csv
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import drafts  # noqa: E402

CELL = 44
PAD = 2  # hull cells shown around the rooms
BG = (14, 15, 18)
GRID = (26, 30, 36)
HULL = (58, 66, 78)
HULL_EDGE = (150, 160, 172)
INK = (6, 7, 10)
ZONE_RGB = {
    "command": (62, 104, 156),
    "weapons": (150, 78, 68),
    "engineering": (176, 128, 52),
    "crew": (66, 130, 94),
}
ZONE_LABEL = {
    "command": ("지휘", "Command"), "weapons": ("무장", "Weapons"),
    "engineering": ("기관", "Engineering"), "crew": ("승조원·지원", "Crew / utility"),
}
FONT = ROOT / "fonts" / "fusion-pixel-12px-proportional-ko.otf"


def strings() -> dict[str, dict[str, str]]:
    out: dict[str, dict[str, str]] = {}
    with open(ROOT / "localization" / "strings.csv", encoding="utf-8", newline="") as fh:
        for row in csv.DictReader(fh):
            out[row["keys"]] = row
    return out


def zone_of(system: str) -> str:
    for z, systems in drafts.ZONES.items():
        if system in systems:
            return z
    return "crew"


def font(size: int = 12) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size)


def door_cells(doc: dict) -> list[tuple[tuple[int, int], tuple[int, int]]]:
    by = {r["id"]: r for r in doc["rooms"]}
    seen, out = set(), []
    for r in doc["rooms"]:
        for lid in r["links"]:
            key = tuple(sorted((r["id"], lid)))
            if key in seen:
                continue
            seen.add(key)
            a, b = r, by[lid]
            ra = (a["x"], a["y"], a["x"] + a["w"], a["y"] + a["h"])
            rb = (b["x"], b["y"], b["x"] + b["w"], b["y"] + b["h"])
            if ra[2] == rb[0] or rb[2] == ra[0]:
                y0, y1 = max(ra[1], rb[1]), min(ra[3], rb[3])
                y = y0 + (y1 - y0 - 1) // 2
                x = ra[2] if ra[2] == rb[0] else ra[0]
                out.append(((x, y), (x, y + 1)))  # vertical wall segment at x
            else:
                x0, x1 = max(ra[0], rb[0]), min(ra[2], rb[2])
                x = x0 + (x1 - x0 - 1) // 2
                y = ra[3] if ra[3] == rb[1] else ra[1]
                out.append(((x, y), (x + 1, y)))
    return out


def hull_cells(doc: dict) -> set[tuple[int, int]]:
    occ = set()
    for r in doc["rooms"]:
        for y in range(r["y"], r["y"] + r["h"]):
            for x in range(r["x"], r["x"] + r["w"]):
                occ.add((x, y))
    hull = set()
    for x, y in occ:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                hull.add((x + dx, y + dy))
    rows: dict[int, list[int]] = {}
    for x, y in hull:
        rows.setdefault(y, []).append(x)
    for y, xs in rows.items():
        for x in range(min(xs), max(xs) + 1):
            hull.add((x, y))
    return hull


def draw_option(ship: str, opt: str, st: dict) -> Image.Image:
    spec = drafts.OPTIONS[ship][opt]
    doc = drafts.build(ship, opt)
    gw, gh = doc["grid"]["w"], doc["grid"]["h"]
    cols, rows = gw + 2 * PAD, gh + 2 * PAD
    W, H = cols * CELL, rows * CELL
    im = Image.new("RGBA", (W, H), BG + (255,))
    d = ImageDraw.Draw(im)
    for x in range(cols + 1):
        d.line([(x * CELL, 0), (x * CELL, H)], fill=GRID)
    for y in range(rows + 1):
        d.line([(0, y * CELL), (W, y * CELL)], fill=GRID)
    ox = oy = PAD * CELL
    f12 = font(12)

    # Hull skin with chamfered convex corners.
    hull = hull_cells(doc)
    ch = int(CELL * 0.42)

    def cell_poly(c: tuple[int, int]) -> list[tuple[float, float]]:
        x, y = c
        x0, y0, x1, y1 = ox + x * CELL, oy + y * CELL, ox + (x + 1) * CELL, oy + (y + 1) * CELL
        n, s = (x, y - 1) in hull, (x, y + 1) in hull
        w, e = (x - 1, y) in hull, (x + 1, y) in hull
        pts: list[tuple[float, float]] = []
        pts += [(x0, y0 + ch), (x0 + ch, y0)] if (not n and not w) else [(x0, y0)]
        pts += [(x1 - ch, y0), (x1, y0 + ch)] if (not n and not e) else [(x1, y0)]
        pts += [(x1, y1 - ch), (x1 - ch, y1)] if (not s and not e) else [(x1, y1)]
        pts += [(x0 + ch, y1), (x0, y1 - ch)] if (not s and not w) else [(x0, y1)]
        return pts

    # Engines (aft = west), prow nose (east), cargo pods.
    mid_y = oy + (gh * CELL) // 2
    for i in range(spec["engines"]):
        off = (i - (spec["engines"] - 1) / 2) * CELL * 1.25
        cy = mid_y + off
        x1 = ox - CELL + 4
        d.polygon([(x1, cy - CELL * 0.4), (x1 - CELL * 0.7, cy - CELL * 0.55), (x1 - CELL * 0.7, cy + CELL * 0.55), (x1, cy + CELL * 0.4)],
                  fill=(70, 78, 90), outline=HULL_EDGE)
        d.polygon([(x1 - 4, cy - CELL * 0.22), (x1 - CELL * 0.6, cy - CELL * 0.3), (x1 - CELL * 0.6, cy + CELL * 0.3), (x1 - 4, cy + CELL * 0.22)],
                  fill=(150, 215, 255))
    right = ox + (gw + 1) * CELL
    top_y, bot_y = oy - CELL, oy + (gh + 1) * CELL
    d.polygon([(right, top_y + CELL * 1.0), (right + CELL * 0.8, mid_y - CELL * 0.4), (right + CELL * 0.8, mid_y + CELL * 0.4),
               (right, bot_y - CELL * 1.0)], fill=HULL, outline=HULL_EDGE)
    if spec.get("pods"):
        mx = ox + (gw * CELL) // 2
        pw = int(CELL * 3 if gw * CELL > 8 * CELL else CELL * 2)
        for side in (-1, 1):
            y0 = top_y - int(CELL * 0.7) if side < 0 else bot_y
            d.rounded_rectangle([mx - pw // 2, y0, mx + pw // 2, y0 + int(CELL * 0.7)], radius=6, fill=(88, 78, 62), outline=(200, 170, 110))
            d.text((mx - 24, y0 + 8), "CARGO", fill=(230, 210, 160), font=f12)
    for c in sorted(hull):
        pts = cell_poly(c)
        d.polygon(pts, fill=HULL)
    # Outline.
    for (x, y) in hull:
        x0, y0 = ox + x * CELL, oy + y * CELL
        for dx, dy, a, b in ((0, -1, (x0, y0), (x0 + CELL, y0)), (1, 0, (x0 + CELL, y0), (x0 + CELL, y0 + CELL)),
                             (0, 1, (x0, y0 + CELL), (x0 + CELL, y0 + CELL)), (-1, 0, (x0, y0), (x0, y0 + CELL))):
            if (x + dx, y + dy) not in hull:
                d.line([a, b], fill=HULL_EDGE, width=3)

    # Rooms.
    s = strings()
    for r in doc["rooms"]:
        z = zone_of(r["system"])
        rect = [ox + r["x"] * CELL + 2, oy + r["y"] * CELL + 2, ox + (r["x"] + r["w"]) * CELL - 2, oy + (r["y"] + r["h"]) * CELL - 2]
        d.rectangle(rect, fill=ZONE_RGB[z], outline=INK, width=2)
        # inner highlight
        d.line([(rect[0] + 2, rect[1] + 2), (rect[2] - 2, rect[1] + 2)], fill=tuple(min(255, c + 40) for c in ZONE_RGB[z]))
        key = r["name_key"]
        if r["id"] == "rail":
            key = "UI_ROOM_RAIL_A_NAME"
        ko, en = s[key]["ko"], s[key]["en"]
        d.text((rect[0] + 5, rect[1] + 5), ko, fill=(240, 244, 250), font=f12)
        d.text((rect[0] + 5, rect[1] + 19), en, fill=(210, 220, 232), font=f12)
        d.text((rect[0] + 5, rect[3] - 15), f"{r['w']}×{r['h']}", fill=(20, 22, 26), font=f12)
    # Doors.
    for a, b in door_cells(doc):
        if a[0] == b[0]:  # vertical wall -> door tick across it
            x = ox + a[0] * CELL
            y0 = oy + a[1] * CELL + 7
            d.rectangle([x - 4, y0, x + 4, y0 + CELL - 14], fill=(236, 196, 70), outline=INK)
        else:
            y = oy + a[1] * CELL
            x0 = ox + a[0] * CELL + 7
            d.rectangle([x0, y - 4, x0 + CELL - 14, y + 4], fill=(236, 196, 70), outline=INK)
    # Caption.
    add, rem = drafts.link_diff(ship, opt)
    cell = drafts.cell_px(gw, gh)
    cells = sum(w * h for _, _, w, h in spec["rooms"].values())
    cap_h = 92
    out = Image.new("RGB", (W, H + cap_h), BG)
    out.paste(im.convert("RGB"), (0, 0))
    d2 = ImageDraw.Draw(out)
    d2.text((8, H + 6), f"{opt}  {spec['name_ko']} / {spec['name']}", fill=(240, 244, 250), font=font(12))
    d2.text((8, H + 24), f"격자 {gw}×{gh} · 칸 {cell}px · 방 {cells}칸 · 문 {len(spec['links'])}개   grid {gw}x{gh}, {cell}px cells, {cells} room cells", fill=(170, 180, 192), font=font(12))
    graph = "연결: 현재와 동일 (시뮬 불변)   links: identical to today" if not add and not rem else \
        f"연결 변경: +{len(add)} −{len(rem)}   links changed: +{len(add)} -{len(rem)}"
    d2.text((8, H + 42), graph, fill=(236, 196, 70) if (add or rem) else (120, 210, 120), font=font(12))
    h1 = drafts.hops(ship, opt, "bridge", "drive")
    h2 = drafts.hops(ship, opt, "bridge", "reactor")
    d2.text((8, H + 60), f"브리지→추진 {h1}칸 · 브리지→원자로 {h2}칸   bridge→drive {h1} hops, bridge→reactor {h2}", fill=(170, 180, 192), font=font(12))
    return out


def board(ship: str, title: str, out: Path) -> None:
    opts = list(drafts.OPTIONS[ship])
    imgs = [draw_option(ship, o, {}) for o in opts]
    gap, head = 16, 70
    W = sum(i.width for i in imgs) + gap * (len(imgs) + 1)
    H = max(i.height for i in imgs) + head + gap
    bd = Image.new("RGB", (W, H), (10, 11, 14))
    d = ImageDraw.Draw(bd)
    d.text((gap, 10), title, fill=(240, 244, 250), font=font(24))
    x = gap
    # zone legend
    lx = gap
    for z, rgb in ZONE_RGB.items():
        d.rectangle([lx, 46, lx + 14, 60], fill=rgb, outline=INK)
        ko, en = ZONE_LABEL[z]
        d.text((lx + 20, 46), f"{ko} {en}", fill=(210, 220, 232), font=font(12))
        lx += 190
    d.rectangle([lx, 46, lx + 14, 60], fill=(236, 196, 70), outline=INK)
    d.text((lx + 20, 46), "문 door", fill=(210, 220, 232), font=font(12))
    d.text((lx + 130, 46), "뱃머리 → 오른쪽  prow = right", fill=(150, 160, 172), font=font(12))
    for im in imgs:
        bd.paste(im, (x, head))
        x += im.width + gap
    bd.save(out)
    print("wrote", out, bd.size)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    board("sparrow", "스패로 (아군) 한 층 배치 시안  Sparrow (player) single-deck drafts", out / "sparrow-options.png")
    board("smuggler_runner", "밀수선 (적) 한 층 배치 시안  Smuggler (enemy) single-deck drafts — 적은 좌우 반전해서 사용  enemy is mirrored in game", out / "smuggler-options.png")
