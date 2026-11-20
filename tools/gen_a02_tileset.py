#!/usr/bin/env python3
"""A-02 CQB environment tileset: 32px-cell sprite stacks.

Floors, autotile walls (straight / corner / T / end), pressure door
(closed / open), low cover (crate, barrier) and high cover. Walls are tall
enough that, at squash 0.85, their visual height reaches a soldier helmet.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gen_concept_stacks import (  # noqa: E402
    PALETTE,
    Volume,
    _mix,
    composite_stack,
    merge_manifest,
    slice_sheet,
    write_png,
)

OUT = ROOT / "art/stack"
PREVIEW = Path("/tmp/a02-preview")
BOX = Path("/workspace/art-dir/a02")
REPO = ROOT / "docs/art-direction/a02"

# Walls/doors use a slightly tighter squash so helmet-height occlusion is
# possible without 80+ slices (budget). Props keep 0.5.
WALL_SLICES = 48
WALL_SQUASH = 0.85
# stack_height = (48-1)*1.0*0.85 = 39.95px, plus footprint, covers a 38px soldier
# standing just behind a 16px-deep wall.
PROP_SQUASH = 0.5
HIGH_COVER_SLICES = 36
HIGH_COVER_SQUASH = 0.75


def _steel() -> tuple[int, int, int]:
    return PALETTE["steel"]


def _frame() -> tuple[int, int, int]:
    return PALETTE["ivory_lo"]


def _dark() -> tuple[int, int, int]:
    return PALETTE["ink"]


def _rivet_row(v: Volume, y: int, z: int, x0: int, x1: int, step: int = 5) -> None:
    for x in range(x0, x1, step):
        v.set(x, y, z, PALETTE["metal"])


def _lamp(v: Volume, x: int, y: int, z: int, color: tuple[int, int, int] | None = None) -> None:
    c = color or PALETTE["teal"]
    v.set(x, y, z, c)
    v.set(x, y, z + 1, PALETTE["teal_lt"] if c == PALETTE["teal"] else PALETTE["amber"])


def make_wall_straight() -> Volume:
    """East-west bulkhead, 32x16 footprint, helmet-height slices."""
    W, D, H = 32, 16, WALL_SLICES
    side, frame, dark = _steel(), _frame(), _dark()
    v = Volume(W, D, H)
    v.box(0, 2, 0, W, 14, H - 1, side, bevel_top=1)
    # ivory end posts so segments read as bolted plates when tiled
    v.box(0, 1, 0, 3, 15, H, frame, bevel_top=1)
    v.box(W - 3, 1, 0, W, 15, H, frame, bevel_top=1)
    # south facade recesses (camera-facing, high Y)
    v.fill(4, 12, 6, 15, 14, H - 6, _mix(side, dark, 0.35))
    v.fill(17, 12, 6, 28, 14, H - 6, _mix(side, dark, 0.35))
    # mid rail
    v.fill(3, 11, H // 2 - 1, W - 3, 14, H // 2 + 2, _mix(side, PALETTE["metal"], 0.4))
    # amber status studs at post height + mid
    _lamp(v, 1, 14, 8, PALETTE["amber"])
    _lamp(v, 1, 14, H - 8, PALETTE["amber"])
    _lamp(v, W - 2, 14, 8, PALETTE["amber"])
    _lamp(v, W - 2, 14, H - 8, PALETTE["amber"])
    # cap / top plate (readable from the high-angle camera)
    v.box(0, 2, H - 2, W, 14, H, frame, bevel_top=1)
    v.fill(4, 4, H - 2, 15, 12, H, _mix(side, dark, 0.35))
    v.fill(17, 4, H - 2, 28, 12, H, _mix(side, dark, 0.35))
    v.fill(0, 2, 0, W, 15, 2, _mix(side, dark, 0.3))
    _rivet_row(v, 3, H - 1, 5, 28, 6)
    return v


def make_wall_end() -> Volume:
    """Finished cap, 16x16, same height. Rotate for N/E/S/W."""
    W, D, H = 16, 16, WALL_SLICES
    side, frame, dark = _steel(), _frame(), _dark()
    v = Volume(W, D, H)
    v.box(1, 2, 0, W - 1, 14, H - 1, side, bevel_top=1)
    v.box(0, 1, 0, 3, 15, H, frame, bevel_top=1)
    v.box(W - 3, 1, 0, W, 15, H, frame, bevel_top=1)
    v.fill(4, 12, 6, W - 4, 14, H - 6, _mix(side, dark, 0.35))
    v.box(0, 2, H - 2, W, 14, H, frame, bevel_top=1)
    _lamp(v, 2, 14, 10, PALETTE["amber"])
    _lamp(v, W - 3, 14, 10, PALETTE["amber"])
    v.fill(0, 2, 0, W, 15, 2, _mix(side, dark, 0.3))
    return v


def make_wall_corner() -> Volume:
    """L-shaped corner in a 32x32 cell (arms along +X and +Y / south-east)."""
    W, D, H = 32, 32, WALL_SLICES
    side, frame, dark = _steel(), _frame(), _dark()
    v = Volume(W, D, H)
    # South arm (east-west), 16 deep at the south edge (y 16..30)
    v.box(0, 18, 0, W, 30, H - 1, side, bevel_top=1)
    # East arm (north-south), 16 wide at the east edge (x 16..30)
    v.box(18, 0, 0, 30, 18, H - 1, side, bevel_top=1)
    # Ivory posts at the three exposed ends and the inner corner
    v.box(0, 17, 0, 3, 31, H, frame, bevel_top=1)
    v.box(17, 0, 0, 31, 3, H, frame, bevel_top=1)
    v.box(29, 17, 0, 32, 31, H, frame, bevel_top=1)
    v.box(17, 29, 0, 31, 32, H, frame, bevel_top=1)
    # Recessed panels on the camera-facing (south) and east facades
    v.fill(5, 28, 6, 14, 30, H - 6, _mix(side, dark, 0.35))
    v.fill(19, 28, 6, 27, 30, H - 6, _mix(side, dark, 0.35))
    v.fill(28, 5, 6, 30, 14, H - 6, _mix(side, dark, 0.35))
    v.box(0, 18, H - 2, W, 30, H, frame, bevel_top=1)
    v.box(18, 0, H - 2, 30, 18, H, frame, bevel_top=1)
    _lamp(v, 1, 30, 10, PALETTE["amber"])
    _lamp(v, 30, 1, 10, PALETTE["amber"])
    return v


def make_wall_t() -> Volume:
    """T-junction in a 32x32 cell: east-west bar along the south + stem north."""
    W, D, H = 32, 32, WALL_SLICES
    side, frame, dark = _steel(), _frame(), _dark()
    v = Volume(W, D, H)
    # South bar
    v.box(0, 18, 0, W, 30, H - 1, side, bevel_top=1)
    # Stem going north from the mid of the bar (16 wide)
    v.box(8, 0, 0, 24, 18, H - 1, side, bevel_top=1)
    v.box(0, 17, 0, 3, 31, H, frame, bevel_top=1)
    v.box(W - 3, 17, 0, W, 31, H, frame, bevel_top=1)
    v.box(8, 0, 0, 24, 3, H, frame, bevel_top=1)
    v.fill(4, 28, 6, 12, 30, H - 6, _mix(side, dark, 0.35))
    v.fill(20, 28, 6, 28, 30, H - 6, _mix(side, dark, 0.35))
    v.box(0, 18, H - 2, W, 30, H, frame, bevel_top=1)
    v.box(8, 0, H - 2, 24, 18, H, frame, bevel_top=1)
    _lamp(v, 1, 30, 10, PALETTE["amber"])
    _lamp(v, W - 2, 30, 10, PALETTE["amber"])
    return v


def _door_frame(v: Volume, W: int, D: int, H: int, opening: bool) -> None:
    side, frame, dark = _steel(), _frame(), _dark()
    # Outer bulkhead around a 40px (W=64) or centered opening
    # Posts
    v.box(0, 1, 0, 8, D - 1, H, frame, bevel_top=1)
    v.box(W - 8, 1, 0, W, D - 1, H, frame, bevel_top=1)
    # Lintel and sill
    v.box(8, 2, H - 5, W - 8, D - 2, H, frame, bevel_top=1)
    v.box(8, 2, 0, W - 8, D - 2, 3, _mix(side, dark, 0.25))
    # Side walls behind the frame (so the opening has depth)
    v.box(6, 2, 3, 8, D - 2, H - 5, side)
    v.box(W - 8, 2, 3, W - 6, D - 2, H - 5, side)
    # Teal lamps on the lintel
    _lamp(v, 10, D - 3, H - 4, PALETTE["teal"])
    _lamp(v, W // 2, D - 3, H - 4, PALETTE["teal"])
    _lamp(v, W - 11, D - 3, H - 4, PALETTE["teal"])
    # Stencil-ish amber ticks (SEC mark, not readable lettering at this scale)
    for x in (14, 18, 22, W - 23, W - 19, W - 15):
        v.set(x, D - 3, H - 7, PALETTE["amber_dk"])


def make_door_closed() -> Volume:
    W, D, H = 64, 16, WALL_SLICES
    v = Volume(W, D, H)
    _door_frame(v, W, D, H, opening=False)
    # Sliding slab fills the opening
    slab = PALETTE["gun"]
    v.box(8, 3, 3, W - 8, 13, H - 5, slab, bevel_top=1)
    # Vertical seam down the middle, pocket handles
    v.fill(W // 2 - 1, 3, 3, W // 2 + 1, 13, H - 5, PALETTE["ink"])
    v.fill(10, 4, 8, 12, 6, H - 8, PALETTE["gun_lo"])
    v.fill(W - 12, 4, 8, W - 10, 6, H - 8, PALETTE["gun_lo"])
    # window slit with teal glass
    v.fill(W // 2 - 8, 12, H // 2 - 3, W // 2 + 8, 13, H // 2 + 3, PALETTE["teal_dk"])
    v.fill(W // 2 - 6, 12, H // 2 - 2, W // 2 + 6, 13, H // 2 + 2, PALETTE["teal"])
    return v


def make_door_open() -> Volume:
    W, D, H = 64, 16, WALL_SLICES
    v = Volume(W, D, H)
    _door_frame(v, W, D, H, opening=True)
    # Slab pocketed into the right jamb — a short tongue still visible
    v.box(W - 12, 3, 3, W - 8, 13, H - 5, PALETTE["gun_lo"])
    # Track on the sill
    v.fill(8, 12, 2, W - 8, 14, 3, PALETTE["ink"])
    return v


def make_floor_base() -> Volume:
    # Same language as floor_c so mixed fields still tile.
    v = Volume(32, 32, 3)
    base, hi, lo = PALETTE["floor"], PALETTE["floor_hi"], PALETTE["floor_lo"]
    seam, rivet = PALETTE["panel"], PALETTE["wall_lo"]
    v.fill(0, 0, 0, 32, 32, 2, lo)
    v.fill(0, 0, 2, 32, 32, 3, base)
    v.fill(0, 15, 2, 32, 17, 3, seam)
    v.fill(15, 0, 2, 17, 32, 3, seam)
    v.fill(16, 16, 2, 32, 32, 3, hi)
    v.fill(16, 15, 2, 32, 17, 3, seam)
    v.fill(15, 16, 2, 17, 32, 3, seam)
    for x, y in ((2, 2), (13, 2), (2, 13), (13, 13), (18, 18), (29, 18), (18, 29), (29, 29)):
        v.set(x, y, 2, rivet)
    return v


def make_floor_wear() -> Volume:
    v = make_floor_base()
    scuff = PALETTE["cover"]
    rust = PALETTE["rust"]
    # Worn patches, still in the dark range — not a bright checker.
    for x, y in (
        (4, 6), (5, 6), (4, 7), (9, 20), (10, 21), (11, 20),
        (22, 4), (23, 5), (24, 4), (20, 24), (21, 25), (26, 28),
        (7, 28), (8, 27),
    ):
        v.set(x, y, 2, scuff)
    for x, y in ((6, 10), (27, 9), (12, 26), (30, 22)):
        v.set(x, y, 2, rust)
    return v


def make_floor_hazard() -> Volume:
    v = make_floor_base()
    stripe, stripe_dk = PALETTE["stripe"], PALETTE["gold_dk"]
    ink = PALETTE["ink"]
    # Diagonal hazard band across one 16px plate, dark + gold, not ivory.
    for i in range(16):
        x, y = 2 + i, 2 + i
        if 0 <= x < 15 and 0 <= y < 15:
            v.set(x, y, 2, stripe if i % 2 == 0 else ink)
            if y + 1 < 15:
                v.set(x, y + 1, 2, stripe_dk if i % 2 == 0 else ink)
    return v


def make_cover_crate() -> Volume:
    """Cargo crate, ~waist high. 32x24x16, props.jpg language."""
    W, D, H = 32, 24, 16
    v = Volume(W, D, H)
    body, lo, hi = PALETTE["cover"], PALETTE["wall_lo"], PALETTE["steel"]
    v.box(1, 1, 0, W - 1, D - 1, H - 1, body, r=1, bevel_top=1)
    # Hazard stripe band
    for x in range(2, W - 2):
        col = PALETTE["stripe"] if (x // 3) % 2 == 0 else PALETTE["ink"]
        v.fill(x, 1, 6, x + 1, D - 1, 10, col)
    # Corner irons
    for x0, y0 in ((1, 1), (1, D - 4), (W - 4, 1), (W - 4, D - 4)):
        v.box(x0, y0, 0, x0 + 3, y0 + 3, H - 1, hi)
    # Lid seam and stencil ticks (CR-8942 impression)
    v.fill(2, 2, H - 2, W - 2, D - 2, H - 1, lo)
    for i, x in enumerate((8, 10, 12, 16, 18, 20, 22)):
        v.set(x, D // 2, H - 1, PALETTE["amber_dk"] if i % 2 == 0 else PALETTE["ivory_dk"])
    v.fill(1, 1, 0, W - 1, D - 1, 1, _mix(body, PALETTE["ink"], 0.35))
    return v


def make_cover_barrier() -> Volume:
    """Low portable barrier, waist-high, 32x12x14."""
    W, D, H = 32, 12, 14
    v = Volume(W, D, H)
    body, frame = PALETTE["wall"], PALETTE["ivory_dk"]
    v.box(0, 2, 0, W, 10, H - 1, body, bevel_top=1)
    v.box(0, 1, 0, 2, 11, H, frame)
    v.box(W - 2, 1, 0, W, 11, H, frame)
    # Chevron faces
    for i in range(0, W, 6):
        col = PALETTE["stripe"] if (i // 6) % 2 == 0 else PALETTE["ink"]
        v.fill(i, 9, 3, min(W, i + 3), 10, H - 3, col)
    v.box(0, 2, H - 2, W, 10, H, frame, bevel_top=1)
    return v


def make_cover_high() -> Volume:
    """Locker / high cover, chest-to-helm. 20x16x36."""
    W, D, H = 20, 16, HIGH_COVER_SLICES
    v = Volume(W, D, H)
    body, frame, dark = PALETTE["steel"], PALETTE["ivory_lo"], PALETTE["ink"]
    v.box(1, 2, 0, W - 1, D - 2, H - 1, body, bevel_top=1)
    v.box(0, 1, 0, 2, D - 1, H, frame, bevel_top=1)
    v.box(W - 2, 1, 0, W, D - 1, H, frame, bevel_top=1)
    # Door split and handle
    v.fill(W // 2 - 1, 2, 4, W // 2 + 1, D - 2, H - 4, dark)
    v.fill(W // 2 + 2, D - 3, H // 2 - 2, W // 2 + 4, D - 2, H // 2 + 2, PALETTE["metal"])
    # Vents near the top
    for z in (H - 10, H - 8, H - 6):
        v.fill(4, D - 3, z, W - 4, D - 2, z + 1, dark)
    _lamp(v, 3, D - 3, H - 5, PALETTE["teal"])
    v.box(1, 2, H - 2, W - 1, D - 2, H, frame, bevel_top=1)
    v.fill(1, 2, 0, W - 1, D - 1, 1, _mix(body, dark, 0.3))
    return v


def _font(size: int = 10):
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ):
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _label(draw: ImageDraw.ImageDraw, xy: tuple[int, int], text: str) -> None:
    font = _font()
    draw.text((xy[0] + 1, xy[1] + 1), text, fill=(5, 6, 8, 255), font=font)
    draw.text(xy, text, fill=(214, 220, 228, 255), font=font)


def make_tileset_sheet(packed: dict[str, tuple[Image.Image, dict]]) -> None:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    bg = PALETTE["void"] + (255,)

    def stack(name: str, yaw: float, squash: float) -> Image.Image:
        img, meta = packed[name]
        return composite_stack(
            img, meta["slice_w"], meta["slice_h"], meta["slices"], yaw, squash=squash
        )

    rows = [
        ("floors", [("floor_base", 0, PROP_SQUASH), ("floor_wear", 0, PROP_SQUASH), ("floor_hazard", 0, PROP_SQUASH)]),
        ("cover", [("cover_crate", 0, PROP_SQUASH), ("cover_barrier", 0, PROP_SQUASH), ("cover_high", 0, HIGH_COVER_SQUASH)]),
        ("walls", [("wall_straight", 0, WALL_SQUASH), ("wall_end", 0, WALL_SQUASH), ("wall_corner", 0, WALL_SQUASH), ("wall_t", 0, WALL_SQUASH)]),
        ("doors", [("door_closed", 0, WALL_SQUASH), ("door_open", 0, WALL_SQUASH)]),
    ]
    # Build a 640x360 sheet and a 2x version. Floors + cover share the short
    # top band so tall walls and doors still leave the cover row unclipped.
    sheet = Image.new("RGBA", (640, 360), bg)
    d = ImageDraw.Draw(sheet)
    _label(d, (8, 4), "A-02  CQB tileset  32px  wall squash 0.85  props 0.5")
    y = 18
    # Draw the two short rows side by side on the first band.
    band_y = y
    def draw_group(origin_x: int, origin_y: int, title: str, items: list, max_h: int) -> int:
        x = origin_x
        _label(d, (origin_x, origin_y), title)
        y2 = origin_y + 11
        row_h = 0
        for name, yaw, sq in items:
            im = stack(name, yaw, sq)
            if im.height > max_h:
                scale = max_h / im.height
                im = im.resize((max(1, int(im.width * scale)), max_h), Image.Resampling.NEAREST)
            sheet.alpha_composite(im, (x, y2))
            _label(d, (x, y2 + im.height + 1), name.replace("_", " "))
            x += im.width + 8
            row_h = max(row_h, im.height + 12)
        return y2 + row_h
    short_bottom = max(
        draw_group(8, band_y, "floors", rows[0][1], 28),
        draw_group(220, band_y, "cover", rows[1][1], 36),
    )
    y = short_bottom + 4
    for title, items in rows[2:]:
        x = 8
        _label(d, (8, y), title)
        y += 11
        row_h = 0
        max_h = 78
        for name, yaw, sq in items:
            im = stack(name, yaw, sq)
            if im.height > max_h:
                scale = max_h / im.height
                im = im.resize((max(1, int(im.width * scale)), max_h), Image.Resampling.NEAREST)
            if x + im.width > 632:
                x = 8
                y += row_h + 10
                row_h = 0
            sheet.alpha_composite(im, (x, y))
            _label(d, (x, y + im.height + 1), name.replace("_", " "))
            x += im.width + 8
            row_h = max(row_h, im.height + 12)
        y += row_h + 4
    write_png(sheet, PREVIEW / "tileset-sheet-640.png")
    write_png(sheet.resize((1280, 720), Image.Resampling.NEAREST), PREVIEW / "tileset-sheet-1280.png")

    # Isolated 4x of each piece
    for name, meta_sq in (
        ("floor_base", PROP_SQUASH),
        ("floor_wear", PROP_SQUASH),
        ("floor_hazard", PROP_SQUASH),
        ("wall_straight", WALL_SQUASH),
        ("wall_end", WALL_SQUASH),
        ("wall_corner", WALL_SQUASH),
        ("wall_t", WALL_SQUASH),
        ("door_closed", WALL_SQUASH),
        ("door_open", WALL_SQUASH),
        ("cover_crate", PROP_SQUASH),
        ("cover_barrier", PROP_SQUASH),
        ("cover_high", HIGH_COVER_SQUASH),
    ):
        im = stack(name, 0, meta_sq)
        pad = Image.new("RGBA", im.size, bg)
        pad.alpha_composite(im)
        write_png(pad, PREVIEW / f"{name}.png")
        write_png(pad.resize((pad.width * 4, pad.height * 4), Image.Resampling.NEAREST), PREVIEW / f"{name}-4x.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    models: list[tuple[str, Volume, float]] = [
        ("floor_base", make_floor_base(), PROP_SQUASH),
        ("floor_wear", make_floor_wear(), PROP_SQUASH),
        ("floor_hazard", make_floor_hazard(), PROP_SQUASH),
        ("wall_straight", make_wall_straight(), WALL_SQUASH),
        ("wall_end", make_wall_end(), WALL_SQUASH),
        ("wall_corner", make_wall_corner(), WALL_SQUASH),
        ("wall_t", make_wall_t(), WALL_SQUASH),
        ("door_closed", make_door_closed(), WALL_SQUASH),
        ("door_open", make_door_open(), WALL_SQUASH),
        ("cover_crate", make_cover_crate(), PROP_SQUASH),
        ("cover_barrier", make_cover_barrier(), PROP_SQUASH),
        ("cover_high", make_cover_high(), HIGH_COVER_SQUASH),
    ]
    packed: dict[str, tuple[Image.Image, dict]] = {}
    metas: list[dict] = []
    for name, vol, squash in models:
        img, meta = slice_sheet(vol, name)
        meta["squash"] = squash
        meta["source"] = "art/source_ai/props_crate_door.jpg"
        write_png(img, OUT / f"{name}.png")
        packed[name] = (img, meta)
        metas.append(meta)
        vis = (vol.d - 1) * squash
        print(f"  {name}: {vol.w}x{vol.h}x{vol.d}  squash={squash}  stack_h={vis:.1f}px")
    merge_manifest(metas)
    make_tileset_sheet(packed)
    for dest in (BOX, REPO):
        dest.mkdir(parents=True, exist_ok=True)
        for pth in PREVIEW.glob("*.png"):
            (dest / pth.name).write_bytes(pth.read_bytes())
    print("done")


if __name__ == "__main__":
    main()
