# F14: One sourced story per room

**Goal:** add one fact and brass marker to each new room.

**Needs:** F05, F08, F11. **Size:** M.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 4 and 7. Also `docs/INTERIOR_AND_DATA_CONTRACT.md`, the topic table in section 4 of `docs/IMPLEMENTATION_PLAN.md`, and the two facts that 2B added.

**Owns:** `data/facts.json`, `data/sources.json`, new files in `assets/media/`, location descriptions in `locations.json`, and the marker nodes and checks (`tests/m2c/`) for the library, General Room and Boiler Room. Their builders have finished by this point.

## Build

| Room | Topic from the main plan | Suggested marker |
| --- | --- | --- |
| `second_class` | Cabins, library and fares | Beside the bookcase |
| `third_class` | Emigrant cabins, common spaces and piano | Beside the piano |
| `boiler_room` | Boilers and coal consumption | At a boiler front in the aft stokehold |

For each fact:

- Fill every required field, including the evidence label and note.
- Link every claim to an entry in `sources.json`. Verify figures such as fares and coal use against a primary source before using them. The reference does not cover them.
- Say when an image shows *Olympic*.
- Add an archival-style plate and a simple diagram, as 2B did. Add captions, alt text and attribution.
- Add `ApproachMarker`, `FocusTarget` and `CameraPose` nodes, with a clear line of sight.

In the General Room fact, note that the piano's make is unknown. If placing the room on C-Deck, mention that one Inquiry passage says B-Deck.

Correct the description of each new location, so that it matches the finished room and states that the Boiler Room door is a tour shortcut.

## Check

- Open each fact on foot, and from the Log.
- Discover each one twice. It must be recorded once.
- Check the text at the largest size, and the focus camera for clipping.
- Open every source link.

Add checks to each space's file in `tests/m2c/`.

## Done when

- [ ] Three facts are complete, sourced and reachable.
- [ ] The data validator reports no errors.
- [ ] All tests pass.

**If time runs short:** finish one room's fact completely before starting the next.

**Not included:** the second fact for each room, the class comparison and the watertight-door activity (Milestone 3).
