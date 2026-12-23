# F05: Third-class General Room

**Goal:** replace the plain General Room with a bright, white-painted room that feels sturdy, communal and clearly different from the library.

**Needs:** F02, F04. **Size:** L. Can run beside F06, F07, F09 and F10.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 6 and the General Room part of section 4. Also the F02 and F04 handoff notes.

**Owns:** the five `third_class_general_room` files, the General Room finish block, and the `third_class` arrival fields in `locations.json`.

## Layout

- 11.0 m long and about 2.5 m high (*estimate*).
- The inner wall is on the ship's centreline, at about X = −5.8. The outer wall follows the hull, from about 11.5 m off the centreline forward to 9.5 m aft.
- Entrance door in the forward wall, near the inner side. Door to the cabin stairs in the aft or inner wall.
- Arrival about (−4.3, 0.05, −4.3), facing aft (yaw 180°).
- A clear loop at least 1.2 m wide.

## Build

- White-enamelled vertical pine boards with visible joints and a dark dado.
- Exposed white beams, two lengthwise girders and slim posts.
- Round portholes along the starboard side, with real sea views.
- Double-sided slatted teak settees with high backs, scrolled arms and turned legs.
- Small square tables with teak armchairs.
- Upright piano on the forward wall, with no maker's name. Export `PianoLid` and `PianoKeys` separately.
- Patterned floor tiles. Their colours are not documented, so label them a reconstruction.
- Multilingual notices, as the main plan requires. Look for a documented example first. If none is found, write plain ones and label them reconstructions.
- Plain globe lamps, a wall clock using `ship_clock.gd`, and one or two generic posters. Do not reproduce a poster without a clear rights record.

## Check

- Compare one capture with the 1911 illustration from a similar viewpoint.
- Sun enters only through portholes. The horizon sits at the right height, by day and night.
- Walk the full loop, including between settees.
- The piano parts exist as separate nodes with sensible pivots.

## Done when

- [ ] The room matches the documented features in reference section 4.
- [ ] No floating furniture, light leaks, flicker or camera clipping.
- [ ] It meets the performance budget, and all tests pass.
- [ ] A full bake is committed or ready to commit.

**If time runs short:** finish the shell, windows, settees, piano and lighting. Notices, posters and the clock can follow.

**Not included:** the cabin (F06), sound (F13), the fact marker (F14), piano playing (Milestone 3).
