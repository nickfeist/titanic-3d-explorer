# Interior Room & Data Contract

Reference for adding enclosed interiors (e.g., Milestone 2B **Grand Staircase** & **Café Parisien**, Milestone 3 rooms), historical facts, routes, and interactive props without re-reading every autoload script.

Template implementation: [scenes/interiors/marconi_room.tscn](../scenes/interiors/marconi_room.tscn).

---

## Enclosed Interior Room Checklist

1. **Isolation (Layer 2):**
   - Root `StaticBody3D` colliders use `collision_layer = 2`, `collision_mask = 0`, and `metadata/surface` (`"carpet"`, `"marble"`, `"teak"`, or `"steel"`).
   - Every `OmniLight3D` / `SpotLight3D` uses `light_cull_mask = 2`.
   - Include a `LocalOceanHorizon` (`MeshInstance3D`, `layers = 2`) with `scripts/world/ocean_surface.gd` positioned at `y = -window_horizon_height` (e.g., `-17.8` for Marconi Room) and `wake_enabled = false`.
2. **Door Portal Pair (`scripts/interactions/door_portal.gd`):**
   - **Exterior door** in `scenes/ship/ship_exterior.tscn` under `InteriorDoorPortals`: `interior_target = false`, `render_layer = 1`, `destination_zone = "<zone_id>"`, matching `portal_id`.
   - **Interior exit door** in `scenes/interiors/<room>.tscn`: `interior_target = true`, `render_layer = 2`, `is_exit_door = true`, `destination_zone = "<exterior_zone_id>"`.
3. **Fact Hotspots (`scripts/interactions/fact_hotspot.gd`):**
   - Set `fact_id`, `anchor_id`, `interaction_radius`, `interior_target = true`, `render_layer = 2`.
   - Add child `Marker3D` nodes: `ApproachMarker`, `FocusTarget`, and `CameraPose`.
4. **Lighting & Bounce Bake:**
   - Call `MaterialEnhancer.enhance_interior_or_prop()` on load (handled by `InteriorManager`).
   - Keep `ReflectionProbe` creation/teardown tied to room load/unload so `AtmosphereController._probes` returns to `3` after exit (asserted by `tests/run.gd`).
   - If using a baked diffuse bounce map (like `marconi_bounce.png`), keep lamp positions and room shell dimensions synchronized between the Blender bake script and its `.gdshader`.
5. **Register Location & Tests:**
   - Add the entry to `data/locations.json` with `zone_type: "interior"` and valid `scene_path`.
   - Add acoustic profile support in `scripts/autoload/audio_manager.gd` if introducing a new room tone.
   - Add round-trip enter/exit, collider, and cleanup assertions in `tests/run.gd`.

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

All four files are validated on startup by `scripts/autoload/fact_database.gd` (`FactDatabase.validate_all()`) and in `tests/run.gd`.

### `data/locations.json`
```json
{
  "schema_version": 1,
  "milestone": "2A",
  "locations": [
    {
      "id": "marconi_room",
      "name": "Marconi Wireless Room",
      "deck": "Boat Deck (Officers' Quarters)",
      "zone_type": "interior",
      "scene_path": "res://scenes/interiors/marconi_room.tscn",
      "ship_position": [0.0, 17.87, -52.0],
      "spawn_position": [0.0, 0.05, 1.55],
      "spawn_yaw_deg": 0.0,
      "exit_return_position": [4.2, 17.88, -52.0],
      "exit_return_yaw_deg": -90.0,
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
