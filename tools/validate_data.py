#!/usr/bin/env python3
"""Burnfold M0 data + localization validator (draft).

Runs without Godot so CI can gate PRs cheaply. Exit code 1 on any ERROR.
Usage: python3 tools/validate_data.py [--strict] [--strings PATH] [--fonts DIR]
  --strict   turns WARN into ERROR
  --strings  check another strings.csv (test fixtures); --fonts: another font folder
Glyph check needs fontTools: pip install -r tools/requirements.txt
"""
import csv, json, re, sys, unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA, LOC = ROOT / "data", ROOT / "localization"
STRINGS, FONTS = LOC / "strings.csv", ROOT / "fonts"
# M0-11: each language is checked against its own Fusion Pixel 12px file (game/core/ui_fonts.gd).
LANG_FONT = {
    "en": "fusion-pixel-12px-proportional-latin.otf",
    "ko": "fusion-pixel-12px-proportional-ko.otf",
    "ja": "fusion-pixel-12px-proportional-ja.otf",
    "zh_Hans": "fusion-pixel-12px-proportional-zh_hans.otf",
}
LANGS = ["en", "ko", "ja", "zh_Hans"]
PH = re.compile(r"\{[a-z_]+\}")
# Display-width budgets (CJK full-width = 2) for the 640x360 UI at 12px; TBD in M0-10.
WIDTH_BUDGET = {"UI_MENU_": 24, "UI_": 48, "CONTRACT_": 32, "FACTION_": 28, "SPECIES_": 20, "SYS_": 24, "EVT_": 120, "CQB_": 60}
REQUIRED = {
    "ship_systems": ["id", "name_key", "category", "max_level", "power_per_level", "mvp"],
    "weapons": ["id", "name_key", "type", "system", "power", "charge_sec", "damage", "pdc_interceptable", "mvp"],
    "crew_species": ["id", "name_key", "recruitable", "mvp", "spawn_weight", "speech", "interjection_ids"],
    "crew_traits": ["id", "name_key", "desc_key", "polarity", "effects", "species_allowed", "mvp"],
    "contracts": ["id", "name_key", "outcome_multipliers", "mvp"],
    "factions": ["id", "name_key", "kind", "mvp"],
}
errors, warns = [], []
GLOSSARY = []
def err(m): errors.append(m)
def warn(m): warns.append(m)

def load_json():
    out = {}
    for p in sorted(DATA.glob("*.json")):
        try:
            out[p.stem] = json.loads(p.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            err(f"{p.name}: invalid JSON: {e}")
    return out

def check_items(d):
    ids = {}
    for name, req in REQUIRED.items():
        doc = d.get(name)
        if doc is None:
            err(f"missing data/{name}.json"); continue
        if "_meta" not in doc or "schema_version" not in doc["_meta"]:
            err(f"{name}: _meta.schema_version missing")
        seen = set()
        for i, it in enumerate(doc.get("items", [])):
            for k in req:
                if k not in it:
                    err(f"{name}[{i}]: missing field '{k}'")
            iid = it.get("id")
            if iid in seen:
                err(f"{name}: duplicate id '{iid}'")
            seen.add(iid)
        ids[name] = seen
    return ids

def check_refs(d, ids):
    for w in d.get("weapons", {}).get("items", []):
        if w.get("system") not in ids.get("ship_systems", set()):
            err(f"weapons.{w.get('id')}: unknown system '{w.get('system')}'")
    for c in d.get("contracts", {}).get("issuers", []):
        if c.get("faction") not in ids.get("factions", set()):
            err(f"contracts.issuers: unknown faction '{c.get('faction')}'")
    species = ids.get("crew_species", set())
    for t in d.get("crew_traits", {}).get("items", []):
        for s in t.get("species_allowed", []):
            if s != "*" and s not in species:
                err(f"crew_traits.{t['id']}: unknown species '{s}'")
    recruit = {s["id"] for s in d.get("crew_species", {}).get("items", []) if s.get("recruitable")}
    if recruit != {"human", "turgan", "silik", "karmak"}:
        err(f"crew_species: recruitable set {sorted(recruit)} != human/turgan/silik/karmak (GDD v0.9)")
    m = {c["id"]: c["outcome_multipliers"] for c in d.get("contracts", {}).get("items", [])}
    expect = {"capture_only": {"capture": 1.5}, "dead_or_alive": {"capture": 1.5, "kill": 1.0, "destroy": 0.6}, "kill_only": {"kill": 1.2}}
    for cid, mm in expect.items():
        for k, v in mm.items():
            if m.get(cid, {}).get(k) != v:
                err(f"contracts.{cid}.{k} must be {v} (confirmed GDD v0.5)")
    cqb = d.get("cqb_rules", {})
    if cqb.get("time", {}).get("ship_seconds_per_cqb_turn") != 2.0:
        err("cqb_rules: 1 CQB turn must equal 2.0 ship seconds (confirmed)")
    if cqb.get("downed", {}).get("turns_before_death") != 2 or cqb.get("recall_beacon", {}).get("cost_cr") != 250:
        err("cqb_rules: downed=2 turns and recall_beacon=250cr are confirmed values")

def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        rows = list(csv.reader(f))
    hdr = rows[0]
    for n, r in enumerate(rows[1:], start=2):
        if len(r) != len(hdr):
            err(f"{path.name}:{n}: {len(r)} columns, header has {len(hdr)}")
    return hdr, [dict(zip(hdr, r)) for r in rows[1:] if len(r) == len(hdr)]

def width(s):
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in s)

def check_loc(d):
    hdr, strings = read_csv(STRINGS)
    if hdr != ["keys"] + LANGS:
        err(f"strings.csv header {hdr} != {['keys'] + LANGS}")
    keys = set()
    for r in strings:
        k = r["keys"]
        if k in keys: err(f"strings.csv: duplicate key {k}")
        keys.add(k)
        base = set(PH.findall(r["en"]))
        for lg in LANGS:
            v = r.get(lg, "")
            if not v.strip():
                err(f"strings.csv {k}: missing {lg}")
            if set(PH.findall(v)) != base:
                err(f"strings.csv {k}: placeholders in {lg} {sorted(set(PH.findall(v)))} != en {sorted(base)}")
            budget = next((b for p, b in sorted(WIDTH_BUDGET.items(), key=lambda x: -len(x[0])) if k.startswith(p)), None)
            if budget and width(v) > budget:
                warn(f"strings.csv {k} [{lg}]: display width {width(v)} > budget {budget} (overflow risk)")
    ghdr, gloss = read_csv(LOC / "glossary.csv")
    GLOSSARY.extend(gloss)
    gids = set()
    for g in gloss:
        gids.add(g["term_id"])
        if g["type"] == "fixed" and len({g[l] for l in LANGS}) != 1:
            err(f"glossary {g['term_id']}: fixed term must be identical in all languages")
        if g["type"] == "translate":
            for r in strings:
                if g["en"].lower() in r["en"].lower():
                    for lg in LANGS[1:]:
                        if g[lg] and g[lg] not in r[lg]:
                            warn(f"glossary {g['term_id']}: '{r['keys']}' [{lg}] lacks term '{g[lg]}'")
    for s in d.get("crew_species", {}).get("items", []):
        for i in s.get("interjection_ids", []):
            if i not in gids:
                err(f"crew_species.{s['id']}: interjection '{i}' not in glossary.csv")
    used = set()
    for name in REQUIRED:
        for it in d.get(name, {}).get("items", []):
            for f in ("name_key", "desc_key"):
                if it.get(f): used.add(it[f])
    missing = sorted(used - keys)
    if missing:
        warn(f"{len(missing)} data name/desc keys not yet in strings.csv (M0 draft; error after M0-10): {', '.join(missing[:8])}...")
    return strings

def check_glyphs(strings, gloss):
    """Every character of every string (strings.csv + glossary.csv) must exist in that language's font."""
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        err("glyph check needs fontTools: pip install -r tools/requirements.txt"); return
    cmaps = {}
    for lg in LANGS:
        path = FONTS / LANG_FONT[lg]
        if not path.exists():
            err(f"font for {lg} missing: {path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}"); continue
        cmaps[lg] = set(TTFont(path).getBestCmap().keys())
    for src, rows, key in (("strings.csv", strings, "keys"), ("glossary.csv", gloss, "term_id")):
        for r in rows:
            for lg, cmap in cmaps.items():
                miss = {c for c in r.get(lg, "") if c not in "\t\n\r" and ord(c) not in cmap}
                if miss:
                    codes = " ".join(f"U+{ord(c):04X}" for c in sorted(miss))
                    err(f"{src} {r[key]} [{lg}]: characters missing from {LANG_FONT[lg]}: {''.join(sorted(miss))} ({codes})")

def _opt(name):
    if name in sys.argv:
        i = sys.argv.index(name)
        if i + 1 < len(sys.argv):
            return Path(sys.argv[i + 1]).resolve()
    return None

def main():
    global STRINGS, FONTS
    strict = "--strict" in sys.argv
    STRINGS = _opt("--strings") or STRINGS
    FONTS = _opt("--fonts") or FONTS
    d = load_json()
    ids = check_items(d)
    check_refs(d, ids)
    strings = check_loc(d)
    check_glyphs(strings, GLOSSARY)
    for w in warns: print("WARN ", w)
    for e in errors: print("ERROR", e)
    n_err = len(errors) + (len(warns) if strict else 0)
    print(f"\n{len(d)} data files, {len(strings)} strings, {len(errors)} errors, {len(warns)} warnings")
    sys.exit(1 if n_err else 0)

if __name__ == "__main__":
    main()
