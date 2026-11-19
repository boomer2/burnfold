"""Data rules (M0-05): a line-by-line mirror of game/core/data_registry.gd.

Both must report the SAME errors ("file.json: key: reason") for the real data and every fixture.
The shared golden list is tests/fixtures/expected_errors.json; tools/tests/test_data_rules.py and
tests/unit/test_data_registry.gd both compare against it, so a rule added on one side only fails CI.
"""
import json, re
from pathlib import Path

SCHEMA_VERSION = 1
SCHEMA_VERSIONS = {"cqb_rules": 2}  # files whose schema moved past 1 (M1-01: cqb_rules v2)
ITEM_FILES = {
    "ship_systems": ["id", "name_key", "category", "max_level", "power_per_level", "mvp"],
    "weapons": ["id", "name_key", "type", "system", "power", "charge_sec", "damage", "pdc_interceptable", "mvp"],
    "crew_species": ["id", "name_key", "recruitable", "mvp", "spawn_weight", "speech", "interjection_ids"],
    "crew_traits": ["id", "name_key", "desc_key", "polarity", "effects", "species_allowed", "mvp"],
    "contracts": ["id", "name_key", "outcome_multipliers", "mvp"],
    "factions": ["id", "name_key", "kind", "mvp"],
    "cqb_weapons": ["id", "name_key", "class", "accuracy_pct", "optimal_range", "max_range", "damage", "ap_cost", "mag", "nonlethal", "two_handed", "mvp"],
    "cqb_enemies": ["id", "name_key", "species", "weapon", "max_hp", "threat_cost", "ai_profile", "is_target", "mvp"],
}
RULE_FILES = {
    "notoriety": ["range", "stages", "increases", "decreases", "inspection"],
    "cqb_rules": ["time", "squad", "grid", "movement", "unit", "stances", "action_costs", "vision", "noise", "accuracy",
                  "body_parts", "injuries", "capture", "downed", "recall_beacon", "breach", "decompression"],
}
MAP_DIR = "cqb_maps"  # data/cqb_maps/*.json, one CQB map per file (M1-01)
MAP_FIELDS = ["id", "name_key", "rows", "rooms", "spawns"]
SCHEMA_NAMES = {
    "ship_systems": "ship_system", "weapons": "weapon", "crew_species": "crew_species",
    "crew_traits": "crew_trait", "contracts": "contract_type", "factions": "faction",
    "notoriety": "notoriety_rules", "cqb_rules": "cqb_rules",
    "cqb_weapons": "cqb_weapon", "cqb_enemies": "cqb_enemy",
}
ENUMS = {
    "ship_systems": {"category": ["hull", "subsystem", "system"]},
    "weapons": {"type": ["emp_torpedo", "railgun", "torpedo"]},
    "crew_species": {"speech": ["common", "common_no_humor", "common_with_interjections", "interjection_only", "pictograph_only"]},
    "crew_traits": {"polarity": ["flavor", "mixed", "negative", "positive"]},
    "factions": {"kind": ["government", "guild", "syndicate"]},
    "cqb_weapons": {"class": ["carbine", "pistol", "shotgun", "stun"]},
    "cqb_enemies": {"ai_profile": ["aggressive", "cautious", "target"]},
}
KEY_FIELDS = ["name_key", "desc_key"]
MAX_ALIEN_SPAWN_PCT = 25
CONFIRMED_MULTIPLIERS = {
    "capture_only": {"capture": 1.5},
    "dead_or_alive": {"capture": 1.5, "kill": 1.0, "destroy": 0.6},
    "kill_only": {"kill": 1.2},
}
RECRUITABLE_SPECIES = ["human", "karmak", "silik", "turgan"]
# Confirmed in GDD v1.2.9 (Stefan, M1 Q1/Q2/Q4).
CONFIRMED_STANCES = {"stealth": [2, 1], "normal": [3, 2], "sprint": [4, 3]}  # [ap_per_turn, cells_per_ap]
CONFIRMED_TURGAN = {"first_part_injury_ignored_per_battle": 1, "move_cells_per_ap_delta": -1, "max_hp": 0}
BODY_PARTS = ["head", "left_arm", "left_leg", "right_arm", "right_leg", "torso"]
ID_RE = re.compile(r"^[a-z][a-z0-9_]*$")
KEY_RE = re.compile(r"^[A-Z][A-Z0-9_]*$")


def _approx(a, b):
    return abs(a - b) <= 1e-5 * max(1.0, abs(a), abs(b))


def _fmt(v):
    if isinstance(v, float) and v == round(v):
        return str(int(v))
    return str(v)


def _num(v, default):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else default


def validate(data_dir, overlay_dir=None):
    """Returns (errors, docs). docs = {stem: parsed dict} for files that loaded."""
    errors, docs, items = [], {}, {}
    def err(stem, key, reason):
        errors.append(f"{stem}.json: {key}: {reason}")

    for stem in list(ITEM_FILES) + list(RULE_FILES):
        path = Path(data_dir) / f"{stem}.json"
        if overlay_dir and (Path(overlay_dir) / f"{stem}.json").exists():
            path = Path(overlay_dir) / f"{stem}.json"
        if not path.exists():
            err(stem, "(file)", "missing file"); continue
        try:
            doc = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            err(stem, "(file)", f"invalid JSON at line {e.lineno}"); continue
        if not isinstance(doc, dict):
            err(stem, "(file)", "top level must be an object"); continue
        docs[stem] = doc
        meta = doc.get("_meta")
        if not isinstance(meta, dict):
            err(stem, "_meta", "missing _meta object")
        else:
            sv = meta.get("schema_version")
            want = SCHEMA_VERSIONS.get(stem, SCHEMA_VERSION)
            if not isinstance(sv, (int, float)) or isinstance(sv, bool) or int(sv) != want:
                err(stem, "_meta.schema_version", f"expected {want}, got {'None' if sv is None else _fmt(sv)}")
            if str(meta.get("schema", "")) != SCHEMA_NAMES[stem]:
                err(stem, "_meta.schema", f"expected '{SCHEMA_NAMES[stem]}', got '{meta.get('schema', '')}'")

    for stem, required in ITEM_FILES.items():
        if stem not in docs:
            continue
        table = {}
        items[stem] = table
        raw_items = docs[stem].get("items")
        if not isinstance(raw_items, list):
            err(stem, "items", "missing items array"); continue
        for i, item in enumerate(raw_items):
            if not isinstance(item, dict):
                err(stem, f"items[{i}]", "item must be an object"); continue
            label = str(item["id"]) if "id" in item else f"items[{i}]"
            for field in required:
                if field not in item:
                    err(stem, label, f"missing field '{field}'")
            if "id" in item:
                iid = str(item["id"])
                if not ID_RE.search(iid):
                    err(stem, iid, "id must be lower_snake_case")
                if iid in table:
                    err(stem, iid, "duplicate id")
                else:
                    table[iid] = item
            for field, allowed in ENUMS.get(stem, {}).items():
                if field in item and str(item[field]) not in allowed:
                    err(stem, f"{label}.{field}", f"'{item[field]}' not one of {', '.join(allowed)}")
            for field in KEY_FIELDS:
                if field in item and not KEY_RE.search(str(item[field])):
                    err(stem, f"{label}.{field}", f"'{item[field]}' must be UPPER_SNAKE_CASE")
            if stem == "ship_systems" and "max_level" in item and isinstance(item.get("power_per_level"), list):
                n = len(item["power_per_level"])
                if n != int(item["max_level"]):
                    err(stem, f"{label}.power_per_level", f"length {n} != max_level {int(item['max_level'])}")

    for stem, blocks in RULE_FILES.items():
        if stem in docs:
            for block in blocks:
                if block not in docs[stem]:
                    err(stem, block, "missing block")

    systems, factions, species = items.get("ship_systems", {}), items.get("factions", {}), items.get("crew_species", {})
    for wid, w in items.get("weapons", {}).items():
        sys_id = str(w.get("system", ""))
        if sys_id not in systems:
            err("weapons", f"{wid}.system", f"unknown ship_systems id '{sys_id}'")
    if "contracts" in docs:
        issuers = docs["contracts"].get("issuers", [])
        if isinstance(issuers, list):
            for issuer in issuers:
                fid = str(issuer.get("faction", ""))
                if fid not in factions:
                    err("contracts", f"issuers.{fid}", f"unknown factions id '{fid}'")
    for tid, t in items.get("crew_traits", {}).items():
        for sp in t.get("species_allowed", []):
            if str(sp) != "*" and str(sp) not in species:
                err("crew_traits", f"{tid}.species_allowed", f"unknown crew_species id '{sp}'")
    cqb_weapons = items.get("cqb_weapons", {})
    for eid, e in items.get("cqb_enemies", {}).items():
        if str(e.get("species", "")) not in species:
            err("cqb_enemies", f"{eid}.species", f"unknown crew_species id '{e.get('species', '')}'")
        if str(e.get("weapon", "")) not in cqb_weapons:
            err("cqb_enemies", f"{eid}.weapon", f"unknown cqb_weapons id '{e.get('weapon', '')}'")

    if "contracts" in docs:
        contracts = items.get("contracts", {})
        for cid, expected in CONFIRMED_MULTIPLIERS.items():
            actual = contracts.get(cid, {}).get("outcome_multipliers", {})
            for outcome, value in expected.items():
                if not _approx(float(_num(actual.get(outcome), -1.0)), value):
                    err("contracts", f"{cid}.outcome_multipliers.{outcome}", f"must be {value} (confirmed GDD v0.5)")
    if "crew_species" in docs:
        recruit = sorted(sid for sid, s in species.items() if bool(s.get("recruitable", False)))
        if recruit != RECRUITABLE_SPECIES:
            err("crew_species", "recruitable", f"set [{', '.join(recruit)}] must be [{', '.join(RECRUITABLE_SPECIES)}] (GDD v0.9)")
        total = alien = 0
        for sid, s in species.items():
            w = int(_num(s.get("spawn_weight"), 0))
            total += w
            if sid != "human":
                alien += w
        if total > 0 and alien * 100 > MAX_ALIEN_SPAWN_PCT * total:
            err("crew_species", "spawn_weight", f"aliens are {alien * 100 // total}% of spawns, max {MAX_ALIEN_SPAWN_PCT}% (GDD v0.8)")
    if "cqb_rules" in docs:
        cqb = docs["cqb_rules"]
        if not _approx(float(_num(cqb.get("time", {}).get("ship_seconds_per_cqb_turn"), -1.0)), 2.0):
            err("cqb_rules", "time.ship_seconds_per_cqb_turn", "must be 2.0 (confirmed v0.2)")
        if int(_num(cqb.get("downed", {}).get("turns_before_death"), -1)) != 2:
            err("cqb_rules", "downed.turns_before_death", "must be 2 (confirmed v0.4)")
        if int(_num(cqb.get("recall_beacon", {}).get("cost_cr"), -1)) != 250:
            err("cqb_rules", "recall_beacon.cost_cr", "must be 250 (confirmed v0.4)")
        squad = cqb.get("squad", {})
        if int(_num(squad.get("min_size"), -1)) != 1 or int(_num(squad.get("max_size"), -1)) != 4:
            err("cqb_rules", "squad", "must be min_size 1, max_size 4 (confirmed v0.2)")
        mv = cqb.get("movement", {})
        if mv.get("diagonal") is not True or mv.get("corner_cutting") is not False:
            err("cqb_rules", "movement", "must be diagonal true, corner_cutting false (confirmed v1.2.9)")
        stance_items = cqb.get("stances", {}).get("items", []) if isinstance(cqb.get("stances"), dict) else []
        by_id = {str(st.get("id", "")): st for st in stance_items if isinstance(st, dict)}
        for sid, (ap, cells) in CONFIRMED_STANCES.items():
            st = by_id.get(sid, {})
            if int(_num(st.get("ap_per_turn"), -1)) != ap or int(_num(st.get("cells_per_ap"), -1)) != cells:
                err("cqb_rules", f"stances.{sid}", f"must be ap_per_turn {ap}, cells_per_ap {cells} (confirmed v1.2.9)")
        parts = cqb.get("body_parts", [])
        part_ids = sorted(str(bp.get("id", "")) for bp in parts if isinstance(bp, dict)) if isinstance(parts, list) else []
        if "body_parts" in cqb and part_ids != BODY_PARTS:
            err("cqb_rules", "body_parts", f"ids [{', '.join(part_ids)}] must be [{', '.join(BODY_PARTS)}] (GDD ch.9)")
    if "crew_species" in docs and "turgan" in species:
        mods = species["turgan"].get("modifiers", {})
        if any(int(_num(mods.get(k), -99)) != v for k, v in CONFIRMED_TURGAN.items()):
            err("crew_species", "turgan.modifiers", "must be first_part_injury_ignored_per_battle 1, move_cells_per_ap_delta -1, max_hp 0 (confirmed v1.2.9)")
    _check_maps(data_dir, overlay_dir, docs, items, errors)
    return errors, docs


def _cell(c):
    return f"[{', '.join(_fmt(v) for v in c)}]" if isinstance(c, list) else str(c)


def _check_maps(data_dir, overlay_dir, docs, items, errors):
    """M1-01 map rules. Map docs go to docs['cqb_maps'] = {file stem: doc}."""
    files = {}
    for d in [Path(data_dir) / MAP_DIR] + ([Path(overlay_dir) / MAP_DIR] if overlay_dir else []):
        if d.is_dir():
            for f in sorted(d.glob("*.json")):
                files[f.stem] = f
    if not files:
        errors.append(f"{MAP_DIR}/: (dir): no map files")
        return
    maps = {}
    grid = docs.get("cqb_rules", {}).get("grid", {}) if isinstance(docs.get("cqb_rules"), dict) else {}
    legend = grid.get("legend", {}) if isinstance(grid.get("legend"), dict) else {}
    walk_kinds = grid.get("walkable", []) if isinstance(grid.get("walkable"), list) else []
    max_cells = grid.get("max_map_cells", [0, 0])
    enemies = items.get("cqb_enemies", {})
    for name in sorted(files):
        stem = f"{MAP_DIR}/{name}"
        def err(key, reason):
            errors.append(f"{stem}.json: {key}: {reason}")
        try:
            doc = json.loads(files[name].read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            err("(file)", f"invalid JSON at line {e.lineno}"); continue
        if not isinstance(doc, dict):
            err("(file)", "top level must be an object"); continue
        maps[name] = doc
        meta = doc.get("_meta")
        if not isinstance(meta, dict):
            err("_meta", "missing _meta object")
        else:
            sv = meta.get("schema_version")
            if not isinstance(sv, (int, float)) or isinstance(sv, bool) or int(sv) != 1:
                err("_meta.schema_version", f"expected 1, got {'None' if sv is None else _fmt(sv)}")
            if str(meta.get("schema", "")) != "cqb_map":
                err("_meta.schema", f"expected 'cqb_map', got '{meta.get('schema', '')}'")
        missing = [f for f in MAP_FIELDS if f not in doc]
        for f in missing:
            err("(map)", f"missing field '{f}'")
        if "id" in doc and str(doc["id"]) != name:
            err("id", f"'{doc['id']}' must match the file name '{name}'")
        if "name_key" in doc and not KEY_RE.search(str(doc["name_key"])):
            err("name_key", f"'{doc['name_key']}' must be UPPER_SNAKE_CASE")
        if missing or not legend:
            continue
        rows = doc["rows"]
        if not isinstance(rows, list) or not rows or not all(isinstance(r, str) for r in rows):
            err("rows", "must be a non-empty list of strings"); continue
        w, h = len(rows[0]), len(rows)
        uneven = False
        for i, r in enumerate(rows):
            if len(r) != w:
                err(f"rows[{i}]", f"length {len(r)} != {w}"); uneven = True
        if uneven:
            continue
        if isinstance(max_cells, list) and len(max_cells) == 2 and (w > int(_num(max_cells[0], 0)) or h > int(_num(max_cells[1], 0))):
            err("rows", f"size {w}x{h} exceeds {_fmt(max_cells[0])}x{_fmt(max_cells[1])}")
        kinds = {}
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                if ch not in legend:
                    err(f"rows[{y}]", f"unknown cell '{ch}' at x={x}"); break
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                kinds[(x, y)] = str(legend.get(ch, "wall"))
        if any(kinds[(x, y)] != "wall" for x in range(w) for y in range(h) if x in (0, w - 1) or y in (0, h - 1)):
            err("rows", "border must be wall")
        if not any(k == "exit" for k in kinds.values()):
            err("rows", "no exit cell")
        walk = sorted([c for c, k in kinds.items() if k in walk_kinds], key=lambda c: (c[1], c[0]))
        if walk:
            seen, todo = {walk[0]}, [walk[0]]
            while todo:
                cx, cy = todo.pop()
                for n in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if n not in seen and kinds.get(n) in walk_kinds:
                        seen.add(n); todo.append(n)
            if len(seen) != len(walk):
                err("rows", f"{len(walk) - len(seen)} walkable cells not connected to the rest")
        def walkable(c):
            return isinstance(c, list) and len(c) == 2 and kinds.get((int(_num(c[0], -1)), int(_num(c[1], -1)))) in walk_kinds
        for room in doc["rooms"] if isinstance(doc["rooms"], list) else []:
            rid, rect = str(room.get("id", "")), room.get("rect", [])
            if not (isinstance(rect, list) and len(rect) == 4 and rect[0] >= 1 and rect[1] >= 1 and rect[0] + rect[2] <= w - 1 and rect[1] + rect[3] <= h - 1):
                err(f"rooms.{rid}", "rect outside map")
        sp = doc["spawns"] if isinstance(doc["spawns"], dict) else {}
        used = set()
        def use(c):
            if isinstance(c, list):
                t = tuple(int(_num(v, -1)) for v in c)
                if t in used:
                    err("spawns", f"cell {_cell(c)} used twice")
                used.add(t)
        for i, c in enumerate(sp.get("player", [])):
            if not walkable(c):
                err(f"spawns.player[{i}]", f"cell {_cell(c)} is not walkable")
            use(c)
        for i, e in enumerate(sp.get("enemies", [])):
            if str(e.get("enemy", "")) not in enemies:
                err(f"spawns.enemies[{i}].enemy", f"unknown cqb_enemies id '{e.get('enemy', '')}'")
            if not walkable(e.get("cell")):
                err(f"spawns.enemies[{i}]", f"cell {_cell(e.get('cell'))} is not walkable")
            use(e.get("cell"))
            for j, c in enumerate(e.get("patrol", [])):
                if not walkable(c):
                    err(f"spawns.enemies[{i}].patrol[{j}]", f"cell {_cell(c)} is not walkable")
    docs[MAP_DIR] = maps


def extra_keys(docs):
    """Localization keys used outside item lists (stance names, map names)."""
    out = []
    st = docs.get("cqb_rules", {}).get("stances", {})
    for it in st.get("items", []) if isinstance(st, dict) else []:
        if isinstance(it, dict) and it.get("name_key"):
            out.append((f"cqb_rules.stances.{it.get('id')}.name_key", it["name_key"]))
    for name, m in sorted(docs.get(MAP_DIR, {}).items()):
        if m.get("name_key"):
            out.append((f"{MAP_DIR}/{name}.name_key", m["name_key"]))
    return out


def normalize(errors):
    """Comparable form: parser line numbers differ between Python and Godot, so drop them."""
    return sorted(re.sub(r"invalid JSON at line \d+", "invalid JSON", e) for e in errors)
