#!/usr/bin/env python3
"""Run the whole pipeline: voxel model -> 4 views -> views_to_slices.py -> 16-direction sheet."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import assets  # noqa: E402
from bake_sheet import bake  # noqa: E402
from make_views import views_image  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "art", "stack")


def main(ids):
    os.makedirs(OUT, exist_ok=True)
    for aid in ids or assets.ASSETS:
        builder, squash, zk = assets.ASSETS[aid]
        m = builder()
        views = os.path.join(OUT, aid + "_views.png")
        slices = os.path.join(OUT, aid + "_slices.png")
        views_image(m).save(views)
        subprocess.run([sys.executable, os.path.join(HERE, "views_to_slices.py"), views, slices,
                        "--slices", str(m.h), "--order", "reading", "--top-nose", "down", "--side-nose", "left",
                        "--dark-thresh", "0", "--colours", "0", "--shade", "0.12"], check=True, stdout=subprocess.DEVNULL)
        meta = bake(slices, m.h, squash, zk, os.path.join(OUT, aid + "_sheet.png"), os.path.join(OUT, aid + ".json"), aid)
        print(aid, meta["fw"], "x", meta["fh"], "x16")


if __name__ == "__main__":
    main(sys.argv[1:])
