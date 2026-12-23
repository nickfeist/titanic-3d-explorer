# Interior Room & Data Contract

Reference for adding enclosed interiors, historical facts, routes, and interactive props without re-reading every autoload script.

Template implementation: [scenes/interiors/cafe_parisien.tscn](../scenes/interiors/cafe_parisien.tscn). The Marconi Room predates the shared room kit and keeps its own bake and shader. For a room with two spaces, copy [scenes/interiors/third_class.tscn](../scenes/interiors/third_class.tscn).

---

## Rooms, Spaces and Passages

A **room** is one scene and one entry in `locations.json`. A **space** is a walkable part of it. The second-class room holds a library on C-Deck and a stateroom on E-Deck.

- **Spaces:** put each space in its own scene under `scenes/interiors/spaces/` and add its root to the group `room_space`. Give each its own `RoomLighting`, colliders, doors and hotspots. A room without the group, such as the café, counts as one space.
- **What the visitor sees:** `InteriorManager.active_space` is the space the visitor is in. Other spaces are hidden but keep their colliders, so place spaces where they cannot overlap.
- **Passages:** a door between spaces is a `door_portal.gd` with `is_room_passage = true` and `target_marker` set to the name of a `Marker3D` in the other space. The marker's −Z axis is the direction the visitor faces. The door calls `InteriorManager.travel_within_interior()`, which does not reload the room. State the deck change in `arrival_caption`.
- **Lighting:** `InteriorManager` calls `AtmosphereController.register_room(room)` on arrival, `set_active_space(space)` at each passage and `unregister_room(room)` on leaving. Do not add probes by hand.
- **Blocked arrivals:** a transfer changes nothing until the destination has loaded and has a clear place to stand. It tries the authored point, then rings up to 1.2 m around it, then the optional `fallback_spawns` in `locations.json`. If all fail, the visitor stays put and sees a message.
- **Rooms without an ocean:** leave out `LocalOceanHorizon` and `window_horizon_height`. Boiler Room 6 has neither.
- **Firelight:** set `fixed_blend` on `RoomLighting` for a room that must not follow day and night. Boiler Room 6 uses it, with its furnaces in the baked map and in `glow`.
- **Reflections:** `local_reflections = true` on `RoomLighting` makes polished surfaces reflect the room instead of the sky. It is off by default. The second-class library and stateroom use it. Compare captures by day and night before turning it on elsewhere.

---

## Enclosed Interior Room Checklist

1. **Isolation (Layer 2):**
   - Build colliders with a `StaticBody3D` running `scripts/world/room_colliders.gd`: `boxes` holds centre/size pairs, `ramps` holds four top corners per slope, `surface` names the footstep sound. Use smooth ramps under stair treads.
   - Hand-placed `StaticBody3D` colliders use `collision_layer = 2`, `collision_mask = 0`, and `metadata/surface` (`"carpet"`, `"marble"`, `"teak"`, `"steel"`, or `"linoleum"`). An unknown name sounds like teak.
   - Every `OmniLight3D` / `SpotLight3D` uses `light_cull_mask = 2`.
   - In a script, write `@export var boxes := PackedVector3Array()`, never `: PackedVector3Array = []`. In Godot 4.8 the second form loses its scene values in exported builds.
   - If the room has windows, include a `LocalOceanHorizon` (`MeshInstance3D`, `layers = 2`) with `scripts/world/ocean_surface.gd` positioned at `y = -window_horizon_height` (e.g., `-17.8` for Marconi Room) and `wake_enabled = false`.
2. **Door Portal Pair (`scripts/interactions/door_portal.gd`):**
   - **Exterior door** in `scenes/ship/ship_exterior.tscn` under `InteriorDoorPortals`: `interior_target = false`, `render_layer = 1`, `destination_zone = "<zone_id>"`, matching `portal_id`.
   - **Interior exit door** in `scenes/interiors/<room>.tscn`: `interior_target = true`, `render_layer = 2`, `is_exit_door = true`, `destination_zone = "<exterior_zone_id>"`.
3. **Fact Hotspots (`scripts/interactions/fact_hotspot.gd`):**
   - Set `fact_id`, `anchor_id`, `interaction_radius`, `interior_target = true`, `render_layer = 2`.
   - Add child `Marker3D` nodes: `ApproachMarker`, `FocusTarget`, and `CameraPose`.
4. **Lighting & Bounce Bake:**
   - Call `MaterialEnhancer.enhance_interior_or_prop()` on load (handled by `InteriorManager`).
   - Keep `ReflectionProbe` creation/teardown tied to room load/unload so `AtmosphereController._probes` returns to `3` after exit (asserted by `tests/run.gd`).
   - Add a `RoomLighting` node (`scripts/world/room_lighting.gd`) to the room root. It sets the probe boxes, ambient levels, baked map, glowing materials and sun strength. `AtmosphereController` finds it by name, in the room or in each space, and drives the day/night blend.
   - Give each lamp `metadata/day_energy` and `metadata/night_energy`. Lamps without them keep their authored energy.
   - Set `live_sun = true` to let the exterior sun in through the windows. The room then needs `Blocker` geometry outside its walls. Blockers cast shadows but are never drawn.
   - To show the ship through the windows, add a node with `scripts/world/deck_view.gd`, set `room_origin` to the room's origin in ship space, and place a GLB cut from the exterior under it (`tools/blender/build_deck_view.py`). It borrows the ship's finishes by material name and follows day and night.
   - Build rooms with `tools/blender/interior_kit.py` and light them with `tools/blender/interior_light.py`. Materials named `Room_*` get their finish from `ROOM_FINISHES` in `MaterialEnhancer`. Pass `-- --quick` to a builder for a fast, noisy preview bake. Always finish with a full one.
   - For Marconi's `marconi_bounce.png`, keep lamp positions and room shell dimensions synchronized between the Blender bake script and its `.gdshader`.
5. **Register Location & Tests:**
   - Add the entry to `data/locations.json` with `zone_type: "interior"` and valid `scene_path`.
   - Add acoustic profile support in `scripts/autoload/audio_manager.gd` if introducing a new room tone.
   - For each space, add `tests/m2c/<space_id>.gd` with `LOCATION`, `SPACE`, `ARRIVAL`, `SURFACE`, `VIEWS`, `ROUTES` and its own `check()`. The suite, `capture_m2c.gd` and `benchmark_m2c.gd` all find it there.
   - Add the room to `ENCLOSED` in `tests/run.gd`, and its second space to `LOWER_SPACE`. The `journeys` part then covers travel to and from every other room, reopening and repeated visits. The older 2B rooms are listed in `_test_rooms` instead.

---

## Exterior Shortcut Portal (`door_portal.gd`)

Used for non-interior exterior jumps (e.g., Foremast Ladder ↔ Crow's Nest, A-Deck screen doors, Boat Deck ↔ A-Deck shortcut). Set:
- `is_exterior_shortcut = true`
- `target_position = Vector3(...)`
- `target_yaw_deg = <float>`
- `shortcut_sfx = "door_wood"` or `"ladder_climb"`
- `arrival_caption = "..."`
- Optional `plaque_offset` and `approach_height` for hatches/ladders.

---

## JSON Data Schemas (`data/*.json`)

All four files are loaded on startup by `scripts/autoload/fact_database.gd`. `FactDatabase.validate_all()` checks them in `tests/run.gd` and in the packaged `benchmark_contents.gd`.

### `data/locations.json`
```json
{
  "schema_version": 1,
  "milestone": "2C",
  "locations": [
    {
      "id": "marconi_room",
      "map_label": "Marconi",
      "name": "Marconi Wireless Room",
      "deck": "Boat Deck (Officers' Quarters)",
      "zone_type": "interior",
      "scene_path": "res://scenes/interiors/marconi_room.tscn",
      "ship_position": [0.0, 17.87, -52.0],
      "spawn_position": [0.0, 0.05, 1.55],
      "spawn_yaw_deg": 0.0,
      "exit_return_position": [4.2, 17.88, -52.0],
      "exit_return_yaw_deg": -90.0,
      "exit_return_zone": "boat_deck",
      "portal_pair_id": "marconi_boat_deck_door",
      "surface": "carpet",
      "nearest_landmark": "Boat Deck Starboard Walkway, aft of Officers' Quarters",
      "connections": ["Cabin Door ↔ Boat Deck (Starboard)"],
      "window_horizon_height": 17.8,
      "window_facing_deg": 90.0,
      "description": "..."
    }
  ]
}
```
- `zone_type`: `"exterior"` or `"interior"` (interiors must have an existing `res://` `scene_path`).
- `exit_return_zone`: required for interiors. The exterior zone you step back into.
- `map_label`: required. `map_offset` (`[x, y]` pixels) and `map_label_below` are optional and keep pins and labels apart. `tests/run.gd` fails if two pins' click areas overlap.
- `window_horizon_height`: height of the room's floor above the waterline. Leave it out for a room without sea views.
- `fallback_spawns`: optional list of `[x, y, z]` arrival points, tried when the spawn position and the area around it are blocked.
- `description`: not shown anywhere in the game yet.
- `connections`: non-empty array of strings displayed on the Deck Map (`M`) and asserted in `tests/run.gd`.

### `data/facts.json`
Required/validated fields per entry in `"facts"`:
- `id` (unique string), `title`, `zone` (must exist in `locations.json`), `category`, `anchor_id` (non-empty)
- `prompt_question`, `prompt_action`, `headline_stat`, `summary`, `body`, `did_you_know`
- `source_ids` (non-empty array; each ID must exist in `sources.json`)
- `evidence`: one of `"documented"`, `"estimate"`, `"reconstruction"`, `"disputed"` (plus `evidence_note`)
- `archival_image` & `blueprint_diagram` (`res://` paths validated to exist if non-empty), plus `*_alt` / `archival_caption`
- `interaction_id` (`""` or matching mini-interaction ID, e.g., `"engine_telegraph"`)

### `data/routes.json`
Each entry in `"routes"` has `id`, `title`, `subtitle`, `description`, and non-empty `stops` array where each stop has:
- `fact_id` (must exist in `facts.json`)
- `zone` (must exist in `locations.json`)
- `direction_hint`

### `data/sources.json`
Each entry in `"sources"` has unique `id`, `title`, `author`, `year`, `url`, and `reference`.

---

## Persistent Save State (`scripts/autoload/game_state.gd`)

- Path: `user://titanic_explorer_save.json` (backup `.bak`, atomic `.tmp` → validate → rename).
- Versioned (`SAVE_VERSION = 1`); migrates v0 `"facts"` → `"discovered_facts"` and filters unknown/retired IDs against `FactDatabase`.
- Comfort/audio settings (`mouse_sensitivity`, `invert_y`, `head_bob`, `reduced_motion`, `captions`, `marker_mode`, `text_scale`, `*_volume`) are preserved across progress resets.
