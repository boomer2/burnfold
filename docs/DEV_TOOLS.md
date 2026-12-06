# Dev tools: screen-state dump and input scripts (SR-10)

Dev-only helpers for agents and humans to **check a screen without reading images**, and to **take
screenshots of any situation, not only the fixed `--demo-battle` ones**. Nothing here runs unless a flag is
given; normal play, tests and the sim are untouched (`summary_hash` unchanged). The idea (state as text,
scripted input, same inputs → same result) is borrowed from the kega engine; no kega code is used.

## Flags (ship and CQB screens)

| Flag | What it does |
| --- | --- |
| `--dump-state` / `--dump-state=brief` | Print the screen state once the screen is ready, then quit (with `--screenshot` it quits after the shot). `brief` leaves out the full sim `state`. Works with `--headless` (no display needed). |
| `--script=path.txt` | Run a command script (below), then quit. Exit code 1 if any command failed. `shot` needs a display, so use `xvfb-run`. Combine with the screen's own set-up flags (`--seed=`, `--locale=`, `--cqb-preview`, `--demo-battle`, …). |
| `--screenshot-scale=N` | Default scale for `shot` commands (as for `--screenshot`). |

With a dev flag the ship screen is paused (`live=false`) and no screen auto-transitions to the result
screen, so scripts are deterministic.

Station + bounty board (rules B1-B14 `docs/rules/BOUNTY_BOARD.md`, draft S1-S5 `docs/rules/STATION.md`): `--station` / `--bounty-board` on the boot screen jump to the station hub / the board. The station scene (`res://game/scenes/station/station_screen.tscn`) takes `--seed= --locale= --screenshot= --station-accept=I`. The board scene
(`res://game/scenes/bounty/bounty_screen.tscn`) takes `--seed=N --locale=ko --screenshot=/abs/path.png --screenshot-scale=2`, `--bounty-accept=I`
(accept offer I first) and `--bounty-detail=I` (open offer I's detail view). Example:
`godot --path . res://game/scenes/bounty/bounty_screen.tscn -- --seed=6 --locale=en --bounty-detail=0 --screenshot=/tmp/detail.png`.

Launcher: `tools/dev_script.sh ship|cqb <script.txt|--dump> [screen flags]` (uses `xvfb-run` when present;
`GODOT=/path/to/godot`). Examples: `tools/scripts/ship_demo.txt`, `tools/scripts/cqb_demo.txt`.

```
GODOT=/workspace/tools/godot/godot tools/dev_script.sh ship --dump
GODOT=/workspace/tools/godot/godot tools/dev_script.sh cqb tools/scripts/cqb_demo.txt --cqb-preview
```

`--cqb-preview --cqb-turret-demo` or `--cqb-preview --cqb-turret-wreck` (CQB, dev only): a sentry turret (T1) and a thug in the airlock, the turn ended so the turret acts, then a frozen tracer from it and the cursor on it (shot tooltip with its bust). `--cqb-turret-wreck` destroys it and freezes a death puff on the wreck (visual only, does not block movement or sight).

## Dump output

A few `[dump] …` text lines (summary, HUD strings, log), then one line `DEV_STATE {json}` (sorted keys,
compact) for tools to parse. Common keys: `screen`, `locale`, `viewport`, `summary`, `hud` (HUD strings),
`log`, `labels` (visible Label/Button texts), `state` (the full `ShipCombat.state_dict()` /
`CqbBattle.state_dict()`; omitted in `brief`).

- Ship: `tick`, `seed`, `paused`, `outcome`, `selected_room`, `aim_room`, `focus_enemy`, `selected_crew`, `last_apply`.
- CQB: `turn`, `seed`, `selected_unit`, `cursor` ([x, y]), `mode`, `paused`, `over`, `result`, `menu`, `units`, `log_kinds`.

Custom-drawn HUD parts (ship HUD frames, CQB overlay widgets) are not Labels; their numbers are in `state`,
and the main strings are in `hud`.

## Script commands

One per line, `#` starts a comment, coordinates are viewport pixels (640×360).

| Command | Screen | Effect |
| --- | --- | --- |
| `wait <frames>` | both | wait that many frames |
| `click <x> <y> [right]` | both | mouse move + press + release through the real GUI pipeline |
| `tap <x> <y>` | screens with `handle_event` (ship) | press handed straight to the screen, skipping Control hit-testing |
| `key <action\|KeyName>` | both | an InputMap action (`ship_fire`, `cqb_confirm`, …) or a key name (`Space`, `Enter`) |
| `dump [brief]` | both | print state |
| `shot <path.png> [scale]` | both | screenshot of the viewport (creates the folder) |
| `echo <text>` / `quit [code]` | both | print / stop early |
| `select_room <id> [enemy]` | ship | move the room cursor (no sim change) |
| `select_crew <id>` | ship | pick a crew member in the roster |
| `focus player\|enemy` | ship | which board has the cursor |
| `tick <n>` | ship | step the sim `n` ticks and stay paused (dev only; replaces real time) |
| `demo [ticks]` | ship, cqb | the screen's own demo set-up (`--demo-battle` / `--cqb-demo`) |
| `select_unit <id>` | cqb | select a unit |
| `cursor <x> <y>` / `click_cell <x> <y>` | cqb | move the cell cursor / act as a click on that cell |

## Note: `click` vs `tap`

`click` goes through the real GUI pipeline (Control hit-testing, then `_unhandled_input`), exactly like a
mouse; `tap` hands the press straight to the screen's `handle_event()`. Both work on the ship screen
now. (Until the fix after SR-10 the ship screen root `Control` kept the default mouse filter STOP and
swallowed real mouse clicks, so only `tap` worked there.) Use `click` to test what a player's mouse does.
