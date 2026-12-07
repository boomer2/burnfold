"""Burnfold's own original voxel models for the sprite-stacking pilot. Hard-SF palette: dark navy
steel, cyan light strips and engine glow on our ships; amber livery, olive pods and warm glow on
the enemy; plain steel and amber hazard marks on CQB props. No shields, no borrowed shapes."""
from model import Vox, shade

STEEL = (62, 74, 96)
STEEL_HI = (96, 110, 134)
STEEL_DK = (36, 42, 56)
CYAN = (110, 222, 232)
GLOW = (170, 240, 255)
RED = (176, 52, 46)
ORANGE = (214, 84, 52)
AMBER = (206, 150, 44)
OLIVE = (74, 90, 62)
PLUM = (88, 68, 80)
WARM = (255, 176, 84)
WARM_HI = (255, 226, 150)


def sparrow():
    m = Vox(26, 40, 9)
    m.hull_profile([(2, 6), (28, 6), (34, 4), (39, 1.2)], 0, 4, STEEL, STEEL_HI)
    m.mbox(0, 3, 8, 30, 4, 5, RED)                       # livery stripe
    m.mbox(0, 3, 24, 32, 5, 7, STEEL_HI)                 # bridge block
    m.mbox(0, 2, 31, 33, 5, 7, CYAN)                     # bridge windows
    m.mbox(6, 10, 12, 15, 2, 4, STEEL_DK)                # nacelle struts
    m.mbox(6, 10, 22, 25, 2, 4, STEEL_DK)
    for cx in (3.5, 22.5):                               # nacelles with light strips
        m.cyl_y(cx, 3.2, 2.7, 3, 27, STEEL, STEEL_HI)
        m.box(int(cx), int(cx) + 1, 5, 25, 5, 6, CYAN)
        m.cyl_y(cx, 3.2, 2.0, 1, 3, STEEL_DK)
        m.cyl_y(cx, 3.2, 1.6, 0, 1, GLOW)
    m.box(10, 16, 0, 3, 1, 4, STEEL_DK)                   # main engine
    m.box(11, 15, 0, 1, 2, 3, GLOW)
    m.mbox(2, 8, 16, 25, 5, 6, ORANGE)                   # radiator fins (deployed)
    for sx in (-4, 4):                                   # gun turrets and barrels
        m.cyl_z(13 + sx + 0.0, 33, 1.9, 4, 7, STEEL_DK, STEEL_HI)
        m.box(int(13 + sx) - 1, int(13 + sx) + 1, 34, 40, 5, 6, STEEL_DK)
    return m


def smuggler():
    m = Vox(26, 36, 9)
    m.hull_profile([(4, 8), (28, 8), (35, 3)], 0, 5, AMBER, shade(AMBER, 1.15))
    m.mbox(0, 4, 5, 26, 5, 6, shade(AMBER, 0.8))          # roof ribs
    m.mbox(0, 2, 26, 32, 5, 7, PLUM)                      # cockpit block
    m.mbox(0, 2, 32, 33, 5, 7, WARM_HI)                   # cockpit glass
    for cx, y0, y1, r in ((3.0, 6, 24, 3.0), (23.0, 8, 22, 2.6)):   # olive cargo pods
        m.cyl_y(cx, 3.0, r, y0, y1, OLIVE, shade(OLIVE, 1.25))
        m.box(int(cx) - 1, int(cx) + 2, y0, y0 + 1, 0, 6, STEEL_DK)
    m.mbox(7, 10, 10, 12, 2, 4, STEEL_DK)
    m.mbox(7, 10, 18, 20, 2, 4, STEEL_DK)
    m.cyl_y(13, 3.4, 4.6, 0, 5, STEEL_DK, STEEL)           # one big engine bell
    m.cyl_y(13, 3.4, 3.4, 0, 1, WARM)
    m.cyl_y(13, 3.4, 1.8, 0, 1, WARM_HI)
    m.cyl_z(8, 30, 1.9, 5, 7, STEEL_DK, STEEL_HI)         # front gun
    m.box(7, 9, 31, 36, 6, 7, STEEL_DK)
    m.box(20, 21, 12, 13, 5, 9, STEEL_HI)                 # antenna
    return m


def missile():
    m = Vox(5, 12, 5)
    m.cyl_y(2.5, 2.5, 1.4, 2, 9, (168, 178, 194), (200, 210, 224))
    m.cone_y(2.5, 2.5, 1.4, 9, 12, (200, 60, 44))
    m.box(0, 5, 2, 4, 2, 3, STEEL_DK)                     # fins (flat pair)
    m.box(2, 3, 2, 4, 0, 5, STEEL_DK)                     # fins (upright pair)
    m.box(2, 3, 1, 2, 2, 3, WARM)
    m.box(2, 3, 0, 1, 2, 3, WARM_HI)
    return m


def drone():
    m = Vox(13, 13, 6)
    m.cyl_z(6.5, 6.5, 3.2, 1, 4, STEEL, STEEL_HI)
    m.box(1, 12, 5, 8, 2, 3, STEEL_DK)
    m.box(5, 8, 1, 12, 2, 3, STEEL_DK)
    m.box(5, 8, 9, 13, 3, 4, CYAN)                       # sensor nose
    m.cyl_z(6.5, 6.5, 1.2, 4, 6, RED, RED)
    return m


# CQB props (top-down board, 16px tiles): the footprint stays inside one tile.
def turret():
    m = Vox(14, 16, 12)
    base, pivot, house = (86, 96, 114), (118, 130, 152), (140, 152, 172)
    m.box(2, 12, 1, 11, 0, 3, base)
    m.box(2, 12, 1, 2, 2, 3, (214, 170, 52))              # hazard edge
    m.box(2, 12, 10, 11, 2, 3, (214, 170, 52))
    m.cyl_z(7, 6, 3.6, 3, 6, pivot, (160, 172, 192))
    m.box(5, 9, 5, 12, 6, 9, house)                       # gun housing
    m.box(5, 9, 5, 7, 6, 9, (96, 106, 126))
    m.box(6, 8, 12, 16, 7, 8, (44, 50, 62))               # barrel
    m.box(6, 8, 14, 15, 8, 9, (44, 50, 62))
    m.box(6, 8, 8, 9, 9, 10, (110, 222, 232))             # sensor eye
    m.box(5, 9, 7, 8, 8, 9, (214, 170, 52))
    return m


# Two-part sentry (articulated pilot). `turret_base` stays on the deck; `turret_gun` turns on the pivot.
# Both are baked with the pivot as their ground anchor (see ARTICULATED), so drawing them at the same
# point lines them up. Same palette as turret().
PIVOT = (7, 7)         # turret_base volume centre; turret_gun / turret_wreck use (7, 12) / (7, 7)
GUN_Z = 7              # the gun starts on top of the base drum


def turret_base():
    m = Vox(14, 14, 8)
    m.box(1, 13, 1, 13, 0, 3, (86, 96, 114))
    m.box(1, 13, 1, 2, 2, 3, (214, 170, 52))              # hazard edges
    m.box(1, 13, 12, 13, 2, 3, (214, 170, 52))
    m.cyl_z(7, 7, 4.0, 3, GUN_Z, (118, 130, 152), (160, 172, 192))   # pivot drum
    return m


def turret_gun(kick=0):
    """Housing, barrel and eye around the pivot (7, 12), nose to +y. `kick` 1 is the recoil pose: the
    housing slips back a voxel and the barrel slides three back into it."""
    m = Vox(14, 24, 12)
    house, house_lo, barrel = (140, 152, 172), (96, 106, 126), (44, 50, 62)
    h = -1 if kick else 0
    b = -3 if kick else 0
    m.box(4, 10, 10 + h, 19 + h, GUN_Z, 11, house)        # gun housing
    m.box(4, 10, 10 + h, 13 + h, GUN_Z, 11, house_lo)
    m.box(6, 8, 19 + b, 24 + b, 8, 10, barrel)            # barrel
    m.box(6, 8, 21 + b, 23 + b, 10, 11, barrel)
    m.box(6, 8, 15 + h, 16 + h, 11, 12, (110, 222, 232))  # sensor eye
    m.box(4, 10, 13 + h, 14 + h, 9, 10, (214, 170, 52))
    return m


def turret_gun_recoil():
    return turret_gun(1)



def turret_wreck():
    """Collapsed, scorched sentry: the base stays, the housing has fallen over, the barrel is snapped
    off on the deck, the eye is dark. Same palette and base as turret_base(), sooted; baked about the
    same pivot so a wreck replaces a live turret without shifting."""
    m = Vox(14, 24, 8)
    base, soot, rust = (52, 58, 70), (28, 26, 24), (92, 48, 32)
    house, house_lo, barrel = (86, 92, 104), (60, 64, 74), (36, 38, 44)
    m.box(1, 13, 1, 13, 0, 3, base)
    m.box(1, 13, 1, 2, 2, 3, (140, 108, 36))              # faded hazard
    m.box(1, 13, 12, 13, 2, 3, soot)
    m.cyl_z(7, 7, 3.4, 3, 5, (70, 76, 88), (44, 48, 56))  # stub of the pivot
    # housing dumped on its side toward the barrel's old heading ( +y )
    m.box(4, 10, 7, 15, 2, 6, house)
    m.box(4, 10, 7, 10, 2, 6, house_lo)
    m.box(5, 9, 14, 21, 3, 5, barrel)                     # snapped barrel on the deck
    m.box(6, 8, 18, 21, 3, 4, barrel)
    m.box(6, 8, 9, 10, 5, 6, soot)                        # dead eye
    m.box(2, 6, 3, 7, 3, 5, rust)                         # scorch on the base
    m.box(8, 12, 3, 7, 1, 3, soot)
    return m


def crate():
    m = Vox(12, 12, 7)
    m.box(0, 12, 0, 12, 0, 7, (120, 92, 54))
    m.box(0, 12, 0, 12, 6, 7, (150, 116, 70))              # lid
    for a, b in ((0, 2), (10, 12)):
        m.box(a, b, 0, 12, 0, 7, (88, 66, 40))             # side battens
        m.box(0, 12, a, b, 0, 7, (88, 66, 40))
    m.box(4, 8, 0, 12, 6, 7, (88, 66, 40))                  # strap across the lid
    m.box(5, 7, 5, 7, 6, 7, (214, 170, 52))
    return m


def barrel():
    m = Vox(9, 9, 11)
    m.cyl_z(4.5, 4.5, 4.0, 0, 11, (150, 62, 46), (92, 98, 108))
    m.cyl_z(4.5, 4.5, 4.1, 2, 3, (60, 62, 70))
    m.cyl_z(4.5, 4.5, 4.1, 8, 9, (60, 62, 70))
    m.cyl_z(4.5, 4.5, 4.1, 5, 6, (214, 170, 52))          # hazard band
    m.cyl_z(4.5, 4.5, 1.4, 10, 11, (50, 54, 62), (50, 54, 62))
    return m


def console():
    m = Vox(14, 10, 12)
    m.box(0, 14, 0, 8, 0, 5, (58, 68, 78))
    m.box(0, 14, 0, 3, 5, 12, (36, 42, 52))               # screen casing
    m.box(1, 13, 3, 4, 6, 11, (60, 190, 230))             # screen face
    m.box(2, 12, 3, 4, 8, 9, (170, 240, 255))
    m.box(0, 14, 4, 8, 5, 6, (92, 104, 118))               # keys
    for x in (3, 6, 9):
        m.box(x, x + 1, 5, 6, 5, 6, (214, 170, 52))
    return m


# id -> (builder, squash, zk): squash = vertical camera squash, zk = px lift per slice
ASSETS = {
    "sparrow": (sparrow, 0.62, 0.6),
    "smuggler": (smuggler, 0.62, 0.6),
    "missile": (missile, 0.6, 0.6),
    "drone": (drone, 0.62, 0.6),
    "turret": (turret, 0.78, 0.72),
    "turret_base": (turret_base, 0.78, 0.72),
    "turret_gun": (turret_gun, 0.78, 0.72),
    "turret_gun_recoil": (turret_gun_recoil, 0.78, 0.72),
    "turret_wreck": (turret_wreck, 0.78, 0.72),
    "crate": (crate, 0.78, 0.72),
    "barrel": (barrel, 0.78, 0.72),
    "console": (console, 0.78, 0.72),
}


# Assets that are cropped to their occupied box before slicing and baked about a pivot (voxel x, y):
# id -> (pivot_x, pivot_y). Their sheets all share the pivot as ground anchor.
ARTICULATED = {
    "turret_base": (7, 7),
    "turret_gun": (7, 12),
    "turret_gun_recoil": (7, 12),
    "turret_wreck": (7, 7),
}
