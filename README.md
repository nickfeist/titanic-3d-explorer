# RMS Titanic 3D Explorer

An interactive 1:1 scale 3D historical exploration experience of RMS *Titanic* built in **Godot 4.8 (GDScript, Forward+)** with a reproducible **Blender 5.3.1** asset pipeline.

See [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) for the full design and milestone roadmap, [docs/EXTERIOR_COMPARISON.md](docs/EXTERIOR_COMPARISON.md) for the Milestone 1 exterior source evaluation, and [docs/M1_PERF_BASELINE.md](docs/M1_PERF_BASELINE.md) for native Apple Silicon performance measurements.

For coding agents, start with [AGENTS.md](AGENTS.md), [docs/SHIP_GEOMETRY_REFERENCE.md](docs/SHIP_GEOMETRY_REFERENCE.md), and [docs/INTERIOR_AND_DATA_CONTRACT.md](docs/INTERIOR_AND_DATA_CONTRACT.md).

See the [Milestone 2C measurements](docs/milestone-2c/handoffs/F15.md) for the newest rooms, and what in them is [documented, estimated or reconstructed](docs/milestone-2c/ESTIMATES.md).

See the [Milestone 1.5 benchmark](docs/M15_VISUAL_BENCHMARK.md) and open the [day/night gallery](docs/m15/index.html) locally to compare the Marconi lighting.

## Quick Start (macOS)

```sh
# Launch directly in Godot 4.8
godot --path .
```

### Controls
- **WASD / Arrows + Mouse**: Walk & look (`Shift` to brisk-walk)
- **E / Left-Click**: Inspect highlighted fact, operate prop, or open deckhouse door
- **V / Tab**: Toggle 360° Exterior Ship Orbit View (works from indoors too!)
- **N**: Toggle Late-Afternoon North Atlantic Day ↔ Starry Night of April 14, 1912
- **M**: Open Fast-Travel Deck Map
- **J**: Open Captain's Log
- **Esc**: Close panel / step back from interaction / return from orbit / Pause & Comfort Settings

## Reproducible Asset Pipeline & Verification

```sh
# 1. Align & export uncompressed exterior GLB (default: KantLex MIT source; also supports --source titanic4d)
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
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_hero_props.py

# 2. Rebuild exterior detail and texture bakes (requires the aligned KantLex GLB)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_ship_detail.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_deck_view.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_sea_texture.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_finishes.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_deck_ao.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_room.py

# 3. Synthesize deterministic WAV audio assets
python3 tools/audio/generate_sfx.py

# 4. Import assets & run automated headless verification suite
godot --headless --import
godot --headless --script res://tests/run.gd
# or run its parts side by side
sh tests/run_parallel.sh

# 5. Capture the opening screen, deck, doors, bridge, room, full exterior and orbit views
godot --script res://tests/capture_m1_review.gd
godot --script res://tests/capture_m15.gd -- --motion
godot --script res://tests/capture_m2a.gd
godot --script res://tests/capture_m2b.gd
godot --script res://tests/capture_m2c.gd

# 6. Export standalone macOS .app (requires Godot 4.8.stable export templates installed)
godot --headless --export-release "macOS" build/RMS_Titanic_3D_Explorer.app
```

The sky and wood maps are bundled locally and credited in [assets/ATTRIBUTION.md](assets/ATTRIBUTION.md). Only surfaces named `deck_planks` use the plank shader. Doors and other varnished fittings use continuous timber grain. Rebuild the contact map after moving fixtures on the forward Boat Deck. All seven interiors are open: the Bridge, Marconi Room, Grand Staircase, Café Parisien, second-class library and stateroom, third-class General Room and cabin, and Boiler Room 6.
