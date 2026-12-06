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
    "ship_rules": ["tick_hz", "heat", "gee", "range", "fire", "breach", "depressurize", "auto_pause", "outcomes"],
}
MAP_DIR = "cqb_maps"  # data/cqb_maps/*.json, one CQB map per file (M1-01)
SHIP_DIR = "ships"  # data/ships/*.json, one ship layout per file (M2-02)
MAP_FIELDS = ["id", "name_key", "rows", "rooms", "spawns"]
SCHEMA_NAMES = {
    "ship_systems": "ship_system", "weapons": "weapon", "crew_species": "crew_species",
    "crew_traits": "crew_trait", "contracts": "contract_type", "factions": "faction",
    "notoriety": "notoriety_rules", "cqb_rules": "cqb_rules",
    "cqb_weapons": "cqb_weapon", "cqb_enemies": "cqb_enemy",
    "ship_rules": "ship_rules",
}
ENUMS = {
    "ship_systems": {"category": ["hull", "subsystem", "system"]},
    "weapons": {"type": ["emp_torpedo", "railgun", "torpedo"]},
    "crew_species": {"speech": ["common", "common_no_humor", "common_with_interjections", "interjection_only", "pictograph_only"]},
    "crew_traits": {"polarity": ["flavor", "mixed", "negative", "positive"]},
    "factions": {"kind": ["government", "guild", "syndicate"]},
    "cqb_weapons": {"class": ["carbine", "pistol", "shotgun", "stun", "turret"]},
    "cqb_enemies": {"ai_profile": ["aggressive", "cautious", "target", "turret"]},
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
    _check_ship_rules(docs, errors)
    _check_ships(data_dir, overlay_dir, docs, items, errors)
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



# Confirmed in GDD v1.2.15 (Stefan, M2 Q1/Q6/Q7/Q8) and GDD ch.14 sparrow starting stats.
CONFIRMED_TICK_HZ = 10
CONFIRMED_AUTO_PAUSE_FLAGS = ["default_on", "weapon_charged", "fire_started", "torpedo_incoming"]
CONFIRMED_OUTCOMES = ["escaped", "destroyed", "disabled"]
CONFIRMED_SPARROW = {
    "hull": 20, "reactor_power": 6, "crew_capacity": 3, "weapon_slots": 2, "brig_berths": 1,
}
SHIP_FIELDS = ["id", "name_key", "hull", "reactor_power", "crew_capacity", "weapon_slots", "grid", "rooms", "systems", "loadout"]
ROOM_FIELDS = ["id", "name_key", "x", "y", "w", "h", "links"]
# A-05/A-11 floor plan: a ship is ONE deck, a top-down grid of 32px ship cells, at most 20x10 so it
# fits a 640x360 screen at 1x. Rooms are x,y,w,h in cells. The A-05 `deck` field was removed.
SHIP_GRID_MAX_W = 20
SHIP_GRID_MAX_H = 10
# A-12 optional `exterior`: outline polygon + external modules, in cells (floats ok).
# Keep in sync with game/core/data_registry.gd and ShipExterior.EXT_KINDS (game/scenes/ship/ship_exterior.gd).
EXT_MARGIN = 6
EXT_DIRS = ["n", "s", "e", "w"]
EXT_RECT_KINDS = ["nacelle", "truss", "engine", "radiator", "pod", "armor", "patch", "crate", "livery"]
EXT_KINDS = EXT_RECT_KINDS + ["turret", "antenna"]
EXT_TONES = ["rust", "primer", "bare", "navy"]
EXT_STYLES = ["band", "hazard"]
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")


def _is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _is_int(v):
    return _is_num(v) and float(v).is_integer()


def _rects_touch(a, b):
    """True when two cell rects (x, y, w, h) share an edge of at least one cell."""
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    if ax + aw == bx or bx + bw == ax:
        return min(ay + ah, by + bh) - max(ay, by) >= 1
    if ay + ah == by or by + bh == ay:
        return min(ax + aw, bx + bw) - max(ax, bx) >= 1
    return False


def _rects_overlap(a, b):
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    return min(ax + aw, bx + bw) - max(ax, bx) >= 1 and min(ay + ah, by + bh) - max(ay, by) >= 1


def _check_ship_layout(doc, room_by_id, err):
    """A-05/A-11 floor plan: grid size, room rects, no overlap, links stay physical.
    A ship is one deck: every link must share a wall of at least one cell (a door fits)."""
    grid = doc.get("grid")
    gw = gh = None
    if "grid" in doc:
        if not isinstance(grid, dict):
            err("grid", "must be an object")
        else:
            for key, mx in (("w", SHIP_GRID_MAX_W), ("h", SHIP_GRID_MAX_H)):
                if key not in grid:
                    err(f"grid.{key}", f"missing field '{key}'")
                elif not _is_int(grid[key]) or not 1 <= grid[key] <= mx:
                    err(f"grid.{key}", f"must be an integer 1..{mx}")
                elif key == "w":
                    gw = int(grid[key])
                else:
                    gh = int(grid[key])
    rects = {}
    for rid, room in room_by_id.items():
        ok = True
        for key, lo in (("x", 0), ("y", 0), ("w", 1), ("h", 1)):
            if key in room and (not _is_int(room[key]) or room[key] < lo):
                err(f"rooms.{rid}.{key}", f"must be an integer >= {lo}")
                ok = False
            elif key not in room:
                ok = False
        if not ok:
            continue
        rect = (int(room["x"]), int(room["y"]), int(room["w"]), int(room["h"]))
        rects[rid] = rect
        if gw is not None and gh is not None and (rect[0] + rect[2] > gw or rect[1] + rect[3] > gh):
            err(f"rooms.{rid}", f"extends outside the {gw}x{gh} grid")
    order = [rid for rid in room_by_id if rid in rects]
    for j, rid in enumerate(order):
        for k in range(j):
            other = order[k]
            if _rects_overlap(rects[rid], rects[other]):
                err(f"rooms.{rid}", f"overlaps room '{other}'")
    for rid in order:
        links = room_by_id[rid].get("links")
        if not isinstance(links, list):
            continue
        for link in links:
            lid = str(link)
            if lid not in rects:
                continue
            back = room_by_id[lid].get("links")
            if rid > lid and isinstance(back, list) and rid in [str(x) for x in back]:
                continue  # the pair is reported once, from the smaller id
            if not _rects_touch(rects[rid], rects[lid]):
                err(f"rooms.{rid}.links", f"room '{lid}' shares no wall")
    if "exterior" in doc:
        _check_ship_exterior(doc["exterior"], rects, gw, gh, err)


def _point_in_poly(pt, poly):
    """Even-odd test; points exactly on an edge are not used (callers nudge inward)."""
    x, y = pt
    inside = False
    n = len(poly)
    for i in range(n):
        ax, ay = poly[i]
        bx, by = poly[(i + 1) % n]
        if (ay <= y < by) or (by <= y < ay):
            if x < ax + (y - ay) / (by - ay) * (bx - ax):
                inside = not inside
    return inside


def _check_ship_exterior(ext, rects, gw, gh, err):
    """A-12 exterior: the painted silhouette. Visual only; the sim never reads it."""
    if not isinstance(ext, dict):
        err("exterior", "must be an object"); return
    if "livery" in ext and not (isinstance(ext["livery"], str) and HEX_RE.match(ext["livery"])):
        err("exterior.livery", "must be a #rrggbb colour")
    def far(x, y):
        return gw is not None and gh is not None and (
            x < -EXT_MARGIN or y < -EXT_MARGIN or x > gw + EXT_MARGIN or y > gh + EXT_MARGIN)
    outline = ext.get("outline")
    poly = []
    if "outline" not in ext:
        err("exterior.outline", "missing field 'outline'")
    elif not isinstance(outline, list):
        err("exterior.outline", "must be an array")
    else:
        for i, pt in enumerate(outline):
            if not (isinstance(pt, list) and len(pt) == 2 and _is_num(pt[0]) and _is_num(pt[1])):
                err(f"exterior.outline[{i}]", "must be [x, y] numbers"); continue
            if far(pt[0], pt[1]):
                err(f"exterior.outline[{i}]", f"lies more than {EXT_MARGIN} cells outside the grid")
            poly.append((float(pt[0]), float(pt[1])))
        if len(outline) < 3:
            err("exterior.outline", "needs at least 3 points")
        elif len(poly) == len(outline):
            for rid, (x, y, w, h) in rects.items():
                e = 0.01
                probes = [(x + e, y + e), (x + w - e, y + e), (x + e, y + h - e), (x + w - e, y + h - e), (x + w / 2, y + h / 2)]
                if not all(_point_in_poly(q, poly) for q in probes):
                    err("exterior.outline", f"does not cover room '{rid}'")
    mods = ext.get("modules", [])
    if not isinstance(mods, list):
        err("exterior.modules", "must be an array"); return
    for i, m in enumerate(mods):
        key = f"exterior.modules[{i}]"
        if not isinstance(m, dict):
            err(key, "must be an object"); continue
        kind = m.get("kind")
        if not isinstance(kind, str) or kind not in EXT_KINDS:
            err(f"{key}.kind", f"unknown kind '{kind}'"); continue
        if kind == "turret":
            need = [("x", False), ("y", False), ("r", True), ("len", True)]
        elif kind == "antenna":
            need = [("x", False), ("y", False), ("x2", False), ("y2", False)]
        else:
            need = [("x", False), ("y", False), ("w", True), ("h", True)]
        ok = True
        for f, pos in need:
            v = m.get(f)
            if f not in m:
                err(f"{key}.{f}", f"missing field '{f}'"); ok = False
            elif not _is_num(v) or (pos and v <= 0):
                err(f"{key}.{f}", "must be a number > 0" if pos else "must be a number"); ok = False
        if kind in ("engine", "radiator", "turret") and m.get("dir") not in EXT_DIRS:
            err(f"{key}.dir", "must be one of n, s, e, w")
        if kind == "radiator" and not (_is_num(m.get("reach")) and m.get("reach") > 0):
            err(f"{key}.reach", "must be a number > 0")
        for f in ("barrels", "struts"):
            if f in m and not (_is_int(m[f]) and 1 <= m[f] <= 4):
                err(f"{key}.{f}", "must be an integer 1..4")
        if kind == "patch" and m.get("tone", "rust") not in EXT_TONES:
            err(f"{key}.tone", "must be one of " + ", ".join(EXT_TONES))
        if kind == "livery" and m.get("style", "band") not in EXT_STYLES:
            err(f"{key}.style", "must be one of " + ", ".join(EXT_STYLES))
        if ok and kind in EXT_RECT_KINDS and (far(m["x"], m["y"]) or far(m["x"] + m["w"], m["y"] + m["h"])):
            err(key, f"lies more than {EXT_MARGIN} cells outside the grid")


def _check_ship_rules(docs, errors):
    rules = docs.get("ship_rules")
    if not isinstance(rules, dict):
        return
    def err(key, reason):
        errors.append(f"ship_rules.json: {key}: {reason}")
    if "tick_hz" in rules and int(_num(rules.get("tick_hz"), -1)) != CONFIRMED_TICK_HZ:
        err("tick_hz", f"must be {CONFIRMED_TICK_HZ} (confirmed v1.2.15)")
    flags = rules.get("auto_pause")
    if isinstance(flags, dict):
        for k in CONFIRMED_AUTO_PAUSE_FLAGS:
            if k not in flags:
                err(f"auto_pause.{k}", f"missing field '{k}'")
            elif not isinstance(flags[k], bool):
                err(f"auto_pause.{k}", "must be a bool")
        if flags.get("default_on") is False:
            err("auto_pause.default_on", "must be true (confirmed v1.2.15)")
    outcomes = rules.get("outcomes")
    if isinstance(outcomes, dict):
        for k in CONFIRMED_OUTCOMES:
            if k not in outcomes:
                err(f"outcomes.{k}", f"missing field '{k}' (confirmed v1.2.15)")


def _check_ships(data_dir, overlay_dir, docs, items, errors):
    """M2-02 ship layout rules. Ship docs go to docs['ships'] = {file stem: doc}."""
    files = {}
    for d in [Path(data_dir) / SHIP_DIR] + ([Path(overlay_dir) / SHIP_DIR] if overlay_dir else []):
        if d.is_dir():
            for f in sorted(d.glob("*.json")):
                files[f.stem] = f
    if not files:
        errors.append(f"{SHIP_DIR}/: (dir): no ship files")
        return
    ships = {}
    systems_by_id = items.get("ship_systems", {})
    weapons_by_id = items.get("weapons", {})
    for name in sorted(files):
        stem = f"{SHIP_DIR}/{name}"
        def err(key, reason, stem=stem):
            errors.append(f"{stem}.json: {key}: {reason}")
        try:
            doc = json.loads(files[name].read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            err("(file)", f"invalid JSON at line {e.lineno}"); continue
        if not isinstance(doc, dict):
            err("(file)", "top level must be an object"); continue
        ships[name] = doc
        meta = doc.get("_meta")
        if not isinstance(meta, dict):
            err("_meta", "missing object")
        else:
            if str(meta.get("schema", "")) != "ship":
                err("_meta.schema", f"expected 'ship', got '{meta.get('schema', '')}'")
            ver = int(_num(meta.get("schema_version"), -1))
            if ver != SCHEMA_VERSION:
                err("_meta.schema_version", f"expected {SCHEMA_VERSION}, got {meta.get('schema_version', '')}")
        for field in SHIP_FIELDS:
            if field not in doc:
                err(field, f"missing field '{field}'")
        if "id" in doc and str(doc["id"]) != name:
            err("id", f"must match file name '{name}', got '{doc.get('id', '')}'")
        if "name_key" in doc and not KEY_RE.match(str(doc.get("name_key", ""))):
            err("name_key", f"'{doc['name_key']}' must be UPPER_SNAKE_CASE")
        if name == "sparrow":
            for field, want in CONFIRMED_SPARROW.items():
                if field in doc and int(_num(doc.get(field), -1)) != want:
                    err(field, f"must be {want} (confirmed v1.2.15)")
        rooms = doc.get("rooms")
        room_by_id = {}
        if not isinstance(rooms, list):
            if "rooms" in doc:
                err("rooms", "must be an array")
        else:
            for i, room in enumerate(rooms):
                if not isinstance(room, dict):
                    err(f"rooms[{i}]", "must be an object"); continue
                rid = str(room.get("id", ""))
                if not rid:
                    err(f"rooms[{i}].id", "missing field 'id'"); continue
                if not ID_RE.match(rid):
                    err(f"rooms.{rid}", f"'{rid}' must be lower_snake_case")
                if rid in room_by_id:
                    err(f"rooms.{rid}", "duplicate id")
                room_by_id[rid] = room
                for field in ROOM_FIELDS:
                    if field not in room:
                        err(f"rooms.{rid}.{field}", f"missing field '{field}'")
                if room.get("name_key") and not KEY_RE.match(str(room["name_key"])):
                    err(f"rooms.{rid}.name_key", f"'{room['name_key']}' must be UPPER_SNAKE_CASE")
                if "deck" in room:
                    err(f"rooms.{rid}.deck", "removed field: a ship is one deck (A-11)")
                if "system" in room and room["system"] not in systems_by_id:
                    err(f"rooms.{rid}.system", f"unknown ship_systems id '{room['system']}'")
            for rid, room in room_by_id.items():
                links = room.get("links")
                if "links" in room and not isinstance(links, list):
                    err(f"rooms.{rid}.links", "must be an array"); continue
                for link in links if isinstance(links, list) else []:
                    lid = str(link)
                    if lid not in room_by_id:
                        err(f"rooms.{rid}.links", f"unknown room id '{lid}'")
                    elif rid not in [str(x) for x in room_by_id[lid].get("links", []) if isinstance(room_by_id[lid].get("links"), list)]:
                        err(f"rooms.{rid}.links", f"room '{lid}' does not link back")
            if room_by_id:
                start = next(iter(room_by_id))
                seen = {start}
                queue = [start]
                while queue:
                    cur = queue.pop(0)
                    links = room_by_id[cur].get("links", [])
                    if not isinstance(links, list):
                        continue
                    for link in links:
                        lid = str(link)
                        if lid in room_by_id and lid not in seen:
                            seen.add(lid)
                            queue.append(lid)
                if len(seen) != len(room_by_id):
                    err("rooms", "graph is not connected")
            _check_ship_layout(doc, room_by_id, err)
        systems = doc.get("systems")
        used_rooms = set()
        if not isinstance(systems, list):
            if "systems" in doc:
                err("systems", "must be an array")
        else:
            for i, entry in enumerate(systems):
                if not isinstance(entry, dict):
                    err(f"systems[{i}]", "must be an object"); continue
                rid = str(entry.get("room", ""))
                sid = str(entry.get("system", ""))
                if "room" not in entry:
                    err(f"systems[{i}].room", "missing field 'room'")
                elif rid not in room_by_id:
                    err(f"systems[{i}].room", f"unknown room id '{rid}'")
                if "system" not in entry:
                    err(f"systems[{i}].system", "missing field 'system'")
                elif sid not in systems_by_id:
                    err(f"systems[{i}].system", f"unknown ship_systems id '{sid}'")
                if rid:
                    if rid in used_rooms:
                        err(f"systems[{i}].room", f"room '{rid}' already has a system")
                    used_rooms.add(rid)
                if "level" in entry and sid in systems_by_id:
                    lvl = int(_num(entry.get("level"), -1))
                    mx = int(_num(systems_by_id[sid].get("max_level"), 0))
                    if lvl < 1 or (mx and lvl > mx):
                        err(f"systems[{i}].level", f"must be 1..{mx}")
        loadout = doc.get("loadout")
        if not isinstance(loadout, list):
            if "loadout" in doc:
                err("loadout", "must be an array")
        else:
            slots = int(_num(doc.get("weapon_slots"), -1))
            if slots >= 0 and len(loadout) > slots:
                err("loadout", f"has {len(loadout)} weapons but weapon_slots is {slots}")
            for i, entry in enumerate(loadout):
                if not isinstance(entry, dict):
                    err(f"loadout[{i}]", "must be an object"); continue
                rid = str(entry.get("room", ""))
                wid = str(entry.get("weapon", ""))
                if "room" not in entry:
                    err(f"loadout[{i}].room", "missing field 'room'")
                elif rid not in room_by_id:
                    err(f"loadout[{i}].room", f"unknown room id '{rid}'")
                if "weapon" not in entry:
                    err(f"loadout[{i}].weapon", "missing field 'weapon'")
                elif wid not in weapons_by_id:
                    err(f"loadout[{i}].weapon", f"unknown weapons id '{wid}'")
                elif rid in room_by_id:
                    need = str(weapons_by_id[wid].get("system", ""))
                    have = str(room_by_id[rid].get("system", ""))
                    if need and have and need != have:
                        err(f"loadout[{i}].room", f"weapon '{wid}' requires system '{need}'")
    docs[SHIP_DIR] = ships


def extra_keys(docs):
    """Localization keys used outside item lists (stance names, map names)."""
    out = []
    st = docs.get("cqb_rules", {}).get("stances", {})
    for it in st.get("items", []) if isinstance(st, dict) else []:
        if isinstance(it, dict) and it.get("name_key"):
            out.append((f"cqb_rules.stances.{it.get('id')}.name_key", it["name_key"]))
    imp = docs.get("cqb_rules", {}).get("implants", {})
    for it in imp.get("items", []) if isinstance(imp, dict) else []:
        for f in ("name_key", "desc_key"):
            if isinstance(it, dict) and it.get(f):
                out.append((f"cqb_rules.implants.{it.get('id')}.{f}", it[f]))
    for name, m in sorted(docs.get(MAP_DIR, {}).items()):
        if m.get("name_key"):
            out.append((f"{MAP_DIR}/{name}.name_key", m["name_key"]))
    for name, sh in sorted(docs.get(SHIP_DIR, {}).items()):
        if sh.get("name_key"):
            out.append((f"{SHIP_DIR}/{name}.name_key", sh["name_key"]))
        for room in sh.get("rooms", []) if isinstance(sh.get("rooms"), list) else []:
            if isinstance(room, dict) and room.get("name_key"):
                rid = room.get("id", "")
                out.append((f"{SHIP_DIR}/{name}.rooms.{rid}.name_key", room["name_key"]))
    return out


def normalize(errors):
    """Comparable form: parser line numbers differ between Python and Godot, so drop them."""
    return sorted(re.sub(r"invalid JSON at line \d+", "invalid JSON", e) for e in errors)
