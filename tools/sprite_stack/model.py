"""A tiny voxel sculptor. x = across (left/right), y = along the hull (tail 0 .. nose max), z = up.
Colours are (r, g, b) tuples. Later shapes overwrite earlier ones."""
import math


class Vox:
    def __init__(self, w, l, h):
        self.w, self.l, self.h = w, l, h
        self.v = {}

    def put(self, x, y, z, col):
        if 0 <= x < self.w and 0 <= y < self.l and 0 <= z < self.h:
            self.v[(x, y, z)] = col

    def box(self, x0, x1, y0, y1, z0, z1, col):
        for x in range(x0, x1):
            for y in range(y0, y1):
                for z in range(z0, z1):
                    self.put(x, y, z, col)

    def mbox(self, x0, x1, y0, y1, z0, z1, col):
        """Box mirrored about the centre line (x0..x1 is the right half measured from the centre)."""
        c = self.w / 2.0
        for x in range(x0, x1):
            for y in range(y0, y1):
                for z in range(z0, z1):
                    self.put(int(c + x), y, z, col)
                    self.put(int(c - 1 - x), y, z, col)

    def cyl_y(self, cx, cz, r, y0, y1, col, col_top=None):
        """Cylinder along y (centre x=cx, z=cz, radius r)."""
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            for z in range(int(cz - r - 1), int(cz + r + 2)):
                d = math.hypot(x + 0.5 - cx, z + 0.5 - cz)
                if d <= r:
                    c = col_top if (col_top and z + 0.5 > cz + r * 0.35) else col
                    for y in range(y0, y1):
                        self.put(x, y, z, c)

    def cyl_z(self, cx, cy, r, z0, z1, col, col_top=None):
        """Upright cylinder (centre x=cx, y=cy)."""
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            for y in range(int(cy - r - 1), int(cy + r + 2)):
                if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r:
                    for z in range(z0, z1):
                        self.put(x, y, z, col_top if (col_top and z == z1 - 1) else col)

    def cone_y(self, cx, cz, r0, y0, y1, col):
        """Cone along y from radius r0 at y0 to a point at y1."""
        n = max(1, y1 - y0)
        for y in range(y0, y1):
            r = r0 * (1.0 - (y - y0) / float(n))
            for x in range(int(cx - r0 - 1), int(cx + r0 + 2)):
                for z in range(int(cz - r0 - 1), int(cz + r0 + 2)):
                    if math.hypot(x + 0.5 - cx, z + 0.5 - cz) <= max(r, 0.6):
                        self.put(x, y, z, col)

    def hull_profile(self, prof, z0, z1, col, col_top=None):
        """prof: list of (y, half_width) control points (linear); fills a centred slab z0..z1."""
        c = self.w / 2.0
        for y in range(self.l):
            hw = None
            for (ya, wa), (yb, wb) in zip(prof, prof[1:]):
                if ya <= y <= yb:
                    t = 0 if yb == ya else (y - ya) / float(yb - ya)
                    hw = wa + (wb - wa) * t
            if hw is None:
                continue
            for x in range(self.w):
                if abs(x + 0.5 - c) <= hw:
                    for z in range(z0, z1):
                        self.put(x, y, z, col_top if (col_top and z == z1 - 1) else col)


def crop(m):
    """(tight copy of m, (x0, y0, z0)): views_to_slices.py stretches whatever it is given to fill its
    box, so articulated parts are cropped to their occupied box first and baked with the offset."""
    xs, ys, zs = zip(*m.v.keys())
    x0, y0, z0 = min(xs), min(ys), min(zs)
    c = Vox(max(xs) - x0 + 1, max(ys) - y0 + 1, max(zs) - z0 + 1)
    for (x, y, z), col in m.v.items():
        c.put(x - x0, y - y0, z - z0, col)
    return c, (x0, y0, z0)


def shade(col, k):
    return tuple(max(0, min(255, int(c * k))) for c in col)
