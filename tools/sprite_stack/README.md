# Sprite stacking pipeline (SR-STACK pilot)

Fake-3D pixel sprites from four orthographic views, after Daniel White's
[sprite-stacking](https://github.com/danielwh2/sprite-stacking) (MIT).

- `views_to_slices.py` and `articulate.py` are vendored **unchanged** from that repo (`skills/sprite-stacking/scripts/`), both from upstream commit `9cdad390731c235c1fab6f743f5e1c0d6647e23d` (2026-11-28). Copyright (c) 2026 Daniel White, MIT, see `LICENSE-sprite-stacking`. `articulate.py` is used only for `write_rig_manifest` (the `turret_rig.json` hinge manifest); the rest of it, `rig_viewer.html` and `viewer.html` are not vendored, so `build_rig_viewer` is unavailable here.
- Everything else here is Burnfold's own: `model.py` (a tiny voxel sculptor), `assets.py` (our own original models: ships, missile, turret and props), `make_views.py` (projects a model to the TOP / SIDE / FRONT / BACK sheet), `bake_sheet.py` (slice strip -> 16-direction sheet) and `build.py` (runs all of it).
- No asset from the sprite-stacking repo, from any game, or from any reference screenshot is used. All shapes and colours are drawn in `assets.py`.

```
python3 tools/sprite_stack/build.py            # all assets -> art/stack/*.png + *.json
python3 tools/sprite_stack/build.py missile    # one asset
```

Outputs per asset id in `art/stack/`: `<id>_views.png` (the four views), `<id>_slices.png` (carved strip), `<id>_sheet.png` (16 frames in a row, frame 0 faces east, then clockwise in 22.5 degree steps) and `<id>.json` (frame size, anchor = ground point, squash, lift). Needs Python 3 with Pillow and NumPy. The game only reads the sheet and the json (`StackArt`).

## Two-part (articulated) props

The CQB sentry is a fixed base plus a gun that turns on a hinge. `assets.ARTICULATED` lists the assets baked this way: each is cropped to its occupied box (`model.crop`, because `views_to_slices.py` stretches whatever it gets to fill its box), sliced at scale 1, and baked by `bake_sheet.bake(..., pivot, z0)` about the pivot, `z0` slices above the deck. Their sheets all share the pivot as ground anchor, so drawing `turret_base` (frame 0), then `turret_gun` or `turret_gun_recoil` (frame = heading) at the same point lines them up. `turret_wreck` uses the same pivot, so a wreck replaces a live turret in place. `art/stack/turret_rig.json` records the hinge (pivot, axis z) in articulate.py's rig.json schema; the game does not read it. The game draws two blits (`StackArt.draw_parts`); there is no runtime multi-part slice stacking. The older one-piece `turret` sheet stays as the fallback when a part sheet is missing.
