# F04: Walkable skeleton of every room

**Goal:** make the whole 2C route walkable with plain shapes, so that every later feature fills in one space without touching shared files.

**Needs:** F01. Better after F03, but not required. **Size:** L. **Unblocks:** F05, F06, F07, F09, F10, F12.

**Read:** [Reference](REFERENCE.md) sections 1–4 and the F01 handoff note. Read the *Layout* part of briefs F05, F06, F07, F09 and F10.

**Owns:** `scenes/ship/ship_exterior.tscn`, the three room scenes, first versions of the five space scenes, `data/locations.json`, `tests/run.gd`, `tests/run_parallel.sh`, `tests/m2c/`, `tests/capture_m2c.gd`, `tests/benchmark_m2c.gd`.

## Build

**1. Confirm the measurements first**

- Look for higher-resolution C, E, F and tank-top plans. If better ones exist, correct reference sections 2 and 3.
- Measure the hull's inner width beside the General Room and at F-Deck. Use it to set the third-class cabin's X and Z in the reference table.
- After this feature merges, these positions are fixed.

**2. Rooms and spaces**

- Create the scenes named in reference section 2, using simple boxes and cylinders with plain materials.
- Add real colliders, floors with correct surface names, arrival markers, exit doors and passages.
- Add a `RoomLighting` node with plain lights to each space. Put one `LocalOceanHorizon` at the root of `second_class` and `third_class`, and none in `boiler_room`.

**3. Deck portals**

Add three portals to `ship_exterior.tscn`, using the positions and labels in reference section 3.

**4. Location records**

- Add `second_class`, `third_class` and `boiler_room` with `accessible_in_m2c`, labels, return positions and connections.
- Add matching connection text to `boat_deck`, `stern` and `bow`.
- Set `map_offset` values so that the current map's pins do not overlap. F12 improves the map later.

**5. Test framework**

- Add an `m2c` part to `tests/run.gd` and `tests/run_parallel.sh`.
- Give each space a `tests/m2c/<space_id>.gd` file with its own checks and a list of review camera positions.
- `capture_m2c.gd` and `benchmark_m2c.gd` read those lists. Both accept `-- --only=<space_id>`.
- Later features then add tests, captures and benchmarks without editing a shared file.

**6. Test the boiler aisle**

The boilers are 4.8 m across, with centres 5.3 m apart and 2.6 m above the floor. That leaves 1.16 m at the capsule's shoulder height and 0.94 m at eye level. Walk between the centre pair. If it feels tight, widen that gap to 1 m, correct the F10 brief and label the change a reconstruction.

## Test

- Three new door pairs in both directions, through the portals themselves: position, facing, zone, layer and floor contact.
- Both passages in both directions, with captions.
- The player capsule moved along every main route, including the boiler aisle, stateroom alley and cabin.
- Horizon heights: the sea appears much closer from the cabins than from the rooms above.
- The Boiler Room has no horizon or sunlight.

## Done when

- [ ] Someone can walk from the Boat Deck through all five spaces and back outside.
- [ ] The map can travel to all three rooms.
- [ ] Every space has a working test, capture and benchmark entry.
- [ ] The handoff note records final positions, clearances and hull widths.

**If time runs short:** finish third class completely, then second class, then the Boiler Room. Each works alone.

**Not included:** finished geometry, sound, stories or map redesign.
