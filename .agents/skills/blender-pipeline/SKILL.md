---
name: blender-pipeline
description: Rebuilding Titanic 3D Explorer Blender assets, hero props, ship details, and contact/bounce texture bakes.
---

# Blender Asset Pipeline Runbook

Use this workflow when editing files under `tools/blender/` or regenerating `.glb` models and baked PNG maps.

> **Reference first:** Check `docs/SHIP_GEOMETRY_REFERENCE.md` and `assets/models/exterior/exterior_alignment_report.json` before writing ad-hoc Blender inspection scripts.

## Rebuild Order

Run only the steps whose inputs changed (always with `--background --factory-startup --python-exit-code 1`):

```sh
# 1. Source exterior alignment (produces titanic_exterior.glb + exterior_alignment_report.json)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/align_exterior_model.py

# 2. Interiors & hero props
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

blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_lookout_bell.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_life_props.py   # -- --prints redraws the printed matter
# People: needs the MPFB add-on in its own BLENDER_USER_RESOURCES (tools/blender/people/README.md)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py -- woman fireman
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_light_grids.py   # after any room rebuild

# 3. Exterior trim, stairs, decks, well-deck bulwarks, Crow's Nest
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_ship_detail.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_deck_view.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_fourth_funnel.py   # cuts Funnel4 from the exterior

# 4. Texture maps & bakes
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_sea_texture.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_finishes.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_deck_ao.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/bake_room.py
```

Follow any rebuild with:
```sh
godot --headless --import
godot --headless --script res://tests/run.gd
```

## Critical Conventions

- **Coordinate conversion:** Godot `(x, y, z)` → Blender `(x, -z, y)` (`fittings.xyz()`).
- **World-space pivots (`fittings.py`):** Always transform batched objects via `obj.matrix_world = rot @ obj.matrix_world` + `bpy.context.view_layer.update()`. Never call `obj.data.transform(rot)` on batched meshes.
- **Deck plank material name:** Only materials literally named `deck_planks` receive `assets/materials/deck.gdshader` in Godot.
- **AO & bounce bake sync:**
  - `bake_deck_ao.py` → `assets/textures/boat_deck_ao.png` (`X ±14.4 m`, `Z −77..-41 m`). Rebuild whenever forward Boat Deck geometry or telegraph placement moves.
  - `bake_room.py` → `assets/textures/marconi_bounce.png` (`5.4 × 4.6 × 2.85 m` shell). Keep lamp coordinates and plane order synced with `assets/materials/marconi_shell.gdshader`.
  - `build_grand_staircase.py` and `build_cafe_parisien.py` bake as they build and write `assets/textures/<room>_light.png` beside the GLB. A full build takes about 1.5 minutes on an M6. Append `-- --quick` for a noisy preview in about 10 seconds, and finish with a full build.
  - The 2C spaces work the same way: `build_<space_id>.py` writes `<space_id>.glb` and `<space_id>_light.png`. Run `build_interior_textures.py` first if a shared pattern changed. `parts_library.py` draws the library's own patterns.
- **Women without hats:** `woman_bare` and `second_class_woman_bare` are built by name. Rebuild one after rebuilding its woman.
- **Shared parts:** `interior_parts.py` holds furniture and fittings for all 2C rooms, `parts_library.py` the library's, and `parts_boiler_room.py` the machinery. Changing one means rebuilding every room that uses it.
- **Rooms:** `interior_kit.py` separates flat architecture (light map on UV2) from closed solids (baked vertex colours). Put sun blockers and glass in the `plain` layer.
- **Log filtering:** Blender emits verbose `INFO`/`Draco`/`Extensions` lines and `Material.use_nodes` deprecation warnings on 5.x; filter stdout if needed while keeping `--python-exit-code 1` active.
