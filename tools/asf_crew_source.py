"""Original large-source crew busts for the ASF pixelize pipeline (Burnfold).

Painted in code at 512x512 (drawn at 2x and smoothed): a bounty-hunter crew member in the
cool-white hardsuit with red shoulder bands, helmet open and visor raised so the face shows.
Light comes from the upper left. One painter, four looks (captain, deckhand, human, turgan);
colours come from art/portraits/palette.json. Nothing is traced from another game.

Lessons from the captain pilot, applied here:
- Small features are laid out on the 32x32 grid (a cell is 16px at 512) and drawn as smooth
  shapes that fill most of their cells, so they win the majority vote without a blocky source.
- Every look has its own swatch (the pipeline locks per look).
- Shapes are anti-aliased ellipses, polygons and soft crescents instead of per-cell squares.
The chest number is not baked in: the HUD stamps it at runtime (AsfPortrait).
"""
from __future__ import annotations

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 512
K = 2  # supersample factor
CELL = SIZE / 32.0

LOOKS = ("captain", "deckhand", "human", "turgan")
HAIR_STYLE = {"captain": "crop", "deckhand": "side", "human": "short", "turgan": "none"}
FEATURE = {"captain": "beard", "deckhand": "freckles", "human": "scar", "turgan": "turgan"}


def swatch(palette_doc: dict, look: str) -> dict[str, tuple[int, int, int]]:
    """shared + the look's family + the look's own colours, as name -> rgb tuple."""
    entry = palette_doc["looks"][look]
    out = {k: tuple(v) for k, v in palette_doc["shared"].items()}
    out.update({k: tuple(v) for k, v in palette_doc["families"][entry["family"]].items()})
    out.update({k: tuple(v) for k, v in entry.items() if k != "family"})
    return out


class _Canvas:
    def __init__(self, bg):
        self.n = SIZE * K
        self.im = Image.new("RGB", (self.n, self.n), bg)

    @staticmethod
    def s(v: float) -> float:
        return v * K

    def mask(self, fn) -> Image.Image:
        m = Image.new("L", (self.n, self.n), 0)
        fn(ImageDraw.Draw(m))
        return m

    def ell(self, cx, cy, rx, ry) -> Image.Image:
        s = self.s
        return self.mask(lambda d: d.ellipse([s(cx - rx), s(cy - ry), s(cx + rx), s(cy + ry)], fill=255))

    def fill(self, mask: Image.Image, colour, feather: float = 0.0) -> None:
        if feather > 0:
            mask = mask.filter(ImageFilter.GaussianBlur(feather * K))
        self.im.paste(colour, (0, 0), mask)

    def shaded_ell(self, cx, cy, rx, ry, base, lo, hi, clip: Image.Image | None = None) -> Image.Image:
        """3-tone ball lit from the upper left; returns the (clipped) shape mask."""
        shape = self.ell(cx, cy, rx, ry)
        if clip is not None:
            shape = ImageChops.multiply(shape, clip)
        self.fill(shape, base)
        lit = self.ell(cx - rx * 0.16, cy - ry * 0.18, rx * 0.93, ry * 0.93)
        self.fill(ImageChops.multiply(shape, ImageChops.invert(lit)), lo, feather=2.5)
        spot = self.ell(cx - rx * 0.36, cy - ry * 0.4, rx * 0.34, ry * 0.3)
        self.fill(ImageChops.multiply(shape, spot), hi, feather=3.5)
        return shape

    def bar(self, x0, y0, x1, y1, colour, radius=None, clip: Image.Image | None = None) -> None:
        s = self.s
        r = radius if radius is not None else (y1 - y0) / 2.0
        m = self.mask(lambda d: d.rounded_rectangle([s(x0), s(y0), s(x1), s(y1)], radius=s(r), fill=255))
        if clip is not None:
            m = ImageChops.multiply(m, clip)
        self.fill(m, colour)

    def blob(self, cx, cy, rx, ry, colour, clip: Image.Image | None = None) -> None:
        m = self.ell(cx, cy, rx, ry)
        if clip is not None:
            m = ImageChops.multiply(m, clip)
        self.fill(m, colour)

    def poly(self, pts, colour, clip: Image.Image | None = None) -> None:
        s = self.s
        m = self.mask(lambda d: d.polygon([(s(x), s(y)) for x, y in pts], fill=255))
        if clip is not None:
            m = ImageChops.multiply(m, clip)
        self.fill(m, colour)

    def result(self) -> Image.Image:
        return self.im.resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def _cell(cx: float, cy: float) -> tuple[float, float]:
    """Centre of a 32-grid cell in 512 px."""
    return ((cx + 0.5) * CELL, (cy + 0.5) * CELL)


def paint_look(look: str, colors: dict[str, tuple[int, int, int]]) -> Image.Image:
    """Return the original 512x512 RGB painting for `look` using its swatch `colors`."""
    if look not in LOOKS:
        raise ValueError(f"unknown look {look!r}")
    c = colors
    cv = _Canvas(c["crt"])
    turgan = look == "turgan"

    # ---- shoulders, shoulder bands, collar ring ----
    sh = cv.shaded_ell(256, 470, 248, 150, c["suit"], c["suit_lo"], c["suit_hi"])
    for side in (-1, 1):
        band = cv.ell(256 + side * 196, 455, 54, 92)
        band = ImageChops.multiply(ImageChops.multiply(band, sh), cv.mask(lambda d: d.rectangle([0, cv.s(366), cv.n, cv.n], fill=255)))
        cv.fill(band, c["band"])
        glow = ImageChops.multiply(band, cv.ell(256 + side * 206, 420, 26, 22))
        cv.fill(glow, c["band_hi"], feather=3)
    ring = ImageChops.subtract(cv.ell(256, 318, 118, 40), cv.ell(256, 310, 78, 20))
    cv.fill(ring, c["collar"])
    cv.fill(ImageChops.multiply(ring, cv.ell(236, 308, 70, 20)), c["collar_hi"], feather=2)

    # ---- helmet shell (open), a little wider for the turgan ----
    hrx = 148 * (9.6 / 8.8) if turgan else 148
    hx, hy, hry = 256, 198, 162
    helm = cv.shaded_ell(hx, hy, hrx, hry, c["suit"], c["suit_lo"], c["suit_hi"])

    # Raised visor slab on the crown and its cyan glint (rows 2-6, glint on row 3).
    crown = cv.mask(lambda d: d.rectangle([0, 0, cv.n, cv.s(128)], fill=255))
    visor = ImageChops.multiply(cv.ell(256, 86, hrx - 22, 58), crown)
    cv.fill(visor, c["visor"])
    cv.fill(ImageChops.multiply(visor, cv.ell(236, 70, 70, 26)), c["visor"], feather=0)
    cv.bar(146, 51, 182, 63, c["glint"])

    # ---- face opening: padding rim, then skin with a lit crescent ----
    fx, fy = 256, 214
    frx = 90 * (6.4 / 5.3) if turgan else 90
    fry = 102 * (6.6 / 6.2) if turgan else 102
    opening = cv.ell(fx, fy, frx, fry)
    cv.fill(opening, c["pad"])
    face = cv.ell(fx, fy + 6, frx - 12, fry - 12)
    cv.fill(face, c["skin_lo"])
    lit = cv.ell(fx - 14, fy - 4, frx - 14, fry - 18)
    cv.fill(ImageChops.multiply(face, lit), c["skin"], feather=2)

    # ---- hair / brow ridge (rows 7-9) ----
    style = HAIR_STYLE[look]
    top_band = cv.mask(lambda d: d.rectangle([0, 0, cv.n, cv.s(10 * CELL)], fill=255))
    hair_area = ImageChops.multiply(opening, top_band)
    if style in ("crop", "short", "side"):
        cv.fill(hair_area, c["hair"])
        # right third in shade, like the helmet
        shade = ImageChops.multiply(hair_area, cv.mask(lambda d: d.rectangle([cv.s(17.3 * CELL), 0, cv.n, cv.n], fill=255)))
        cv.fill(shade, c["hair_lo"], feather=2)
        if style == "side":
            # swept red hair: also falls over the left temple (cols 11-12, rows 10-12)
            temple = cv.mask(lambda d: d.polygon([(cv.s(11.0 * CELL), cv.s(9.5 * CELL)), (cv.s(13.0 * CELL), cv.s(9.5 * CELL)),
                                                  (cv.s(13.0 * CELL), cv.s(12.0 * CELL)), (cv.s(12.0 * CELL), cv.s(12.6 * CELL)),
                                                  (cv.s(11.0 * CELL), cv.s(12.0 * CELL))], fill=255))
            cv.fill(ImageChops.multiply(temple, opening), c["hair"])
        if style == "short":
            # tight dark sideburns, cols 11 and 20, rows 10-11
            for col in (11, 20):
                cv.bar(col * CELL + 1, 10 * CELL, (col + 1) * CELL - 1, 12 * CELL - 2, c["hair"], radius=5, clip=opening)

    # ---- brows (row 10), eyes (row 11): cols 13-14 left, 17-18 right ----
    if turgan:
        # heavy brow ridge across the whole row, small amber eyes under it
        cv.bar(12.1 * CELL, 10.0 * CELL + 1, 19.9 * CELL, 11.0 * CELL - 1, c["brow"], radius=6, clip=face)
        for col in (14, 17):
            ex, ey = _cell(col, 11)
            cv.blob(ex, ey, 7.2, 7.2, c["eyes"], clip=face)
    else:
        for x0, x1 in ((13, 15), (17, 19)):
            cv.bar(x0 * CELL + 1, 10.0 * CELL + 2, x1 * CELL - 1, 11.0 * CELL - 2, c["brow"], radius=5, clip=face)
        for (x0, iris_col) in ((13, 14), (17, 17)):
            # sclera almond across both cells, iris in the inner cell
            cv.blob((x0 + 1) * CELL, 11.5 * CELL, 15.2, 7.8, c["sclera"], clip=face)
            ix, iy = _cell(iris_col, 11)
            cv.blob(ix, iy, 7.6, 7.6, c["eyes"], clip=face)

    # ---- nose (rows 12-13), mouth (row 14) ----
    if turgan:
        cv.bar(14.8 * CELL, 12.5 * CELL, 17.2 * CELL, 13.9 * CELL, c["skin_lo"], radius=6, clip=face)
        ny0 = 13.1 * CELL
        for nx in (15.55, 16.45):
            cv.blob(nx * CELL, ny0 + 2, 3.6, 3.0, c["nostril"], clip=face)
        cv.bar(13.0 * CELL, 15.0 * CELL + 3, 19.0 * CELL, 16.0 * CELL - 3, c["mouth"], radius=5, clip=face)
        for col in (13, 18):
            tx, ty = _cell(col, 16)
            cv.poly([(tx - 5.5, ty - 6), (tx + 5.5, ty - 6), (tx, ty + 6.5)], c["tusk"])
    else:
        nx, ny = _cell(16, 13)
        cv.blob(nx, ny, 7.0, 7.0, c["skin_lo"], clip=face)
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=face)

    # ---- look features ----
    feat = FEATURE[look]
    if feat == "beard":
        # grey beard over the jaw (rows 15-17) and moustache wings beside the mouth (row 14)
        jaw = ImageChops.multiply(face, cv.mask(lambda d: d.rectangle([0, cv.s(15 * CELL), cv.n, cv.n], fill=255)))
        cv.fill(jaw, c["hair_lo"])
        cv.fill(ImageChops.multiply(jaw, cv.mask(lambda d: d.rectangle([0, cv.s(15 * CELL), cv.s(13.5 * CELL), cv.n], fill=255))), c["hair_lo"])
        cv.bar(14 * CELL + 1, 14 * CELL + 2, 15 * CELL, 15 * CELL - 2, c["hair_lo"], radius=5, clip=face)
        cv.bar(17 * CELL, 14 * CELL + 2, 18 * CELL - 1, 15 * CELL - 2, c["hair_lo"], radius=5, clip=face)
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=face)
    elif feat == "freckles":
        # three freckles on the cheeks, each filling most of its cell
        for col, row in ((13, 13), (18, 13), (14, 14)):
            fx_, fy_ = _cell(col, row)
            cv.blob(fx_, fy_, 6.8, 6.8, c["skin_lo"], clip=face)
    elif feat == "scar":
        # a thin pale scar: a one-cell staircase through the right brow end and down the cheek,
        # each step a narrow bar that still fills most of its cell (a wide patch smudged at 32px)
        for col, row, off in ((19, 10, 0), (19, 11, 0), (18, 12, 3), (18, 13, 3)):
            sx, sy = _cell(col, row)
            cv.bar(sx - 4.2 + off, row * CELL + 1, sx + 4.2 + off, (row + 1) * CELL - 1, c["scar"], radius=3.5, clip=face)

    return cv.result()


if __name__ == "__main__":
    import json
    import sys
    from pathlib import Path

    doc = json.loads((Path(__file__).resolve().parents[1] / "art" / "portraits" / "palette.json").read_text())
    for look in LOOKS:
        dest = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/asf-work") / f"{look}-source.png"
        dest.parent.mkdir(parents=True, exist_ok=True)
        paint_look(look, swatch(doc, look)).save(dest)
        print("wrote", dest)
