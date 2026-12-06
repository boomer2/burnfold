"""Original large-source busts for hostiles and bounty targets (Burnfold ASF pipeline).

Same method and helpers as tools/asf_crew_source.py: a 512px source of smooth anti-aliased shapes,
small features laid out on the 32x32 grid (a cell is 16px) so they win the majority vote, and one
swatch per look (art/portraits/palette.json: shared + family + the look's own colours).
Hostiles vary by head, not only colour: closed helmets with a slit, twin lenses or a crest,
bare heads with a bandana, goggles, scars and hair, station-guard visors and antennae, Turgan
tusks, brow ridges and crests. The three wanted targets each carry bounty-gold epaulets and
a signature (smart-visor band, eyepatch + mohawk, gold ring + broken tusk).
Light comes from the upper left. Nothing is traced from another game.
"""
from __future__ import annotations

from PIL import Image, ImageChops

from asf_crew_source import CELL, SIZE, _Canvas, _cell, swatch  # noqa: F401  (swatch re-exported)

# Looks, in the order of the contact sheet.
THUG_LOOKS = ("foe_thug_0", "foe_thug_1", "foe_thug_2", "foe_thug_3")
GUARD_LOOKS = ("foe_guard_0", "foe_guard_1", "foe_guard_2")
BRUTE_LOOKS = ("foe_brute_0", "foe_brute_1", "foe_brute_2")
WANTED_LOOKS = ("wanted_0", "wanted_1", "wanted_2")
FOE_LOOKS = THUG_LOOKS + GUARD_LOOKS + BRUTE_LOOKS + WANTED_LOOKS


def _rect_mask(cv: _Canvas, x0, y0, x1, y1) -> Image.Image:
    return cv.mask(lambda d: d.rectangle([cv.s(x0), cv.s(y0), cv.s(x1), cv.s(y1)], fill=255))


def _shoulders(cv, c, pad, pad_hi=None, gold=None) -> Image.Image:
    sh = cv.shaded_ell(256, 470, 248, 150, c["suit"], c["suit_lo"], c["suit_hi"])
    low = _rect_mask(cv, 0, 366, SIZE, SIZE)
    for side in (-1, 1):
        band = ImageChops.multiply(ImageChops.multiply(cv.ell(256 + side * 196, 455, 54, 92), sh), low)
        cv.fill(band, pad)
        if pad_hi is not None:
            cv.fill(ImageChops.multiply(band, cv.ell(256 + side * 206, 420, 26, 22)), pad_hi, feather=3)
        if gold is not None:
            # bounty-gold epaulet trim across the pad
            cv.fill(ImageChops.multiply(band, _rect_mask(cv, 0, 392, SIZE, 406)), gold)
    return sh


def _collar(cv, c, high: bool = False, trim=None) -> None:
    ring = ImageChops.subtract(cv.ell(256, 318, 118, 40), cv.ell(256, 310, 78, 20))
    cv.fill(ring, c["collar"])
    if high:
        # high stand-up collar behind the jaw
        cv.fill(ImageChops.multiply(cv.ell(256, 290, 130, 62), _rect_mask(cv, 0, 250, SIZE, 340)), c["collar"])
        if trim is not None:
            cv.fill(ImageChops.subtract(cv.ell(256, 296, 130, 62), cv.ell(256, 296, 122, 55)), trim)


def _closed_helmet(cv, c, rx=148) -> Image.Image:
    return cv.shaded_ell(256, 198, rx, 162, c["suit"], c["suit_lo"], c["suit_hi"])


def _visor(cv, colour, rx=104, ry=72, cy=200) -> Image.Image:
    v = cv.ell(256, cy, rx, ry)
    cv.fill(v, colour)
    return v


def _bare_head(cv, c, rx=124, ry=138, cy=204) -> Image.Image:
    return cv.shaded_ell(256, cy, rx, ry, c["skin"], c["skin_lo"], c["skin"])


def _face_features(cv, c, head, mouth=True, brows=True, eyes=True, nose=True) -> None:
    """Brows row 10, eyes row 11 (cols 13-14 / 17-18), nose (16,13), mouth row 14: crew-look layout."""
    if brows:
        for x0, x1 in ((13, 15), (17, 19)):
            cv.bar(x0 * CELL + 1, 10.0 * CELL + 2, x1 * CELL - 1, 11.0 * CELL - 2, c["brow"], radius=5, clip=head)
    if eyes:
        for (x0, iris_col) in ((13, 14), (17, 17)):
            cv.blob((x0 + 1) * CELL, 11.5 * CELL, 15.2, 7.8, c["sclera"], clip=head)
            ix, iy = _cell(iris_col, 11)
            cv.blob(ix, iy, 7.6, 7.6, c["eyes"], clip=head)
    if nose:
        nx, ny = _cell(16, 13)
        cv.blob(nx, ny, 7.0, 7.0, c["skin_lo"], clip=head)
    if mouth:
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=head)


def _turgan_face(cv, c, head, tusks=2, mouth_row=15) -> None:
    """Heavy brow ridge, small amber eyes, broad nose, wide mouth, tusks (cells (13,16) and (18,16))."""
    cv.bar(12.1 * CELL, 10.0 * CELL + 1, 19.9 * CELL, 11.0 * CELL - 1, c["brow"], radius=6, clip=head)
    for col in (14, 17):
        ex, ey = _cell(col, 11)
        cv.blob(ex, ey, 7.2, 7.2, c["eyes"], clip=head)
    cv.bar(14.8 * CELL, 12.5 * CELL, 17.2 * CELL, 13.9 * CELL, c["skin_lo"], radius=6, clip=head)
    for nx in (15.55, 16.45):
        cv.blob(nx * CELL, 13.1 * CELL + 2, 3.6, 3.0, c["nostril"], clip=head)
    cv.bar(13.0 * CELL, mouth_row * CELL + 3, 19.0 * CELL, (mouth_row + 1) * CELL - 3, c["mouth"], radius=5, clip=head)
    for i, col in enumerate((13, 18)):
        if i >= tusks and tusks < 2:
            continue
        tx, ty = _cell(col, mouth_row + 1)
        cv.poly([(tx - 5.5, ty - 6), (tx + 5.5, ty - 6), (tx, ty + 6.5)], c["tusk"])


# ----------------------------------------------------------------- hostiles ----

def _thug(cv, c, look: str) -> None:
    sh = _shoulders(cv, c, c["pad"], c["pad_hi"])
    _collar(cv, c)
    if look in ("foe_thug_0", "foe_thug_1"):
        _closed_helmet(cv, c)
        _visor(cv, c["visor"])
        if look == "foe_thug_0":
            # glowing slit across rows 11-12
            cv.bar(7 * CELL, 11.6 * CELL, 25 * CELL, 12.9 * CELL, c["pad"], radius=6)
            cv.bar(9 * CELL, 12.0 * CELL, 23 * CELL, 12.7 * CELL, c["pad_hi"], radius=4)
            # side lugs for the comm pods break the helmet outline
            for col in (5, 26):
                lx, ly = _cell(col, 11)
                cv.blob(lx, ly, 15.0, 24.0, c["suit_lo"])
                cv.blob(lx, ly - 7, 5.0, 6.0, c["suit_hi"])
        else:
            # twin lenses (cells (8..9,11..12) and (14..15...)) and a crest ridge down the crown
            for col in (9, 21):
                lx, ly = _cell(col, 12)
                cv.blob(lx, ly, 15.0, 13.0, c["pad_hi"])
            cv.bar(15 * CELL, 1.0 * CELL, 17 * CELL, 8.0 * CELL, c["pad"], radius=5, clip=cv.ell(256, 198, 148, 162))
        for col in (14, 16):  # breather grille
            gx, gy = _cell(col, 16)
            cv.blob(gx, gy, 6.5, 6.5, c["grille"])
        return
    head = _bare_head(cv, c)
    if look == "foe_thug_2":
        # bandana over the brow (rows 8-9) with a knot on the right, dark stubble, scar on the cheek
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 8 * CELL, SIZE, 10 * CELL)), c["cloth"])
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 9 * CELL, SIZE, 10 * CELL)), c["cloth_lo"])
        cv.poly([(20.4 * CELL, 8.2 * CELL), (23.2 * CELL, 7.4 * CELL), (22.4 * CELL, 10.2 * CELL), (20.6 * CELL, 9.8 * CELL)], c["cloth"])
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 0, SIZE, 8 * CELL)), c["hair"])
        _face_features(cv, c, head)
        for col, row in ((18, 12), (19, 13), (19, 14)):
            sx, sy = _cell(col, row)
            cv.bar(sx - 4.2, row * CELL + 1, sx + 4.2, (row + 1) * CELL - 1, c["scar"], radius=3.5, clip=head)
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 15.2 * CELL, SIZE, SIZE)), c["hair_lo"])
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=head)
    else:  # foe_thug_3: shaved, goggles pushed up on the forehead, heavy stubble
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 0, SIZE, 7 * CELL)), c["hair_lo"])
        cv.bar(10.6 * CELL, 8.0 * CELL, 21.4 * CELL, 9.0 * CELL, c["grille"], radius=5, clip=head)
        for col in (13, 17):
            gx, gy = _cell(col + 0.5, 8.5)
            cv.blob(gx, gy, 14.5, 7.8, c["visor"], clip=head)
            cv.blob(gx - 5, gy - 2, 4.5, 3.0, c["pad_hi"], clip=head)
        _face_features(cv, c, head)
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 15.2 * CELL, SIZE, SIZE)), c["hair"])
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=head)
        # comms headset: an earcup on each side sticks out of the skull outline
        for col in (7.5, 24.5):
            ex, ey = _cell(col, 12.0)
            cv.blob(ex, ey, 13.0, 21.0, c["grille"])
            cv.blob(ex - 2, ey - 6, 4.5, 6.0, c["pad_hi"])


def _guard(cv, c, look: str) -> None:
    _shoulders(cv, c, c["pad"], gold=c["trim"])
    _collar(cv, c)
    helm = _closed_helmet(cv, c)
    # amber trim stripe across the crown (row 3-4)
    cv.fill(ImageChops.multiply(helm, _rect_mask(cv, 0, 3.2 * CELL, SIZE, 4.2 * CELL)), c["trim"])
    if look == "foe_guard_0":
        v = _visor(cv, c["visor"], 112, 66, 206)
        cv.fill(ImageChops.multiply(v, _rect_mask(cv, 0, 9.6 * CELL, SIZE, 12.0 * CELL)), c["screen"], feather=1)
        cv.bar(15 * CELL, 14 * CELL, 17 * CELL, 17 * CELL, c["suit_lo"], radius=4)  # chin filter
    elif look == "foe_guard_1":
        v = _visor(cv, c["visor"], 112, 66, 206)
        for col in (11, 18):
            lx, ly = _cell(col + 1.0, 11.5)
            cv.blob(lx, ly, 22.0, 15.0, c["screen"], clip=v)
        cv.bar(23 * CELL, 0.2 * CELL, 24 * CELL, 6.0 * CELL, c["suit_hi"], radius=4)   # comm antenna
        cv.blob(23.5 * CELL, 0.7 * CELL, 8, 8, c["trim"])
        cv.bar(15 * CELL, 14 * CELL, 17 * CELL, 17 * CELL, c["suit_lo"], radius=4)
    else:
        # officer: open-face helmet, visor raised, skin, moustache
        cv.fill(ImageChops.multiply(cv.ell(256, 86, 126, 56), _rect_mask(cv, 0, 0, SIZE, 128)), c["visor"])
        cv.bar(146, 51, 182, 63, c["screen"])
        opening = cv.ell(256, 214, 90, 102)
        cv.fill(opening, c["pad"])
        face = cv.ell(256, 220, 78, 90)
        cv.fill(face, c["skin_lo"])
        cv.fill(ImageChops.multiply(face, cv.ell(242, 210, 76, 84)), c["skin"], feather=2)
        cv.fill(ImageChops.multiply(opening, _rect_mask(cv, 0, 0, SIZE, 9.2 * CELL)), c["trim"])  # badge band
        _face_features(cv, c, face)
        cv.bar(14 * CELL + 1, 14 * CELL + 2, 15 * CELL, 15 * CELL - 2, c["hair"], radius=5, clip=face)
        cv.bar(17 * CELL, 14 * CELL + 2, 18 * CELL - 1, 15 * CELL - 2, c["hair"], radius=5, clip=face)
        cv.bar(15.0 * CELL + 2, 14.0 * CELL + 2, 17.0 * CELL - 2, 15.0 * CELL - 2, c["mouth"], radius=5, clip=face)


def _brute(cv, c, look: str) -> None:
    _shoulders(cv, c, c["pad"])
    _collar(cv, c)
    if look == "foe_brute_0":
        _closed_helmet(cv, c, rx=160)
        _visor(cv, c["visor"], 112, 60, 196)
        cv.bar(7 * CELL, 11.4 * CELL, 25 * CELL, 12.7 * CELL, c["eyes"], radius=6)
        for col in (13, 18):  # tusks show under the chin guard
            tx, ty = _cell(col, 15.6)
            cv.poly([(tx - 6, ty - 7), (tx + 6, ty - 7), (tx, ty + 8)], c["tusk"])
        cv.bar(12 * CELL, 14.2 * CELL, 20 * CELL, 15.0 * CELL, c["suit_lo"], radius=4)
        return
    head = _bare_head(cv, c, rx=134, ry=138)
    if look == "foe_brute_1":
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 8 * CELL, SIZE, 9.2 * CELL)), c["pad"])   # hazard head-band
        _turgan_face(cv, c, head, tusks=1)
        for col, row, off in ((18, 11, 0), (18, 12, 3), (19, 13, 3)):
            sx, sy = _cell(col, row)
            cv.bar(sx - 4.2 + off, row * CELL + 1, sx + 4.2 + off, (row + 1) * CELL - 1, c["scar"], radius=3.5, clip=head)
        tx, ty = _cell(18, 16)  # one tusk snapped to a stub
        cv.poly([(tx - 5.5, ty - 6), (tx + 5.5, ty - 6), (tx + 2, ty - 1)], c["tusk"])
    else:  # foe_brute_2: crest ridges up the crown, hazard face-paint stripes
        for col in (14, 15, 16, 17):
            cv.bar(col * CELL + 2, 0.4 * CELL, (col + 1) * CELL - 2, 8.0 * CELL, c["suit_lo"] if col in (15, 16) else c["skin_lo"], radius=5)
        _bare_head(cv, c, rx=134, ry=138)
        for col in (11, 20):
            cv.bar(col * CELL + 1, 11.6 * CELL, (col + 1) * CELL - 1, 14.4 * CELL, c["pad"], radius=5, clip=head)
        _turgan_face(cv, c, head)


# ------------------------------------------------------------------ wanted ----

def _wanted(cv, c, look: str) -> None:
    _shoulders(cv, c, c["pad"], gold=c["gold"])
    # bounty-gold epaulet studs
    for side in (-1, 1):
        cv.blob(256 + side * 196, 430, 16, 12, c["gold"])
    _collar(cv, c, high=True, trim=c["trim"])
    if look == "wanted_0":
        # corporate defector: slick silver hair, a smart-visor band across the eyes
        head = _bare_head(cv, c)
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 0, SIZE, 10 * CELL)), c["hair"])
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 17.3 * CELL, 0, SIZE, 10 * CELL)), c["hair_lo"], feather=2)
        _face_features(cv, c, head, brows=False, eyes=False)
        cv.bar(11.2 * CELL, 10.0 * CELL + 1, 20.8 * CELL, 12.0 * CELL - 1, c["collar"], radius=8, clip=head)
        cv.bar(11.8 * CELL, 10.6 * CELL, 20.2 * CELL, 11.4 * CELL, c["screen"], radius=5, clip=head)
        cv.bar(11.8 * CELL, 10.6 * CELL, 14.0 * CELL, 11.4 * CELL, c["trim"], radius=5, clip=head)
    elif look == "wanted_1":
        # pirate warlord: orange mohawk, shaved sides, eyepatch over the right eye, scar through the left brow
        for col in (14, 15, 16, 17):
            cv.bar(col * CELL + 1, 0.2 * CELL, (col + 1) * CELL - 1, 8.0 * CELL, c["hair"] if col in (14, 15) else c["hair_lo"], radius=6)
        head = _bare_head(cv, c)
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 14 * CELL, 0, 18 * CELL, 9.4 * CELL)), c["hair"])
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 16 * CELL, 0, 18 * CELL, 9.4 * CELL)), c["hair_lo"])
        _face_features(cv, c, head, eyes=False)
        # left eye normal, right eye patched
        cv.blob(14 * CELL, 11.5 * CELL, 15.2, 7.8, c["sclera"], clip=head)
        ix, iy = _cell(14, 11)
        cv.blob(ix, iy, 7.6, 7.6, c["eyes"], clip=head)
        cv.bar(17.0 * CELL, 10.8 * CELL, 19.0 * CELL, 12.4 * CELL, c["patch"], radius=6, clip=head)
        cv.poly([(11.0 * CELL, 8.6 * CELL), (12.0 * CELL, 8.2 * CELL), (20.6 * CELL, 11.0 * CELL), (20.0 * CELL, 11.6 * CELL)], c["patch"], clip=head)
        for col, row in ((12, 12), (12, 13), (13, 14)):
            sx, sy = _cell(col, row)
            cv.bar(sx - 4.2, row * CELL + 1, sx + 4.2, (row + 1) * CELL - 1, c["scar"], radius=3.5, clip=head)
    else:
        # Turgan crime boss: broad jaw, brow ridge, broken tusk, gold ring in the ear
        head = _bare_head(cv, c, rx=138, ry=140)
        _turgan_face(cv, c, head, tusks=1)
        tx, ty = _cell(18, 16)
        cv.poly([(tx - 5.5, ty - 6), (tx + 5.5, ty - 6), (tx + 1, ty)], c["tusk"])
        cv.fill(ImageChops.multiply(head, _rect_mask(cv, 0, 0, SIZE, 7 * CELL)), c["skin_lo"], feather=2)
        ex, ey = _cell(23.2, 13)
        cv.blob(ex, ey, 10.0, 12.0, c["gold"])
        cv.blob(ex, ey, 4.0, 6.0, c["skin_lo"])


def paint_foe(look: str, colors: dict[str, tuple[int, int, int]]) -> Image.Image:
    """Return the original 512x512 RGB painting for a hostile or wanted look."""
    if look not in FOE_LOOKS:
        raise ValueError(f"unknown foe look {look!r}")
    cv = _Canvas(colors["crt"])
    if look in THUG_LOOKS:
        _thug(cv, colors, look)
    elif look in GUARD_LOOKS:
        _guard(cv, colors, look)
    elif look in BRUTE_LOOKS:
        _brute(cv, colors, look)
    else:
        _wanted(cv, colors, look)
    return cv.result()


if __name__ == "__main__":
    import json
    import sys
    from pathlib import Path

    doc = json.loads((Path(__file__).resolve().parents[1] / "art" / "portraits" / "palette.json").read_text())
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/asf-work/foe-src")
    out.mkdir(parents=True, exist_ok=True)
    for look in FOE_LOOKS:
        paint_foe(look, swatch(doc, look)).save(out / f"{look}-source.png")
        print("wrote", out / f"{look}-source.png")
