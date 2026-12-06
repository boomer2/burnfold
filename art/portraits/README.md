# Crew portraits (Agent Sprite Forge method)

Original Burnfold art. Nothing here is copied, traced, or extracted from another game.

Four 32x32 crew busts (`crew_captain.png`, `crew_deckhand.png`, `crew_human.png`, `crew_turgan.png`), one per
`CrewPortraitPainter` look. Each is made with the Agent Sprite Forge v0.7 method: paint a large original source
(`tools/asf_crew_source.py`), read each grid cell back to its majority colour, lock every pixel to that look's swatch
in `palette.json` (shared colours + the look's own; the colours are the existing CrewPortraitPainter ones), then close a
1px ink outline by rule (`tools/asf_pixelize.py`).

Regenerate everything and the contact sheet:

```
python3 tools/asf_pixelize.py --all-crew --outdir art/portraits --sheet /tmp/asf-crew-portraits-sheet.png
```

Or one look with its stages strip:

```
python3 tools/asf_pixelize.py --paint deckhand -o art/portraits/crew_deckhand.png --stages /tmp/stages.png
```

The pipeline needs Pillow. The busts carry no chest number: the CQB HUD stamps the roster number at runtime.
The CQB HUD loads `art/portraits/crew_<look>.png` for the selected unit; hostiles (`foe_*`) and any look without a
file fall back to the 24x24 code painter.
