# Test fixtures (M0-04)

Each `data_*` folder holds only the files that differ from `data/`. Tests copy `data/*.json` into a
temp folder under `user://`, overlay the fixture files, then load it with `DataRegistry`.
`.gdignore` keeps Godot from importing these files (the malformed JSON is intentional).

| Folder | Broken on purpose | Expected error |
|---|---|---|
| data_malformed | `weapons.json` is not valid JSON | `weapons.json: (file): invalid JSON` |
| data_bad_ref | weapon `rail_light.system` = `no_such_mount`; issuer faction `no_such_faction` | `unknown ship_systems id`, `unknown factions id` |
| data_missing_field | faction `quiet_hand` has no `kind`; duplicate id `reclaimers_guild` | `missing field 'kind'`, `duplicate id` |
| data_bad_version | `cqb_rules.json` has `schema_version` 99 and beacon 300cr | `_meta.schema_version`, `recall_beacon.cost_cr` |
| loc_missing_glyph (M0-11) | `strings.csv` with 3 rows; `UI_TEST_MISSING_GLYPH` zh_Hans has U+20000 (CJK Ext. B), not in Fusion Pixel | `characters missing from fusion-pixel-12px-proportional-zh_hans.otf` (Python `--strings` and Godot `GlyphCheck.audit_csv`) |
