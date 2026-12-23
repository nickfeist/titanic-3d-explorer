# F12: Deck map below the waterline

**Goal:** show the new rooms, including those below the sea, clearly on the deck map.

**Needs:** F04. **Size:** S.

**Read:** [Reference](REFERENCE.md) sections 1, 2 and 3. Also `scripts/ui/deck_map_overlay.gd`.

**Owns:** `scripts/ui/deck_map_overlay.gd`, and the `map_label`, `map_offset` and `map_label_below` fields in `locations.json`.

## Problem

`_map_ship` limits heights to 2–38 m and draws the waterline at 4 m. Boiler Room 6 is about 8 m **below** the waterline, so its pin sits in the wrong place.

## Build

- Extend the height range to −11…38 m and draw the waterline at 0.
- Extend the hull outline down to the keel. Tint the part below the water slightly differently.
- Increase the drawing height from 152 to about 190 px. The map panel must still fit the smallest supported window.
- Add faint lines for the C, E and F decks, with small labels if they stay readable.
- Draw the five new connections in reference section 3: three deck doors and two passages. Use the existing shortcut colour.
- Show the number of decks travelled on each location card.
- Set final label positions for the three new pins.

## Check

- Pins and labels do not overlap at the smallest window size, the default size and the largest text size.
- Every pin can be clicked, and travels to the right place.
- Existing pins still match their real positions.
- The map marks the correct room when opened from inside each one, including from a cabin.

The `rooms` tests already check that pins do not overlap. Add map checks for the new rooms to a new file, `tests/m2c/deck_map.gd`, if F04's test part supports it. Otherwise describe them in the handoff note for F15.

## Done when

- [ ] Boiler Room 6 appears at the tank top, near the bow, below the waterline.
- [ ] Captures at all three sizes are readable.
- [ ] All tests pass.

**Not included:** a new map layout or a deck-by-deck plan.
