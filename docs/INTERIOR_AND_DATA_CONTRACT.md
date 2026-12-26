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
- **Rooms that reach below the sea:** set `hollow` on `LocalOceanHorizon` (X and Z of its own origin, in metres) to push the sea down inside that rectangle. The swimming bath uses it.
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

## JSON Data Schemas (`data/`)

Every file has `schema_version`. `scripts/autoload/fact_database.gd` loads the places, stories, sources and routes on startup. `FactDatabase.validate_all()` checks them in `tests/run.gd` and in the packaged `benchmark_contents.gd`. The guide, class ledger and photo library read their own files.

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

### `data/facts/` and `data/sources/`

Stories and sources are split into **content sets**, one pair of files per set. `data/facts/sets.json` lists the sets in display order: `{"sets": [{"id": "bow", "zone": "bow"}, ...]}`. A set is usually a place. `fourth_funnel` is a second set in the `boat_deck` zone.

`data/facts/<set>.json` is `{"schema_version", "set", "facts": [...]}`. Each fact:
- `id` (unique across all sets), `title`, `zone` (the set's zone, and in `locations.json`), `category`, `anchor_id` (non-empty)
- `category`: one of `command`, `safety`, `communication`, `design`, `daily life`, `engineering`
- `prompt_question`, `prompt_action`, `headline_stat`, `summary`, `body`, `did_you_know`
- `source_ids` (non-empty; each ID must exist in some set's sources)
- `evidence`: `"documented"`, `"estimate"`, `"reconstruction"` or `"disputed"`, with `evidence_note`
- `archival_image` and `blueprint_diagram` (`res://` paths, checked if non-empty), with `archival_alt`, `archival_caption`, `blueprint_alt`
- `interaction_id`: `""`, or the ID of the story's activity

`data/sources/<set>.json` is `{"schema_version", "set", "sources": [...]}`. Each source has `id`, `title`, `author`, `year`, `url`, `reference`. IDs are shared by all sets, so cite another set's source without copying it.

### `data/routes.json`

Each entry in `"routes"` has `id`, `title`, `subtitle`, `description` and a non-empty `stops` array. Each stop has `fact_id`, `zone` and `direction_hint` (where the stop is, true from anywhere). There are two routes, and `tests/m3/milestone.gd` expects that number.

### `data/photographs.json`

`"photographs"` entries: `id`, `file` (in `assets/media/photographs/`), `zone`, `fact_ids`, `ship` (`titanic`, `olympic`, `both` or `uncertain`), `identification`, `photographer`, `date`, `caption`, `alt`, `archive`, `rights`, `page` (URL).

This is the only link between a picture and a story: never add one from a story file. Put *Titanic* pictures first. Copy the `.import` settings of an existing picture and credit the new one in `assets/ATTRIBUTION.md`.

### `data/classes.json`

The class comparison (`scripts/ui/class_comparison.gd`):
- `topics`: `id`, `title`, `intro`, `rows`. A row has `title`, `basis` and `entries` for `first`, `second` and `third`.
- An entry has `status` (`"found"` with a `value`, or `"not_found"`), `detail` and `source_ids`. For `not_found` the sources are where we looked.
- `story_links`: story ID → topic ID. The story's dossier then shows "Compare the Classes".
- `sources`: sources that no story uses, in the same form as above. A story's source with the same ID wins.

### `data/walkways.json`

The ways through the ship, used by `scripts/ui/guide.gd`:
- `nodes`: ID → `{"place": "ship" or a room ID, "at": [x, y, z], "name"}`
- `walks`: `[node_a, node_b]`, walked both ways. A third item names an entry in `stairs`.
- `stairs`: ID → `{"name", "top", "bottom"}`
- `doors`: one-way `{"from", "to", "portal", "say"}`. `say` must quote the door's plate.
- `stories`: story ID → node, only where the nearest point is wrong, such as a room with two levels.

The guide finds the shortest way from where the visitor stands to a place, a story or the next stop of the route, and plans again if they stray. A path on the floor (`guide_path.gd`) leads to the next door or the story, and the HUD shows the present step. If the visitor looks away from the path, `guide_cue.gd` says where it is. The path lies on the colliders, so a floor that is drawn more than about 5 cm above its collider hides it. The map shows every step. A story is found by its marker, and until its room is loaded the way ends at the room's door. So a new story needs no change here, if an existing walk reaches its marker. After moving a marker run `--part=m3 --only=guidance_stories`. `guidance_ways` walks every walk and uses every door.

---

## Content Slots and Adding a Story

Each set has `data/facts/<set>.json`, `data/sources/<set>.json`, `scenes/stories/<set>.tscn` and `tests/m3/<set>.gd`. Each place also has a life scene (below). All are already placed in the ship and rooms. A story edits only its own set's files:

1. Add the fact, with `"anchor_id": "<fact_id>_marker"`, and any new sources.
2. In the story scene add a `Node3D` named `<fact_id>_marker` with `fact_hotspot.gd`, `fact_id`, `anchor_id`, and the three child markers. On deck use ship coordinates. In a room use the space's coordinates, `interior_target = true` and `render_layer = 2`.
3. In the test add cameras to `VIEWS` and walks to `ROUTES`, and call `check_story()` and `check_marker()` from `tests/m2c/story_markers.gd`.

`tests/m3/milestone.gd` lists the planned stories and activities. Add any new one there.

## Activities (mini-interactions)

An activity extends `MiniInteraction` (`scripts/interactions/core/mini_interaction.gd`). Its panel extends `InteractionOverlay`. Copy `tests/fixtures/sample_activity.gd` and its scene.

1. Put the node in the set's story scene. Set `interaction_id`, `fact_id` and `overlay_script`.
2. Give the story the same `interaction_id`. `main.gd` finds the activity by that ID.
3. Fill in `_play()`, `_reset()`, `_play_demo()` (ends with `finish_demo()`) and `handle_interaction_input()`.
4. Make every delay, sound, loop and movement with `after()`, `play_sound()`, `start_loop()` and `animate()`, so that closing stops them all. `play_sound()` needs a caption: a visitor with the sound off must miss nothing. `animate()` respects reduced motion.
5. Add it to `ACTIVITIES` in `milestone.gd`. To photograph its panel, add `capture()` to the test file (see `tests/capture_m3.gd`).

## Life Scenes

`scenes/life/<place>.tscn` holds a place's people and loose props. It sits at its parent's origin: `ShipRoot/Life/<Place>` on deck (ship coordinates, layer 1) and `Life` in each space (space coordinates, layer 2). The [life brief](milestone-3/LIFE_BRIEF.md) has the figures, clips and rules.

A person is an instance of `scenes/people/<figure>.tscn` (`scripts/world/people/person.gd`), facing −Z with feet at y = 0:

| Export | Use |
| --- | --- |
| `figure` | Model name, set by the figure's scene |
| `clip` | `stand`, `talk`, `walk`, `sit`, `sit_read`, `lean_rail` or `work`, as the figure has them |
| `render_layer` | 1 on deck, 2 in a room |
| `time_of_day` | `both`, `day` or `night` |
| `path` | A `Path3D` for `walk` |
| `phase` | Seconds into the clip, different for neighbours |
| `tint` | A slight colour change |
| `find_floor` | Settles a standing person onto a floor within 0.25 m |

- **Limits:** at most 12 people visible at once on deck, 8 in a room, 1 in a cabin or the Marconi Room. Per figure: 25,000 triangles close up, 6,300 from 6 m, 1,600 from 18 m, and at most 4 MB.
- **Movement:** standing and seated people are solid. Walkers are not: they wait for visitors. Their path is at least 1.2 m long with 0.35 m free on each side. With reduced motion nobody walks, works or talks.
- **Keep clear:** `tests/fixtures/keep_clear.gd` lists places nobody may stand in.
- **Check:** `check_people()` in `tests/fixtures/people_checks.gd` looks by day and night at layers, numbers, floors, overlaps, walkers, routes and `walkways.json`, doors, arrival points, markers and cameras. Call it from `tests/m3/life_<place>.gd`, and never weaken it: move the person.
- **Light:** rebuild a space's light grid (`tools/blender/people/build_light_grids.py`) after rebuilding that room.
- **Props:** `scenes/props/life/`, built by `tools/blender/build_life_props.py`. No colliders and no lights.

---

## Persistent Save State (`scripts/autoload/game_state.gd`)

- Path: `user://titanic_explorer_save.json` (backup `.bak`, atomic `.tmp` → validate → rename).
- That file is written all the time, and Continue uses it. Games saved by hand are in `titanic_explorer_save_slot_1.json` to `_5.json`, with the same fields and:
  - `saved_at` (Unix time) and `spot` (room, space, position, heading), so loading returns to the very spot. If nobody can stand there now, the visitor arrives at the place's usual point.
  - no `settings`: loading a game or starting a new one never changes them.
- New game and Load game replace the Continue file, after a question. New game never touches the slots.
- Versioned (`SAVE_VERSION = 1`); migrates v0 `"facts"` → `"discovered_facts"` and filters unknown/retired IDs against `FactDatabase`.
- Comfort/audio settings (`mouse_sensitivity`, `invert_y`, `head_bob`, `reduced_motion`, `captions`, `marker_mode`, `text_scale`, `*_volume`) are preserved across progress resets.
