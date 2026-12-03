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

Launcher: `tools/dev_script.sh ship|cqb <script.txt|--dump> [screen flags]` (uses `xvfb-run` when present;
`GODOT=/path/to/godot`). Examples: `tools/scripts/ship_demo.txt`, `tools/scripts/cqb_demo.txt`.

```
GODOT=/workspace/tools/godot/godot tools/dev_script.sh ship --dump
GODOT=/workspace/tools/godot/godot tools/dev_script.sh cqb tools/scripts/cqb_demo.txt --cqb-preview
```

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
| `tap <x> <y>` | both with `handle_event` (ship) | press handed straight to the screen, skipping Control hit-testing |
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

## Known gap (found while building this)

On the ship screen the root `Control` keeps the default mouse filter (STOP), so a real mouse click is
consumed by the GUI before `_unhandled_input` runs; `click` therefore changes nothing there, while `tap`
(which calls `handle_event` directly, as the unit tests do) works. This looks like a pre-existing bug for
real mouse play; it is deliberately **not** fixed here because it would change normal runs.
