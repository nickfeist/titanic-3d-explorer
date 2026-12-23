# F03: Deck entrances

**Goal:** add the three outside doors, including a new second-class entrance house on the aft Boat Deck.

**Needs:** entry check. **Size:** M. Can run beside F01 and F02.

**Read:** [Reference](REFERENCE.md) sections 1, 3 and 5. Also `docs/SHIP_GEOMETRY_REFERENCE.md` and the first-class entrance in `build_hero_props.py`.

**Owns:** `tools/blender/build_hero_props.py`, `assets/models/props/boat_deck_details.glb`, `scripts/world/deck_collider_builder.gd`.

Door positions are fixed in reference section 3. F04 adds the working portals at those positions, so this feature builds only what visitors see and bump into.

## Build

**Second-class entrance house**

- The 1911 plan scales to about 8.1 × 5.9 m, spanning Z = 63–71.
- Start with Z = 62–69.5 and X = ±2.9. The plan position would touch a vent near (3.0, 70) and come close to one near (−4, 69).
- If the vents can be cleared cleanly, use the plan position. Otherwise keep the shift and record it.
- White panelled walls, small windows, cornice, lamps, a flat roof and a panelled door on the starboard side at Z = 66.
- Keep the deck chairs at X = 6.8–8 and the walkway beside them clear.
- Add `SecondEntranceBlocker` to `deck_collider_builder.gd`.

**Third-class door** in the ivory bulkhead at (3.6, 9.92, 102.48), facing the bow. Plain painted steel or timber, with a simple lamp.

**Boiler Room door** in the ivory bulkhead at (3.6, 10.65, −96.40), facing aft. A heavier crew door, with a simple lamp.

All doors stay closed, so the bulkheads need no openings. Set each panel just in front of the wall surface to prevent flicker. Match the first-class entrance in quality, but make the third-class and crew doors plainer.

## Test

- Walk the deck around the new house in both directions, on both sides.
- Stand at each return position in reference section 3 with the player capsule. It must be clear, on the floor and within 2 m of the door.
- Confirm that the forward Boat Deck details are unchanged. `boat_deck_ao.png` covers only the forward deck and needs no rebake.

`tests/run.gd` belongs to F01 at this stage. Run these checks from a temporary script and describe them in the handoff note, so that F04 can add them.

## Done when

- [ ] All three doors look right at arm's length and from 15 m, by day and night.
- [ ] The house does not intersect vents, boats, rails or chairs.
- [ ] Orbit views show no floating or flickering parts.
- [ ] Existing tests pass.

**If time runs short:** finish the two bulkhead doors and the house's walls, door and blocker. Trim can follow.

**Not included:** portals and prompts (F04).
