"""Original large-source captain bust for the ASF pixelize pipeline.

Painted in code at 512×512: a bounty-hunter captain in a cool-white hardsuit,
red shoulder bands, visor raised so the face shows, grey cropped hair and a
short beard. Lighting from the upper left. Nothing is traced from another game.
"""
from __future__ import annotations

import math
from typing import Callable

from PIL import Image

SIZE = 512

# Colours match CrewPortraitPainter (and art/portraits/palette.json). The
# large source also uses in-between shades; the pipeline locks them later.
INK = (10, 11, 14)
CRT = (18, 34, 40)
SKIN = (196, 150, 118)
SKIN_LO = (150, 108, 84)
SKIN_HI = (214, 176, 148)  # in-between highlight; snaps to skin or sclera
HAIR = (168, 170, 172)
HAIR_LO = (134, 136, 138)
BROW = (120, 120, 122)
EYES = (30, 26, 26)
SCLERA = (232, 228, 220)
MOUTH = (96, 56, 48)
SUIT = (222, 228, 236)
SUIT_LO = (160, 168, 182)
SUIT_HI = (248, 250, 252)
BAND = (206, 44, 38)
BAND_HI = (218, 97, 92)
COLLAR = (64, 70, 80)
COLLAR_HI = (102, 107, 115)
VISOR = (30, 46, 66)
GLINT = (140, 222, 246)
PAD = (44, 48, 56)

DIGIT_1 = ["010", "110", "010", "010", "111"]  # IsoHudStyle.DIGITS["1"]


def _lerp(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def _blend(dst: tuple[int, int, int], src: tuple[int, int, int], a: float) -> tuple[int, int, int]:
    if a <= 0.0:
        return dst
    if a >= 1.0:
        return src
    return _lerp(dst, src, a)


def _ell_t(x: float, y: float, cx: float, cy: float, rx: float, ry: float) -> float:
    dx = (x + 0.5 - cx) / max(0.001, rx)
    dy = (y + 0.5 - cy) / max(0.001, ry)
    return dx * dx + dy * dy


def _cover(t: float, aa: float = 0.045) -> float:
    if t <= 1.0 - aa:
        return 1.0
    if t >= 1.0 + aa:
        return 0.0
    return (1.0 + aa - t) / (2.0 * aa)


def _shade(x: float, y: float, cx: float, cy: float, rx: float, ry: float,
           lo: tuple[int, int, int], base: tuple[int, int, int], hi: tuple[int, int, int]) -> tuple[int, int, int]:
    nx = (x + 0.5 - cx) / max(0.001, rx)
    ny = (y + 0.5 - cy) / max(0.001, ry)
    nz = math.sqrt(max(0.0, 1.0 - nx * nx - ny * ny))
    ndl = -0.55 * nx - 0.5 * ny + 0.67 * nz
    if ndl > 0.72:
        return _lerp(base, hi, min(1.0, (ndl - 0.72) / 0.28))
    if ndl < 0.22:
        return _lerp(base, lo, min(1.0, (0.22 - ndl) / 0.22))
    return base


def _stamp(pix, w: int, h: int, coverage: Callable[[int, int], float], colour: Callable[[int, int], tuple[int, int, int]],
           bbox: tuple[int, int, int, int]) -> None:
    x0, y0, x1, y1 = bbox
    for y in range(max(0, y0), min(h, y1)):
        for x in range(max(0, x0), min(w, x1)):
            a = coverage(x, y)
            if a <= 0.0:
                continue
            pix[x, y] = _blend(pix[x, y], colour(x, y), a)


def paint_captain(size: int = SIZE) -> Image.Image:
    """Return an original 512×512 (or `size`) RGB painting of the captain bust."""
    s = float(size) / float(SIZE)
    def sc(v: float) -> float:
        return v * s

    img = Image.new("RGB", (size, size), CRT)
    pix = img.load()
    w = h = size

    # Faint CRT scanlines on the backing, thinner than a 32px cell so majority
    # voting keeps a flat background.
    for y in range(h):
        if (y // max(1, int(round(2 * s)))) % 2 == 1:
            for x in range(w):
                pix[x, y] = _lerp(pix[x, y], INK, 0.18)

    # ---- shoulders / chest (cool-white hardsuit) ----
    sh_cx, sh_cy, sh_rx, sh_ry = sc(256), sc(470), sc(248), sc(150)

    def shoulders_cov(x, y):
        return _cover(_ell_t(x, y, sh_cx, sh_cy, sh_rx, sh_ry), 0.03)

    def shoulders_col(x, y):
        return _shade(x, y, sc(256), sc(400), sc(260), sc(160), SUIT_LO, SUIT, SUIT_HI)

    _stamp(pix, w, h, shoulders_cov, shoulders_col,
           (int(sh_cx - sh_rx - 4), int(sh_cy - sh_ry - 4), int(sh_cx + sh_rx + 4), h))

    # Red shoulder bands, left and right.
    for side in (-1, 1):
        bx = sc(256 + side * 196)
        def band_cov(x, y, bx=bx):
            if y < sc(368):
                return 0.0
            t = _ell_t(x, y, bx, sc(455), sc(52), sc(90))
            # Stay on the suit.
            if shoulders_cov(x, y) < 0.5:
                return 0.0
            return _cover(t, 0.06)
        def band_col(x, y):
            return _shade(x, y, sc(256), sc(400), sc(260), sc(160), BAND, BAND, BAND_HI)
        _stamp(pix, w, h, band_cov, band_col,
               (int(bx - sc(60)), int(sc(360)), int(bx + sc(60)), h))

    # Grid-aligned stamps (32x32 cells at this canvas). Features smaller than a
    # cell lose the majority vote, so eyes, brows, mouth, hair cap and the chest
    # number are painted to dominate their target cells, with a short antialiased rim.
    cell = size / 32.0

    def fill_cell(cx: int, cy: int, colour, inset: float = 1.0, oval: bool = True) -> None:
        x0, y0 = cx * cell, cy * cell
        x1, y1 = x0 + cell, y0 + cell
        cxp, cyp = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        rx = max(1.0, (cell * 0.5) - inset)
        ry = rx
        for y in range(max(0, int(y0) - 1), min(h, int(y1) + 2)):
            for x in range(max(0, int(x0) - 1), min(w, int(x1) + 2)):
                if oval:
                    a = _cover(_ell_t(x, y, cxp, cyp, rx, ry), 0.12)
                else:
                    px, py = x + 0.5, y + 0.5
                    dx = max(0.0, abs(px - cxp) - (rx - 1.2))
                    dy = max(0.0, abs(py - cyp) - (ry - 1.2))
                    a = 1.0 if dx == 0.0 and dy == 0.0 else _cover((dx / 1.6) ** 2 + (dy / 1.6) ** 2, 0.5)
                if a > 0.0:
                    pix[x, y] = _blend(pix[x, y], colour, a)

    # Chest number "1" (IsoHudStyle 3x5 stencil), one 32-grid cell per digit pixel.
    # Right chest, clear of the red band (cells 18-20 x 24-28).
    num_ox, num_oy = 18, 24
    for ry, row in enumerate(DIGIT_1):
        for rx, ch in enumerate(row):
            if ch == "1":
                fill_cell(num_ox + rx, num_oy + ry, COLLAR, inset=1.2, oval=False)

    # ---- collar ring ----
    def collar_cov(x, y):
        outer = _cover(_ell_t(x, y, sc(256), sc(318), sc(118), sc(40)), 0.05)
        inner = _cover(_ell_t(x, y, sc(256), sc(312), sc(78), sc(22)), 0.05)
        return max(0.0, outer - inner * 0.85)
    def collar_col(x, y):
        return COLLAR_HI if x + y < sc(560) else COLLAR
    _stamp(pix, w, h, collar_cov, collar_col, (int(sc(120)), int(sc(270)), int(sc(392)), int(sc(370))))

    # ---- helmet shell ----
    hx, hy, hrx, hry = sc(256), sc(198), sc(148), sc(162)

    def helm_cov(x, y):
        return _cover(_ell_t(x, y, hx, hy, hrx, hry), 0.03)

    def helm_col(x, y):
        return _shade(x, y, hx, hy, hrx, hry, SUIT_LO, SUIT, SUIT_HI)

    _stamp(pix, w, h, helm_cov, helm_col,
           (int(hx - hrx - 4), int(hy - hry - 4), int(hx + hrx + 4), int(hy + hry + 4)))

    # Raised visor sitting on top of the helmet (a dark slab with a cyan glint).
    def visor_cov(x, y):
        t = _ell_t(x, y, sc(256), sc(86), sc(126), sc(58))
        a = _cover(t, 0.05)
        if y > sc(118):
            a *= max(0.0, 1.0 - (y - sc(118)) / sc(16))
        if helm_cov(x, y) < 0.15 and y > sc(70):
            a *= 0.15
        return a
    def visor_col(x, y):
        c = _shade(x, y, sc(256), sc(80), sc(126), sc(58), INK, VISOR, _lerp(VISOR, GLINT, 0.25))
        if sc(48) < y < sc(70) and sc(150) < x < sc(230):
            if abs(_ell_t(x, y, sc(256), sc(86), sc(118), sc(50)) - 1.0) < 0.12:
                c = _lerp(c, GLINT, 0.85)
        return c
    _stamp(pix, w, h, visor_cov, visor_col, (int(sc(110)), int(sc(20)), int(sc(402)), int(sc(140))))
    # A 32-grid glint cell so the cyan highlight survives majority vote.
    fill_cell(10, 3, GLINT, inset=2.5)

    # Face opening (cut the helmet) with a dark padding rim, then skin.
    fx, fy, frx, fry = sc(256), sc(214), sc(90), sc(102)

    def opening_cov(x, y):
        return _cover(_ell_t(x, y, fx, fy, frx, fry), 0.04)

    def rim_cov(x, y):
        outer = opening_cov(x, y)
        inner = _cover(_ell_t(x, y, fx, fy + sc(4), frx - sc(10), fry - sc(10)), 0.05)
        return max(0.0, outer - inner)
    _stamp(pix, w, h, rim_cov, lambda x, y: PAD if y > sc(200) else COLLAR,
           (int(fx - frx - 4), int(fy - fry - 4), int(fx + frx + 4), int(fy + fry + 4)))

    def face_cov(x, y):
        return _cover(_ell_t(x, y, fx, fy + sc(6), frx - sc(12), fry - sc(12)), 0.04)

    def face_col(x, y):
        return _shade(x, y, fx - sc(8), fy - sc(4), frx, fry, SKIN_LO, SKIN, SKIN_HI)

    _stamp(pix, w, h, face_cov, face_col,
           (int(fx - frx), int(fy - fry), int(fx + frx), int(fy + fry)))

    # Hair: a solid grey crop that owns the forehead cells, no checker pattern
    # (the checker lost the majority vote and read as a smear).
    def hair_cov(x, y):
        # Hard stop at the end of 32-grid row 9 so brows (row 10) and eyes (row 11) stay clear.
        if y >= 10 * cell:
            return 0.0
        cap = _cover(_ell_t(x, y, sc(256), sc(140), sc(76), sc(40)), 0.05)
        fringe = _cover(_ell_t(x, y, sc(256), sc(152), sc(70), sc(18)), 0.06)
        a = max(cap, fringe)
        if opening_cov(x, y) < 0.35 and y > sc(140):
            a *= 0.0
        return a
    def hair_col(x, y):
        return _shade(x, y, sc(248), sc(140), sc(80), sc(50), HAIR_LO, HAIR, HAIR)
    _stamp(pix, w, h, hair_cov, hair_col, (int(sc(170)), int(sc(110)), int(sc(342)), int(sc(200))))
    # Guarantee the fringe wins its 32-grid row (full-cell fill so it holds the vote).
    for cx in range(12, 20):
        fill_cell(cx, 9, HAIR if cx % 2 == 0 else HAIR_LO, inset=0.6)

    # Brows, eyes, nose, mouth: fill nearly the whole cell so majority vote keeps them.
    for cx in (13, 14):
        fill_cell(cx, 10, BROW, inset=0.6, oval=False)
    for cx in (17, 18):
        fill_cell(cx, 10, BROW, inset=0.6, oval=False)
    # Left eye: sclera + iris. Right eye: iris + sclera (same as the 24px painter).
    fill_cell(13, 11, SCLERA, inset=0.6, oval=False)
    fill_cell(14, 11, EYES, inset=0.8, oval=False)
    fill_cell(17, 11, EYES, inset=0.8, oval=False)
    fill_cell(18, 11, SCLERA, inset=0.6, oval=False)

    def nose_cov(x, y):
        if face_cov(x, y) < 0.4:
            return 0.0
        bridge = _cover(_ell_t(x, y, sc(258), sc(230), sc(8), sc(16)), 0.15)
        tip = _cover(_ell_t(x, y, sc(260), sc(248), sc(10), sc(8)), 0.15)
        return max(bridge, tip)
    def nose_col(x, y):
        if x > sc(260):
            return SKIN_LO
        return _lerp(SKIN, SKIN_HI, 0.4)
    _stamp(pix, w, h, nose_cov, nose_col, (int(sc(240)), int(sc(214)), int(sc(276)), int(sc(262))))
    fill_cell(16, 13, SKIN_LO, inset=0.8)

    fill_cell(15, 14, MOUTH, inset=0.8, oval=False)
    fill_cell(16, 14, MOUTH, inset=0.8, oval=False)

    # Short grey beard on the jaw (rows 15-16 only), leaving the mouth cells clear.
    def beard_cov(x, y):
        if face_cov(x, y) < 0.25:
            return 0.0
        if y < 15 * cell or y >= 17 * cell:
            return 0.0
        return _cover(_ell_t(x, y, sc(256), sc(252), sc(64), sc(22)), 0.05)
    def beard_col(x, y):
        return _lerp(HAIR_LO, BROW, 0.4)
    _stamp(pix, w, h, beard_cov, beard_col, (int(sc(186)), int(15 * cell), int(sc(326)), int(17 * cell)))
    for cx in (12, 13, 18, 19):
        fill_cell(cx, 15, HAIR_LO, inset=0.6)
    for cx in range(13, 19):
        fill_cell(cx, 16, BROW, inset=0.6)

    return img



if __name__ == "__main__":
    import sys
    dest = sys.argv[1] if len(sys.argv) > 1 else "/tmp/asf-work/captain-source.png"
    paint_captain().save(dest)
    print("wrote", dest)
