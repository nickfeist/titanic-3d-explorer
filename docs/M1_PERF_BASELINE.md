# Milestone 1 — Native macOS Performance Baseline

Captured on Apple Silicon (`Apple M6`, `Apple M6 (Apple9)`), Godot `4.8.stable` Forward+ renderer at `1920 × 1080` internal resolution.

| Scenario | Avg FPS | Avg Frame Time | p95 Frame Time | Draw Calls | Static Mem |
| --- | ---: | ---: | ---: | ---: | ---: |
| Boat Deck Walkthrough (Day) | 119.9 | 8.34 ms | 8.65 ms | 733 | 96.4 MiB |
| Marconi Wireless Room (Interior) | 120.0 | 8.34 ms | 8.50 ms | 171 | 104.6 MiB |
| Exterior 360° Orbit (April 14 Night) | 119.9 | 8.34 ms | 8.52 ms | 535 | 105.0 MiB |

- **Cold Marconi Room Door-Load Latency**: `30.16 ms`
- **Target Budget (Section 7 — Apple M6 Baseline)**: `≥60 FPS` (`p95 ≤ 16.7 ms`, targeting `90–120 FPS` with SSAO, SSIL, SSR, 4K shadows, and full-detail PBR meshes)
