# Sprite stacking pipeline (SR-STACK pilot)

Fake-3D pixel sprites from four orthographic views, after Daniel White's
[sprite-stacking](https://github.com/danielwh2/sprite-stacking) (MIT).

- `views_to_slices.py` is vendored **unchanged** from that repo (`skills/sprite-stacking/scripts/`). Copyright (c) 2026 Daniel White, MIT, see `LICENSE-sprite-stacking`.
- Everything else here is Burnfold's own: `model.py` (a tiny voxel sculptor), `assets.py` (our own original models: ships, missile, turret and props), `make_views.py` (projects a model to the TOP / SIDE / FRONT / BACK sheet), `bake_sheet.py` (slice strip -> 16-direction sheet) and `build.py` (runs all of it).
- No asset from the sprite-stacking repo, from any game, or from any reference screenshot is used. All shapes and colours are drawn in `assets.py`.

```
python3 tools/sprite_stack/build.py            # all assets -> art/stack/*.png + *.json
python3 tools/sprite_stack/build.py missile    # one asset
```

Outputs per asset id in `art/stack/`: `<id>_views.png` (the four views), `<id>_slices.png` (carved strip), `<id>_sheet.png` (16 frames in a row, frame 0 faces east, then clockwise in 22.5 degree steps) and `<id>.json` (frame size, anchor = ground point, squash, lift). Needs Python 3 with Pillow and NumPy. The game only reads the sheet and the json (`StackArt`).
