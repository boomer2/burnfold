#!/usr/bin/env python3
"""A-06 dedicated ship room / corridor stack pieces.

Procedural voxel volumes in the A-03b warship palette (Expanse/BSG used-future
navy). Original art, ballistic only. Not copied from other games.

Usage: python3 tools/gen_a06_rooms.py
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from gen_concept_stacks import Volume, composite_stack, merge_manifest, slice_sheet, write_png  # noqa: E402
import gen_a03b_tileset as a03b  # noqa: E402

OUT = ROOT / "art/stack"
BOX = Path("/workspace/art-dir/a06")
REPO = ROOT / "docs/art-direction/a06"

WALL_SLICES = a03b.WALL_SLICES  # 48
WALL_SQUASH = a03b.WALL_SQUASH  # 0.85
PROP_SQUASH = 0.70  # taller than A-03b 0.5 so machines read at zoom-to-fit
ICON_SQUASH = 0.55
HATCH_SQUASH = 0.50

GUN, GUN_HI, GUN_LO = a03b.GUN, a03b.GUN_HI, a03b.GUN_LO
OLIVE, OLIVE_LO = a03b.OLIVE, a03b.OLIVE_LO
INK, RIVET, HAZ, HAZ_DK = a03b.INK, a03b.RIVET, a03b.HAZ, a03b.HAZ_DK
STENCIL, CRT, CRT_DK = a03b.STENCIL, a03b.CRT, a03b.CRT_DK
RED, AMBER, CYAN = a03b.RED, a03b.AMBER, a03b.CYAN
DECK, DECK_HI, DECK_LO = a03b.DECK, a03b.DECK_HI, a03b.DECK_LO
mix, stripe = a03b.mix, a03b.stripe

# Per-system accents (muted, grounded).
ACCENT = {
    "bridge": CYAN,
    "railgun": AMBER,
    "pdc": (220, 120, 40),
    "reactor": (232, 188, 48),
    "drive": (160, 200, 220),
    "radiators": (160, 92, 58),
    "fold": (48, 140, 150),
    "pod": HAZ,
    "brig": (180, 70, 48),
    "life": (70, 150, 120),
}


def rivets(v: Volume, xs, ys, z, col=RIVET) -> None:
    for x in xs:
        for y in ys:
            v.set(x, y, z, col)


def lamp(v: Volume, x, y, z, col) -> None:
    v.set(x, y, z, col)
    v.set(x + 1, y, z, mix(col, (255, 255, 255), 0.35))


# ---------------------------------------------------------------------------
# 1-cell pressure hatch door (32px wide, same height as the 2-cell door)
# ---------------------------------------------------------------------------

def make_door_closed_1() -> Volume:
    W, D, H = 32, 16, WALL_SLICES
    v = Volume(W, D, H)
    a03b._hatch_frame(v, W, D, H)
    v.box(4, 3, 2, W - 4, 13, H - 6, GUN_LO, bevel_top=1)
    face = 12
    for x in range(5, W - 5):
        v.set(x, face, 3, GUN_HI)
        v.set(x, face, H - 8, GUN_HI)
    cx, cz, r = W // 2, (H - 6) // 2 + 1, 6
    for x in range(cx - r - 1, cx + r + 2):
        for z in range(cz - r - 1, cz + r + 2):
            d2 = (x - cx) ** 2 + (z - cz) ** 2
            if (r - 1) ** 2 <= d2 <= r ** 2 + 2:
                v.set(x, face, z, HAZ)
            elif d2 <= 2:
                v.set(x, face, z, GUN_HI)
    for t in range(-r + 1, r):
        v.set(cx + t, face, cz, GUN_HI)
        v.set(cx, face, cz + t, GUN_HI)
    for z in (10, H - 16):
        v.fill(5, face, z, 8, face + 1, z + 2, HAZ_DK)
        v.fill(W - 8, face, z, W - 5, face + 1, z + 2, HAZ_DK)
    return v


def make_door_open_1() -> Volume:
    W, D, H = 32, 16, WALL_SLICES
    v = Volume(W, D, H)
    a03b._hatch_frame(v, W, D, H)
    v.box(W - 8, 3, 2, W - 5, 13, H - 6, GUN_LO)
    for z in range(4, H - 8, 3):
        v.set(W - 8, 12, z, HAZ)
    v.fill(4, 11, 1, W - 4, 13, 2, INK)
    return v


# ---------------------------------------------------------------------------
# Deck hatch / ladder (replaces floor_hazard)
# ---------------------------------------------------------------------------

def make_hatch_closed() -> Volume:
    W, D, H = 32, 32, 10
    v = Volume(W, D, H)
    v.fill(0, 0, 0, W, D, 2, DECK_LO)
    v.fill(0, 0, 2, W, D, 3, DECK)
    # recessed well
    v.fill(6, 6, 1, 26, 26, 3, INK)
    v.box(7, 7, 3, 25, 25, 8, GUN, bevel_top=0)
    v.fill(9, 9, 7, 23, 23, 8, GUN_LO)
    # wheel lock
    cx, cy, r = 16, 16, 6
    face_z = 8
    for x in range(cx - r - 1, cx + r + 2):
        for y in range(cy - r - 1, cy + r + 2):
            d2 = (x - cx) ** 2 + (y - cy) ** 2
            if (r - 1) ** 2 <= d2 <= r ** 2 + 1:
                v.set(x, y, face_z, HAZ)
            elif d2 <= 2:
                v.set(x, y, face_z, GUN_HI)
    for t in range(-r + 1, r):
        v.set(cx + t, cy, face_z, GUN_HI)
        v.set(cx, cy + t, face_z, GUN_HI)
    # kick-plate ring
    for x in range(6, 26):
        v.set(x, 6, 2, stripe(x, 6, 6))
        v.set(x, 25, 2, stripe(x, 25, 6))
    for y in range(6, 26):
        v.set(6, y, 2, stripe(6, y, 6))
        v.set(25, y, 2, stripe(25, y, 6))
    return v


def make_hatch_open() -> Volume:
    W, D, H = 32, 32, 16
    v = Volume(W, D, H)
    v.fill(0, 0, 0, W, D, 2, DECK_LO)
    v.fill(0, 0, 2, W, D, 3, DECK)
    # lit shaft — cool-white well so an open hatch reads at 16–22px
    well = mix(CYAN, (255, 255, 255), 0.25)
    v.fill(8, 8, 0, 24, 24, 3, mix(INK, well, 0.55))
    v.fill(10, 10, 0, 22, 22, 2, mix(well, (255, 255, 255), 0.2))
    # ladder rails + rungs going down the south face of the well
    for z in range(0, H):
        v.set(11, 23, z, GUN_HI)
        v.set(20, 23, z, GUN_HI)
        if z % 3 == 0:
            v.fill(11, 23, z, 21, 24, z + 1, mix(GUN, (255, 255, 255), 0.2))
    # open lid leaned north, brighter hazard lip
    v.box(8, 2, 3, 24, 8, 8, GUN, bevel_top=1)
    for x in range(9, 23):
        v.set(x, 7, 7, HAZ if (x // 2) % 2 == 0 else INK)
        v.set(x, 6, 8, HAZ if (x // 2) % 2 == 0 else GUN_HI)
    lamp(v, 9, 3, 8, mix(CYAN, (255, 255, 255), 0.4))
    return v


# ---------------------------------------------------------------------------
# Hull exterior
# ---------------------------------------------------------------------------

def make_hull_edge() -> Volume:
    """Armored outer plate, 32×16, slightly shorter than interior bulkheads."""
    W, D, H = 32, 16, 36
    v = Volume(W, D, H)
    v.box(0, 2, 0, W, D - 1, H - 1, mix(GUN, INK, 0.25), bevel_top=1)
    face = D - 2
    for x in range(W):
        v.set(x, face, 0, INK)
        for z in range(1, 5):
            v.set(x, face, z, stripe(x, z, 8))
        v.set(x, face, 16, GUN_LO)
        v.set(x, face, 28, GUN_LO)
    for x in range(3, W, 4):
        v.set(x, face, 17, RIVET)
        v.set(x, face, 27, RIVET)
    # narrow viewport slit
    v.fill(10, face, 20, 22, face + 1, 24, mix(CYAN, INK, 0.65))
    v.box(0, 2, H - 2, W, D - 1, H, GUN_HI, bevel_top=1)
    return v


def make_hull_corner() -> Volume:
    W, D, H = 32, 32, 36
    v = Volume(W, D, H)
    # L-shaped armor
    v.box(0, 16, 0, W, D, H - 1, mix(GUN, INK, 0.25), bevel_top=1)
    v.box(16, 0, 0, W, 16, H - 1, mix(GUN, INK, 0.25), bevel_top=1)
    for x in range(16, W):
        for z in range(1, 5):
            v.set(x, 0, z, stripe(x, z, 8))
    for y in range(16, D):
        for z in range(1, 5):
            v.set(0, y, z, stripe(z, y, 8))
    return v


def make_hull_fill() -> Volume:
    """Dark hull plating used in the 1-cell margin around a deck."""
    W, D, H = 32, 32, 6
    v = Volume(W, D, H)
    v.fill(0, 0, 0, W, D, 3, mix(INK, GUN, 0.25))
    v.fill(0, 0, 3, W, D, 6, mix(GUN, INK, 0.45))
    for i in range(0, 32, 8):
        v.fill(i, 0, 4, i + 1, D, 5, GUN_LO)
        v.fill(0, i, 4, W, i + 1, 5, GUN_LO)
    return v


# ---------------------------------------------------------------------------
# Room machines
# ---------------------------------------------------------------------------

def make_prop_bridge() -> Volume:
    """Horseshoe command console, cyan CRTs facing south."""
    W, D, H = 64, 32, 24
    v = Volume(W, D, H)
    # deck plinth
    v.box(2, 8, 0, W - 2, D - 2, 6, GUN, bevel_top=0)
    # U-shaped desk (open to the south / camera)
    v.box(4, 8, 6, 18, D - 4, 12, GUN_LO)
    v.box(W - 18, 8, 6, W - 4, D - 4, 12, GUN_LO)
    v.box(4, 8, 6, W - 4, 16, 12, GUN_LO)
    # three CRTs on the north wall of the desk
    for x0 in (8, 26, 44):
        v.box(x0, 9, 12, x0 + 12, 14, H - 1, GUN, bevel_top=1)
        v.fill(x0 + 2, 13, 14, x0 + 10, 14, H - 3, INK)
        v.fill(x0 + 3, 13, 15, x0 + 9, 14, H - 4, mix(CYAN, CRT, 0.4))
        lamp(v, x0 + 1, 13, H - 2, CYAN)
    # chair backs (two)
    for x0 in (22, 36):
        v.box(x0, 20, 0, x0 + 8, 28, 10, OLIVE, bevel_top=1)
        v.fill(x0 + 2, 27, 6, x0 + 6, 28, 9, mix(CYAN, GUN, 0.5))
    rivets(v, range(6, 60, 6), (8,), 11)
    return v


def make_prop_railgun() -> Volume:
    """Long breech and recoil rails, amber power bus. 3×1 cells."""
    W, D, H = 96, 32, 20
    v = Volume(W, D, H)
    # mount bed
    v.box(2, 6, 0, W - 2, D - 4, 6, GUN, bevel_top=0)
    for x in range(4, W - 4, 4):
        v.fill(x, 8, 6, x + 2, D - 6, 7, GUN_LO)  # recoil rails
    # breech block
    v.box(12, 8, 6, 44, 24, 18, GUN_HI, bevel_top=1)
    v.fill(16, 23, 10, 28, 24, 16, INK)
    lamp(v, 18, 23, 17, AMBER)
    lamp(v, 22, 23, 17, RED)
    # barrel pointing east, leaving the room
    v.box(44, 12, 10, W - 2, 20, 16, mix(GUN, GUN_HI, 0.4))
    v.box(W - 10, 13, 11, W, 19, 15, GUN_LO)
    # amber bus
    v.fill(8, 7, 4, W - 8, 8, 5, AMBER)
    return v


def make_prop_pdc() -> Volume:
    """Compact rotary mount, orange accent, longer barrels for a readable silhouette."""
    W, D, H = 32, 32, 28
    v = Volume(W, D, H)
    v.box(3, 3, 0, 29, 29, 6, GUN, bevel_top=0)
    # octagonal shield house
    v.box(6, 6, 6, 26, 26, 16, mix(GUN, INK, 0.15), bevel_top=1)
    v.box(8, 8, 16, 24, 24, 20, GUN_HI, bevel_top=1)
    # turret ring
    cx, cy, r = 16, 16, 11
    for x in range(4, 28):
        for y in range(4, 28):
            d2 = (x - cx) ** 2 + (y - cy) ** 2
            if d2 <= r * r and d2 >= (r - 3) ** 2:
                v.set(x, y, 20, mix(GUN_HI, (220, 120, 40), 0.35))
    # six barrels clustered, pointing east, longer and thicker
    acc = (220, 120, 40)
    for by, bz in ((10, 14), (15, 14), (20, 14), (10, 19), (15, 19), (20, 19)):
        v.fill(14, by, bz, 31, by + 3, bz + 3, mix(GUN_LO, acc, 0.25))
        v.fill(28, by, bz, 32, by + 3, bz + 3, mix(acc, (255, 180, 80), 0.4))
    lamp(v, 7, 7, 18, acc)
    lamp(v, 7, 22, 18, acc)
    return v


def make_prop_reactor() -> Volume:
    """Vertical core cylinder with hazard jacket."""
    W, D, H = 48, 48, 28
    v = Volume(W, D, H)
    v.box(4, 4, 0, 44, 44, 4, GUN, bevel_top=0)
    cx, cy, r = 24, 24, 14
    for z in range(4, H - 2):
        for x in range(cx - r - 1, cx + r + 2):
            for y in range(cy - r - 1, cy + r + 2):
                d2 = (x - cx) ** 2 + (y - cy) ** 2
                if d2 <= r * r:
                    col = HAZ if ((z + x) // 3) % 2 == 0 and 6 <= z <= 10 else GUN
                    if d2 <= 25:
                        col = mix((232, 188, 48), (255, 255, 200), 0.35)  # core glow
                    elif d2 > (r - 2) ** 2:
                        col = GUN_HI
                    v.set(x, y, z, col)
    # cap
    for x in range(cx - 8, cx + 9):
        for y in range(cy - 8, cy + 9):
            if (x - cx) ** 2 + (y - cy) ** 2 <= 64:
                v.set(x, y, H - 2, GUN_HI)
    lamp(v, 8, 8, 6, RED)
    lamp(v, 38, 8, 6, AMBER)
    return v


def make_prop_drive() -> Volume:
    """Twin engine bells facing south (stern), pale heat glow."""
    W, D, H = 64, 32, 22
    v = Volume(W, D, H)
    v.box(4, 2, 0, W - 4, 18, 8, GUN, bevel_top=0)
    heat = (160, 200, 220)
    for x0 in (10, 36):
        # bell widening toward +Y (camera/stern)
        for y in range(8, 30):
            r = 4 + (y - 8) // 3
            for x in range(x0 - r, x0 + 8 + r):
                if abs((x0 + 4) - x) <= r:
                    z0, z1 = 6, 6 + r + 2
                    for z in range(z0, min(z1, H)):
                        col = mix(GUN, heat, 0.15 if y < 22 else 0.45)
                        v.set(x, y, z, col)
        # inner glow
        v.fill(x0 + 1, 26, 8, x0 + 7, 30, 14, mix(heat, (255, 255, 255), 0.25))
    lamp(v, 6, 4, 10, heat)
    return v


def make_prop_radiators() -> Volume:
    """Stacked heat-sink vanes, copper."""
    W, D, H = 64, 32, 18
    v = Volume(W, D, H)
    cop = (160, 92, 58)
    cop_hi = mix(cop, (220, 180, 140), 0.35)
    v.box(2, 8, 0, W - 2, 24, 4, GUN)
    for i in range(8):
        x0 = 4 + i * 7
        v.box(x0, 4, 4, x0 + 4, 28, H - 1, cop if i % 2 == 0 else cop_hi, bevel_top=1)
        v.fill(x0 + 1, 4, 5, x0 + 3, 5, H - 2, GUN_LO)  # leading edge
    return v


def make_prop_fold() -> Volume:
    """Fold-drive ring and coil, deep teal."""
    W, D, H = 48, 32, 22
    v = Volume(W, D, H)
    teal = (48, 140, 150)
    v.box(4, 6, 0, 44, 26, 5, GUN)
    cx, cy, r = 24, 16, 12
    for x in range(cx - r - 1, cx + r + 2):
        for y in range(cy - r - 1, cy + r + 2):
            d2 = (x - cx) ** 2 + (y - cy) ** 2
            if (r - 2) ** 2 <= d2 <= r * r:
                for z in range(6, 16):
                    v.set(x, y, z, teal if z % 2 == 0 else mix(teal, GUN_HI, 0.4))
    # inner coil
    for z in range(8, 18):
        for t in range(0, 16):
            import math
            ang = t / 16 * 6.283 + z * 0.2
            x = cx + int(6 * math.cos(ang))
            y = cy + int(5 * math.sin(ang))
            v.set(x, y, z, mix(teal, (200, 255, 255), 0.3))
    lamp(v, 6, 8, 8, teal)
    return v


def make_prop_pod() -> Volume:
    """Escape-pod hull in a clamp bay: taller capsule, window, heavier hazard hatch."""
    W, D, H = 48, 32, 26
    v = Volume(W, D, H)
    # clamp cradle
    v.box(2, 10, 0, 46, 30, 5, GUN_LO)
    v.box(4, 12, 5, 10, 28, 14, GUN)
    v.box(38, 12, 5, 44, 28, 14, GUN)
    # taller rounded capsule
    body = mix(GUN_HI, OLIVE, 0.12)
    for x in range(8, 40):
        for y in range(7, 27):
            dy = min(y - 7, 26 - y)
            dx = min(x - 8, 39 - x)
            if dy < 0:
                continue
            # taper the ends
            cap = 2 if dx < 3 else 0
            h = 10 + dy - cap
            if h <= 4:
                continue
            col = body if (x + y) % 6 else mix(body, (255, 255, 255), 0.08)
            v.fill(x, y, 5, x + 1, y + 1, 5 + h, col)
    # viewport band
    v.fill(16, 8, 14, 28, 10, 20, mix(CYAN, (255, 255, 255), 0.15))
    v.fill(16, 24, 14, 28, 26, 20, mix(CYAN, INK, 0.35))
    # hatch ring on the east end, heavier hazard
    v.fill(36, 11, 8, 44, 23, 22, GUN)
    for y in range(12, 22):
        for z in range(9, 20):
            v.set(43, y, z, stripe(y, z, 4))
            v.set(42, y, z, stripe(y, z, 4))
    lamp(v, 10, 9, 20, HAZ)
    lamp(v, 10, 24, 20, HAZ)
    return v


def make_prop_brig() -> Volume:
    """Cell bars and a dim amber lamp."""
    W, D, H = 48, 32, 22
    v = Volume(W, D, H)
    v.box(2, 4, 0, 46, 28, 3, DECK)
    # back wall
    v.box(4, 4, 3, 44, 10, H - 2, GUN)
    # bars across the south opening
    for x in range(8, 42, 4):
        v.fill(x, 20, 3, x + 1, 22, H - 4, mix(GUN_HI, STENCIL, 0.3))
    v.fill(6, 20, H - 4, 42, 22, H - 3, GUN)  # top rail
    v.fill(6, 20, 3, 42, 22, 5, GUN)
    # bunk
    v.box(10, 8, 6, 28, 18, 9, OLIVE_LO)
    lamp(v, 36, 6, 16, (180, 70, 48))
    return v


def make_prop_life() -> Volume:
    """CO2 tanks, scrubber stack, ducting. Muted teal-green."""
    W, D, H = 48, 32, 22
    v = Volume(W, D, H)
    life = (70, 150, 120)
    v.box(2, 6, 0, 46, 28, 4, GUN)
    # two standing tanks
    for x0 in (8, 20):
        v.box(x0, 8, 4, x0 + 10, 22, 20, mix(GUN, life, 0.2), r=2, bevel_top=1)
        v.fill(x0 + 3, 8, 18, x0 + 7, 9, 19, life)
        lamp(v, x0 + 4, 8, 20, life)
    # duct run
    v.box(30, 10, 12, 46, 16, 16, GUN_LO)
    v.box(40, 10, 4, 46, 16, 12, GUN_LO)
    v.fill(32, 10, 14, 44, 11, 15, life)
    return v


# ---------------------------------------------------------------------------
# 32px system-icon stacks (short, readable at HUD scale)
# ---------------------------------------------------------------------------

def _icon_base(accent) -> Volume:
    W, D, H = 32, 32, 12
    v = Volume(W, D, H)
    v.box(2, 2, 0, 30, 30, 3, GUN_LO, bevel_top=0)
    v.box(3, 3, 3, 29, 29, 5, GUN, bevel_top=0)
    # accent corner ticks
    v.fill(3, 3, 4, 8, 4, 5, accent)
    v.fill(24, 3, 4, 29, 4, 5, accent)
    return v


def make_icon_bridge() -> Volume:
    v = _icon_base(CYAN)
    v.box(8, 10, 5, 24, 22, 11, GUN_HI, bevel_top=1)
    v.fill(10, 20, 7, 22, 21, 10, mix(CYAN, INK, 0.2))
    return v


def make_icon_railgun() -> Volume:
    v = _icon_base(AMBER)
    v.box(6, 12, 5, 16, 20, 11, GUN_HI)
    v.fill(16, 14, 7, 28, 18, 10, AMBER)
    return v


def make_icon_pdc() -> Volume:
    v = _icon_base((220, 120, 40))
    for a, b in ((14, 10), (10, 14), (18, 14), (14, 18)):
        v.fill(a, b, 5, a + 4, b + 4, 10, mix(GUN, (220, 120, 40), 0.3))
    return v


def make_icon_reactor() -> Volume:
    v = _icon_base((232, 188, 48))
    cx = 16
    for x in range(10, 22):
        for y in range(10, 22):
            if (x - cx) ** 2 + (y - cx) ** 2 <= 36:
                v.set(x, y, 8, (232, 188, 48))
    return v


def make_icon_drive() -> Volume:
    v = _icon_base((160, 200, 220))
    v.box(8, 8, 5, 16, 24, 11, GUN_HI)
    v.fill(16, 12, 6, 26, 20, 10, (160, 200, 220))
    return v


def make_icon_radiators() -> Volume:
    v = _icon_base((160, 92, 58))
    for i in range(5):
        x = 8 + i * 4
        v.fill(x, 8, 5, x + 2, 24, 11, (160, 92, 58))
    return v


def make_icon_fold() -> Volume:
    v = _icon_base((48, 140, 150))
    cx = 16
    for x in range(8, 24):
        for y in range(8, 24):
            d2 = (x - cx) ** 2 + (y - cx) ** 2
            if 36 <= d2 <= 64:
                v.set(x, y, 8, (48, 140, 150))
    return v


def make_icon_pod() -> Volume:
    v = _icon_base(HAZ)
    v.box(10, 8, 5, 22, 24, 11, GUN_HI, r=2, bevel_top=1)
    v.fill(18, 12, 7, 22, 20, 10, HAZ)
    return v


def make_icon_brig() -> Volume:
    v = _icon_base((180, 70, 48))
    for x in range(10, 24, 3):
        v.fill(x, 8, 5, x + 1, 24, 11, STENCIL)
    return v


def make_icon_life() -> Volume:
    v = _icon_base((70, 150, 120))
    v.box(10, 10, 5, 16, 22, 11, mix(GUN, (70, 150, 120), 0.3), r=2)
    v.box(18, 10, 5, 24, 22, 11, mix(GUN, (70, 150, 120), 0.3), r=2)
    return v


MODELS: list[tuple[str, object, float]] = [
    ("door_closed_1", make_door_closed_1, WALL_SQUASH),
    ("door_open_1", make_door_open_1, WALL_SQUASH),
    ("hatch_closed", make_hatch_closed, HATCH_SQUASH),
    ("hatch_open", make_hatch_open, HATCH_SQUASH),
    ("hull_edge", make_hull_edge, 0.80),
    ("hull_corner", make_hull_corner, 0.80),
    ("hull_fill", make_hull_fill, 0.50),
    ("prop_bridge", make_prop_bridge, PROP_SQUASH),
    ("prop_railgun", make_prop_railgun, PROP_SQUASH),
    ("prop_pdc", make_prop_pdc, PROP_SQUASH),
    ("prop_reactor", make_prop_reactor, PROP_SQUASH),
    ("prop_drive", make_prop_drive, PROP_SQUASH),
    ("prop_radiators", make_prop_radiators, PROP_SQUASH),
    ("prop_fold", make_prop_fold, PROP_SQUASH),
    ("prop_pod", make_prop_pod, PROP_SQUASH),
    ("prop_brig", make_prop_brig, PROP_SQUASH),
    ("prop_life", make_prop_life, PROP_SQUASH),
    ("icon_bridge", make_icon_bridge, ICON_SQUASH),
    ("icon_railgun", make_icon_railgun, ICON_SQUASH),
    ("icon_pdc", make_icon_pdc, ICON_SQUASH),
    ("icon_reactor", make_icon_reactor, ICON_SQUASH),
    ("icon_drive", make_icon_drive, ICON_SQUASH),
    ("icon_radiators", make_icon_radiators, ICON_SQUASH),
    ("icon_fold", make_icon_fold, ICON_SQUASH),
    ("icon_pod", make_icon_pod, ICON_SQUASH),
    ("icon_brig", make_icon_brig, ICON_SQUASH),
    ("icon_life", make_icon_life, ICON_SQUASH),
]


LABELS = {
    "prop_bridge": "함교",
    "prop_railgun": "레일건",
    "prop_pdc": "PDC",
    "prop_reactor": "원자로",
    "prop_drive": "추진",
    "prop_radiators": "방열판",
    "prop_fold": "접힘",
    "prop_pod": "탈출정",
    "prop_brig": "영창",
    "prop_life": "생명유지",
    "door_closed_1": "1칸 문",
    "hatch_closed": "해치",
    "hatch_open": "해치 열림",
    "hull_edge": "선체",
}


def make_catalog(packed: dict[str, tuple[Image.Image, dict]]) -> None:
    BOX.mkdir(parents=True, exist_ok=True)
    REPO.mkdir(parents=True, exist_ok=True)
    names = [
        "prop_bridge", "prop_railgun", "prop_pdc", "prop_reactor", "prop_drive",
        "prop_radiators", "prop_fold", "prop_pod", "prop_brig", "prop_life",
        "door_closed_1", "hatch_closed", "hatch_open", "hull_edge",
    ]
    cell_w, cell_h, cols = 280, 220, 5
    rows = (len(names) + cols - 1) // cols
    board = Image.new("RGB", (cols * cell_w + 24, rows * cell_h + 48), (14, 16, 18))
    draw = ImageDraw.Draw(board)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc", 16)
        font_s = ImageFont.truetype("/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc", 12)
    except OSError:
        font = ImageFont.load_default()
        font_s = font
    draw.text((16, 12), "A-06 함선 방 조각", font=font, fill=(220, 220, 210))
    for i, name in enumerate(names):
        img, meta = packed[name]
        prev = composite_stack(img, meta["slice_w"], meta["slice_h"], meta["slices"], 0,
                               squash=float(meta.get("squash", 0.7)), pad=4)
        # nearest scale to fit
        max_w, max_h = cell_w - 24, cell_h - 48
        scale = min(max_w / prev.width, max_h / prev.height, 4.0)
        scale = max(1, int(scale))
        prev = prev.resize((prev.width * scale, prev.height * scale), Image.Resampling.NEAREST)
        cx = 12 + (i % cols) * cell_w
        cy = 40 + (i // cols) * cell_h
        board.paste(prev, (cx + (cell_w - prev.width) // 2, cy + 8), prev)
        label = f"{LABELS.get(name, name)}  {name}"
        draw.text((cx + 8, cy + cell_h - 28), label, font=font_s, fill=(200, 200, 190))
    dest = BOX / "room-catalog.png"
    write_png(board, dest)
    write_png(board, REPO / "room-catalog.png")


def main() -> None:
    BOX.mkdir(parents=True, exist_ok=True)
    sheets = []
    packed: dict[str, tuple[Image.Image, dict]] = {}
    for name, fn, squash in MODELS:
        vol = fn()
        img, meta = slice_sheet(vol, name)
        meta["squash"] = squash
        meta["quality"] = True
        meta["style"] = "warship_a06"
        meta["source"] = "procedural:tools/gen_a06_rooms.py"
        write_png(img, OUT / f"{name}.png")
        sheets.append(meta)
        packed[name] = (img, meta)
    merge_manifest(sheets)
    make_catalog(packed)
    print(f"wrote {len(sheets)} A-06 sheets")


if __name__ == "__main__":
    main()
