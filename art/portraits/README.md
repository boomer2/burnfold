# Crew, hostile and wanted portraits (Agent Sprite Forge method)

Original Burnfold art. Nothing here is copied, traced, or extracted from another game.

Four 32x32 crew busts (`crew_captain.png`, `crew_deckhand.png`, `crew_human.png`, `crew_turgan.png`), one per
`CrewPortraitPainter` look, plus thirteen hostile and bounty-target busts: `foe_thug_0..3` (syndicate thugs),
`foe_guard_0..2` (station guards), `foe_brute_0..2` (Turgan bruisers) and `wanted_0..2` (the bounty target: corporate
defector, pirate warlord, Turgan crime boss). Each is made with the Agent Sprite Forge v0.7 method: paint a large
original source (`tools/asf_crew_source.py` for crew, `tools/asf_foe_source.py` for the rest), read each grid cell back
to its majority colour, lock every pixel to that look's swatch in `palette.json` (shared colours + the look's family
+ its own), then close a 1px ink outline by rule (`tools/asf_pixelize.py`). Hostiles differ by silhouette and gear
(helmets, visors, crests, tusks, headsets, hair), not only by colour.

Regenerate everything and the contact sheets:

```
python3 tools/asf_pixelize.py --all-crew --outdir art/portraits --sheet /tmp/asf-crew-portraits-sheet.png
python3 tools/asf_pixelize.py --all-foes --outdir art/portraits --sheet /tmp/asf-foe-portraits-sheet.png
```

Or one look with its stages strip:

```
python3 tools/asf_pixelize.py --paint deckhand -o art/portraits/crew_deckhand.png --stages /tmp/stages.png
python3 tools/asf_pixelize.py --paint wanted_1 -o art/portraits/wanted_1.png --stages /tmp/stages.png
```

The pipeline needs Pillow. The crew busts carry no chest number: the CQB HUD stamps the roster number at runtime.
The CQB HUD loads `art/portraits/crew_<look>.png` (crew) or `<look>.png` (hostiles) through `AsfPortrait`:
syndicate_thug / station_guard / turgan_bruiser pick a variant by unit id, the bounty target picks `wanted_N` by the
battle seed. Any look without a file falls back to the 24x24 code painter. Dev preview of a wanted face:
`--cqb-preview=wanted --seed=N` on the CQB screen.
