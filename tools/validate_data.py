#!/usr/bin/env python3
"""Burnfold M0 data + localization validator (draft).

Runs without Godot so CI can gate PRs cheaply. Exit code 1 on any ERROR.
Usage: python3 tools/validate_data.py [--strict] [--data DIR] [--data-overlay DIR] [--strings PATH] [--fonts DIR]
  --strict   turns WARN into ERROR
  --data / --data-overlay  validate another data folder / data/ with a fixture folder on top
  --strings  check another strings.csv (test fixtures); --fonts: another font folder
Glyph check needs fontTools: pip install -r tools/requirements.txt
"""
import csv, json, re, sys, unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import data_rules  # noqa: E402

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
REQUIRED = data_rules.ITEM_FILES  # data rules live in tools/data_rules.py (mirror of DataRegistry)
errors, warns = [], []
GLOSSARY = []
def err(m): errors.append(m)
def warn(m): warns.append(m)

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
    data_errors, d = data_rules.validate(_opt("--data") or DATA, _opt("--data-overlay"))
    errors.extend(data_errors)
    strings = check_loc(d)
    check_glyphs(strings, GLOSSARY)
    for w in warns: print("WARN ", w)
    for e in errors: print("ERROR", e)
    n_err = len(errors) + (len(warns) if strict else 0)
    print(f"\n{len(d)} data files, {len(strings)} strings, {len(errors)} errors, {len(warns)} warnings")
    sys.exit(1 if n_err else 0)

if __name__ == "__main__":
    main()
