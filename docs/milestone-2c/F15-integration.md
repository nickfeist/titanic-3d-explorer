# F15: Full verification and documentation

**Goal:** prove that Milestone 2C works as a whole, fix what does not, and bring the shared documents up to date.

**Needs:** all other features. **Size:** L.

**Read:** the [orchestration guide](../MILESTONE_2C_PLAN.md), all of the [Reference](REFERENCE.md), and every handoff note.

**Owns:** `tests/run.gd`, `tests/export_benchmark.py`, all shared documents, and small fixes in any file. Send a larger problem back to the feature it came from.

## Test

**Travel**

- All six door pairs in both directions, through the portals themselves: Marconi, Grand Staircase, Café, second class, third class and Boiler Room.
- Boat Deck to Bridge and back, with no transfer.
- Every ordered pair of the six enclosed rooms, 30 trips in all. After each, check for one room, one active camera, no leftover colliders and correct probes.
- Failed loads and blocked arrival points, from outdoors and from inside each new room.
- Orbit, day/night changes, and saving and reopening, in every space.
- 20 repeated visits: node count returns to its start, and memory does not keep rising.

**Appearance**

- Day and night captures of all five spaces, three deck doors and the map.
- Window views: the library shows promenade, then sea. The cabins show the sea much closer than the rooms above.
- Compare the five spaces side by side, using reference section 6.
- Sound in each room, by ear.

**Performance**

- Run `benchmark_m2c.gd` and the 2B benchmark on the same machine, with nothing else running.
- Record average and 95th-percentile frame times, first and second entry times, triangles and file sizes.
- Check a packaged macOS build with `tests/export_benchmark.py`, including the new rooms and data.

Run long suites as separate parts, using the lock in reference section 1. Do not skip any of them.

## Document

- `docs/IMPLEMENTATION_PLAN.md`: mark 2C complete. Correct zone 10 to sycamore with a mahogany dado.
- `docs/INTERIOR_AND_DATA_CONTRACT.md`: spaces, passages, `register_room`, `fallback_spawns`, rooms without an ocean, and firelight.
- `docs/SHIP_GEOMETRY_REFERENCE.md`: room and door positions, and the entrance house.
- `AGENTS.md`, `README.md` and both skills in `.agents/skills/`: new builders, tests and captures.
- `assets/ATTRIBUTION.md`: check every new asset.
- A short list of estimates and reconstructions, collected from the builders.

## Done when

- [ ] Every item in [section 6 of the guide](../MILESTONE_2C_PLAN.md#6-2c-is-complete-when) has recorded evidence.
- [ ] Anything not verified is stated plainly.
- [ ] The user has the captures and measurements they need to accept the result.

**If time runs short:** finish the travel tests and performance first, then captures, then documents. Record what remains.
