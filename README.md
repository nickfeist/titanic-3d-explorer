# RMS Titanic 3D Explorer

An interactive 1:1 scale 3D historical exploration experience of RMS *Titanic* built in **Godot 4.8 (GDScript, Forward+)** with a reproducible **Blender 5.3.1** asset pipeline.

See [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) for the full design and milestone roadmap, [docs/EXTERIOR_COMPARISON.md](docs/EXTERIOR_COMPARISON.md) for the Milestone 1 exterior source evaluation, and [docs/M1_PERF_BASELINE.md](docs/M1_PERF_BASELINE.md) for native Apple Silicon performance measurements.

For coding agents, start with [AGENTS.md](AGENTS.md), [docs/SHIP_GEOMETRY_REFERENCE.md](docs/SHIP_GEOMETRY_REFERENCE.md), and [docs/INTERIOR_AND_DATA_CONTRACT.md](docs/INTERIOR_AND_DATA_CONTRACT.md).

## What You Can Do

- Explore the ship bow to stern, its eight interiors, by day and on the night of April 14, 1912.
- Find 31 sourced stories. Each says how sure it is. 28 period photographs, many of the sister ship *Olympic* and labelled so, go with them.
- Try seven activities: ring orders on the engine telegraph, tap the Morse key, ring the lookout bell, open up the fourth funnel, close a watertight door, read the menus and play the piano.
- Meet passengers and crew going about an ordinary day and evening. They are unnamed and stand for no real person.
- Follow one of two guided walks, or choose **Guide Me** on the chart for any place or story.
- Watch a simulated sea, drifting clouds, funnel smoke and the true stars of that night. Reduced motion stills what you did not cause.
- Choose a picture quality and change the keys in Settings. Game controllers are supported, but no real one has been tried yet.
- Filter the Captain's Log and compare the three classes.

See the [Milestone 4 benchmark](docs/M4_BENCHMARK.md) for performance, [pictures before and after](docs/milestone-4/after/), and the [Milestone 3 benchmark](docs/M3_BENCHMARK.md) for what still needs a person to judge.

See [known issues](docs/KNOWN_ISSUES.md) for what is wrong, uncertain or unchecked.

See the [Milestone 2C measurements](docs/milestone-2c/handoffs/F15.md) for the newest rooms, and what in them is [documented, estimated or reconstructed](docs/milestone-2c/ESTIMATES.md).

See [the swimming bath](docs/SWIMMING_BATH.md) for the sources and estimates of the newest room.

See the [Milestone 1.5 benchmark](docs/M15_VISUAL_BENCHMARK.md) and open the [day/night gallery](docs/m15/index.html) locally to compare the Marconi lighting.

## Quick Start (macOS)

```sh
# Launch directly in Godot 4.8
godot --path .
```

The first start prepares the shaders and can take about a minute.

### Controls

These are the usual keys. All but Esc can be changed in Settings.

- **WASD / Arrows + Mouse**: Walk & look (`Shift` to brisk-walk)
- **E / Left-Click**: Inspect highlighted fact, operate prop, or open deckhouse door
- **V / Tab**: Toggle 360° Exterior Ship Orbit View (works from indoors too!)
- **N**: Toggle Late-Afternoon North Atlantic Day ↔ Starry Night of April 14, 1912
- **M**: Open the Chart, to travel or be guided
- **J**: Open Captain's Log
- **G**: Hide or show the path on the floor that guides you, or start the second route when it is offered
- **Page Up / Page Down**: Scroll a story
- **Activities**: each panel names its keys, and every activity also works with the mouse
- **Esc**: Close panel / step back from interaction / return from orbit / open the menu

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
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_swimming_bath.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_hero_props.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_lookout_bell.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_life_props.py
# People need the MPFB add-on: see tools/blender/people/README.md

# 2. Rebuild exterior detail and texture bakes (requires the aligned KantLex GLB)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_ship_detail.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_deck_view.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_fourth_funnel.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_sea_texture.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_finishes.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_deck_ao.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_room.py
# After any change to the exterior, in this order
godot --headless --import
godot --headless --script res://tools/windows/build_window_table.gd
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_ship_light.py
blender --background --factory-startup --python-exit-code 1 --python tools/ui/build_chart.py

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
godot --script res://tests/capture_m3.gd

# 6. Export standalone macOS .app (requires Godot 4.8.stable export templates installed)
#    With Xcode and its Metal toolchain, shaders are baked in (needs a window, so no --headless)
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer godot --export-release "macOS" build/RMS_Titanic_3D_Explorer.app
```

## Credits

Full credits and licences are in [assets/ATTRIBUTION.md](assets/ATTRIBUTION.md):

- Ship exterior: KantLex's 3D-Titanic-Model (MIT).
- Dark wood: Poly Haven (CC0).
- People: bodies from MPFB (CC0 output); clothes and movements are original.
- Photographs: Library of Congress, Public Record Office of Northern Ireland, National Library of Ireland, National Maritime Museum and other archives, each with its rights line.
- Interiors, props, drawings and sounds: made for this project. No recording is used.

## Notes on Assets

The wood maps are bundled locally, and the sky is computed. Only surfaces named `deck_planks` use the plank shader. Doors and other varnished fittings use continuous timber grain. Rebuild the contact map after moving fixtures on the forward Boat Deck. All seven interiors are open: the Bridge, Marconi Room, Grand Staircase, Café Parisien, second-class library and stateroom, third-class General Room and cabin, and Boiler Room 6.
