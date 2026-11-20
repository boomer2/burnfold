# Steam AI disclosure (draft)

Burnfold uses **pre-generated** AI images as concept paintings only.

- Source files and hashes: `art/source_ai/` (see the README there).
- In-game pixels are sprite-stack sheets in `art/stack/` and 8-direction character sheets in `art/units/`, derived from those paintings (downscale, silhouette, colour sampling, palette quantize, cleanup). They are not the raw AI images.
- A-03b (2026-11-20) added the EVA trooper set (`eva_*`, `soldier_v4_*`) and the warship mood painting `env_v3_warship.jpg`. The soldier sheet is cut, downscaled and palette-quantized from the `eva_*` paintings; the warship tiles are built voxel by voxel in `tools/gen_a03b_tileset.py` using the painting only as a colour/motif reference.
- A-03c (2026-11-20) added per-direction aim (`eva_aim_*`) and downed (`eva_downed_head*`) paintings. The sheet is recoloured onto a fixed cool suit palette, so in-game colours are not sampled straight from the paintings.
- A-03f (2026-11-20) added south-east and north-east walk paintings (`eva_walkSE_contact`, `eva_walkSE_passing`, `eva_walkNE_contact`, `eva_walkNE_passing`). The SE and NE walk rows are cut, downscaled and recoloured from them onto the same cool suit palette; backpacks are relit to gunmetal and arm bands follow the 1px front/oblique wrap. The NE contact painting is mirrored so the rifle sits on the same side as idle NE. In-between frames, the second step (legs swapped), and SW/NW (mirrors) are generated, not painted. Walk frames are registered to that facing's idle so the torso does not jitter.
- A-03e (2026-11-20) added south and north walk paintings (`eva_walkS_contact`, `eva_walkS_passing`, `eva_walkN_contact`, `eva_walkN_passing`). The S and N walk rows are cut, downscaled and recoloured from them onto the same cool suit palette; backpacks are relit to gunmetal and front-facing arm bands are thinned to a 1px wrap. In-between frames and the second step (legs swapped) are generated, not painted.
- A-03d (2026-11-20) added new idle (`eva_idle_*`) and east walk (`eva_walkE_contact`, `eva_walkE_passing`) paintings. The idle and walk rows are cut, downscaled and recoloured from them onto the fixed cool suit palette; arm bands and the backpack are repainted by the generator (one strong red, one gunmetal), and walk in-betweens and other directions are generated, not painted.
- The game does **not** generate images, text, or voice at runtime.
- On the Steamworks questionnaire, answer that pre-generated AI assets were used in the art pipeline, and point to this note plus `art/source_ai/README.md`.
- Re-check the current Steam rules before shipment. This draft is not a legal filing.
