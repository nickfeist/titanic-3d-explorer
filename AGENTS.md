# AGENTS.md — RMS Titanic 3D Explorer

Concise guide for AI coding agents working in this repository (Codex, Claude Code, Cursor, Antigravity, etc.). Tool-specific notes are labeled explicitly.

## Project Overview

1:1 scale interactive 3D exploration of RMS *Titanic* built in **Godot 4.8 (GDScript, Forward+)** with a repeatable **Blender 5.3.1** Python asset pipeline on macOS (Apple Silicon).

- **Current milestone status & roadmap:** [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)
- **Known issues (delete a row when you fix it):** [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)
- **Ship coordinates, deck sheer, stairs & source-mesh quirks:** [docs/SHIP_GEOMETRY_REFERENCE.md](docs/SHIP_GEOMETRY_REFERENCE.md)
- **Adding interiors, hotspots, portals & JSON schemas:** [docs/INTERIOR_AND_DATA_CONTRACT.md](docs/INTERIOR_AND_DATA_CONTRACT.md)
- **Visual benchmark & bake dimensions:** [docs/M15_VISUAL_BENCHMARK.md](docs/M15_VISUAL_BENCHMARK.md)
- **Milestone 4 speed & how it was measured:** [docs/M4_BENCHMARK.md](docs/M4_BENCHMARK.md); notes of each part: `docs/milestone-4/handoffs/`
- **Swimming bath: sources, estimates & how it is built:** [docs/SWIMMING_BATH.md](docs/SWIMMING_BATH.md)
- **Interior benchmark & reconstruction notes:** [docs/M2B_ROOMS_BENCHMARK.md](docs/M2B_ROOMS_BENCHMARK.md)

## Canonical Coordinate Frame

- **Units:** `1 unit = 1 meter`
- **Origin `(0, 0, 0)`:** Midship, centerline, load waterline (`Y = 0`)
- **Godot ship axes:** `+X` = Starboard, `-X` = Port, `+Y` = Up, `-Z` = Forward (Bow), `+Z` = Aft (Stern)
- **Blender conversion** (`fittings.xyz()` / `build_ship_detail.py`): Godot `(x, y, z)` → Blender `(x, -z, y)`

## Architecture Map

| Path | Responsibility |
| --- | --- |
| `scenes/main.tscn` + `scripts/main.gd` | Root coordinator linking `ShipRoot`, `InteriorRoot`, `Player`, `OrbitRig`, `AtmosphereController`, `InteriorManager`, `CameraRig`, `InputRouter`, and UI overlays |
| `scenes/ship/ship_exterior.tscn` | `ExteriorVisualSlot` (swappable GLBs), `WalkableCollisionLayer`, `ZoneTrackers`, `InteriorDoorPortals`, `NightLightingRig`, and exterior hotspots/telegraph |
| `scenes/interiors/marconi_room.tscn` | The oldest enclosed interior (layer 2 isolation, local ocean horizon, exit door, hotspot) |
| `scripts/world/deck_collider_builder.gd` | Procedural sheer-matched colliders, perimeter/transverse rails, deckhouse blockers, Crow's Nest, Docking Bridge, and all 6 exterior stair runs |
| `scenes/interiors/grand_staircase.tscn`, `cafe_parisien.tscn` | Rooms built with the shared kit. Copy these, not Marconi, for new rooms |
| `scenes/interiors/second_class.tscn`, `third_class.tscn`, `boiler_room.tscn` | Milestone 2C rooms. Each holds one or two spaces from `scenes/interiors/spaces/`. Copy `third_class.tscn` for a room with two spaces |
| `scenes/interiors/swimming_bath.tscn` + `scripts/world/pool_water.gd` | First-class swimming bath, F-Deck, and its water. `hollow` on `ocean_surface.gd` keeps the sea out of it |
| `scripts/world/room_lighting.gd` | Per-room probes, ambient, baked map, glowing materials and sun, driven by `AtmosphereController` |
| `scripts/world/room_colliders.gd` | Builds a room's box and ramp colliders on physics layer 2 |
| `assets/materials/room_surface.gdshaderinc` | Shared interior shader: blends the baked daylight and lamplight |
| `scripts/world/deck_view.gd` | The real deck outside the staircase windows, using the ship's own materials (`tools/blender/build_deck_view.py` cuts it) |
| `scripts/world/interior_manager.gd` | Exterior ↔ interior door transfers, passages between the spaces of one room, exterior shortcuts (e.g., Foremast Ladder, A-Deck screen doors), fast-travel, and render/physics/sun layer switching |
| `scripts/world/atmosphere_controller.gd` | Day ↔ April 14, 1912 night blend (`blend_changed(t)`), sky/ocean/fog and `ReflectionProbe` lifecycle |
| `scripts/world/deck_lamps.gd` | Every lamp on deck (table `LAMPS`), its shadows, glare and the navigation lights |
| `scripts/world/ocean/`, `ocean_surface.gd`, `ship_wash.gd` | FFT sea in compute shaders, and the ship's own waves, foam and spray. Heights: `ShipWash.height_at()` |
| `scripts/world/sky/` | Computed day sky with moving clouds, and the stars of that night |
| `scripts/world/air/`, `ensign.gd`, `sea_birds.gd` | Funnel smoke, steam, breath, ensign, gulls: all listed in `exterior_effects.gd` |
| `scripts/world/finishes/{paint,windows}.gd`, `ship_light.gd` | Painted steel, rooms behind windows, and baked bounced light for everything outside |
| `scripts/world/room_air/room_air.gd` | Sun shafts, dust, embers and polish in rooms |
| `scripts/world/{ship_motion,sound_places,warm_up}.gd` | Slow pitch and roll, sound placed in space, shaders made behind the title's black |
| `scripts/world/look/ship_look.gd` | Colour grading by place and light (`assets/looks/`, made by `tools/look/build_looks.gd`) |
| `scripts/autoload/graphics_quality.gd` | `LOW`, `MEDIUM`, `HIGH` (default) and `ULTRA`, and the resolution, screen shape and upscaling. Change the window's 3D size only through it, or memory can double |
| `scripts/world/material_enhancer.gd` | Runtime material overrides (never mutates imported GLBs). Only `deck_planks` uses `assets/materials/deck.gdshader` |
| `scripts/world/zone_tracker.gd` | `Area3D` zone triggers updating `GameState` zone and `AudioManager` acoustic profile |
| `scripts/player/player_controller.gd` | First-person `CharacterBody3D` (`floor_max_angle = 48°`, `floor_snap_length = 0.28`), footsteps, and single-target Notice raycast |
| `scripts/player/camera_rig.gd` | Owns camera exclusivity (`FIRST_PERSON`, `ORBIT`, `INSPECT_FOCUS`). Always strictly 1 active `Camera3D` |
| `scripts/player/orbit_camera.gd` | 360° exterior ship orbit view (also accessible from indoors) |
| `scripts/interactions/door_portal.gd` | Deckhouse doors, interior exits, and exterior shortcuts (`is_exterior_shortcut = true`) |
| `scripts/interactions/fact_hotspot.gd` | Diegetic brass fact beacon with `ApproachMarker`, `FocusTarget`, and `CameraPose` child markers |
| `scripts/ui/input_router.gd` | Input ownership & panel stack (`Esc` closes top panel before pause menu). `key_bindings.gd` holds keys that the visitor changed |
| `scenes/boot.tscn` + `scripts/ui/boot.gd` | What the game starts with: a picture and a line while `main.tscn` loads. Let the engine change the scene, never `add_child()` |
| `scripts/ui/title_screen.gd`, `ship_menu.gd`, `save_list.gd` | Title over the live ship, the menu behind `Esc`, and the list of saved games in both. `main.gd` `_change_game()` starts or loads one |
| `scripts/ui/kit/`, `display/`, `folio/`, `chart/` | Shared interface parts ([UI kit](docs/milestone-4/UI_KIT.md)), HUD lines and place names, stories and album, the ship's chart |
| `scripts/ui/deck_map_overlay.gd` | Fast-Travel Deck Map (`M`) with interactive 269 m ship side-profile schematic |
| `scripts/autoload/fact_database.gd` | Loads & validates `data/{locations,routes}.json` and the per-set `data/{facts,sources}/` |
| `scripts/autoload/game_state.gd` | Versioned atomic saves (`user://titanic_explorer_save.json` for Continue, `…_slot_1` to `_5` for saved games), settings, night state, active route |
| `scripts/autoload/audio_manager.gd` | Buses, indoor low-pass filtering on `OceanWind`, room tone crossfades, surface footsteps |
| `scripts/interactions/core/` + `mini_interactions/` | Base class and panel for the seven activities |
| `scripts/world/people/` + `scenes/{people,life}/` | `Person`, the figures, and one life scene per place |
| `scenes/stories/`, `scenes/props/life/` | Story markers and activities per content set; loose everyday props |
| `scripts/ui/{guide,guide_path,guide_cue,class_comparison,photo_library}.gd` | Guide Me (`data/walkways.json`), its path on the floor and the words when that is out of view, class ledger (`classes.json`), photographs (`photographs.json`) |
| `tests/m3/*.gd`, `tests/benchmark_m3.gd` | Sets, views and checks of Milestones 3 and 4 (`m4_*.gd`), and Milestone 3 release timing |
| `tests/benchmark_m4.gd`, `time_views.gd`, `time_hitches.gd` | Release timing, and quick timing of views and of single slow frames in the editor build |
| `tools/blender/*.py` | Repeatable Blender 5.3.1 asset builders and texture bakers (`fittings.py` holds shared close-range parts, `interior_kit.py` and `interior_light.py` build and light rooms, `interior_parts.py`, `parts_library.py` and `parts_boiler_room.py` hold furniture and machinery) |
| `tests/run.gd` | Automated headless verification suite (alignment, data, save recovery, colliders, stairs, portals, UI, day/night, whole journeys) |
| `tests/m2c/*.gd` | Checks, walking routes and camera views for each 2C space, used by the suite, the captures and the benchmark |
| `tests/benchmark_*.gd` + `tests/export_benchmark.py` | Packaged release benchmarks (`benchmark_m2c.gd`) and a check of the packaged contents (`benchmark_contents.gd`) |
| `tests/capture_*.gd` | Rendered viewport screenshot capture scripts (`capture_m1_review.gd`, `capture_m15.gd`, `capture_m2a.gd`, `capture_m2b.gd`, `capture_m2c.gd`) |

## Layer Isolation Contract

- **Exterior (ship, sky, ocean, exterior props/portals):** render layer `1`, physics layer `1` (`cull_mask = 1`, `light_cull_mask = 1`).
- **Enclosed interiors:** render layer `2`, physics layer `2`, with a `LocalOceanHorizon` mesh synchronized to the exterior sky/sea and positioned relative to `window_horizon_height`.
- Always check `is_indoors` / `set_active_render_layer()` in `InteriorManager` and `AtmosphereController` when changing cameras or lighting.

## Essential Commands

```sh
# Headless import & automated verification suite (run after asset or code changes)
godot --headless --import
godot --headless --script res://tests/run.gd
sh tests/run_parallel.sh          # the same checks, with each part in its own process
godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=bow   # one file in tests/m3/

# Blender rebuild order (run only the scripts whose inputs changed)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/align_exterior_model.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_interiors.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_grand_staircase.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_cafe_parisien.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_interior_textures.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_second_class_library.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_second_class_stateroom.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_third_class_general_room.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_third_class_cabin.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_boiler_room.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_swimming_bath.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_hero_props.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_ship_detail.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_deck_view.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_deck_ao.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_room.py

# After a new exterior, boat_deck_details or ship_detail, also run these in this order, then import
godot --headless --import
godot --headless --script res://tools/windows/build_window_table.gd
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_ship_light.py
blender --background --factory-startup --python-exit-code 1 --python tools/ui/build_chart.py

# Pictures of the interface: build_ui_art.py, and build_album.gd after changing a photograph (see each file's head)

# After adding a shader, or a new kind of material made in code: bakes it into builds (docs/M4_BENCHMARK.md)
godot --script res://tools/shaders/build_shader_list.gd

# Audio SFX regeneration
python3 tools/audio/generate_sfx.py

# Rendered visual review captures (requires macOS GUI / Metal WindowServer access)
godot --script res://tests/capture_m2a.gd
godot --script res://tests/capture_m2b.gd -- --only=cafe_parisien   # or deck, grand_staircase, panels
godot --script res://tests/capture_m2c.gd -- --only=third_class_cabin   # or any space ID, deck, panels
godot --script res://tests/capture_m15.gd -- --motion
godot --script res://tests/capture_m3.gd -- --only=life_bow --time=night --moving   # options may be left out
python3 tests/export_benchmark.py --driver benchmark_m4.gd --cold   # see docs/M4_BENCHMARK.md

# People (needs MPFB, see tools/blender/people/README.md), then light in rooms
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py -- woman
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_close.py   # after any rebuilt figure
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_light_grids.py
```

## Critical Invariants & Gotchas

1. **`fittings.py` pivot rule:** When rotating/positioning batched objects, mutate `obj.matrix_world = rot @ obj.matrix_world` followed by `bpy.context.view_layer.update()`. Do **not** call `obj.data.transform(rot)` on batched meshes—it shifts local vertices around the wrong pivot and sends doors/lanterns offshore.
2. **Material boundaries:** Never mutate imported `.glb` materials directly; apply upgrades in `MaterialEnhancer`. Only surfaces named `deck_planks` receive `deck.gdshader` (caulked teak planks + contact AO).
3. **Bake sync triggers:**
   - Rebuild `assets/textures/boat_deck_ao.png` (`bake_deck_ao.py`) after changing forward Boat Deck geometry, platforms, benches, or telegraph placement (covers `X ±14.4 m`, `Z −77..-41 m`).
   - Rebuild `assets/textures/marconi_bounce.png` (`bake_room.py`) after changing Marconi Room geometry, glazing, furniture, or light positions (`5.4 × 4.6 × 2.85 m` shell; projections must stay in sync with `assets/materials/marconi_shell.gdshader`).
   - Rerun a room's own builder (`build_grand_staircase.py`, `build_cafe_parisien.py`, or `build_<space_id>.py` for a 2C space) after changing its geometry, furniture or lamps. It writes the GLB and its `*_light.png` together. For the staircase, `carving.py` sculpts the ornament (kept in `build/carving`), `stair_rails.py` builds the balustrades and `cherub.npz` is the statue (`cherub.py` remakes it from its source). After a change to its plan, also run `staircase_colliders.py`. `-- --quick` makes a noisy preview; never commit one.
   - Rerun `build_deck_view.py` after rebuilding the exterior, `boat_deck_details` or `ship_detail`, or the staircase windows will show the old deck.
4. **Expected errors in `tests/run.gd`:** The save-corruption recovery tests intentionally emit `ERROR: Parse JSON failed` and `WARNING: GameState: Primary save unreadable, falling back to backup`. Judge pass/fail by the final summary line and exit code (`0`), not those expected lines.
5. **Rendered captures require GUI access:** `tests/capture_*.gd` fail if run headless or in a restricted environment without macOS WindowServer/Metal XPC (`com.apple.hiservices-xpcservice`).
6. **Check [docs/SHIP_GEOMETRY_REFERENCE.md](docs/SHIP_GEOMETRY_REFERENCE.md) before probing GLBs:** Avoid writing ad-hoc Blender inspection scripts unless measuring a part not already documented there or in `assets/models/exterior/exterior_alignment_report.json`.
7. **Keep visual inspection focused:** When reviewing captures, open only the views affected by your changes plus 1–2 regression frames instead of loading every screenshot into context at once.

### People, stories and guidance

- Captures turn reduced motion on. Add `--moving` to see walkers and workers.
- With `--fixed-fps`, wait with `suite._until()`, not frames. A set that measures sound needs `REAL_TIME`.
- Keep solid people off the walks in `data/walkways.json`. Move them; never weaken `check_people()`.
- After rebuilding a room, rerun `build_light_grids.py`, or people and props are lit wrongly.
- `ship_light.gd`, `windows.gd` and `deck_lamps.gd` change only what the renderer draws: `get_active_material()` still gives the imported material. Use `worn_for()`.
- Rebake `bake_ship_light.py` after changing `LAMPS`, the sun or the paint colours.
- `ship_motion.gd` and the title are off in anything started with `--script`.
- `cloth_wind.gdshader` repeats the boat positions in `build_ship_detail.py` and the aerial in `mast_fittings.py`. Change both.
- `tests/m3/deck_edges.gd` walks every open deck and fails if a visitor can fall off. Run it after changing `deck_collider_builder.gd`.

## Large Work

Plan any milestone or many-part feature with [`plan-milestone`](.agents/skills/plan-milestone/SKILL.md), which sizes the parts and chooses a model level for each. Carry it out with [`run-milestone`](.agents/skills/run-milestone/SKILL.md).

## Antigravity-Specific Notes

- **Skills discovery:** Antigravity automatically discovers progressive-disclosure runbooks in `.agents/skills/*/SKILL.md` ([`blender-pipeline`](.agents/skills/blender-pipeline/SKILL.md) and [`verify-and-capture`](.agents/skills/verify-and-capture/SKILL.md)). Other agents can ignore `.agents/` or read those Markdown files directly if useful.
- **Sandbox & rendered Godot captures:** In Antigravity's standard terminal sandbox, `godot --script res://tests/capture_*.gd` hangs/fails on macOS XPC (`ClientCallsAuxiliary`). Run `godot --headless ...` sandboxed, and run non-headless `capture_*.gd` commands with `BypassSandbox: true`.
