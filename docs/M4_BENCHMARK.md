# Milestone 4: speed of the release build

**Limit:** 16.7 ms at the 95th percentile, and no frame of 50 ms or more when something is first seen. All views, rooms and walks pass. **One of three title cross-fades does not** (18.1 ms).

Apple M6, 1920 × 1080, `HIGH`, Godot 4.8 release build, Metal, 25 December 2026. One run each after the last change.

## How to measure

```sh
python3 tests/export_benchmark.py --driver benchmark_m4.gd --cold
build/visual-review/Cold.app/Contents/MacOS/* -- --only=first    # then title, views, rooms, change, walk
```

`--cold` gives each build a new name and id, so its first run has no stored shaders and the visitor's own game data is not touched. Each cold build leaves a `Titanic Cold …` folder in Godot's `app_userdata`.

## First sight, with no stored shaders

| | Result |
| --- | --- |
| First start of the app, from launch to the title | 12 s. A picture of the ship shows from second 2, and stands still for 4.5 s. Without baked shaders: 52 to 55 s, and 36 s |
| Later starts, from launch to the title | 2.9 s |
| Worst frame seen, 12 places by day and night | 17.8 ms (Promenade) |
| Worst frame of the title | 28.9 ms |
| Title to ship, one frame | 16 to 53 ms; two of 15 runs were over 50, the last ten were not |
| Longest frame behind a door's black, first visit | Grand Staircase 1.9 s, Marconi Room 1.5 s, others about 0.9 s or less. Without baked shaders: 3.0, 5.7 and up to 2.2 s |

Builds hold baked shaders. That needs Xcode with its Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`), an export **without** `--headless`, and macOS 14 or later to play. Godot bakes only what saved scenes hold, so `assets/materials/shader_list.tscn` lists every shader made while the game runs.

## Size and memory

- App: 724 MB. About 200 MB of it is baked shaders; before them it was 496 MB. Removing the unused sky photograph saved 32 MB.
- Peak memory of the process: 3.3 to 3.8 GB. Video memory: 2.3 to 2.6 GB.
- `benchmark_contents.gd` passed: all data, 28 stories, 26 photographs, every room and its sound. The sea, clouds and smoke were seen working in pictures from the build.

## Very large screens

A 57-inch Samsung G9 (7680 × 2160) has eight times the pixels of the table below, and native full screen is far over the limit. No single effect is to blame: with the main effects and antialiasing off it still ran at 36 FPS. Settings, Picture has **Resolution**, **Screen shape** and **Upscaling** for this. All start as before: whole window, all its pixels, plain.

`ULTRA`, editor build, 27 December 2026. One full turn of two seconds on the Boat Deck by day.

| Picture | Drawn | Upscaling | FPS | GPU ms | Video memory |
| --- | --- | --- | ---: | ---: | ---: |
| 7680 × 2160 | 7680 × 2160 | none needed | 13 | 72.7 | 6.1 GB |
| 7680 × 2160 | 6400 × 1800 | MetalFX | 17 | 56.2 | 5.2 GB |
| 7680 × 2160 | 5120 × 1440 | MetalFX | 24 | 39.6 | 4.6 GB |
| 7680 × 2160 | 3840 × 1080 | MetalFX | 34 | 28.0 | 3.2 GB |
| 7680 × 2160 | 3840 × 1080 | plain | 38 | 25.1 | 3.5 GB |
| 21:9, 5120 × 2160 | 2560 × 1080 | MetalFX | 49 | 19.3 | 3.2 GB |
| 16:9, 3840 × 2160 | 3840 × 2160 | none needed | 26 | 37.3 | 4.2 GB |
| 16:9, 3840 × 2160 | 2560 × 1440 | MetalFX | 43 | 21.9 | 3.2 GB |
| 16:9, 3840 × 2160 | 1920 × 1080 | MetalFX | 60 | 15.5 | 2.9 GB |

- MetalFX is close to native, not equal: ropes have slightly rougher edges and thin seams can break into dots. Its temporal form cost 5 ms more, so it is not offered.
- Every change of size makes the renderer's buffers afresh. Quick steps through the list once passed 10 GB, so `graphics_quality.gd` spaces them out and empties large buffers first. The same steps now peak at 6.3 GB.

## Steady speed

A full turn or circle in each view, and brisk walks from the prow to the A-Deck screen and from the Bridge to the stern rail.

| View | FPS | p95 ms | Two worst frames, ms | GPU ms |
| --- | ---: | ---: | ---: | ---: |
| title | 103 | 9.99 | 15.0, 10.9 | 8.91 |
| title cross-fade 1 | 57 | 18.14 **over** | 19.1, 18.4 | 12.23 |
| title cross-fade 2 | 62 | 16.48 | 16.7, 16.7 | 9.46 |
| title cross-fade 3 | 71 | 14.48 | 15.3, 14.7 | 8.98 |
| bow prow day turn | 97 | 11.94 | 12.5, 12.3 | 9.61 |
| bow rail sea day turn | 97 | 11.90 | 14.8, 13.5 | 9.55 |
| well foremast day turn | 95 | 11.98 | 12.5, 12.3 | 9.83 |
| crows nest day turn | 102 | 10.21 | 11.1, 10.9 | 9.03 |
| boat deck day turn | 89 | 12.29 | 13.2, 13.0 | 10.49 |
| funnels day turn | 94 | 11.63 | 12.5, 12.1 | 9.92 |
| promenade day turn | 92 | 11.69 | 12.5, 11.9 | 10.06 |
| stern sun day turn | 92 | 11.90 | 12.2, 12.2 | 10.07 |
| orbit stbd bow day orbit | 89 | 11.60 | 12.1, 12.0 | 10.41 |
| orbit stbd stern day orbit | 87 | 11.86 | 12.8, 12.6 | 10.61 |
| orbit port bow day orbit | 89 | 11.71 | 12.9, 12.1 | 10.47 |
| orbit beam high day orbit | 80 | 12.94 | 14.1, 13.5 | 11.64 |
| bow prow night turn | 108 | 11.33 | 14.7, 11.7 | 8.74 |
| bow rail sea night turn | 108 | 11.20 | 11.4, 11.4 | 8.79 |
| well foremast night turn | 101 | 11.89 | 12.2, 12.1 | 9.47 |
| crows nest night turn | 119 | 8.57 | 17.5, 11.6 | 7.39 |
| boat deck night turn | 91 | 12.17 | 12.3, 12.3 | 10.62 |
| funnels night turn | 102 | 11.47 | 11.9, 11.7 | 9.34 |
| promenade night turn | 101 | 10.61 | 15.7, 14.1 | 9.42 |
| stern sun night turn | 103 | 11.05 | 15.7, 11.4 | 9.20 |
| orbit stbd bow night orbit | 109 | 9.53 | 13.4, 9.9 | 8.61 |
| orbit stbd stern night orbit | 108 | 9.49 | 17.0, 13.7 | 8.66 |
| orbit port bow night orbit | 109 | 9.57 | 15.0, 12.9 | 8.58 |
| orbit beam high night orbit | 105 | 9.77 | 10.0, 9.9 | 9.01 |
| room stairs gallery day turn | 93 | 12.87 | 20.3, 16.2 | 10.30 |
| room stairs gallery night turn | 98 | 11.81 | 18.9, 14.3 | 9.88 |
| room stairs floor day turn | 102 | 11.68 | 11.9, 11.9 | 9.41 |
| room stairs floor night turn | 106 | 10.94 | 16.3, 11.4 | 9.14 |
| room boiler furnace day turn | 118 | 9.18 | 16.6, 12.8 | 7.85 |
| room boiler furnace night turn | 118 | 9.07 | 16.8, 16.5 | 7.78 |
| room boiler stokehold day turn | 117 | 9.24 | 16.8, 16.8 | 7.66 |
| room boiler stokehold night turn | 118 | 9.04 | 17.0, 9.6 | 7.54 |
| room cafe day turn | 100 | 11.77 | 15.4, 13.9 | 9.52 |
| room cafe night turn | 109 | 10.27 | 10.7, 10.6 | 8.82 |
| room library day turn | 102 | 11.46 | 15.4, 14.1 | 9.37 |
| room library night turn | 106 | 10.89 | 13.3, 11.2 | 9.07 |
| room stateroom day turn | 120 | 8.61 | 9.6, 9.1 | 7.17 |
| room stateroom night turn | 120 | 8.56 | 8.7, 8.7 | 6.97 |
| room general room day turn | 95 | 11.98 | 14.5, 12.6 | 10.14 |
| room general room night turn | 100 | 11.47 | 16.1, 16.1 | 9.76 |
| room cabin day turn | 120 | 8.52 | 17.1, 9.1 | 7.14 |
| room cabin night turn | 119 | 8.54 | 17.4, 16.7 | 6.96 |
| room marconi day turn | 101 | 11.41 | 13.0, 12.0 | 9.45 |
| room marconi night turn | 103 | 11.26 | 12.0, 11.7 | 9.50 |
| change to night | 106 | 10.22 | 14.9, 10.8 | 8.79 |
| change to day | 100 | 11.04 | 11.4, 11.3 | 9.30 |
| walk prow s to brow s day | 91 | 11.71 | 13.0, 12.6 | 10.21 |
| walk bridge s to stern rail day | 96 | 11.79 | 14.6, 13.9 | 9.65 |
| walk prow s to brow s night | 96 | 11.27 | 12.1, 11.8 | 9.91 |
| walk bridge s to stern rail night | 102 | 11.73 | 14.6, 14.0 | 9.28 |
