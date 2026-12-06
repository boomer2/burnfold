#!/usr/bin/env python3
"""Large source for the turret_sentry HUD bust (ASF method): the baked turret frame facing the viewer
(art/stack/turret_sheet.png, frame 0) centred on the CRT background and enlarged 8x. Then:

    python3 tools/asf_turret_source.py /tmp/turret_src.png
    python3 tools/asf_pixelize.py /tmp/turret_src.png --look foe_turret_0 -o art/portraits/foe_turret_0.png

Original art: the turret model is tools/sprite_stack/assets.py::turret."""
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
FRAME = 0


def source() -> Image.Image:
    doc = json.loads((ROOT / "art" / "portraits" / "palette.json").read_text(encoding="utf-8"))
    bg = tuple(doc["shared"][doc["background"]])
    sheet = Image.open(ROOT / "art" / "stack" / "turret_sheet.png").convert("RGBA")
    fw = sheet.width // 16
    fr = sheet.crop((FRAME * fw, 0, (FRAME + 1) * fw, sheet.height))
    box = fr.getbbox()
    fr = fr.crop(box)
    canvas = Image.new("RGBA", (32, 32), bg + (255,))
    canvas.alpha_composite(fr, ((32 - fr.width) // 2, (32 - fr.height) // 2 + 1))
    return canvas.resize((256, 256), Image.NEAREST).convert("RGB")


if __name__ == "__main__":
    source().save(sys.argv[1] if len(sys.argv) > 1 else "turret_src.png")
