# Milestone 1.5 · Visual benchmark

**Passed on Apple M6.** Open the [local gallery](m15/index.html) for 12 matched camera pairs. The slider on the entrance, room, window and exit compares the earlier visual upgrade with this pass. The earlier [M1 timings](M1_PERF_BASELINE.md) used different sampling conditions.

The deck now shows grain along the bench slats and door stiles. Both door faces share recessed panels, hardware and fitted plaques. On the Bridge, the dark pointer sends the order and the red pointer follows the reply. Horizontal controls and buttons follow the starboard dial, with ahead on the left. The davit camera clears the invisible walking boundary. The room shows softer shadows beneath the chair and desk, a visible sea through the glazed sash and warmer lamplight after dark. The window fill supplies diffuse light only to avoid a false bright reflection.

## Release measurements

Godot 4.8 stable, arm64 macOS release, Metal Forward+, Apple M6 (Apple9), 1920 × 1080 at 1× scale, 8× MSAA, 4096 directional shadows, SSAO, SSR and SSIL. A clean staged export uses the game scene with an automated test driver. Frame times come from successive frame completions. CPU and GPU columns are mean viewport rendering times in ms. Memory is Godot's rendering allocation in MiB.

| Scenario | Frames | FPS | p95 ms | CPU | GPU | Draw calls | MiB |
|---|---:|---:|---:|---:|---:|---:|---:|
| Day walk to Bridge | 530 | 114.8 | 9.40 | 0.17 | 8.33 | 789 | 1392 |
| Night brisk walk | 310 | 114.7 | 9.64 | 0.64 | 8.33 | 152 | 1520 |
| Room turn, day | 419 | 104.6 | 11.00 | 0.30 | 9.49 | 112 | 1520 |
| Room turn, night | 437 | 109.0 | 10.69 | 0.13 | 9.06 | 108 | 1520 |
| Full night orbit | 655 | 109.1 | 9.72 | 0.75 | 9.04 | 230 | 1520 |
| Fixed deck, day | 228 | 114.0 | 9.51 | 0.27 | 8.69 | 948 | 1392 |
| Fixed desk, day | 180 | 90.0 | 13.77 | 0.28 | 10.88 | 296 | 1520 |
| Fixed desk, night | 194 | 96.4 | 11.59 | 0.22 | 10.28 | 301 | 1520 |
| Fixed orbit, night | 210 | 104.6 | 10.68 | 0.58 | 9.48 | 230 | 1520 |

The 60 FPS and 16.7 ms p95 thresholds apply after warm-up. First door entry took **48.30 ms** in the final run, including one process frame with fades disabled. An earlier fresh-cache run took **1474 ms**, then **30 ms** on relaunch of the same binary. First-use shader preparation remains a potential hitch. These timings exclude the transition from the walking samples.

The release driver walks from Z −51.8 to −73 m, positions the player at interaction approaches, sends STOP, checks the delayed reply, uses both doors and verifies the pose after indoor orbit. The expanded headless suite passed 110 checks. The capture run verified three inspection cameras and recorded short daytime and nighttime walking sequences separately.

## Reproduction

Follow the [asset build order](../README.md#reproducible-asset-pipeline--verification). The capture command writes full-size PNGs and optional motion frames under `build/visual-review/m15/`. To keep a reference before changing assets, pass `-- --before`. The gallery stores 1280-pixel copies outside Godot's import tree.

```sh
godot --headless --import
godot --headless --script res://tests/run.gd
godot --script res://tests/capture_m15.gd -- --motion
# Use installed 4.8 templates or append the path to the official macos.zip.
python3 tests/export_benchmark.py
build/visual-review/Benchmark.app/Contents/MacOS/"Titanic Benchmark" --log-file "$PWD/build/visual-review/benchmark.log"
```

## Reusable dimensions and bakes

- `fittings.py` builds a 1.04 × 2.09 m door leaf with a 292 mm clear deadlight, 178 mm lever and 450 × 109 mm interactive plaque. Lantern shoes measure 179 × 286 mm. The telegraph drum is 450 mm across with a 1.14 m pivot height. The compass card is 366 mm across. These are model dimensions for reconstruction.
- Authored joinery uses a 2.30 × 1.16 m timber repeat. Deck boards retain 132 mm pitch, 4.2–6 m lengths, caulk and plugs. The 2K roughness channels are brass, enamel, glass and varnish in RGBA order. Brass and woven cloth repeat every 0.5 m, glazing every 0.59 m and house paint every 2.22 m.
- Rebuild `boat_deck_ao.png` after changing the aligned exterior, platform heights, forward gear, benches or instruments. Match the telegraph placement in the bake and ship scene. The 512 × 640 map covers X ±14.4 m and Z −77 to −41 m.
- Rebuild `marconi_bounce.png` after changing room geometry, furniture, glazing or light positions. Keep the two lamp samples and window sampler in sync with the scene. The 5.4 × 4.6 × 2.85 m shell uses six 160² projections with 48 hemisphere rays per texel. The shader combines contact visibility, window and tungsten bounce from RGB. Direct light and reflections remain dynamic. Changes to dimensions require matching projection edits in the bake and shader.
