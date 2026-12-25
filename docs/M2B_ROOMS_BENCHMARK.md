# Milestone 2B · Grand Staircase and Café Parisien

**Passed on Apple M6.** Both rooms hold more than 105 FPS at the shipping settings. The target is 60 FPS with 95th-percentile frame time at or below 16.7 ms.

## Release measurements

Godot 4.8 stable, arm64 macOS release, Metal Forward+, Apple M6, 1920 × 1080 at 1× scale, 8× MSAA. Each row is a full turn on the spot over three seconds. CPU and GPU columns are mean rendering times in ms.

| Room and view | Light | FPS | p95 ms | CPU | GPU | Draw calls |
|---|---|---:|---:|---:|---:|---:|
| Staircase, Boat Deck gallery | Day | 108.9 | 11.03 | 0.16 | 8.71 | 254 |
| Staircase, clock landing | Day | 108.0 | 10.34 | 0.26 | 9.13 | 265 |
| Staircase, A-Deck foyer | Day | 114.0 | 9.98 | 0.26 | 8.38 | 244 |
| Staircase, Boat Deck gallery | Night | 108.4 | 11.06 | 0.17 | 8.78 | 240 |
| Staircase, clock landing | Night | 107.3 | 10.75 | 0.22 | 9.17 | 247 |
| Staircase, A-Deck foyer | Night | 114.2 | 9.47 | 0.26 | 8.40 | 236 |
| Café, entrance | Day | 117.7 | 9.30 | 0.67 | 7.48 | 91 |
| Café, middle | Day | 117.4 | 8.99 | 0.67 | 8.20 | 91 |
| Café, entrance | Night | 117.7 | 9.12 | 0.65 | 7.45 | 80 |
| Café, middle | Night | 118.0 | 8.91 | 0.67 | 8.17 | 87 |

The staircase rows were measured again after its windows gained the real deck. The café rows, and the next two paragraphs, are from the earlier build.

A second launch of the same build ranged from 112.7 to 119.3 FPS, with p95 no higher than 10.28 ms.

**Door entry.** Entering either room took 805 to 847 ms including both fades. The longest single frame was 19.6 ms. An earlier staircase build stalled for one frame of **2,194 ms** on its first entry. Later launches did not. First-use shader preparation is the likely cause but was not isolated, so a player may see one pause on the first visit after installing.

These runs used the engine from an earlier Benchmark.app with a new game pack, because the 4.8 export templates were not installed.

## Checks

`tests/run.gd` passes 248 checks, 63 of them for these rooms. They cover both door pairs in both directions, map travel between rooms, both staircase flights up and down, the real deck outside the staircase windows, the ropes to B-Deck, the café aisle (2.41 m at its narrowest), marker sightlines, map click areas, and day/night values including a change made during orbit.

## Reproduction

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_grand_staircase.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_cafe_parisien.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_deck_view.py
godot --headless --import
sh tests/run_parallel.sh
godot --script res://tests/capture_m2b.gd
# Needs the 4.8 export templates, or the path to the official macos.zip.
python3 tests/export_benchmark.py --driver benchmark_m2b.gd
build/visual-review/Benchmark.app/Contents/MacOS/"Titanic Benchmark"
```

**Rebuilt staircase, December 2026.** The rows above are from the room before it was rebuilt from photographs. It now has 1.13 million triangles. In the editor build (`time_views.gd --only=grand_staircase`, six views) it takes 12.2 to 14.9 ms a frame, against 10.9 to 13.6 ms for the old room on the same day. The release build has not been timed again.

## What is reconstructed

- The café's size (4.7 × 24.8 m) and table count are estimates. No measured plan was found.
- The staircase follows photographs of *Olympic*. Its direction and step counts come from later published accounts.
- The bronze cherub is a downloaded model (see [ATTRIBUTION](../assets/ATTRIBUTION.md)), fitted to a 1914 photograph of *Olympic*'s. It is a likeness, not a survey of the real casting.
- Whether *Titanic*'s clock was fitted by sailing day is disputed. The dossier says so.
- The café door on A-Deck is a shortcut. Guests used the restaurant on B-Deck.
