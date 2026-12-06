# Crew portraits (Agent Sprite Forge method)

Original Burnfold art. Nothing here is copied, traced, or extracted from another game.

The 32×32 busts are made with the v0.7 method described for Agent Sprite Forge: paint a large source, read each grid cell back to its majority colour, lock every pixel to this folder's palette (the existing CrewPortraitPainter colours), then close a 1px ink outline by rule.

Regenerate the captain pilot (and a stages strip):

```
python3 tools/asf_pixelize.py --captain \
  --output art/portraits/crew_captain.png \
  --stages /tmp/asf-pipeline-stages.png
```

`crew_captain.png` is the only look with a file so far. The CQB HUD loads `art/portraits/crew_<look>.png` for the selected unit and falls back to the 24×24 code painter when the file is missing.
