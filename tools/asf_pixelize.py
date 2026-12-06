#!/usr/bin/env python3
"""Agent Sprite Forge v0.7-style pixelize pipeline for Burnfold portraits.

1. Read a large source image (or paint a crew look with tools/asf_crew_source.py).
2. Read each grid cell back to its majority colour (ties: colour nearest the cell mean).
3. Lock every pixel to the nearest colour in art/portraits/palette.json.
4. Close a 1px ink outline around the subject by rule.

The large source is original Burnfold art, never traced from another game.

Usage:
  python3 tools/asf_pixelize.py SOURCE.png --look captain -o art/portraits/crew_captain.png
  python3 tools/asf_pixelize.py --paint deckhand -o art/portraits/crew_deckhand.png --stages stages.png
  python3 tools/asf_pixelize.py --all-crew --outdir art/portraits --sheet sheet.png
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_PALETTE = ROOT / "art" / "portraits" / "palette.json"
DEFAULT_SIZE = 32


def load_palette(path: Path, look: str | None = None) -> dict:
    """Palette for a look: shared + families[look.family] + looks[look] (schema 3). Without a look: shared only."""
    doc = json.loads(path.read_text(encoding="utf-8"))
    if look:
        if look not in (doc.get("looks") or {}):
            raise SystemExit(f"palette has no look '{look}'")
        from asf_crew_source import swatch

        colors = {name: tuple(int(c) for c in rgb) for name, rgb in swatch(doc, look).items()}
    else:
        colors = {name: tuple(int(c) for c in rgb) for name, rgb in doc["shared"].items()}
    bg_name = str(doc.get("background", "crt"))
    ink_name = str(doc.get("outline", "ink"))
    if bg_name not in colors or ink_name not in colors:
        raise SystemExit("background/outline colours must be in the shared swatch")
    return {"doc": doc, "colors": colors, "bg": colors[bg_name], "ink": colors[ink_name],
            "list": list(colors.values()), "look": look}


def _rgb(px) -> tuple[int, int, int]:
    return (int(px[0]), int(px[1]), int(px[2]))


def nearest_palette(rgb: tuple[int, int, int], palette: list[tuple[int, int, int]]) -> tuple[int, int, int]:
    r, g, b = rgb
    best = palette[0]
    best_d = 10**18
    for pr, pg, pb in palette:
        d = (r - pr) ** 2 + (g - pg) ** 2 + (b - pb) ** 2
        if d < best_d:
            best_d = d
            best = (pr, pg, pb)
    return best


def _mean_color(pixels: list[tuple[int, int, int]]) -> tuple[float, float, float]:
    n = max(1, len(pixels))
    return (sum(p[0] for p in pixels) / n, sum(p[1] for p in pixels) / n, sum(p[2] for p in pixels) / n)


def majority_color(pixels: list[tuple[int, int, int]]) -> tuple[int, int, int]:
    """Most frequent exact colour in the cell. Ties go to the colour nearest the mean."""
    if not pixels:
        return (0, 0, 0)
    counts = Counter(pixels)
    top = counts.most_common()
    best_n = top[0][1]
    tied = [c for c, n in top if n == best_n]
    if len(tied) == 1:
        return tied[0]
    mr, mg, mb = _mean_color(pixels)
    return min(tied, key=lambda c: (c[0] - mr) ** 2 + (c[1] - mg) ** 2 + (c[2] - mb) ** 2)


def majority_readback(src: Image.Image, size: int) -> Image.Image:
    """Scale `src` to `size`×`size` by taking the majority colour of each grid cell."""
    src = src.convert("RGB")
    sw, sh = src.size
    out = Image.new("RGB", (size, size))
    opix = out.load()
    spix = src.load()
    for y in range(size):
        y0 = (y * sh) // size
        y1 = max(y0 + 1, ((y + 1) * sh) // size)
        for x in range(size):
            x0 = (x * sw) // size
            x1 = max(x0 + 1, ((x + 1) * sw) // size)
            cell = [spix[i, j] for j in range(y0, y1) for i in range(x0, x1)]
            opix[x, y] = majority_color(cell)
    return out


def lock_palette(img: Image.Image, palette: list[tuple[int, int, int]]) -> Image.Image:
    img = img.convert("RGB")
    out = Image.new("RGB", img.size)
    ipix, opix = img.load(), out.load()
    w, h = img.size
    cache: dict[tuple[int, int, int], tuple[int, int, int]] = {}
    for y in range(h):
        for x in range(w):
            c = _rgb(ipix[x, y])
            if c not in cache:
                cache[c] = nearest_palette(c, palette)
            opix[x, y] = cache[c]
    return out


def _in_bounds(x: int, y: int, w: int, h: int) -> bool:
    return 0 <= x < w and 0 <= y < h


def close_outline(img: Image.Image, bg: tuple[int, int, int], ink: tuple[int, int, int]) -> Image.Image:
    """Put a closed 1px ink outline around the subject (non-background pixels).

    Rules:
    - Every background pixel 4-adjacent to a subject (non-bg, non-ink) pixel becomes ink.
    - A dark non-bg edge pixel (luma under 40) that already touches background is snapped to ink,
      so antialiased rims do not leave holes after the palette lock.
    - A background pixel that sits in a 1px gap (two opposite ink/subject neighbours, or three
      neighbours) is filled, so the outline is a closed ring.
    - Interior ink (no background 4-neighbour) is restored to a neighbouring subject colour so
      the outline stays 1px thick.
    """
    out = img.convert("RGB").copy()
    pix = out.load()
    w, h = out.size
    n4 = ((1, 0), (-1, 0), (0, 1), (0, -1))

    def is_bg(x: int, y: int) -> bool:
        return _rgb(pix[x, y]) == bg

    def is_ink(x: int, y: int) -> bool:
        return _rgb(pix[x, y]) == ink

    def is_fg(x: int, y: int) -> bool:
        c = _rgb(pix[x, y])
        return c != bg and c != ink

    def luma(c: tuple[int, int, int]) -> float:
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]

    # Snap dark edge leftovers to ink before tracing the ring.
    for y in range(h):
        for x in range(w):
            c = _rgb(pix[x, y])
            if c in (bg, ink):
                continue
            if luma(c) >= 40:
                continue
            if any(_in_bounds(x + dx, y + dy, w, h) and is_bg(x + dx, y + dy) for dx, dy in n4):
                pix[x, y] = ink

    # 4-adjacent outline around subject pixels.
    pending: list[tuple[int, int]] = []
    for y in range(h):
        for x in range(w):
            if not is_bg(x, y):
                continue
            if any(_in_bounds(x + dx, y + dy, w, h) and is_fg(x + dx, y + dy) for dx, dy in n4):
                pending.append((x, y))
    for x, y in pending:
        pix[x, y] = ink

    # Close 1px gaps in the ring.
    changed = True
    while changed:
        changed = False
        fill: list[tuple[int, int]] = []
        for y in range(h):
            for x in range(w):
                if not is_bg(x, y):
                    continue
                neigh = [
                    (x + dx, y + dy)
                    for dx, dy in n4
                    if _in_bounds(x + dx, y + dy, w, h) and not is_bg(x + dx, y + dy)
                ]
                if len(neigh) >= 3:
                    fill.append((x, y))
                elif len(neigh) == 2:
                    ax, ay = neigh[0]
                    bx, by = neigh[1]
                    if ax == bx or ay == by:  # opposite sides: a hole in a straight edge
                        fill.append((x, y))
        for x, y in fill:
            if is_bg(x, y):
                pix[x, y] = ink
                changed = True

    # Thin interior ink back to a subject colour so the stroke stays 1px.
    for y in range(h):
        for x in range(w):
            if not is_ink(x, y):
                continue
            if any(_in_bounds(x + dx, y + dy, w, h) and is_bg(x + dx, y + dy) for dx, dy in n4):
                continue
            # Canvas-edge ink with no bg neighbour also counts as outline if it sits on the rim.
            if x in (0, w - 1) or y in (0, h - 1):
                continue
            replacement = None
            for dx, dy in n4 + ((1, 1), (1, -1), (-1, 1), (-1, -1)):
                nx, ny = x + dx, y + dy
                if _in_bounds(nx, ny, w, h) and is_fg(nx, ny):
                    replacement = _rgb(pix[nx, ny])
                    break
            if replacement is not None:
                pix[x, y] = replacement

    return out


def pixelize(src: Image.Image, size: int, pal: dict) -> dict[str, Image.Image]:
    """Run the four stages. Returns dict with source, majority, locked, outline (final)."""
    majority = majority_readback(src, size)
    locked = lock_palette(majority, pal["list"])
    outlined = close_outline(locked, pal["bg"], pal["ink"])
    return {"source": src.convert("RGB"), "majority": majority, "locked": locked, "outline": outlined}


def write_stages(stages: dict[str, Image.Image], path: Path, panel: int = 256) -> Image.Image:
    """A horizontal strip: large source, grid readback, palette lock, closed outline."""
    labels = [
        ("1. Large source", stages["source"]),
        ("2. Grid readback", stages["majority"]),
        ("3. Palette lock", stages["locked"]),
        ("4. 1px outline", stages["outline"]),
    ]
    pad, header, footer = 16, 28, 28
    canvas = Image.new("RGB", (pad + (panel + pad) * 4, header + panel + footer + pad), (12, 14, 18))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 16)
        small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
    except OSError:
        font = ImageFont.load_default()
        small = font
    draw.text((pad, 8), "Burnfold ASF portrait pipeline  (majority cell, palette lock, closed 1px outline)", font=font, fill=(214, 244, 222))
    for i, (label, im) in enumerate(labels):
        x = pad + i * (panel + pad)
        y = header
        if i == 0:
            thumb = im.resize((panel, panel), Image.Resampling.BILINEAR)
        else:
            thumb = im.resize((panel, panel), Image.Resampling.NEAREST)
        canvas.paste(thumb, (x, y))
        draw.rectangle([x, y, x + panel - 1, y + panel - 1], outline=(92, 222, 128))
        draw.text((x, y + panel + 6), label, font=small, fill=(112, 172, 132))
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path)
    return canvas


def run(src: Image.Image, output: Path, size: int, pal: dict, stages_path: Path | None) -> dict[str, Image.Image]:
    stages = pixelize(src, size, pal)
    output.parent.mkdir(parents=True, exist_ok=True)
    stages["outline"].save(output)
    if stages_path is not None:
        write_stages(stages, stages_path)
    return stages


def write_sheet(rows: list[tuple[str, Image.Image, Image.Image]], path: Path, big: int = 256, cols: int | None = None,
                name_fmt: str = "crew_{look}.png", title: str | None = None) -> Image.Image:
    """Contact sheet: per look, the large source on top and the final 32px bust (nearest) below.
    With `cols`, looks wrap into several row-pairs."""
    pad, head, foot = 12, 30, 20
    n = len(rows)
    cols = cols or n
    groups = (n + cols - 1) // cols
    pair_h = 2 * (big + foot)
    canvas = Image.new("RGB", (pad + cols * (big + pad), head + groups * pair_h + pad), (12, 14, 18))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 15)
        small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 11)
    except OSError:
        font = small = ImageFont.load_default()
    draw.text((pad, 7), title or "Burnfold portraits (ASF v0.7 method): large source above, 32x32 final below", font=font, fill=(214, 244, 222))
    for i, (look, src, final) in enumerate(rows):
        x = pad + (i % cols) * (big + pad)
        y0 = head + (i // cols) * pair_h
        canvas.paste(src.resize((big, big), Image.Resampling.BILINEAR), (x, y0))
        canvas.paste(final.resize((big, big), Image.Resampling.NEAREST), (x, y0 + big + foot))
        for y in (y0, y0 + big + foot):
            draw.rectangle([x, y, x + big - 1, y + big - 1], outline=(92, 222, 128))
        draw.text((x, y0 + big + 3), f"{look}: source", font=small, fill=(112, 172, 132))
        draw.text((x, y0 + 2 * big + foot + 3), name_fmt.format(look=look), font=small, fill=(112, 172, 132))
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path)
    return canvas


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("source", nargs="?", help="Large source PNG (omit with --paint / --all-crew)")
    p.add_argument("-o", "--output", type=Path, help="Final size x size PNG")
    p.add_argument("--size", type=int, default=DEFAULT_SIZE, help="Target square size (default 32)")
    p.add_argument("--palette", type=Path, default=DEFAULT_PALETTE)
    p.add_argument("--look", help="Lock to this look's swatch (shared + looks[look])")
    p.add_argument("--stages", type=Path, help="Optional four-panel stages strip")
    p.add_argument("--paint", metavar="LOOK", help="Paint this crew look as the large source (implies --look)")
    p.add_argument("--source-out", type=Path, help="Also write the large source PNG")
    p.add_argument("--all-crew", action="store_true", help="Paint and pixelize every crew look into --outdir")
    p.add_argument("--all-foes", action="store_true", help="Paint and pixelize every hostile and wanted look into --outdir")
    p.add_argument("--outdir", type=Path, default=ROOT / "art" / "portraits")
    p.add_argument("--sheet", type=Path, help="With --all-crew: write a contact sheet")
    args = p.parse_args(argv)

    if args.size < 8:
        p.error("--size must be at least 8")
    if args.all_foes:
        from asf_foe_source import FOE_LOOKS, paint_foe, swatch

        doc = json.loads(args.palette.read_text(encoding="utf-8"))
        rows = []
        for look in FOE_LOOKS:
            pal = load_palette(args.palette, look=look)
            src = paint_foe(look, swatch(doc, look))
            stages = run(src, args.outdir / f"{look}.png", args.size, pal, None)
            rows.append((look, src, stages["outline"]))
            print(f"wrote {args.outdir / f'{look}.png'}")
        if args.sheet is not None:
            write_sheet(rows, args.sheet, cols=7, big=144, name_fmt="{look}.png")
            print(f"wrote {args.sheet}")
        return 0
    if args.all_crew:
        from asf_crew_source import LOOKS, paint_look, swatch

        doc = json.loads(args.palette.read_text(encoding="utf-8"))
        rows = []
        for look in LOOKS:
            pal = load_palette(args.palette, look=look)
            src = paint_look(look, swatch(doc, look))
            stages = run(src, args.outdir / f"crew_{look}.png", args.size, pal, None)
            rows.append((look, src, stages["outline"]))
            print(f"wrote {args.outdir / f'crew_{look}.png'}")
        if args.sheet is not None:
            write_sheet(rows, args.sheet)
            print(f"wrote {args.sheet}")
        return 0
    if args.output is None:
        p.error("-o/--output is required")
    look = args.paint or args.look
    pal = load_palette(args.palette, look=look)
    if args.paint:
        from asf_crew_source import paint_look, swatch
        from asf_foe_source import FOE_LOOKS, paint_foe

        sw = swatch(json.loads(args.palette.read_text(encoding="utf-8")), args.paint)
        src = paint_foe(args.paint, sw) if args.paint in FOE_LOOKS else paint_look(args.paint, sw)
    elif args.source:
        src = Image.open(args.source)
    else:
        p.error("pass a source image, --paint LOOK, --all-crew or --all-foes")
        return 2
    if args.source_out is not None:
        args.source_out.parent.mkdir(parents=True, exist_ok=True)
        src.convert("RGB").save(args.source_out)
    run(src, args.output, args.size, pal, args.stages)
    print(f"wrote {args.output} ({args.size}x{args.size})")
    if args.stages is not None:
        print(f"wrote {args.stages}")
    return 0


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    raise SystemExit(main())
