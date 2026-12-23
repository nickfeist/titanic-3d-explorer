# F01: Safe room travel and multi-space rooms

**Goal:** make travel between rooms recover cleanly from any failure, and let one room hold several separately built spaces.

**Needs:** entry check. **Size:** L. **Unblocks:** F04.

**Read:** [Reference](REFERENCE.md) sections 1 and 2, and `docs/INTERIOR_AND_DATA_CONTRACT.md`.

**Owns:** `scripts/world/interior_manager.gd`, `atmosphere_controller.gd`, `room_lighting.gd`, `room_colliders.gd`, `scripts/interactions/door_portal.gd`, `scripts/main.gd`, `scripts/autoload/fact_database.gd`, `tests/run.gd`, and small test scenes under `tests/fixtures/`.

## Problems to fix

- `_place_player` never checks whether the arrival point is clear.
- `_activate_interior` unloads the old room before the new one is known to work.
- `queue_free()` waits until the end of the frame, so two rooms' colliders overlap briefly.
- Room lighting starts only through `register_interior_horizon`, so a room without an ocean gets none.
- `is_exterior_shortcut` unloads the room, so nothing can connect two spaces inside one.

## Build

**1. All-or-nothing transfers**

1. Load and instantiate the destination while the old room is still active.
2. Fade out. Take the old room out of the tree, but keep it.
3. Add the new room and wait one physics frame for its colliders.
4. Look for a clear arrival pose.
5. If there is one, place the player and free the old room. If not, free the new room and restore the old one: lighting, sound, zone, layers, active space and player pose. Show the existing failure message.

Apply the same pose check in `travel_to_exterior_point` and `_activate_exterior`. **Return to Safe Spot** uses `travel_to_location`, so it benefits automatically.

**2. Clear arrival pose**

Try the authored point, then `fallback_spawns`, then eight directions at 0.4, 0.8 and 1.2 m. A pose is clear when:

- The player's own capsule fits. It has a radius of 0.34 m and a height of 1.72 m, centred 0.86 m up. Lift it 0.04 m and exclude the player.
- There is floor within 0.3 m below.
- For the ring positions, a clear line runs from the authored point. Recovery must never put someone behind a wall. If the authored point is itself inside an obstacle, start the line from that obstacle's far side or use the fallbacks.

**3. Rooms without an ocean**

Add `register_room` and `unregister_room` for lights and probes, with the horizon optional. Existing rooms must look the same.

**4. Several spaces in one room**

- Find nodes in the `room_space` group. Enhance each one's materials separately, so two spaces never share a light map.
- Show only the active space. Hidden spaces keep their colliders, which are far enough apart not to interfere.
- `set_active_space` applies that space's ambient light, `live_sun` and `sun_day`, and refreshes its probes.
- Orbiting and returning must restore the same active space.

**5. Passages**

Add `is_room_passage` and `target_marker` to the portal, and `travel_within_interior()` to the manager. Lock controls, fade, check the pose, switch space, place the player and show the caption. Skip the fade in reduced motion. Route the action in `main.gd`.

**6. Convex colliders**

Add `hulls` to `RoomColliders`. Several bodies per space are already possible, so floors can have different surfaces.

## Test

Use existing rooms and small fixture scenes, not the future rooms.

- Block an arrival point: recovery finds a clear pose nearby. Block everything: the transfer rolls back.
- Missing scene, broken scene and unknown destination, each from outdoors and from inside a room.
- A fixture with two spaces and no ocean: passages both ways, correct lighting per space, orbit and return, clean release.
- Repeated door presses during a transfer do nothing.
- After every case: one room, one active camera, controls unlocked, probe count back to its outdoor value.

## Done when

- [ ] All interfaces in reference section 2 exist with those exact names.
- [ ] All new and existing tests pass.
- [ ] Captures of the three existing rooms look unchanged.
- [ ] The handoff note shows a minimal example of a room with two spaces.

**If time runs short:** finish parts 1–3 with tests, then stop. Parts 4–6 can be a second session, but F04 needs all six.

**Not included:** firelight (F10), new rooms (F04).
