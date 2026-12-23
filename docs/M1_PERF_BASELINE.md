# Milestone 1 — Native macOS Performance Baseline

Captured on Apple Silicon (`Apple M6`, `Apple M6 (Apple9)`), Godot `4.8.stable` Forward+ renderer at `1920 × 1080` internal resolution.

| Scenario | Avg FPS | Avg Frame Time | p95 Frame Time | Draw Calls | Static Mem |
| --- | ---: | ---: | ---: | ---: | ---: |
| Boat Deck Walkthrough (Day) | 119.9 | 8.34 ms | 8.65 ms | 733 | 96.4 MiB |
| Marconi Wireless Room (Interior) | 120.0 | 8.34 ms | 8.50 ms | 171 | 104.6 MiB |
| Exterior 360° Orbit (April 14 Night) | 119.9 | 8.34 ms | 8.52 ms | 535 | 105.0 MiB |

- **Cold Marconi Room Door-Load Latency**: `30.16 ms`
- **Target Budget (Section 7 — Apple M6 Baseline)**: `≥60 FPS` (`p95 ≤ 16.7 ms`, targeting `90–120 FPS` with SSAO, SSIL, SSR, 4K shadows, and full-detail PBR meshes)

## Visual upgrade

Native Godot 4.8 Forward+ on the same Apple M6 at 1920 × 1080, using 8× MSAA, HDR sky lighting, screen-space reflections, local reflection probes and 4096-pixel directional shadows. Each result covers a fixed camera with 45 warm-up frames and 120 sampled frames. Traversal, shader compilation and day/night transitions are outside these samples. The updated orbit uses the new default bow-quarter view.

| View | Average FPS | Mean frame | 95th percentile | Draw calls |
| --- | ---: | ---: | ---: | ---: |
| Boat Deck by day | 120.1 | 8.33 ms | 9.42 ms | 1102 |
| Marconi Wireless Room | 120.0 | 8.34 ms | 9.40 ms | 270 |
| Day orbit | 105.7 | 9.46 ms | 9.55 ms | 548 |
| Night orbit | 118.1 | 8.47 ms | 8.57 ms | 283 |

The first transfer to the Marconi room took 23.74 ms in this run, including one process frame. Run `godot --script res://tests/capture_m1_review.gd` from the project root to regenerate the local report and screenshots in `build/visual-review/`.

## First-person movement

At roughly 120 FPS, the camera used to hold its position between 60 Hz physics updates. It now interpolates the distance travelled during the last physics tick, including head bob. Mouse look still updates directly from input.

Run `godot --script res://tests/capture_motion.gd` with a graphical display. The test walks about 18 m along the Boat Deck with head bob enabled, checks that the camera settles after stopping, then times a full turn. A repeated position means the camera made less than 0.01 mm of forward progress between rendered frames during the walk.

| Walk | Repeated frames before | Repeated frames after | FPS after | p95 frame time after |
| --- | ---: | ---: | ---: | ---: |
| Day | 246 / 498 | 0 / 503 | 119.8 | 8.50 ms |
| Night, brisk | 141 / 289 | 0 / 295 | 120.0 | 8.54 ms |

The same route at 60 FPS had zero repeated positions in 399 walking frames. These measurements cover steady movement on the open deck. Loading and door transitions are timed separately.
