#!/usr/bin/env python3
"""Run the whole pipeline: voxel model -> 4 views -> views_to_slices.py -> 16-direction sheet."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import assets  # noqa: E402
from articulate import write_rig_manifest  # noqa: E402  (vendored, MIT)
from bake_sheet import bake  # noqa: E402
from make_views import views_image  # noqa: E402
from model import crop  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "art", "stack")


def main(ids):
    os.makedirs(OUT, exist_ok=True)
    for aid in ids or assets.ASSETS:
        builder, squash, zk = assets.ASSETS[aid]
        m = builder()
        pivot, z0 = None, 0
        if aid in assets.ARTICULATED:
            full = m
            m, (x0, y0, z0) = crop(full)
            pivot = (assets.ARTICULATED[aid][0] - x0, assets.ARTICULATED[aid][1] - y0)
        views = os.path.join(OUT, aid + "_views.png")
        slices = os.path.join(OUT, aid + "_slices.png")
        views_image(m).save(views)
        subprocess.run([sys.executable, os.path.join(HERE, "views_to_slices.py"), views, slices,
                        "--slices", str(m.h), "--order", "reading", "--top-nose", "down", "--side-nose", "left",
                        "--dark-thresh", "0", "--colours", "0", "--shade", "0.12"], check=True, stdout=subprocess.DEVNULL)
        meta = bake(slices, m.h, squash, zk, os.path.join(OUT, aid + "_sheet.png"), os.path.join(OUT, aid + ".json"), aid, pivot, z0)
        print(aid, meta["fw"], "x", meta["fh"], "x16")
    if not ids or "turret_gun" in ids:
        write_turret_rig()


def write_turret_rig():
    """art/stack/turret_rig.json: the sentry's hinge manifest in articulate.py's rig.json schema. The game
    bakes both parts into 16-direction sheets and never reads this file; it documents the hinge."""
    base, gun = assets.turret_base(), assets.turret_gun()
    parts = [
        {"name": "turret_base", "w": base.w, "l": base.l, "h": base.h, "offset": [0.0, 5.0, 0.0],
         "pivot": [7.0, 12.0, 0.0], "axis": None, "slices": "turret_base_slices.png", "voxels": len(base.v)},
        {"name": "turret_gun", "w": gun.w, "l": gun.l, "h": gun.h, "offset": [0.0, 0.0, 0.0],
         "pivot": [7.0, 12.0, float(assets.GUN_Z)], "axis": "z", "slices": "turret_gun_slices.png", "voxels": len(gun.v)},
    ]
    os.replace(write_rig_manifest(OUT, parts, (gun.w, gun.l, gun.h)), os.path.join(OUT, "turret_rig.json"))


if __name__ == "__main__":
    main(sys.argv[1:])
