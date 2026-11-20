# Steam AI disclosure (draft)

Burnfold uses **pre-generated** AI images as concept paintings only.

- Source files and hashes: `art/source_ai/` (see the README there).
- In-game pixels are sprite-stack sheets in `art/stack/` and 8-direction character sheets in `art/units/`, derived from those paintings (downscale, silhouette, colour sampling, palette quantize, cleanup). They are not the raw AI images.
- The game does **not** generate images, text, or voice at runtime.
- On the Steamworks questionnaire, answer that pre-generated AI assets were used in the art pipeline, and point to this note plus `art/source_ai/README.md`.
- Re-check the current Steam rules before shipment. This draft is not a legal filing.
