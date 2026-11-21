# Test fixtures (M0-04, M0-05, M0-11)

Each `data_*` folder holds only the files that differ from `data/` (a `cqb_maps/` or `ships/` subfolder overlays those files the same way). Tests copy `data/*.json` plus those folders into a
temp folder under `user://`, overlay the fixture files, then load it with `DataRegistry`.
`.gdignore` keeps Godot from importing these files (the malformed JSON is intentional).

| Folder | Broken on purpose | Expected error |
|---|---|---|
| data_malformed | `weapons.json` is not valid JSON | `weapons.json: (file): invalid JSON` (and ship loadout errors, since weapons did not load) |
| data_bad_ref | weapon `rail_light.system` = `no_such_mount`; issuer faction `no_such_faction` | `unknown ship_systems id`, `unknown factions id` (plus ship loadout errors that follow the bad weapon system) |
| data_missing_field | faction `quiet_hand` has no `kind`; duplicate id `reclaimers_guild` | `missing field 'kind'`, `duplicate id` |
| data_bad_version | `cqb_rules.json` has `schema_version` 99 and beacon 300cr | `_meta.schema_version`, `recall_beacon.cost_cr` |
| data_bad_confirmed (M0-05) | kill_only kill ×1.0, dead_or_alive destroy ×0.5, 1 turn = 3.0 s, downed 3 turns | 4 × `must be ... (confirmed ...)` |
| data_bad_schema (M0-05) | weapon type `laser`, faction kind `cult`, id `Brig-Room`, ECM power list too short, lowercase name_key, humans 50 (aliens 33%), notoriety `_meta.schema` wrong | 7 schema errors, plus ship errors if `brig` is missing from the overlaid `ship_systems` |
| data_bad_cqb (M1-01) | sprint 4 cells/AP, corner cutting on, a body part missing, Turgan move delta 0, enemy weapon `laser_rifle` / species `vogon`; `cqb_maps/m1_three_rooms.json` with an unknown cell, no exit, walled-up door, unknown enemy, reused spawn cell, patrol on cover, room rect outside; `cqb_maps/bad_rows.json` with uneven rows, wrong id, lowercase key | 16 errors |
| data_bad_ship (M2-02) | `ship_rules.tick_hz` = 7; sparrow `crew_capacity` 2, unknown room link, unknown system, unknown loadout weapon | `must be 10`, `must be 3`, `unknown room id`, `unknown ship_systems id`, `unknown weapons id` |
| data_bad_layout (A-05, A-11, A-12) | sparrow: rail_a overlaps pdc, rail_b too narrow to reach the bridge, fold off the drive wall, pod keeps the removed `deck` field, radiators x -1, life h 0, an `exterior` outline that stops short of the bridge and rail_a, a module of unknown kind `laser`, an engine with dir `up`; smuggler: grid 10x5 (drive and fold stick out), rail has no `w`, life y 2.5 | `overlaps room`, `shares no wall`, `removed field`, `extends outside`, `must be an integer`, `missing field 'w'`, `does not cover room`, `unknown kind`, `must be one of n, s, e, w` (14 errors) |
| loc_missing_glyph (M0-11) | `strings.csv` with 3 rows; `UI_TEST_MISSING_GLYPH` zh_Hans has U+20000 (CJK Ext. B), not in Fusion Pixel | `characters missing from fusion-pixel-12px-proportional-zh_hans.otf` (Python `--strings` and Godot `GlyphCheck.audit_csv`) |

**Golden list (M0-05):** `expected_errors.json` holds the exact (sorted) errors for real data, a missing folder and every `data_*` fixture. `tools/tests/test_data_rules.py` (Python) and `tests/unit/test_data_registry.gd` (Godot) must both match it. A new `data_*` folder must be added there too (tested).

**Localization cases (M0-10):** `loc_cases/cases.json` lists 11 one-change mutations of strings.csv / glossary.csv (missing data key, empty translation, placeholder mismatch, malformed placeholder, width overflow x2, glossary term, fixed term in a sentence, translated interjection, interjection marked translate, unknown key prefix). `tools/tests/test_loc_checks.py` applies each to a temp copy and expects exactly the listed errors.
