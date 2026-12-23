# F07: Library structure

**Goal:** build the library's walls, windows, promenade, columns, ceiling and bookcase. F08 furnishes it.

**Needs:** F02, F04. **Size:** L. **Unblocks:** F08.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 6 and the library part of section 4. Also the F02 and F04 handoff notes.

**Owns:** the five `second_class_library` files, the Library finish block, and the `second_class` arrival fields in `locations.json`. All pass to F08 afterwards.

## Layout

- 17.7 m wide × 12.2 m long, and about 2.75 m high (*estimate*).
- Both sides step in to about 14.5 m wide over the last 3.5 m aft.
- **Forward wall:** bookcase in the centre. Entrance door at about X = +5.5.
- **Aft wall:** door to the second-class stairs and the stateroom.
- Arrival (5.5, 0.05, −4.9), facing aft (yaw 180°).

## Build

- **Walls:** light sycamore panels with carved detail above a **mahogany dado**. Do not make the whole wall mahogany.
- **Windows:** tall pairs along each side, with sash bars, a narrow column between them and carved frames. Two raised mahogany panels sit below each pair.
- **Promenade:** an enclosed strip about 4 m deep outside each side, with deck boards and a glazed outer wall. The sea shows through both layers. Visitors cannot enter it.
- **Ceiling:** white beams, including a long carved lengthwise beam, and small globe lamps.
- **Columns:** fluted and white, on square mahogany pedestals.
- **Bookcase:** wide, low and glazed, with a raised middle section. Leave the books to F08.
- **Floor:** patterned Wilton carpet without obvious repetition.
- Organise the builder so that structure and furniture are separate functions. F08 can then add furniture in a new file, `parts_library.py`.

## Check

- Compare one capture with the *Olympic* library photograph from a similar viewpoint.
- Daylight is soft, because it arrives through the promenade.
- From each window: promenade first, then sea, with the horizon at the right height.
- Columns and pedestals have accurate colliders.

## Done when

- [ ] The empty room is convincing by day and night, with no light leaks.
- [ ] All tests pass, and the frame time leaves clear room for furniture. Aim for no more than half the triangle budget.
- [ ] A `--quick` bake is enough at this stage. F08 makes the full bake.
- [ ] The handoff note lists builder functions, lamp positions and remaining budget.

**If time runs short:** finish walls, windows, promenade and ceiling. Carving and bookcase detail can move to F08.

**Not included:** furniture, curtains and books (F08), the stateroom (F09).
