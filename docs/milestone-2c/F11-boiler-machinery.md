# F11: Boiler Room machinery and detail

**Goal:** turn the structure into a working boiler room, as it was before the collision.

**Needs:** F10. **Size:** L. **Unblocks:** F14.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 6 and the Boiler Room part of section 4. Also the F10 handoff note.

**Owns:** the five `boiler_room` space files, a new `tools/blender/parts_boiler_room.py`, the Boiler Room finish block, and the `boiler_room` arrival fields in `locations.json`.

## Layout

Keep F10's structure. The centre aisle, both stokeholds and the entry passage stay clear.

## Build

**Boiler fronts:** furnace doors with hinges and latches, ash pits, pressure gauges and water glasses.

**Overhead:** two main steam lines with shut-off valves at the bulkheads, smaller pipes, ventilation trunks, gratings and ladders.

**Aft watertight door:** a ribbed cast-iron door that slides vertically, left raised. Export `WatertightDoorLeaf`, `WatertightDoorLever` and `WatertightDoorClutch` separately. The leaf must be able to drop to the floor without hitting anything.

**Signals on the aft bulkhead:** stoking indicator, telegraph and warning bell, readable from the walkway. Red for stop and white for full are documented. Label blue for slow as uncertain.

**Escape ladder** on the port side. It is scenery only.

**Coal and tools:** irregular lumps on sloped piles at the bunker openings, with ash, shovels, rakes and barrows. Avoid smooth mounds. Keep everything out of the walking line.

**Ash ejector** near the aft passage.

Do not show flooding or damage.

## Check

- Look closely at one boiler front, the signals and the watertight door from 0.7 m.
- Move the player capsule through every route again. Pipes must not catch the camera.
- Lower the door leaf in the editor to confirm that it closes cleanly, then raise it.
- Stand at each end of the aisle and check that there is no flicker in fine pipework.

## Done when

- [ ] It shows every documented item in reference section 4.
- [ ] All three door parts are separate nodes with correct pivots.
- [ ] It meets the performance budget, and all tests pass.
- [ ] A full bake is committed or ready to commit.

**If over budget:** simplify the hidden backs of the boilers and high pipework first, then the coal.

**If time runs short:** finish the boiler fronts, steam lines, watertight door and full bake. Tools and smaller pipes can follow.

**Not included:** moving the watertight door, crew and shovelling (Milestone 3), sound (F13), the fact marker (F14).
