---
name: verify-and-capture
description: Running Titanic 3D Explorer headless verification tests and macOS rendered visual review captures.
---

# Verification & Visual Capture Runbook

## 1. Headless Verification (No GPU Required)

```sh
godot --headless --import
sh tests/run_parallel.sh
# One part only: core, systems, walk, travel, rooms, m2c, m3 or journeys
# One Milestone 3 file (tests/m3/<name>.gd):
godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=life_bow
# Fails unless all 28 stories, 7 activities and 2 routes exist
sh tests/run_parallel.sh --milestone-complete
godot --headless --script res://tests/run.gd -- --part=rooms
# The journeys part takes 4 minutes in real time, or half a minute with a fixed step
godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=journeys
```

`run_parallel.sh` runs the parts of `tests/run.gd` side by side (`JOBS`, 6 by default), each `tests/m3/` file as its own part, and fails if any fails or stops early. Leave out `--fixed-fps 60` for a file with `const REAL_TIME := true`.

- **Antigravity-specific:** Safe to run inside the standard sandbox (`BypassSandbox: false`).
- **Expected test noise:** Save-corruption recovery tests intentionally print:
  - `ERROR: Parse JSON failed`
  - `WARNING: GameState: Primary save unreadable, falling back to backup`
- Pass criteria: final line shows `0 failed` and exit code is `0`.

## 2. Rendered Visual Review Captures (macOS Metal / WindowServer Required)

| Script | Output Dir | Coverage |
| --- | --- | --- |
| `tests/capture_m1_review.gd` | `build/visual-review/` | Opening screen, deck, doors, bridge, room, orbit |
| `tests/capture_m15.gd` (`-- --motion`) | `build/visual-review/m15/` | Matched M1.5 Boat Deck, Bridge, dial, compass, Marconi Room, night orbit |
| `tests/capture_m2a.gd` | `build/visual-review/m2a/` | Bow, Forecastle stairs, Well Decks, Crow's Nest, A-Deck, Poop/Docking Bridge, 4-angle orbit, Deck Map |
| `tests/capture_m2b.gd` (`-- --only=<group>`) | `build/visual-review/m2b/` | Entrances, every staircase landing, dome, café from both ends, deck map, both dossiers |
| `tests/capture_m2c.gd` (`-- --only=<space_id>`, `deck` or `panels`, `--out=res://…`) | `build/visual-review/m2c/` | Every view of the five 2C spaces by day and night, their deck doors, the map and dossiers |
| `tests/capture_m3.gd` (`-- --only=<file in tests/m3/>`, `--time=day\|night`, `--moving`, `--out=res://…`) | `build/visual-review/m3/` | Every Milestone 3 view by day and night, and activity panels. Without `--moving`, people stand still |
| `tests/capture_cast.gd` | see the script | Every figure |

```sh
godot --script res://tests/capture_m2a.gd
godot --script res://tests/capture_m15.gd
```

- **Why GUI access is needed:** Non-headless Godot captures fail/hang in restricted sandboxes without macOS WindowServer/Metal XPC (`com.apple.hiservices-xpcservice` / `ClientCallsAuxiliary`).
- **Antigravity-specific:** Run non-headless `tests/capture_*.gd` commands with `BypassSandbox: true`.

## 3. Packaged Benchmarks

```sh
python3 tests/export_benchmark.py --driver benchmark_m2c.gd          # needs the 4.8 export templates
python3 tests/export_benchmark.py --driver benchmark_m2c.gd --pack-only   # without them, see the script's opening note
```

`benchmark_m3.gd` times every Milestone 3 view ([docs/M3_BENCHMARK.md](../../../docs/M3_BENCHMARK.md)). `benchmark_m2c.gd` measures frame times and entry times, and `benchmark_contents.gd` checks that every room, fact, picture and room tone is in the build. Run them with nothing else busy.

## 4. Token-Efficient Screenshot Review

- Open **only the views directly affected** by your edit plus 1–2 regression frames (e.g., day/night pair for the modified deck or room).
- Do not read all 20–30 generated images into context in a single session unless performing a full milestone sign-off.
