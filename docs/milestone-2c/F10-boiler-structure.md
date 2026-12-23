# F10: Boiler Room structure and firelight

**Goal:** build the space, boilers, bunkers and fire lighting. F11 adds machinery and detail.

**Needs:** F02, F04. **Size:** L. **Unblocks:** F11.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 6 and the Boiler Room part of section 4. Also the F01, F02 and F04 handoff notes.

**Owns:** the five `boiler_room` space files, the Boiler Room finish block, `scripts/world/room_lighting.gd`, and the `boiler_room` arrival fields in `locations.json`. All but `room_lighting.gd` pass to F11 afterwards.

## Layout

| Part, bow to stern | Local Z |
| --- | --- |
| Forward bunkers, with the entry passage on the centreline | −8.25 to −5.4 |
| Forward stokehold (No. 11) | −5.4 to −2.85 |
| Boilers | −2.85 to +3.25 |
| Aft stokehold (No. 10) | +3.25 to +5.85 |
| Aft bunkers, with the watertight passage to starboard | +5.85 to +8.25 |

- Boilers are 4.8 m across, centred at X = ±2.9 and ±8.2 and 2.6 m above the floor. F04 widened the gap between the centre pair from 0.5 m to 1 m, because the aisle felt tight. This is a *reconstruction*: the plan scales to about ±2.65 and ±7.95. The aisle is now 1.66 m wide at shoulder height and 1.44 m at eye level.
- Visitors walk between the two centre boilers. Nothing may project into that aisle.
- The room is about 8.5 m high, and its sides narrow with the hull.
- Arrival (0, 0.05, −6.6), facing aft (yaw 180°). The exit is behind the visitor.

## Build

**Firelight, in `room_lighting.gd`**

The baked map holds daylight in red and lamplight in green. This room has no daylight, so bake the **furnaces into red**. The shader already exposes each channel's colour and strength. Add three optional settings that leave other rooms unchanged:

- `fixed_blend` (default −1): ignore day and night. Use 0 here.
- `primary_color`: sets the shader's `day_light`. Use deep orange.
- `flicker` (default 0): gently varies `day_gain`, the `Fire` glow and the two nearest fire lights together.

Set `day_lamp_share` to 1, so that electric lamps stay at full strength. Keep flicker within about ±12%, with no rapid flashing. In reduced motion, hold it at its average.

**Structure**

- Four riveted boilers with plate seams, end fronts and cradles. Reuse one mesh where the bake allows.
- Three furnace openings at each end of each boiler, 24 in all. Leave about one door in four open.
- Riveted bulkheads, hull frames and coal bunker walls with openings.
- Chequered steel floor plates.
- Uptakes that disappear into shadow.
- The aft watertight door opening at (2.7, 0, 8.25), with a short, blocked passage beyond.
- Convex colliders for the boilers. Boxes would close the aisle.

## Check

- Walk both stokeholds and the centre aisle, in both directions.
- Switch between day and night: nothing changes.
- Turn on reduced motion: the light holds steady.
- The other rooms look the same as before.
- Dark areas stay readable without looking floodlit.

## Done when

- [ ] The room is convincing from both stokeholds using structure and light alone.
- [ ] Firelight settings are tested, including their defaults.
- [ ] All tests pass, and no more than about half the triangle budget is used.
- [ ] A `--quick` bake is enough at this stage. F11 makes the full bake.
- [ ] The handoff note lists builder functions, light positions and remaining budget.

**If time runs short:** finish the boilers, fronts, floor, bulkheads and firelight. Hull frames and uptakes can move to F11.

**Not included:** pipes, gauges, coal, tools and the watertight door itself (F11).
