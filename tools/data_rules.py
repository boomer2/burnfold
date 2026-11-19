"""Data rules (M0-05): a line-by-line mirror of game/core/data_registry.gd.

Both must report the SAME errors ("file.json: key: reason") for the real data and every fixture.
The shared golden list is tests/fixtures/expected_errors.json; tools/tests/test_data_rules.py and
tests/unit/test_data_registry.gd both compare against it, so a rule added on one side only fails CI.
"""
import json, re
from pathlib import Path

SCHEMA_VERSION = 1
ITEM_FILES = {
    "ship_systems": ["id", "name_key", "category", "max_level", "power_per_level", "mvp"],
    "weapons": ["id", "name_key", "type", "system", "power", "charge_sec", "damage", "pdc_interceptable", "mvp"],
    "crew_species": ["id", "name_key", "recruitable", "mvp", "spawn_weight", "speech", "interjection_ids"],
    "crew_traits": ["id", "name_key", "desc_key", "polarity", "effects", "species_allowed", "mvp"],
    "contracts": ["id", "name_key", "outcome_multipliers", "mvp"],
    "factions": ["id", "name_key", "kind", "mvp"],
}
RULE_FILES = {
    "notoriety": ["range", "stages", "increases", "decreases", "inspection"],
    "cqb_rules": ["time", "squad", "grid", "action_points", "downed", "recall_beacon", "breach", "decompression"],
}
SCHEMA_NAMES = {
    "ship_systems": "ship_system", "weapons": "weapon", "crew_species": "crew_species",
    "crew_traits": "crew_trait", "contracts": "contract_type", "factions": "faction",
    "notoriety": "notoriety_rules", "cqb_rules": "cqb_rules",
}
ENUMS = {
    "ship_systems": {"category": ["hull", "subsystem", "system"]},
    "weapons": {"type": ["emp_torpedo", "railgun", "torpedo"]},
    "crew_species": {"speech": ["common", "common_no_humor", "common_with_interjections", "interjection_only", "pictograph_only"]},
    "crew_traits": {"polarity": ["flavor", "mixed", "negative", "positive"]},
    "factions": {"kind": ["government", "guild", "syndicate"]},
}
KEY_FIELDS = ["name_key", "desc_key"]
MAX_ALIEN_SPAWN_PCT = 25
CONFIRMED_MULTIPLIERS = {
    "capture_only": {"capture": 1.5},
    "dead_or_alive": {"capture": 1.5, "kill": 1.0, "destroy": 0.6},
    "kill_only": {"kill": 1.2},
}
RECRUITABLE_SPECIES = ["human", "karmak", "silik", "turgan"]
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
            if not isinstance(sv, (int, float)) or isinstance(sv, bool) or int(sv) != SCHEMA_VERSION:
                err(stem, "_meta.schema_version", f"expected {SCHEMA_VERSION}, got {'None' if sv is None else _fmt(sv)}")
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
    return errors, docs


def normalize(errors):
    """Comparable form: parser line numbers differ between Python and Godot, so drop them."""
    return sorted(re.sub(r"invalid JSON at line \d+", "invalid JSON", e) for e in errors)
