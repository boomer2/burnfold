#!/usr/bin/env python3
"""Generate Burnfold art-direction mockups at 640x360 and 2x nearest.

Original pixel mockups for direction review. Not copied from other games.
Usage: python3 tools/art_direction_mockups.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
FONT_PATH = ROOT / "fonts/fusion-pixel-12px-proportional-ko.otf"
OUT_BOX = Path("/workspace/art-dir")
OUT_REPO = ROOT / "docs/art-direction"
W, H = 640, 360
TILE = 16
UNIT_H = 24

# CQB m1_three_rooms
MAP_ROWS = [
    "##############################",
    "#E.......#..........#........#",
    "#........#....cc....#...c....#",
    "#..cc....D..........D........#",
    "#........#..........#..c.....#",
    "#........#....cc....#........#",
    "#........#..........#........#",
    "##############################",
]
PLAYER = (2, 2)
ENEMIES = [(14, 3, "thug"), (23, 5, "turgan"), (26, 2, "target")]
# visible cells: airlock + crew deck fully, bridge left edge only
FOG_X = 24


def hx(s: str) -> tuple[int, int, int]:
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


# ---------------------------------------------------------------------------
# Palettes (24 / 28 / 20 colors). Ally = cool, enemy = warm, never red-vs-green.
# ---------------------------------------------------------------------------
ASH = {
    "void": hx("0C0D11"),
    "panel": hx("16181F"),
    "panel2": hx("1E2129"),
    "floor": hx("2A2D36"),
    "floor_hi": hx("3A3E49"),
    "floor_lo": hx("1E2128"),
    "wall": hx("4A4E58"),
    "wall_hi": hx("6B707C"),
    "wall_lo": hx("2C2F36"),
    "metal": hx("8A8F99"),
    "rust": hx("8A4A32"),
    "rust_hi": hx("B86840"),
    "amber": hx("E0A04A"),
    "amber_dk": hx("A66C28"),
    "teal": hx("3DB8B0"),
    "teal_dk": hx("1E6E6A"),
    "teal_lt": hx("8EE8E0"),
    "cream": hx("E6E0D4"),
    "dim": hx("9AA0A8"),
    "ink": hx("08090B"),
    "fire": hx("E07030"),
    "fire_core": hx("F0D080"),
    "life": hx("5A9A6A"),
    "cover": hx("3A4A3C"),
    "blood": hx("7A3030"),
    "gold": hx("D4C078"),
    "gold_dk": hx("8A7840"),
    "window": hx("6A8AAA"),
}

LANTERN = {
    "void": hx("07060C"),
    "panel": hx("100E18"),
    "panel2": hx("1A1624"),
    "floor": hx("1A1C2C"),
    "floor_hi": hx("2A2438"),
    "floor_lo": hx("10101C"),
    "wall": hx("3A2E28"),
    "wall_hi": hx("5A4A3C"),
    "wall_lo": hx("241C18"),
    "metal": hx("8A7A62"),
    "rust": hx("A05A3A"),
    "rust_hi": hx("C87848"),
    "amber": hx("F0C878"),
    "amber_dk": hx("C4924A"),
    "teal": hx("4AD4E0"),
    "teal_dk": hx("2A7A88"),
    "teal_lt": hx("A8F0F4"),
    "cream": hx("E8D8B8"),
    "dim": hx("8A7A6A"),
    "ink": hx("06050A"),
    "fire": hx("E87838"),
    "fire_core": hx("FFE8A0"),
    "life": hx("4A8A6A"),
    "cover": hx("2A3828"),
    "blood": hx("8A2830"),
    "gold": hx("E0B860"),
    "gold_dk": hx("8A6030"),
    "window": hx("3A5068"),
    "brass": hx("C4924A"),
    "wine": hx("6A2838"),
    "lamp": hx("FFE8A8"),
}

REGISTRY = {
    "void": hx("141612"),
    "panel": hx("1C1E18"),
    "panel2": hx("262820"),
    "floor": hx("3A3C34"),
    "floor_hi": hx("4A4C44"),
    "floor_lo": hx("2A2C24"),
    "wall": hx("5A5C54"),
    "wall_hi": hx("7A7C74"),
    "wall_lo": hx("2C2E26"),
    "metal": hx("8A8C82"),
    "rust": hx("8A4038"),
    "rust_hi": hx("B85848"),
    "amber": hx("C9A04A"),
    "amber_dk": hx("8A6C28"),
    "teal": hx("2A6A68"),
    "teal_dk": hx("1A4240"),
    "teal_lt": hx("7AB8B0"),
    "cream": hx("F0E8D4"),
    "dim": hx("8A8C80"),
    "ink": hx("101208"),
    "fire": hx("C05028"),
    "fire_core": hx("E8C878"),
    "life": hx("3A6A48"),
    "cover": hx("3A4A38"),
    "blood": hx("8A2820"),
    "gold": hx("C0A45A"),
    "gold_dk": hx("6A5828"),
    "window": hx("3A5A7A"),
    "paper": hx("D8D2C0"),
    "stamp": hx("C03A32"),
}

STYLES = {
    "ash": {
        "id": "A-ash-deck",
        "name_ko": "잿빛 갑판",
        "name_en": "Ash Deck",
        "pal": ASH,
        "kind": "ash",
        "order": list(ASH.keys()),
    },
    "lantern": {
        "id": "B-dock-lantern",
        "name_ko": "부두 등불",
        "name_en": "Dock Lantern",
        "pal": LANTERN,
        "kind": "lantern",
        "order": list(LANTERN.keys()),
    },
    "registry": {
        "id": "C-registry-plate",
        "name_ko": "등기 철판",
        "name_en": "Registry Plate",
        "pal": REGISTRY,
        "kind": "registry",
        "order": list(REGISTRY.keys()),
    },
}


def rgba(rgb, a=255):
    return (rgb[0], rgb[1], rgb[2], a)


def new_canvas(p, color="void"):
    return Image.new("RGBA", (W, H), rgba(p[color]))


def font():
    return ImageFont.truetype(str(FONT_PATH), 12)


def text(draw: ImageDraw.ImageDraw, xy, s, fill, anchor="lt"):
    draw.text(xy, s, font=font(), fill=rgba(fill) if len(fill) == 3 else fill, anchor=anchor)


def px(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), rgba(c) if len(c) == 3 else c)


def fill_rect(im, x, y, w, h, c):
    if w <= 0 or h <= 0:
        return
    draw = ImageDraw.Draw(im)
    draw.rectangle([x, y, x + w - 1, y + h - 1], fill=rgba(c) if len(c) == 3 else c)


def rect_outline(im, x, y, w, h, c):
    draw = ImageDraw.Draw(im)
    draw.rectangle([x, y, x + w - 1, y + h - 1], outline=rgba(c) if len(c) == 3 else c)


def hline(im, x, y, w, c):
    for i in range(w):
        px(im, x + i, y, c)


def vline(im, x, y, h, c):
    for i in range(h):
        px(im, x, y + i, c)


def blit_sprite(im, ox, oy, rows, cmap):
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch in (".", " "):
                continue
            col = cmap.get(ch)
            if col:
                px(im, ox + i, oy + j, col)


# ---------------------------------------------------------------------------
# 16x16 tiles
# ---------------------------------------------------------------------------
def tile_floor(p, kind, gx, gy):
    im = Image.new("RGBA", (TILE, TILE), rgba(p["floor"]))
    for y in range(TILE):
        for x in range(TILE):
            if kind == "ash":
                if x == 0 or y == 0:
                    px(im, x, y, p["floor_lo"])
                elif (x + y * 3 + gx + gy * 5) % 17 == 0:
                    px(im, x, y, p["floor_hi"])
                elif (x == 15 or y == 15) and (x + y) % 2 == 0:
                    px(im, x, y, p["floor_lo"])
            elif kind in ("lantern", "lantern_lit", "lantern_soft"):
                band = (y + gy) % 4
                base = p["floor_hi"] if kind == "lantern_soft" else (p["wall"] if kind == "lantern_lit" else p["floor"])
                px(im, x, y, base)
                if band == 0:
                    px(im, x, y, p["floor_lo"] if kind == "lantern" else p["floor"])
                elif (x + gx * 2) % 8 == 3 and band == 2 and kind == "lantern":
                    px(im, x, y, p["amber_dk"])
                elif (x + y + gx) % 13 == 0:
                    px(im, x, y, p["floor_hi"] if kind == "lantern" else p["wall_hi"])
            else:  # registry: stamped plate
                if x == 0 or y == 0:
                    px(im, x, y, p["floor_hi"])
                if x == 15 or y == 15:
                    px(im, x, y, p["floor_lo"])
                if x in (7, 8) or y in (7, 8):
                    if (x + y) % 2 == 0:
                        px(im, x, y, p["floor_lo"])
    return im


def tile_wall(p, kind):
    im = Image.new("RGBA", (TILE, TILE), rgba(p["wall"]))
    for y in range(TILE):
        for x in range(TILE):
            if x == 0 or y == 0 or x == 15 or y == 15:
                px(im, x, y, p["ink"])
            elif x == 1 or y == 1:
                px(im, x, y, p["wall_hi"] if kind != "lantern" else p["wall_hi"])
            elif x == 14 or y == 14:
                px(im, x, y, p["wall_lo"])
    # rivets / stamps
    rivets = [(3, 3), (12, 3), (3, 12), (12, 12)]
    for rx, ry in rivets:
        px(im, rx, ry, p["ink"])
        px(im, rx + 1, ry, p["metal"] if kind != "registry" else p["cream"])
    if kind == "registry":
        # stencil bar
        hline(im, 4, 8, 8, p["ink"])
    if kind == "lantern":
        hline(im, 2, 7, 12, p["wall_lo"])
        hline(im, 2, 8, 12, p["amber_dk"])
    return im


def tile_cover(p):
    im = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    # crate / low cover, 1px outline
    fill_rect(im, 2, 7, 12, 8, p["cover"])
    hline(im, 2, 7, 12, p["ink"])
    vline(im, 2, 7, 8, p["ink"])
    vline(im, 13, 7, 8, p["ink"])
    hline(im, 2, 14, 12, p["ink"])
    hline(im, 3, 8, 10, p["life"])  # light edge, not ally-green identity
    hline(im, 5, 10, 6, p["ink"])
    return im


def tile_door(p, open_=False):
    im = Image.new("RGBA", (TILE, TILE), rgba(p["floor"]))
    # door in a wall gap, vertical
    if open_:
        fill_rect(im, 0, 0, 4, 16, p["wall_lo"])
        vline(im, 0, 0, 16, p["ink"])
        vline(im, 3, 0, 16, p["ink"])
        # open jamb
        fill_rect(im, 13, 0, 3, 16, p["wall"])
        vline(im, 13, 0, 16, p["ink"])
        vline(im, 15, 0, 16, p["ink"])
    else:
        fill_rect(im, 3, 0, 10, 16, p["rust"])
        rect_outline(im, 3, 0, 10, 16, p["ink"])
        hline(im, 4, 1, 8, p["rust_hi"])
        px(im, 11, 8, p["amber"])  # handle
        vline(im, 7, 2, 12, p["ink"])
    return im


def tile_exit(p):
    im = Image.new("RGBA", (TILE, TILE), rgba(p["floor_lo"]))
    rect_outline(im, 1, 1, 14, 14, p["teal"])
    rect_outline(im, 2, 2, 12, 12, p["ink"])
    # chevron up (shape + teal, colorblind safe)
    for i, y in enumerate(range(5, 11)):
        hline(im, 8 - i, y, 1 + i * 2, p["teal_lt"] if i < 2 else p["teal"])
    return im


def tile_fog(p):
    im = Image.new("RGBA", (TILE, TILE), rgba(p["void"]))
    for y in range(TILE):
        for x in range(TILE):
            if (x + y) % 5 == 0:
                px(im, x, y, p["panel"])
    return im


# ---------------------------------------------------------------------------
# Units 16x24  (occupies tile + 8px head)
# k=ink outline, a=armor/body, h=highlight, v=visor, s=skin/trim, l=leg, b=boot
# ---------------------------------------------------------------------------
CAPTAIN = [
    "................",
    "......kkkk......",
    ".....kvvvvk.....",
    "....kkvvvvkk....",
    ".....khhhhk.....",
    "......kssk......",
    ".....kaaaak.....",
    "....kaaaaaak....",
    "....kahaaahk....",
    "....kaaaaaak....",
    ".....kabbak.....",
    ".....kbkkbk.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    "......k..k......",
    "......k..k......",
    "......k..k......",
    "......k..k......",
    ".....kk..kk.....",
    ".....kb..bk.....",
    ".....kk..kk.....",
    "................",
    "................",
]

THUG = [
    "................",
    ".....kkkkkk.....",
    "....kvvvvvvk....",
    "....kkvvvvkk....",
    ".....kssssk.....",
    "......kssk......",
    "....kkaaaakk....",
    "...kaaaaaaaak...",
    "...kahaaaaahk...",
    "...kaaaaaaaak...",
    "....kaaaaak.....",
    ".....kabbak.....",
    ".....kbkkbk.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    "......k..k......",
    "......k..k......",
    ".....kk..kk.....",
    ".....kb..bk.....",
    ".....kk..kk.....",
    "................",
    "................",
    "................",
]

TURGAN = [  # wider, shorter legs, heavy shoulders
    "................",
    "................",
    "....kkkkkkkk....",
    "...kvvvvvvvvk...",
    "...kkvvvvvvkk...",
    "....kssssssk....",
    "...kkaaaaaakk...",
    "..kaaaaaaaaaak..",
    "..kaaaaaaaaaak..",
    "..kahaaaaaaahk..",
    "...kaaaaaaaak...",
    "...kaaaaaaaak...",
    "....kabbak......"[0:16] if False else "....kabbbbak....",
    "....kbbbbbbk....",
    "....kbkxxkbk....".replace("x", ".") ,
    "....kl....lk....",
    "....kl....lk....",
    "....kl....lk....",
    "....kk....kk....",
    "....kb....bk....",
    "....kk....kk....",
    "................",
    "................",
    "................",
]

TARGET = [  # hat brim + coat
    "................",
    "....kkkkkkkk....",
    "...kvvvvvvvvk...",
    "....kkvvvvkk....",
    ".....kssssk.....",
    "......khhk......",
    "....kkaaaakk....",
    "...kaaaaaaaak...",
    "...kahhhaahak...",
    "...kaaaaaaaak...",
    "....kaaaaaak....",
    "....kaaaaak.....",
    ".....kabbak.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    ".....kl..lk.....",
    "......k..k......",
    "......k..k......",
    "......k..k......",
    ".....kk..kk.....",
    ".....kb..bk.....",
    ".....kk..kk.....",
    "................",
    "................",
]


def cmap_captain(p):
    return {
        "k": p["ink"],
        "a": p["teal"],
        "h": p["teal_lt"],
        "v": p["cream"],
        "s": p["teal_dk"],
        "l": p["teal_dk"],
        "b": p["wall_lo"],
    }


def cmap_thug(p):
    return {
        "k": p["ink"],
        "a": p["rust"],
        "h": p["rust_hi"],
        "v": p["amber"],
        "s": p["amber_dk"],
        "l": p["wall_lo"],
        "b": p["ink"],
    }


def cmap_turgan(p):
    return {
        "k": p["ink"],
        "a": p["wall"],
        "h": p["metal"],
        "v": p["amber_dk"],
        "s": p["rust"],
        "l": p["wall_lo"],
        "b": p["wall_lo"],
    }


def cmap_target(p):
    return {
        "k": p["ink"],
        "a": p["gold_dk"],
        "h": p["gold"],
        "v": p["cream"],
        "s": p["amber_dk"],
        "l": p["wall_lo"],
        "b": p["ink"],
    }


def draw_cursor(im, x, y, p, kind="cell"):
    c = p["cream"]
    # corner brackets, 5px, not a full box (readable on any floor)
    for n in range(5):
        px(im, x + n, y, c)
        px(im, x, y + n, c)
        px(im, x + 15 - n, y, c)
        px(im, x + 15, y + n, c)
        px(im, x + n, y + 15, c)
        px(im, x, y + 15 - n, c)
        px(im, x + 15 - n, y + 15, c)
        px(im, x + 15, y + 15 - n, c)
    if kind == "aim":
        for n in range(5):
            px(im, x + n, y, p["amber"])
            px(im, x, y + n, p["amber"])
            px(im, x + 15 - n, y, p["amber"])
            px(im, x + 15, y + n, p["amber"])
            px(im, x + n, y + 15, p["amber"])
            px(im, x, y + 15 - n, p["amber"])
            px(im, x + 15 - n, y + 15, p["amber"])
            px(im, x + 15, y + 15 - n, p["amber"])


def draw_path(im, cells, origin, p):
    for i, (cx, cy) in enumerate(cells):
        x = origin[0] + cx * TILE + 6
        y = origin[1] + cy * TILE + 6
        fill_rect(im, x, y, 4, 4, p["teal"] if i < len(cells) - 1 else p["teal_lt"])
        rect_outline(im, x, y, 4, 4, p["ink"])


# ---------------------------------------------------------------------------
# CQB scene
# ---------------------------------------------------------------------------
def draw_cqb(style):
    p = style["pal"]
    kind = style["kind"]
    im = new_canvas(p)
    d = ImageDraw.Draw(im)

    # top bar
    fill_rect(im, 0, 0, W, 18, p["panel"])
    hline(im, 0, 18, W, p["ink"])
    text(d, (8, 3), "번폴드  ·  방 3개 화물선", p["cream"])
    text(d, (W - 8, 3), "턴 2   함선 2초   아군 턴", p["dim"], anchor="rt")

    # map origin: 30*16=480, centered
    ox, oy = (W - 30 * TILE) // 2, 26
    # faintly frame the hull
    fill_rect(im, ox - 4, oy - 4, 30 * TILE + 8, 8 * TILE + 8, p["wall_lo"])
    rect_outline(im, ox - 4, oy - 4, 30 * TILE + 8, 8 * TILE + 8, p["ink"])

    floors = {}
    walls = tile_wall(p, kind)
    cover = tile_cover(p)
    door_s = tile_door(p, False)
    door_o = tile_door(p, True)
    ex = tile_exit(p)
    fog = tile_fog(p)

    # lantern: lamp positions in crew deck
    lamps = {(12, 2), (17, 5)} if kind == "lantern" else set()

    for gy, row in enumerate(MAP_ROWS):
        for gx, ch in enumerate(row):
            x, y = ox + gx * TILE, oy + gy * TILE
            seen = gx < FOG_X or gy == 0 or gy == 7 or ch == "#"
            if not seen and ch != "#":
                im.paste(fog, (x, y))
                continue
            if ch == "#":
                im.paste(walls, (x, y))
                continue
            fl = floors.get((gx % 4, gy % 4))
            if fl is None:
                fl = tile_floor(p, kind, gx, gy)
                floors[(gx % 4, gy % 4)] = fl
            # lantern lamp pool: brighter floor, not speckles
            if kind == "lantern" and ch not in "#":
                dist = min(abs(gx - lx) + abs(gy - ly) for lx, ly in lamps) if lamps else 99
                if dist <= 2:
                    fl = tile_floor(p, "lantern_lit" if dist == 0 else "lantern_soft", gx, gy)
            im.paste(fl, (x, y))
            if kind == "lantern" and (gx, gy) in lamps:
                # hanging lamp: small brass fixture, not a floor stain
                fill_rect(im, x + 6, y + 1, 4, 3, p["amber_dk"])
                rect_outline(im, x + 6, y + 1, 4, 3, p["ink"])
                px(im, x + 7, y + 2, p["lamp"])
                px(im, x + 8, y + 2, p["lamp"])
                vline(im, x + 7, y + 0, 2, p["metal"])
            if ch == "c":
                im.paste(cover, (x, y), cover)
            elif ch == "D":
                # first door open, second shut
                im.paste(door_o if gx < 15 else door_s, (x, y))
            elif ch == "E":
                im.paste(ex, (x, y), ex)

    # path from player toward first door
    draw_path(im, [(3, 2), (4, 2), (5, 3), (6, 3), (7, 3)], (ox, oy), p)

    # units (draw after tiles so heads overlap walls correctly)
    def unit_pos(cell):
        cx, cy = cell
        return ox + cx * TILE, oy + cy * TILE - 8

    blit_sprite(im, *unit_pos(PLAYER), CAPTAIN, cmap_captain(p))
    blit_sprite(im, *unit_pos(ENEMIES[0][:2]), THUG, cmap_thug(p))
    blit_sprite(im, *unit_pos(ENEMIES[1][:2]), TURGAN, cmap_turgan(p))
    blit_sprite(im, *unit_pos(ENEMIES[2][:2]), TARGET, cmap_target(p))

    # cursor on player
    draw_cursor(im, ox + PLAYER[0] * TILE, oy + PLAYER[1] * TILE, p)

    # mid HUD panel
    hy = oy + 8 * TILE + 10
    fill_rect(im, 8, hy, 320, 36, p["panel"])
    rect_outline(im, 8, hy, 320, 36, p["ink"])
    text(d, (14, hy + 3), "함장  보통   HP 10/10   AP 2   탄약 4/4", p["cream"])
    # stance pips
    for i, lab in enumerate(("은밀", "보통", "질주")):
        bx = 14 + i * 52
        by = hy + 18
        on = i == 1
        fill_rect(im, bx, by, 48, 14, p["teal_dk"] if on else p["panel2"])
        rect_outline(im, bx, by, 48, 14, p["teal"] if on else p["ink"])
        text(d, (bx + 24, by + 1), lab, p["cream"] if on else p["dim"], anchor="mt")
    text(d, (180, hy + 19), "이전  다음  행동  턴 종료", p["dim"])

    # log
    ly = hy + 42
    fill_rect(im, 8, ly, W - 16, H - ly - 8, p["panel"])
    rect_outline(im, 8, ly, W - 16, H - ly - 8, p["ink"])
    logs = [
        ("신디케이트 깡패 이동.", p["dim"]),
        ("문을 열었다.  양옆 방이 소음을 들었다.", p["cream"]),
        ("목표를 시야에 넣지 못했다.", p["dim"]),
        ("WASD 이동   Enter 확인   Esc 취소   Space 턴 종료", p["teal_lt"]),
    ]
    for i, (line, col) in enumerate(logs):
        text(d, (14, ly + 4 + i * 14), line, col)

    # style label sits in the top bar so it never covers the map
    tag = f"{style['name_ko']}  {style['name_en']}"
    text(d, (W // 2, 3), tag, p["amber"], anchor="mt")
    return im


# ---------------------------------------------------------------------------
# Ship system icons 16x16
# ---------------------------------------------------------------------------
def icon_base(p, bg):
    im = Image.new("RGBA", (TILE, TILE), rgba(bg))
    rect_outline(im, 0, 0, 16, 16, p["ink"])
    return im


def icon_bridge(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 2, 3, 12, 6, p["window"])
    hline(im, 2, 3, 12, p["ink"])
    fill_rect(im, 5, 10, 6, 4, p["teal_dk"])
    rect_outline(im, 5, 10, 6, 4, p["ink"])
    return im


def icon_rail(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 2, 6, 12, 4, p["metal"])
    rect_outline(im, 2, 6, 12, 4, p["ink"])
    fill_rect(im, 10, 5, 5, 6, p["amber_dk"])
    return im


def icon_pdc(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 5, 5, 6, 6, p["metal"])
    rect_outline(im, 5, 5, 6, 6, p["ink"])
    vline(im, 8, 2, 4, p["metal"])
    return im


def icon_life(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 4, 3, 8, 10, p["life"])
    rect_outline(im, 4, 3, 8, 10, p["ink"])
    px(im, 7, 7, p["teal_lt"])
    px(im, 9, 9, p["teal_lt"])
    return im


def icon_brig(p):
    im = icon_base(p, p["wall_lo"])
    for x in (4, 7, 10, 13):
        vline(im, x, 3, 10, p["metal"])
    hline(im, 3, 3, 11, p["ink"])
    hline(im, 3, 12, 11, p["ink"])
    return im


def icon_drive(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 3, 5, 7, 6, p["metal"])
    # nozzle
    for i in range(4):
        hline(im, 10, 6 + i, 3 + (1 if i in (1, 2) else 0), p["teal"])
    rect_outline(im, 3, 5, 7, 6, p["ink"])
    return im


def icon_reactor(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 4, 4, 8, 8, p["amber_dk"])
    rect_outline(im, 4, 4, 8, 8, p["ink"])
    fill_rect(im, 6, 6, 4, 4, p["fire_core"])
    return im


def icon_rad(p):
    im = icon_base(p, p["wall_lo"])
    for i in range(5):
        vline(im, 3 + i * 2, 3, 10, p["life"])
    hline(im, 3, 12, 10, p["ink"])
    return im


def icon_fold(p):
    im = icon_base(p, p["wall_lo"])
    # diamond
    pts = [(8, 2), (13, 8), (8, 13), (2, 8)]
    ImageDraw.Draw(im).polygon(pts, fill=rgba(p["gold_dk"]), outline=rgba(p["ink"]))
    fill_rect(im, 7, 7, 2, 2, p["gold"])
    return im


def icon_pod(p):
    im = icon_base(p, p["wall_lo"])
    fill_rect(im, 5, 3, 6, 11, p["metal"])
    rect_outline(im, 5, 3, 6, 11, p["ink"])
    fill_rect(im, 6, 5, 4, 3, p["window"])
    return im


ICONS = {
    "bridge": icon_bridge,
    "railgun_mount": icon_rail,
    "pdc": icon_pdc,
    "life_support": icon_life,
    "brig": icon_brig,
    "main_drive": icon_drive,
    "reactor": icon_reactor,
    "radiators": icon_rad,
    "fold_drive": icon_fold,
    "escape_pod": icon_pod,
}

SPARROW = [
    # deck 2
    [("bridge", "조종")],
    # deck 1
    [("railgun_mount", "레일"), ("railgun_mount", "레일"), ("pdc", "PDC"), ("life_support", "생명"), ("brig", "구금")],
    # deck 0
    [("main_drive", "엔진"), ("reactor", "원자로"), ("radiators", "방열"), ("fold_drive", "점프"), ("escape_pod", "탈출")],
]
SMUGGLER = [
    [("bridge", "조종")],
    [("pdc", "PDC"), ("railgun_mount", "레일"), ("life_support", "생명")],
    [("main_drive", "엔진"), ("reactor", "원자로"), ("radiators", "방열"), ("fold_drive", "점프")],
]



def _floor_fill(im, x, y, w, h, p, kind):
    for gy in range(0, h, TILE):
        for gx in range(0, w, TILE):
            tw, th = min(TILE, w - gx), min(TILE, h - gy)
            fl = tile_floor(p, kind if kind != "lantern" else "lantern", (x + gx) // TILE, (y + gy) // TILE)
            piece = fl.crop((0, 0, tw, th))
            im.paste(piece, (x + gx, y + gy))


def draw_hull(im, area, decks, p, kind, damaged=(), aimed=None, powered=None, fire=None, title=None, accent="teal"):
    """area: (x,y,w,h). decks: list of lists of (sys, label) top to bottom."""
    ax, ay, aw, ah = area
    powered = powered or set()
    damaged = set(damaged or [])
    fire = fire or set()
    # outer hull
    fill_rect(im, ax, ay, aw, ah, p["wall_lo"])
    rect_outline(im, ax, ay, aw, ah, p["ink"])
    # greeble / plating on the frame
    for gx in range(ax + 2, ax + aw - 2, 8):
        px(im, gx, ay + 2, p["metal"] if kind != "lantern" else p["amber_dk"])
        px(im, gx, ay + ah - 3, p["rust"] if kind == "ash" else p["ink"])
    if kind == "registry":
        rect_outline(im, ax + 2, ay + 2, aw - 4, ah - 4, p["cream"])
    elif kind == "lantern":
        hline(im, ax + 2, ay + 1, aw - 4, p["amber_dk"])
    else:
        hline(im, ax + 2, ay + 1, aw - 4, p["metal"])
        hline(im, ax + 2, ay + ah - 2, aw - 4, p["rust"])

    # engine nozzles at the bottom
    for i in range(3):
        nx = ax + aw // 2 - 20 + i * 14
        fill_rect(im, nx, ay + ah - 6, 10, 6, p["teal_dk"] if kind != "registry" else p["wall"])
        rect_outline(im, nx, ay + ah - 6, 10, 6, p["ink"])
        hline(im, nx + 2, ay + ah - 2, 6, p["teal_lt"] if accent == "teal" else p["amber"])

    d = ImageDraw.Draw(im)
    if title:
        text(d, (ax + 8, ay + 2), title, p["cream"])

    # fixed deck heights so rooms are dense, leftover is structure
    inner_x, inner_y = ax + 8, ay + 16
    inner_w = aw - 16
    shaft_w = 10
    rooms_x = inner_x + shaft_w + 2
    rooms_w = inner_w - shaft_w - 2
    row_h = 72
    rows = len(decks)
    total_h = row_h * rows
    # vertical shaft / ladder
    fill_rect(im, inner_x, inner_y, shaft_w, total_h, p["floor_lo"])
    rect_outline(im, inner_x, inner_y, shaft_w, total_h, p["ink"])
    for ly in range(inner_y + 4, inner_y + total_h - 2, 6):
        hline(im, inner_x + 2, ly, shaft_w - 4, p["metal"])

    for ri, rooms in enumerate(decks):
        n = len(rooms)
        cell_w = rooms_w // n
        ry = inner_y + ri * row_h
        hline(im, inner_x, ry, inner_w, p["ink"])
        for ci, (sys, lab) in enumerate(rooms):
            rx = rooms_x + ci * cell_w
            rw, rh = cell_w - 3, row_h - 4
            key = (ri, ci)
            _floor_fill(im, rx, ry + 1, rw, rh, p, kind)
            rect_outline(im, rx, ry + 1, rw, rh, p["ink"])
            # 32px system art
            ico = ICONS[sys](p).resize((32, 32), Image.Resampling.NEAREST)
            ix = rx + (rw - 32) // 2
            iy = ry + 8
            im.paste(ico, (ix, iy), ico)
            # console shelf under icon
            fill_rect(im, ix - 2, iy + 32, 36, 4, p["wall"])
            hline(im, ix - 2, iy + 32, 36, p["ink"])
            # power pips
            pips = 4 if sys == "reactor" else (2 if sys in ("main_drive", "fold_drive", "pdc") else 1)
            for pi in range(pips):
                px_ = rx + 4 + pi * 6
                py_ = ry + rh - 8
                if sys == "reactor":
                    col = p["amber"] if pi < 3 else p["wall_lo"]
                elif key in powered:
                    col = p["teal"]
                else:
                    col = p["wall_lo"]
                fill_rect(im, px_, py_, 5, 4, col)
                rect_outline(im, px_, py_, 5, 4, p["ink"])
            # tiny crew in occupied rooms
            if sys in ("bridge", "railgun_mount", "main_drive") and accent == "teal":
                cx, cy = rx + rw - 10, ry + rh - 14
                fill_rect(im, cx, cy, 5, 8, p["teal"])
                rect_outline(im, cx, cy, 5, 8, p["ink"])
                px(im, cx + 2, cy + 1, p["cream"])
            if key in damaged:
                for i in range(0, min(rw, rh), 2):
                    px(im, rx + 2 + i, ry + 2 + i, p["blood"])
            if key in fire:
                fill_rect(im, rx + rw - 10, ry + 4, 7, 9, p["fire"])
                px(im, rx + rw - 7, ry + 6, p["fire_core"])
                px(im, rx + rw - 8, ry + 8, p["fire_core"])
            if aimed == key:
                draw_room_cursor(im, rx, ry + 1, rw, rh, p["amber"])
            # small label
            text(d, (rx + 3, ry + 3), lab, p["dim"])

    # unused hull below decks: plating
    by = inner_y + total_h
    if by < ay + ah - 8:
        for gx in range(inner_x, inner_x + inner_w, 6):
            vline(im, gx, by + 2, min(8, ay + ah - 10 - by), p["wall"])


def draw_room_cursor(im, x, y, w, h, c):
    for n in range(5):
        px(im, x + n, y, c)
        px(im, x, y + n, c)
        px(im, x + w - 1 - n, y, c)
        px(im, x + w - 1, y + n, c)
        px(im, x + n, y + h - 1, c)
        px(im, x, y + h - 1 - n, c)
        px(im, x + w - 1 - n, y + h - 1, c)
        px(im, x + w - 1, y + h - 1 - n, c)


def draw_bar(im, x, y, w, h, t, fill, p, label, d):
    text(d, (x, y), label, p["dim"])
    by = y + 13
    fill_rect(im, x, by, w, h, p["panel2"])
    rect_outline(im, x, by, w, h, p["ink"])
    fw = max(1, int((w - 2) * t))
    fill_rect(im, x + 1, by + 1, fw, h - 2, fill)


def draw_ship(style):
    p = style["pal"]
    kind = style["kind"]
    im = new_canvas(p)
    d = ImageDraw.Draw(im)
    fill_rect(im, 0, 0, W, 18, p["panel"])
    hline(im, 0, 18, W, p["ink"])
    text(d, (8, 3), "일시 정지", p["amber"])
    text(d, (W // 2, 3), "선체 20 / 적 16    거리 40    열 18%", p["cream"], anchor="mt")

    # left sparrow, right smuggler
    draw_hull(
        im,
        (8, 24, 228, 300),
        SPARROW,
        p,
        kind,
        powered={(1, 0), (1, 1)},
        title="스패로",
    )
    # small crew dots in sparrow bridge
    # already drawn rooms

    draw_hull(
        im,
        (404, 24, 228, 300),
        SMUGGLER,
        p,
        kind,
        damaged={(2, 3)} if False else set(),
        aimed=(2, 3),  # fold
        fire={(1, 1)} if kind != "registry" else set(),
        title="밀수선",
        accent="amber",
    )

    # mid gauges
    mx, mw = 252, 136
    fill_rect(im, mx, 24, mw, 300, p["panel"])
    rect_outline(im, mx, 24, mw, 300, p["ink"])
    text(d, (mx + mw // 2, 30), "교전", p["cream"], anchor="mt")
    draw_bar(im, mx + 10, 52, mw - 20, 8, 0.72, p["teal"], p, "거리", d)
    draw_bar(im, mx + 10, 88, mw - 20, 8, 0.40, p["life"], p, "속도 차", d)
    draw_bar(im, mx + 10, 124, mw - 20, 8, 0.18, p["fire"], p, "열", d)
    draw_bar(im, mx + 10, 160, mw - 20, 8, 0.35, p["gold"], p, "점프 충전", d)

    # pause + command hint
    fill_rect(im, mx + 10, 200, mw - 20, 28, p["panel2"])
    rect_outline(im, mx + 10, 200, mw - 20, 28, p["amber"])
    text(d, (mx + mw // 2, 207), "일시 정지", p["amber"], anchor="mt")

    text(d, (mx + 10, 240), "조준  점프 드라이브", p["cream"])
    text(d, (mx + 10, 256), "명중  62%", p["dim"])
    text(d, (mx + 10, 280), "R 방열   C 승무원", p["dim"])

    text(d, (W - 8, H - 16), "WASD ± Enter Space", p["dim"], anchor="rt")

    tag = f"{style['name_ko']}  {style['name_en']}"
    tw = font().getbbox(tag)[2]
    fill_rect(im, 8, H - 18, tw + 10, 14, p["panel"])
    rect_outline(im, 8, H - 18, tw + 10, 14, p["ink"])
    text(d, (13, H - 17), tag, p["amber"])
    return im


def draw_palette(style):
    p = style["pal"]
    keys = list(p.keys())
    cols = 8
    rows = (len(keys) + cols - 1) // cols
    pad, sw, sh, gap = 8, 72, 28, 4
    w = pad * 2 + cols * (sw + gap)
    h = 36 + rows * (sh + gap) + 8
    im = Image.new("RGBA", (w, h), rgba(p["void"]))
    d = ImageDraw.Draw(im)
    text(d, (pad, 8), f"{style['name_ko']}  {style['name_en']}  ·  {len(keys)}색", p["cream"])
    for i, k in enumerate(keys):
        r, c = divmod(i, cols)
        # wait, I used cols as count in a row, so c = i % cols, r = i // cols
        r, c = i // cols, i % cols
        x = pad + c * (sw + gap)
        y = 28 + r * (sh + gap)
        fill_rect(im, x, y, sw, sh, p[k])
        rect_outline(im, x, y, sw, sh, p["ink"])
        # readable label: cream or ink depending on luminance
        lum = 0.2126 * p[k][0] + 0.7152 * p[k][1] + 0.0722 * p[k][2]
        col = p["ink"] if lum > 140 else p["cream"]
        text(d, (x + 3, y + 8), k, col)
    return im


def scale2(im: Image.Image) -> Image.Image:
    return im.resize((im.width * 2, im.height * 2), Image.Resampling.NEAREST)


def save_all(im: Image.Image, *rel: str):
    name = rel[-1]
    for root in (OUT_BOX, OUT_REPO):
        dest_dir = root.joinpath(*rel[:-1])
        dest_dir.mkdir(parents=True, exist_ok=True)
        path = dest_dir / name
        im.save(path)
        print("wrote", path)


def contact_sheet(images, labels, p_bg=(12, 13, 17)):
    # 3 columns (styles) x 2 rows (cqb, ship), each 640x360 — too big.
    # Instead 3x2 of 2x downscaled? Better: use 640 width thumbs (half = 320x180)
    tw, th = 320, 180
    pad = 8
    header = 20
    w = pad + 3 * (tw + pad)
    h = header + pad + 2 * (th + 16 + pad)
    im = Image.new("RGBA", (w, h), rgba(p_bg))
    d = ImageDraw.Draw(im)
    text(d, (pad, 4), "Burnfold 아트 방향 목업  ·  640×360 원본을 50%로만 배치 (검토용)", (230, 224, 212))
    for i, (img, lab) in enumerate(zip(images, labels)):
        r, c = divmod(i, 3)
        # 3 cols: i 0,1,2 row0; 3,4,5 row1
        c, r = i % 3, i // 3
        x = pad + c * (tw + pad)
        y = header + pad + r * (th + 16 + pad)
        thumb = img.resize((tw, th), Image.Resampling.NEAREST)
        im.paste(thumb, (x, y))
        rect_outline(im, x, y, tw, th, (8, 9, 11))
        text(d, (x, y + th + 1), lab, (230, 224, 212))
    return im


def main():
    OUT_BOX.mkdir(parents=True, exist_ok=True)
    OUT_REPO.mkdir(parents=True, exist_ok=True)
    cqb_imgs = []
    ship_imgs = []
    labels_c = []
    labels_s = []
    for key in ("ash", "lantern", "registry"):
        st = STYLES[key]
        sid = st["id"]
        cqb = draw_cqb(st)
        ship = draw_ship(st)
        pal = draw_palette(st)
        save_all(cqb, sid, "cqb-640.png")
        save_all(scale2(cqb), sid, "cqb-1280.png")
        save_all(ship, sid, "ship-640.png")
        save_all(scale2(ship), sid, "ship-1280.png")
        save_all(pal, sid, "palette.png")
        save_all(scale2(pal), sid, "palette-2x.png")
        cqb_imgs.append(cqb)
        ship_imgs.append(ship)
        labels_c.append(f"CQB  ·  {st['name_ko']}")
        labels_s.append(f"함선전  ·  {st['name_ko']}")
    sheet = contact_sheet(cqb_imgs + ship_imgs, labels_c + labels_s)
    save_all(sheet, "contact-sheet.png")
    print("done")


if __name__ == "__main__":
    main()
