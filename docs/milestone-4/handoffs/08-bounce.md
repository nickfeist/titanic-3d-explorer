# 08 Bounced light and soft shade

`tools/blender/bake_ship_light.py` bakes a 3D map of 66 × 60 × 453 cells round the ship (0.45 × 0.3 × 0.6 m where people walk, following the sheer): the sky each place sees and from where, sun and sky light sent back by teak and paint, and the lamps' bounce at night. It takes about 95 s and writes `assets/textures/ship_light_{sky,sun,way}.png` (6.4 MB). `ship_light.gdshaderinc` holds the same grid: change both.

- **Rebake** after changing the exterior, `boat_deck_details`, `ship_detail`, the pools in `_add_ship_lights()`, the sun or the paint colours. Then run the headless import.
- **Who reads it:** `ship_paint` and `deck` directly. `scripts/world/ship_light.gd` gives it to the rest: people, loose props and cloth get a copy of their shader with the map read last, made at run time. Imported opaque materials are drawn with a generated shader that has the same colours and textures.
- **Nodes keep their StandardMaterial3D.** Only the renderer is told of the replacement, because `tests/run.gd`, `m4_paint.gd` and other scripts ask for the imported type. So `get_active_material()` does not show what is drawn: use `worn_for()`. A later change to such a material's values does not show on deck.
- **Why not a Godot feature:** light probes give one value for a whole mesh, and the ship's meshes are long. VoxelGI cells over 270 m are about half a metre and leak through decks.
- **Leaks:** light is read one cell in front of a surface. Cells inside things take their neighbours' light.
- **By eye, not measured:** warmth, gain and haze at the top of the include. The bounce is toned down to 36% of its colour.
- **Forward promenade:** its screen is a blank plate in the model, so the bake lets half the light through it.
- **`boat_deck_ao.png` stays,** as it is finer than the map. Shade that both have counts once.
- **Open:** in the staircase windows, planks and paint read the map but fittings do not. Glass and lamp fittings do not read it anywhere.
