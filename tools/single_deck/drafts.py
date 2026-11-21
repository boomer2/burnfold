#!/usr/bin/env python3
"""Single-deck ship layout DRAFTS for Stefan to pick from (design only; no game code).

Every option is a one-deck floor plan in 32px ship cells, authored with the prow to the
EAST (player ship on the left faces right). The enemy is mirrored on x when it is put in
the right-hand panel, so it faces west. Room ids, systems and max_hp are copied from
data/ships/*.json, so every system keeps its home.

Usage:
  python3 tools/single_deck/drafts.py check            validate every option
  python3 tools/single_deck/drafts.py write DIR        write DIR/<ship>_<opt>.json (+ _mirrored)
"""
from __future__ import annotations

import copy
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import data_rules  # noqa: E402

# id: (x, y, w, h)
SPARROW_OLD_LINKS = [
    ("bridge", "life"), ("bridge", "rail_a"), ("bridge", "rail_b"), ("brig", "life"), ("brig", "rail_b"),
    ("drive", "fold"), ("drive", "pod"), ("drive", "reactor"), ("life", "reactor"), ("pdc", "rail_a"),
    ("pdc", "reactor"), ("radiators", "reactor"),
]
SMUGGLER_OLD_LINKS = [
    ("bridge", "life"), ("bridge", "pdc"), ("drive", "fold"), ("drive", "reactor"), ("life", "reactor"),
    ("pdc", "rail"), ("pdc", "reactor"), ("radiators", "reactor"),
]

ZONES = {  # zone -> (rooms by system)
    "command": ["bridge"],
    "weapons": ["railgun_mount", "pdc"],
    "engineering": ["reactor", "main_drive", "radiators", "fold_drive"],
    "crew": ["life_support", "brig", "escape_pod"],
}

OPTIONS = {
    "sparrow": {
        "A": {
            "name": "Spine dagger", "name_ko": "척추형 단검",
            "idea": "Drive-reactor-life-bridge along one spine; weapons in flank galleries; shoulders step down to a bridge nose.",
            "rooms": {
                "pod": (0, 0, 3, 2), "pdc": (3, 0, 4, 2), "rail_a": (7, 0, 5, 2),
                "drive": (0, 2, 3, 3), "reactor": (3, 2, 4, 3), "life": (7, 2, 3, 3), "bridge": (10, 2, 4, 3),
                "fold": (0, 5, 3, 2), "radiators": (3, 5, 4, 2), "brig": (7, 5, 2, 2), "rail_b": (9, 5, 3, 2),
            },
            "links": SPARROW_OLD_LINKS, "engines": 2,
        },
        "B": {
            "name": "Hub ring", "name_ko": "허브 링",
            "idea": "Reactor core in the middle; every other room ringed around it with a loop of doors; blunt armoured arrowhead.",
            "rooms": {
                "pod": (0, 0, 3, 2), "radiators": (3, 0, 3, 2), "pdc": (6, 0, 3, 2), "rail_a": (9, 0, 4, 2),
                "drive": (0, 2, 3, 4), "reactor": (3, 2, 6, 4), "bridge": (9, 2, 4, 4),
                "fold": (0, 6, 3, 2), "life": (3, 6, 3, 2), "brig": (6, 6, 3, 2), "rail_b": (9, 6, 4, 2),
            },
            "links": [
                ("pod", "radiators"), ("radiators", "pdc"), ("pdc", "rail_a"), ("rail_a", "bridge"), ("bridge", "rail_b"),
                ("rail_b", "brig"), ("brig", "life"), ("life", "fold"), ("fold", "drive"), ("drive", "pod"),
                ("drive", "reactor"), ("reactor", "radiators"), ("reactor", "pdc"), ("reactor", "life"), ("reactor", "bridge"),
            ],
            "engines": 2,
        },
        "C": {
            "name": "Compact brick", "name_ko": "압축 벽돌형",
            "idea": "Dense 11x7 armoured block: three bands (weapons | spine | utility), shortest walks, biggest cells.",
            "rooms": {
                "pod": (0, 0, 3, 2), "pdc": (3, 0, 3, 2), "rail_a": (6, 0, 5, 2),
                "drive": (0, 2, 3, 3), "reactor": (3, 2, 3, 3), "life": (6, 2, 2, 3), "bridge": (8, 2, 3, 3),
                "fold": (0, 5, 3, 2), "radiators": (3, 5, 3, 2), "brig": (6, 5, 2, 2), "rail_b": (8, 5, 3, 2),
            },
            "links": SPARROW_OLD_LINKS, "engines": 2,
        },
    },
    "smuggler_runner": {
        "A": {
            "name": "Hauler spine", "name_ko": "화물선 척추형",
            "idea": "Blunt box hull; spine drive-reactor-life-bridge; pdc and the single rail forward; cargo pods hang off the flanks.",
            "rooms": {
                "radiators": (1, 0, 4, 2), "pdc": (5, 0, 4, 2), "rail": (9, 0, 2, 2),
                "drive": (0, 2, 3, 2), "reactor": (3, 2, 3, 2), "life": (6, 2, 2, 2), "bridge": (8, 2, 3, 2),
                "fold": (0, 4, 3, 2),
            },
            "links": SMUGGLER_OLD_LINKS, "engines": 1, "pods": True,
        },
        "B": {
            "name": "Hub block", "name_ko": "허브 블록",
            "idea": "Reactor in the middle, everything one or two doors away; squat 9x6 hull with side cargo pods.",
            "rooms": {
                "radiators": (2, 0, 2, 2), "pdc": (4, 0, 3, 2), "rail": (7, 0, 2, 2),
                "drive": (0, 2, 2, 2), "reactor": (2, 2, 3, 2), "bridge": (5, 2, 4, 2),
                "fold": (0, 4, 2, 2), "life": (2, 4, 4, 2),
            },
            "links": [
                ("radiators", "reactor"), ("pdc", "reactor"), ("pdc", "rail"), ("pdc", "bridge"), ("drive", "reactor"),
                ("drive", "fold"), ("reactor", "life"), ("life", "bridge"), ("reactor", "bridge"),
            ],
            "engines": 1, "pods": True,
        },
        "C": {
            "name": "Twin-row freighter", "name_ko": "2열 화물선",
            "idea": "Two rows of four 3x3 rooms: engineering row aft-to-fore along the bottom, weapons and utility on top; long and blunt.",
            "rooms": {
                "fold": (0, 0, 3, 3), "radiators": (3, 0, 3, 3), "pdc": (6, 0, 3, 3), "rail": (9, 0, 3, 3),
                "drive": (0, 3, 3, 3), "reactor": (3, 3, 3, 3), "life": (6, 3, 3, 3), "bridge": (9, 3, 3, 3),
            },
            "links": [
                ("drive", "fold"), ("drive", "reactor"), ("radiators", "reactor"), ("life", "reactor"), ("bridge", "life"),
                ("pdc", "rail"), ("pdc", "life"), ("bridge", "rail"),
            ],
            "engines": 1, "pods": True,
        },
    },
}


def load_ship(ship: str) -> dict:
    return json.loads((ROOT / "data" / "ships" / f"{ship}.json").read_text(encoding="utf-8"))


def bounds(rooms: dict) -> tuple[int, int]:
    return max(x + w for x, y, w, h in rooms.values()), max(y + h for x, y, w, h in rooms.values())


def build(ship: str, opt: str, mirrored: bool = False) -> dict:
    """Ship JSON for one option (single deck, deck 0), optionally mirrored on x."""
    doc = copy.deepcopy(load_ship(ship))
    spec = OPTIONS[ship][opt]
    gw, gh = bounds(spec["rooms"])
    by_id = {r["id"]: r for r in doc["rooms"]}
    assert set(by_id) == set(spec["rooms"]), (ship, opt, set(by_id) ^ set(spec["rooms"]))
    links: dict[str, list[str]] = {rid: [] for rid in by_id}
    for a, b in spec["links"]:
        links[a].append(b)
        links[b].append(a)
    rooms = []
    for r in doc["rooms"]:
        x, y, w, h = spec["rooms"][r["id"]]
        if mirrored:
            x = gw - x - w
        nr = dict(r)
        nr.update({"deck": 0, "x": x, "y": y, "w": w, "h": h, "links": sorted(links[r["id"]])})
        rooms.append(nr)
    doc["rooms"] = rooms
    doc["grid"] = {"w": gw, "h": gh}
    return doc


def touches(a, b) -> bool:
    return data_rules._rects_touch(a, b)


def check() -> list[str]:
    problems: list[str] = []
    for ship, opts in OPTIONS.items():
        for opt, spec in opts.items():
            tag = f"{ship}/{opt}"
            doc = build(ship, opt)
            room_by_id = {r["id"]: r for r in doc["rooms"]}
            errs: list[str] = []
            data_rules._check_ship_layout(doc, room_by_id, lambda k, m: errs.append(f"{k}: {m}"))
            problems += [f"{tag}: {e}" for e in errs]
            # connected
            seen, todo = set(), [next(iter(room_by_id))]
            while todo:
                n = todo.pop()
                if n in seen:
                    continue
                seen.add(n)
                todo += [str(l) for l in room_by_id[n]["links"]]
            if seen != set(room_by_id):
                problems.append(f"{tag}: graph not connected")
            # no room cells outside the grid, rooms must not overlap (covered by rules)
    return problems


def old_graph(ship: str) -> set[frozenset]:
    return {frozenset(p) for p in (SPARROW_OLD_LINKS if ship == "sparrow" else SMUGGLER_OLD_LINKS)}


def link_diff(ship: str, opt: str) -> tuple[list, list]:
    new = {frozenset(p) for p in OPTIONS[ship][opt]["links"]}
    old = old_graph(ship)
    return sorted(sorted(p) for p in new - old), sorted(sorted(p) for p in old - new)


def hops(ship: str, opt: str, src: str, dst: str) -> int:
    adj: dict[str, set[str]] = {}
    for a, b in OPTIONS[ship][opt]["links"]:
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    dist, q = {src: 0}, [src]
    for n in q:
        for m in adj.get(n, ()):
            if m not in dist:
                dist[m] = dist[n] + 1
                q.append(m)
    return dist.get(dst, -1)


def cell_px(cols: int, rows: int, pad: int = 2, avail=(312, 220)) -> int:
    c = min(avail[0] // (cols + 2 * pad), avail[1] // (rows + 2 * pad))
    return max(16, min(32, c))


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    if cmd == "check":
        p = check()
        for line in p:
            print("PROBLEM", line)
        for ship, opts in OPTIONS.items():
            for opt, spec in opts.items():
                gw, gh = bounds(spec["rooms"])
                add, rem = link_diff(ship, opt)
                cells = sum(w * h for x, y, w, h in spec["rooms"].values())
                print(f"{ship}/{opt} {spec['name']}: grid {gw}x{gh} cell {cell_px(gw, gh)}px rooms {cells} cells, links +{len(add)} -{len(rem)}")
        sys.exit(1 if p else 0)
    if cmd == "write":
        out = Path(sys.argv[2])
        out.mkdir(parents=True, exist_ok=True)
        for ship, opts in OPTIONS.items():
            for opt in opts:
                for mir in (False, True):
                    name = f"{ship}_{opt}{'_mirrored' if mir else ''}.json"
                    (out / name).write_text(json.dumps(build(ship, opt, mir), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print("wrote", out)
