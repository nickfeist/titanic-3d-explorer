# F09: Second-class stateroom

**Goal:** build a comfortable two-berth cabin based on *Olympic* cabin E89.

**Needs:** F02, F04. Reading the F06 handoff helps if it exists. **Size:** M.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 6 and the stateroom part of section 4. Also the F02 and F04 handoff notes.

**Owns:** the five `second_class_stateroom` files and the Stateroom finish block.

## Layout

- Cabin about 2.6 × 3.0 × 2.3 m, with an alley about 0.8 × 2.4 m leading to the porthole (*estimates*).
- Floor at Y = −5.9 from the library. Centred near X = +10, so that the alley reaches the hull at about X = +14.
- At least 0.9 m of clear floor in the cabin, and 0.8 m in the alley.
- `StateroomArrival` faces into the cabin, with the exit door within reach.

## Build

- White panelled walls and exposed, riveted ceiling beams.
- Two-tier mahogany berth with shaped ends, turned posts and a floral curtain.
- Mahogany washstand with a folding basin, mirror and bottle racks. Export the basin as `WashbasinFold`, pivoted at its hinge and left open.
- Upholstered settee, coat hooks and a patterned floor.
- One porthole at the end of the alley, and one lamp.
- No visible cabin number. Captions may name E89 as the *Olympic* reference.

## Check

- Compare one capture with the E89 photograph from a similar viewpoint.
- Walk to the porthole and back. The camera must not clip the upper berth or alley walls.
- Daylight falls off naturally from the alley into the cabin.
- The passage and return to the library both work.
- Compare with the third-class cabin, if built. Construction and comfort should differ clearly.

## Done when

- [ ] It matches the evidence, with estimates labelled in the builder.
- [ ] `WashbasinFold` is a separate node with a correct pivot.
- [ ] It meets the performance budget, and all tests pass.
- [ ] A full bake is committed or ready to commit.

**If time runs short:** finish the shell, berth, washstand, porthole and lighting. Curtain detail and bottle racks can follow.

**Not included:** folding the basin (Milestone 3), the fact marker (F14).
