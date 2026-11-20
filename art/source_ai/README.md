# AI concept sources (Art-01 / Art-02 / Art-03)

These files are **pre-generated** concept paintings. They are not in-game
sprites. Environment and prop stacks in `art/stack/` and the 8-direction
character sheets in `art/units/` are derived from them (downscale, palette
quantize, silhouette cleanup). Nothing is generated at runtime.

| File | Content | Generated |
|---|---|---|
| `soldier_turnaround.jpg` | Hard-SF soldier, four facings (front, right 3/4, two backs) plus a top view. Off-white / gunmetal armour, cyan visor, amber shoulder lights, brown boots and pouches, rifle, backpack. 1280×720 JPEG. | 2026-11-20, for the Burnfold quality target |
| `props_crate_door.jpg` | Cargo crate (hazard stripes, stencil CR-8942) and a bulkhead with a sliding pressure door (SEC-77A, cyan lamps). 1280×720 JPEG. | 2026-11-20, for the Burnfold quality target |
| `soldier_diag_SE_NE.jpg` | Hard-SF soldier, two facings: left = 3/4 front SE, right = 3/4 back NE. 1280×720 JPEG. | 2026-11-20, for the Burnfold A-02 8-dir upgrade |
| `soldier_east_walk.jpg` | Hard-SF soldier, true east side profile, mid-stride walk, rifle forward. 1024×1024 JPEG. | 2026-11-20, for the Burnfold A-02 8-dir upgrade |
| `soldier_8dir_failed.jpg` | FAILED 8-direction sheet attempt. Stored for provenance only. Do not use as a sprite source. 1280×720 JPEG. | 2026-11-20, for the Burnfold A-02 8-dir upgrade |
| `soldier_actions_E.jpg` | Hard-SF soldier, east side-profile row: aim, fire with muzzle flash and recoil, two weak mid poses (ignored), wounded kneeling, collapsed on the ground. 1280×720 JPEG. | 2026-11-20, for the Burnfold A-03 action set |
| `soldier_reload_E.jpg` | Hard-SF soldier, east side-profile reload: grab mag, mag dropping with hand at pouch, fresh mag up, charge handle. Rifle vanishes in poses 2–3 in the painting; those frames use only body/hand/magazine motion. 1280×720 JPEG. | 2026-11-20, for the Burnfold A-03 reload |

Brief: original hard-SF mood for Burnfold. Technique references
(sprite stacking) were used for method only; these paintings do not copy
another game's assets. The images are high-resolution fake-pixel
illustrations and are not grid-aligned.

## Steam disclosure

On the Steamworks questionnaire, list **pre-generated** AI art (concept
paintings used as a source for hand-cleaned sprite-stack slices and
8-direction character sprites). There is no runtime generation. Re-check
the current Steam rules before shipment.

## Provenance (sha256)

| File | Bytes | sha256 |
|---|---|---|
| `soldier_turnaround.jpg` | 192699 | `4f9adcc49bac60dface0eb22371e40f18c5ec7cf31870fa389440c6e5b366a92` |
| `props_crate_door.jpg` | 227972 | `7fcd1401cbc349c34ca5f2ce5ae139e02f255fa352a42d1e09b82a853a99fd8b` |
| `soldier_diag_SE_NE.jpg` | 162388 | `ed04b4f332012895303f9f43e22acd9785fc5366ac5885b5de25dc7eb0d78c5b` |
| `soldier_east_walk.jpg` | 154446 | `0a569b7408d11ede2058a2cf1f4864d0887b7fd5deb0d707289329ef717834e2` |
| `soldier_8dir_failed.jpg` | 211435 | `0c7d27b552951ae124bbff6c6e451e1bf384c06b608fbe556820c1a8c870a5b5` |
| `soldier_actions_E.jpg` | 164317 | `1d88225a186e29342db7b4d41d1f836034603063ef208a8e62b65933fc0baef7` |
| `soldier_reload_E.jpg` | 219994 | `75b0bd20471b5befe7b788123e1439b9cff95714a2fb79281419d9a383e9bd55` |

Source paths on the build box (2026-11-20): `/workspace/art-dir/concept/soldier.jpg`, `/workspace/art-dir/concept/props.jpg`, `/workspace/art-dir/concept/soldier-diag-SE-NE.jpg`, `/workspace/art-dir/concept/soldier-east-walk.jpg`, `/workspace/art-dir/concept/soldier-8dir-failed.jpg` (failed attempt, provenance only). A-03 also used `/workspace/art-dir/concept/soldier-actions-E.jpg` and `/workspace/art-dir/concept/soldier-reload-E.jpg`.
