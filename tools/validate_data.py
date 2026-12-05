#!/usr/bin/env python3
"""Burnfold M0 data + localization validator (draft).

Runs without Godot so CI can gate PRs cheaply. Exit code 1 on any ERROR.
Usage: python3 tools/validate_data.py [--strict] [--data DIR] [--data-overlay DIR] [--strings PATH] [--fonts DIR]
  --strict   turns WARN into ERROR
  --data / --data-overlay  validate another data folder / data/ with a fixture folder on top
  --strings / --glossary / --budgets / --fonts  use other files (test fixtures)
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
PH_ANY = re.compile(r"\{[^{}]*\}|[{}]")
KEY_RE = re.compile(r"^[A-Z][A-Z0-9_]*$")
KEY_PREFIXES = ("UI_", "SYS_", "WPN_", "SPECIES_", "TRAIT_", "CONTRACT_", "FACTION_", "EVT_", "CQB_")
GLOSSARY_PATH = LOC / "glossary.csv"
BUDGETS = LOC / "display_budgets.json"  # M0-10 display-width budgets (pixels, measured per language font)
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

def check_loc(d):
    """M0-10: every localization rule is an ERROR (missing/duplicate keys, key format, empty cells,
    placeholders, glossary terms, interjections, data name/desc keys). Widths: check_widths()."""
    hdr, strings = read_csv(STRINGS)
    if hdr != ["keys"] + LANGS:
        err(f"strings.csv header {hdr} != {['keys'] + LANGS}")
    keys = set()
    for r in strings:
        k = r["keys"]
        if k in keys:
            err(f"strings.csv {k}: duplicate key")
        keys.add(k)
        if not KEY_RE.search(k):
            err(f"strings.csv {k}: key must be UPPER_SNAKE_CASE")
        elif not k.startswith(KEY_PREFIXES):
            err(f"strings.csv {k}: unknown prefix (use {', '.join(KEY_PREFIXES)})")
        base = set(PH.findall(r["en"]))
        for lg in LANGS:
            v = r.get(lg, "")
            if not v.strip():
                err(f"strings.csv {k} [{lg}]: missing translation")
                continue
            bad = [m for m in PH_ANY.findall(v) if not PH.fullmatch(m)]
            if bad:
                err(f"strings.csv {k} [{lg}]: malformed placeholder {' '.join(bad)} (use {{lower_snake}})")
            if lg != "en" and set(PH.findall(v)) != base:
                err(f"strings.csv {k} [{lg}]: placeholders {sorted(set(PH.findall(v)))} != en {sorted(base)}")
    ghdr, gloss = read_csv(GLOSSARY_PATH)
    GLOSSARY.extend(gloss)
    gtypes = {}
    for g in gloss:
        tid, typ = g["term_id"], g["type"]
        gtypes[tid] = typ
        if typ not in ("translate", "fixed"):
            err(f"glossary.csv {tid}: type '{typ}' must be translate or fixed")
        if not tid.startswith(("TERM_", "INTJ_")):
            err(f"glossary.csv {tid}: term_id must start with TERM_ or INTJ_")
        if tid.startswith("INTJ_") and typ != "fixed":
            err(f"glossary.csv {tid}: interjections are never translated (type must be fixed)")
        if typ == "fixed" and len({g[l] for l in LANGS}) != 1:
            err(f"glossary.csv {tid}: fixed term must be identical in all languages")
        for r in strings:
            if typ == "translate" and g["en"].lower() in r["en"].lower():
                for lg in LANGS[1:]:
                    if g[lg] and g[lg] not in r[lg]:
                        err(f"strings.csv {r['keys']} [{lg}]: glossary {tid}: lacks term '{g[lg]}' (en has '{g['en']}')")
            if typ == "fixed" and g["en"] in r["en"]:
                for lg in LANGS[1:]:
                    if g["en"] not in r[lg]:
                        err(f"strings.csv {r['keys']} [{lg}]: fixed term '{g['en']}' ({tid}) must appear unchanged")
    for sp in d.get("crew_species", {}).get("items", []):
        for i in sp.get("interjection_ids", []):
            if i not in gtypes:
                err(f"crew_species.json: {sp.get('id')}.interjection_ids: '{i}' not in glossary.csv")
            elif gtypes[i] != "fixed":
                err(f"crew_species.json: {sp.get('id')}.interjection_ids: '{i}' must be a fixed glossary term")
    for name in REQUIRED:
        for it in d.get(name, {}).get("items", []) if isinstance(d.get(name, {}).get("items"), list) else []:
            for f in ("name_key", "desc_key"):
                if isinstance(it, dict) and it.get(f) and it[f] not in keys:
                    err(f"strings.csv: data key '{it[f]}' ({name}.{it.get('id')}.{f}) is missing")
    for label, k in data_rules.extra_keys(d):
        if k not in keys:
            err(f"strings.csv: data key '{k}' ({label}) is missing")
    return strings


def load_fonts():
    """lang -> (cmap, hmtx, unitsPerEm) for each language's Fusion Pixel file, or None on error."""
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        err("glyph/width checks need fontTools: pip install -r tools/requirements.txt"); return None
    fonts = {}
    for lg in LANGS:
        path = FONTS / LANG_FONT[lg]
        if not path.exists():
            err(f"font for {lg} missing: {path.relative_to(ROOT) if path.is_relative_to(ROOT) else path}"); continue
        f = TTFont(path)
        fonts[lg] = (f.getBestCmap(), f["hmtx"].metrics, f["head"].unitsPerEm)
    return fonts


def text_px(text, font, size):
    cmap, hmtx, upm = font
    return sum(hmtx[cmap[ord(c)]][0] for c in text if ord(c) in cmap) * size / upm


def check_widths(strings, fonts):
    """M0-10: pixel width of every string (placeholders filled with worst-case samples) <= its budget."""
    cfg = json.loads(BUDGETS.read_text(encoding="utf-8"))
    rules = [(re.compile(r["match"]), r["units"]) for r in cfg["rules"]]
    unit_px, size, samples = cfg["unit_px"], cfg["font_size"], cfg["placeholder_samples"]
    for r in strings:
        k = r["keys"]
        units = next((u for rx, u in rules if rx.search(k)), None)
        if units is None:
            err(f"strings.csv {k}: no display budget rule matches (add one to display_budgets.json)"); continue
        for ph in PH.findall(r["en"]):
            if ph[1:-1] not in samples:
                err(f"strings.csv {k}: placeholder {ph} has no sample in display_budgets.json")
        for lg in LANGS:
            if lg not in fonts:
                continue
            filled = PH.sub(lambda m: samples.get(m.group(0)[1:-1], m.group(0)), r[lg])
            px = text_px(filled, fonts[lg], size)
            if px > units * unit_px:
                err(f"strings.csv {k} [{lg}]: width {px:.0f}px > budget {units * unit_px}px ({units} units)")


def check_glyphs(strings, gloss, fonts):
    """M0-11: every character of every string (strings.csv + glossary.csv) must exist in that language's font."""
    for src, rows, key in (("strings.csv", strings, "keys"), ("glossary.csv", gloss, "term_id")):
        for r in rows:
            for lg, (cmap, _, _) in fonts.items():
                miss = {c for c in r.get(lg, "") if c not in "\t\n\r" and ord(c) not in cmap}
                if miss:
                    codes = " ".join(f"U+{ord(c):04X}" for c in sorted(miss))
                    err(f"{src} {r[key]} [{lg}]: characters missing from {LANG_FONT[lg]}: {''.join(sorted(miss))} ({codes})")


PALETTE_FILE = "cqb_palettes.json"  # Art-QM-5 sector palettes (view-only art data; game/scenes/cqb/qm_palettes.gd)
PALETTE_COLORS = ["floor", "floor2", "seam", "wall", "hull", "face", "edge", "accent",
                  "ink", "crate", "crate2", "door", "screen", "locker", "pipe"]


def _rgb(v, n):
    return isinstance(v, list) and len(v) == n and all(isinstance(x, int) and not isinstance(x, bool) and 0 <= x <= 255 for x in v)


def check_palettes(data_dir):
    """Art-QM-5: data/cqb_palettes.json (skipped when the folder has none, e.g. fixtures)."""
    path = Path(data_dir) / PALETTE_FILE
    if not path.exists():
        return
    def e(key, reason):
        err(f"cqb_palettes.json: {key}: {reason}")
    try:
        doc = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as ex:
        e("(file)", f"invalid JSON at line {ex.lineno}"); return
    meta = doc.get("_meta") if isinstance(doc, dict) else None
    if not isinstance(meta, dict) or meta.get("schema") != "cqb_palettes" or meta.get("schema_version") != 1:
        e("_meta", "expected schema 'cqb_palettes', schema_version 1")
    items = doc.get("items") if isinstance(doc, dict) else None
    if not isinstance(items, list) or not items:
        e("items", "missing or empty"); return
    ids = []
    for i, it in enumerate(items):
        pid = it.get("id") if isinstance(it, dict) else None
        if not isinstance(pid, str) or not data_rules.ID_RE.match(pid):
            e(f"items[{i}].id", "missing or not snake_case"); continue
        if pid in ids:
            e(f"items[{i}].id", f"duplicate '{pid}'")
        ids.append(pid)
        cols = it.get("colors")
        if not isinstance(cols, dict):
            e(f"{pid}.colors", "missing object"); continue
        for k in PALETTE_COLORS:
            if not _rgb(cols.get(k), 3):
                e(f"{pid}.colors.{k}", "expected [r, g, b] 0-255")
        for k in cols:
            if k not in PALETTE_COLORS:
                e(f"{pid}.colors.{k}", "unknown colour key")
        if not _rgb(it.get("shade"), 3):
            e(f"{pid}.shade", "expected [r, g, b] 0-255")
        if not _rgb(it.get("memory"), 4):
            e(f"{pid}.memory", "expected [r, g, b, a] 0-255")
    if doc.get("default") not in ids:
        e("default", f"unknown palette '{doc.get('default')}'")
    sel = doc.get("select", {})
    if not isinstance(sel, dict):
        e("select", "expected object"); return
    for table in ("hull", "maps", "enemies"):
        t = sel.get(table, {})
        if not isinstance(t, dict):
            e(f"select.{table}", "expected object"); continue
        for k, v in t.items():
            if v not in ids:
                e(f"select.{table}.{k}", f"unknown palette '{v}'")


def _opt(name):
    if name in sys.argv:
        i = sys.argv.index(name)
        if i + 1 < len(sys.argv):
            return Path(sys.argv[i + 1]).resolve()
    return None

def main():
    global STRINGS, FONTS, GLOSSARY_PATH, BUDGETS
    strict = "--strict" in sys.argv
    STRINGS = _opt("--strings") or STRINGS
    FONTS = _opt("--fonts") or FONTS
    GLOSSARY_PATH = _opt("--glossary") or GLOSSARY_PATH
    BUDGETS = _opt("--budgets") or BUDGETS
    data_errors, d = data_rules.validate(_opt("--data") or DATA, _opt("--data-overlay"))
    errors.extend(data_errors)
    check_palettes(_opt("--data") or DATA)
    strings = check_loc(d)
    fonts = load_fonts()
    if fonts:
        check_glyphs(strings, GLOSSARY, fonts)
        check_widths(strings, fonts)
    for w in warns: print("WARN ", w)
    for e in errors: print("ERROR", e)
    n_err = len(errors) + (len(warns) if strict else 0)
    print(f"\n{len(d)} data files, {len(strings)} strings, {len(errors)} errors, {len(warns)} warnings")
    sys.exit(1 if n_err else 0)

if __name__ == "__main__":
    main()
