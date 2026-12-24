# Parts that clip, hang, double or flicker

Found by `tools/blender/find_clipping.py` in about 40 seconds. Full list: [clipping.json](clipping.json). To compare after a repair, run it with `-- --json=/tmp/after.json`. `--near=x,y,z,radius` lists one area.

| Kind | Before (a mirrored pair is one) | After G2 |
| --- | --- | --- |
| Cut into each other | 165 | 111 |
| Hang in the air | 93 | 35 |
| Stand twice | 5 | 0 |
| Would flicker | 153 | 152 |

**Repaired in G2:** every row below except 1, 3, 10 and 16, which later parts rebuild. `clipping.json` now lists what is left, and `tests/m3/m4_clipping.gd` holds the limits. The capstans went 7 to 9 m aft, not inboard: the bow is too narrow for them between the rail and the walk to the prow. The first two rows of "Smaller" are done too, except two benches in `boat_deck_details.glb` that hover 1.8 cm.

*Trim* is `build_ship_detail.py`. *Source* is the original model, corrected in `align_exterior_model.py`, `build_kantlex()` unless named. Places are ship coordinates. All were seen in pictures from `tests/m3/m4_clipping.gd`, except where noted.

## Worst first

| # | Fault | Place (x, y, z) | Made by | Suggested fix |
| --- | --- | --- | --- | --- |
| 1 | Emergency cutters: davit post through the gunwale, handrail into the hull | ±12.0, 19.2, -67 to -68.3 | Source, `fix_lifeboat_placements()`; trim, `guardrails()` | Move the cutters, open the rail |
| 2 | Benches inside benches (first two not seen) | ±5.9, 18.1, -12.4 and 0.1; ±5.45, 18.1, 19.5; ±4.65, 18.1, 46.5 | Trim, `hull_fitted_equipment()`; source | Remove these four trim pairs |
| 3 | Rails run through davit frames, 36 places (one seen) | ±13.97, 17.7, 46.3 | Trim, `guardrails()` | End the rail each side of a davit |
| 4 | Lifebuoys through rails and a window | ±8.45, 14.2, -96.45; ±6.9, 17.2, 124.88; ±9.55, 16.6, -58 | Trim, `lifebuoy_wall()` | Brackets inboard of the rail; bare wall |
| 5 | Capstans cut the bow rail and overhang the hull | ±3.7, 15.6, -122; ±2.9, 15.6, -125 | Source | Move inboard |
| 6 | Cowl vent stands in a deck chair | ±7.6, 18.1, 2.3 | Source | Move the chair |
| 7 | Mushroom vent inside a cowl vent | ±8.4, 18.6, -16.1 | Trim, `mushroom_vent()` | Remove this pair |
| 8 | Funnel overhangs its casing aft by 18 cm; the ladder ends there (2 and 3 not seen) | 0, 20.0, 50.4; also z 15.2, -20.5 | Source | Lengthen the casing |
| 9 | Two pipes on the **forward** face cut the casing rim and end in mid-air (2 and 3 not seen) | ±0.83, 20.0, 42.5; also z 7.3, -28.3 | Source | Carry down to the deck, or flange |
| 10 | Boat falls hang through the bridge wing cabs | ±10.2, 20.7, -74 | Source | Stow these falls |
| 11 | Tips of facing crane jibs cut each other (aft not seen) | 3.1, 16.6, -88.7; ±3.2, 16.0, 95.0 | Source | Turn one jib of each pair |
| 12 | Lookout boards come through the crow's nest wall | 0, 28.45, -89.8 | Trim, `foremast_and_crows_nest()` | Cut to the round wall |
| 13 | A-Deck lifebuoys 11 to 16 cm off the wall | ±9.16, 16.3, -24, 12, 46 | Trim, `lifebuoy_wall()` | Move to the wall |
| 14 | Bench end in the bollards | ±10.45, 13.0, 107.9 | Trim, `bollard_pair()`; source | Move the bollards aft |
| 15 | Foremast steps have nothing holding the treads | 3.3, 10.9, -90.5 | Trim, `foremast_and_crows_nest()` | Add stringers |
| 16 | Oars float inside the cutters | ±11.4, 19.5, -69 | Source | Rest them on thwarts |
| 17 | Lamp post in the corner rail | ±13.76, 18.6, 74 | Trim, `deck_lamps()` | Move 25 cm inboard |
| 18 | White strip level with the terrace planks | ±2.1, 14.94, 74.2 | Trim, `exterior_stairs_and_decks()` | Lower it 5 mm |

## Smaller, not looked at

- 34 slats on source benches hover 2 cm. Some trim benches, hawsers, vents and lamp posts hover 2 to 5 cm.
- Crane hook sets hang 4 and 20 cm from anything (±2.79, 15, 94.3 and -87.4).
- Cushions and frames share planes in 66 places on the deck chairs.

## False alarms

- **Allowed in the script:** boat covers over gunwales, vents above wall tops, davit feet on the deck edge, pipes through house roofs.
- **Still counted:** promenade columns and rails (23) read as joints. The slabs at 0, 18.7, 19.5 and 0, 17.7, 21 are shut inside the skylight house. The bridge front (0, 18.5, -76.6) showed nothing in a still picture.

## Limits

Contacts under 3 cm count as joints. Touching pieces of one source become one object, so faults inside an object are missed. Flicker comes from geometry; still pictures cannot confirm it. People, stories and loose props are not tested.
