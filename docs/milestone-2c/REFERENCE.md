# Milestone 2C reference

Shared rules, names and evidence for every 2C feature. The [orchestration guide](../MILESTONE_2C_PLAN.md) explains the order of work. Each brief says which sections of this file to read.

1. [Working rules](#1-working-rules)
2. [Fixed names and interfaces](#2-fixed-names-and-interfaces)
3. [Doors and connections](#3-doors-and-connections)
4. [Historical evidence](#4-historical-evidence)
5. [Existing assets](#5-existing-assets)
6. [Making the spaces distinct](#6-making-the-spaces-distinct)
7. [Sources](#7-sources)

---

## 1. Working rules

These apply to every feature, whether an agent team or a single session does the work.

**Before starting**

- Read `AGENTS.md`, your brief, and the sections of this file that it names. You do not need the other briefs.
- Confirm that every feature you depend on is merged. Read its handoff note in `docs/milestone-2c/handoffs/`.
- In a new worktree, run `godot --headless --import` first. The `.godot` cache is not shared between worktrees.
- `third_party_sources/` is not in worktrees either. No 2C build needs it. To look at a KantLex model, open it read-only from the main checkout.

**While working**

- Edit only the files your brief lists under **Owns**. If you need a change elsewhere, stop and report it.
- Do not change a name or interface in [section 2](#2-fixed-names-and-interfaces). Ask the orchestrator, or the user if you are working alone.
- Use `-- --quick` for every bake until the geometry is final. Commit a full bake once, because each room file is about 25–35 MB.
- Label dimensions and details as documented, scaled, reconstruction or estimate in the builder's opening comment.

**Take turns on heavy work.** All worktrees share one GPU, 16 GB of memory and one `user://` folder. Two test runs at once overwrite each other's save files. Put this lock in front of every test run, bake, capture and benchmark. It waits for its turn and passes the exit code through.

```sh
lockf -k /tmp/titanic-m2c.lock sh tests/run_parallel.sh
```

```sh
lockf -k /tmp/titanic-m2c.lock blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_boiler_room.py -- --quick
```

**Before finishing**

- `sh tests/run_parallel.sh` passes with no fewer checks than when you started.
- You looked at captures of everything you changed, by day and by night.
- Write `docs/milestone-2c/handoffs/FNN.md` with these headings: *Result*, *Checks run and their results*, *Differences from the brief*, *Notes for later features*, *Open problems*. Keep it under a page.
- Do not edit the status table, `AGENTS.md`, `README.md` or other shared documents. F15 updates them from the handoff notes.
- Commit only if the user has approved commits for this work. Never push or merge into `main`.

**Stop and ask when** a dependency does not behave as described, a fixed name has to change, evidence contradicts the brief, or the performance budget cannot be met without removing something the brief requires.

---

## 2. Fixed names and interfaces

These let features be built separately and still fit together.

### Rooms and spaces

A **room** is one scene and one map location. A **space** is a walkable part of it with its own scene file, mesh, light bake and tests. This lets different sessions build a library and its stateroom without sharing files.

Coordinates are metres from the room's origin, at floor level in the centre of the main space. −Z is toward the bow and +X is starboard.

| Room (location ID) | Space node | Origin in the room | Space ID |
| --- | --- | --- | --- |
| `second_class` | Library | (0, 0, 0) | `second_class_library` |
| `second_class` | Stateroom | (10, −5.9, 0) | `second_class_stateroom` |
| `third_class` | General Room | (0, 0, 0) | `third_class_general_room` |
| `third_class` | Cabin | (4.55, −8.5, −12) | `third_class_cabin` |
| `boiler_room` | Boiler Room 6 | (0, 0, 0) | `boiler_room` |

For a space ID such as `third_class_cabin`, the files are:

| File | Purpose |
| --- | --- |
| `scenes/interiors/spaces/third_class_cabin.tscn` | The space |
| `tools/blender/build_third_class_cabin.py` | Builder |
| `assets/models/interiors/third_class_cabin.glb` | Generated model |
| `assets/textures/third_class_cabin_light.png` | Generated light map |
| `tests/m2c/third_class_cabin.gd` | Checks and review camera positions |

The room scenes are `scenes/interiors/second_class.tscn`, `third_class.tscn` and `boiler_room.tscn`. Each holds its spaces and, except the Boiler Room, one `LocalOceanHorizon` at the root.

| Room | Ship position of origin | `window_horizon_height` | Returns to zone |
| --- | --- | --- | --- |
| `second_class` | [0, 9.5, 75] | 9.5 | `boat_deck` |
| `third_class` | [5.8, 10.2, 112] | 10.2 | `stern` |
| `boiler_room` | [0, −8.4, −67.5] | Omit | `bow` |

F04 found no better plans (the scans online are about 1,000 pixels for the whole ship), so these positions are confirmed and now fixed. The Boiler Room floor height is an estimate, and affects only the map and the door caption.

**Hull width.** Distance from the centreline to the outside of the plating, measured on the exterior model. Allow 0.2–0.25 m for frames and lining.

| Beside | Ship Z → distance (m) |
| --- | --- |
| General Room, Y 10.2–12.7 | 106.5 → 11.6, 110 → 11.1, 112 → 10.7, 114 → 10.35, 117.5 → 9.6 |
| Cabin floor, Y 1.7 | 98 → about 12.5, 100 → 12.2, 102 → 11.9 (0.1 m wider at the ceiling) |
| Library, Y 9.6–11 | 69 → 14.0, 75 → 13.9, 81 → 13.7 |
| Stateroom, Y 3.6–5.9 | 73–77 → 13.9 |
| Boiler Room floor, Y −8.4 | −75.75 → 10.4, −67.5 → 11.5, −59.25 → 12.3 |
| Boiler Room, 2.4 m up, Y −6 | −75.75 → 11.15, −67.5 → 12.1, −59.25 → 12.8 |

### Runtime interface (built in F01)

| Name | Meaning |
| --- | --- |
| Group `room_space` | Marks each space node. A room with none, such as the café, is treated as one space |
| `RoomLighting` inside a space | Lights only that space |
| `InteriorManager.active_space` | The space the player is in. Other spaces are hidden, but keep their colliders |
| `InteriorManager.travel_within_interior(target_marker: StringName, sfx_key := "door_wood", caption := "", instant := false) -> bool` | Moves between spaces without reloading |
| `door_portal.gd`: `is_room_passage`, `target_marker` | A door between two spaces. It also uses the existing `shortcut_sfx` and `arrival_caption` |
| `AtmosphereController.register_room(room)`, `unregister_room(room)`, `set_active_space(space)` | Lighting and probes, with or without an ocean |
| `locations.json`: `fallback_spawns` | Optional list of extra arrival positions |
| `RoomColliders.hulls` | Optional convex shapes, as an array of point lists |

### Arrival markers

A passage points to a `Marker3D` by name, never to coordinates. The space that contains the marker owns it and may move it. Its −Z axis is the direction the visitor faces.

| Marker | In space | Used by |
| --- | --- | --- |
| `LibraryFromStateroom` | Library | Stateroom door |
| `StateroomArrival` | Stateroom | Library aft door |
| `GeneralRoomFromCabin` | General Room | Cabin door |
| `CabinArrival` | Cabin | General Room stair door |

### Moving parts reserved for Milestone 3

Export these as separate, correctly pivoted nodes: `WashbasinFold`, `PianoLid`, `PianoKeys`, `WatertightDoorLeaf`, `WatertightDoorLever`, `WatertightDoorClutch`. 2C does not animate them. To close `WashbasinFold`, turn it −90° about +Z. F09 tests this. F02's handoff note gives the opposite sign and is wrong.

### Performance budget per room

- 95th-percentile frame time of 16.7 ms or less, on an Apple M6 Mac at 1920 × 1080 with the shipping settings.
- No more triangles or file size than the larger 2B room. That is `grand_staircase.glb`, with 742,279 triangles and 36.1 MB.
- At most two shadow-casting lights besides the sun.

---

## 3. Doors and connections

These positions were checked against the current exterior, `boat_deck_details` and `ship_detail` models. All use the canonical ship frame.

| Door | Portal position, facing | Return position, yaw | Notes |
| --- | --- | --- | --- |
| Second class | Starboard side of the new house, (2.977, 17.75, 66.0), +X | (4.4, 17.80, 66.0), −90° | House at the 1911 plan position: Z = 63–71, X = ±2.9 |
| Third class | (3.6, 9.92, 102.403), −Z | (3.6, 9.97, 100.9), 0° | Clear approach. Avoid X = 5.4, where the crane blocks it |
| Boiler Room | (3.6, 10.65, −96.323), +Z | (3.6, 10.70, −94.6), 180° | Clear approach. Avoid X = 5.0–5.6, where the crane blocks it |

All three doors stay visually closed, like the Marconi door, so the two existing bulkheads need no openings. The visible doors stand on the walls at X = 2.90, Z = 102.48 and Z = −96.40. Each portal is 0.077 m farther out, so that its brass plaque sits on the door's dark plate instead of inside the door.

**Passages and captions**

| Connection | Label |
| --- | --- |
| Boat Deck ↔ library | Second-class stairs · down 3 decks to C-Deck |
| Library ↔ stateroom | Second-class stairs · down 2 decks to E-Deck |
| Aft well deck ↔ General Room | Third-class entrance · C-Deck, same level |
| General Room ↔ cabin | Third-class stairs · down 3 decks to F-Deck |
| Forward well deck ↔ Boiler Room 6 | Tour shortcut · down about 19 m to the tank top |

Each return passage shows the same label with the direction reversed.

---

## 4. Historical evidence

**Evidence labels:** *Documented* means a primary source says or shows it. *Scaled* means I measured it from a low-resolution 1911 plan, so expect about 5% error. *Estimate* means a reasoned choice without a direct source.

Most interior photographs show *Olympic*. Say so in captions and evidence notes.

### Second-class library

| Detail | Evidence |
| --- | --- |
| 40 ft long × 58 ft wide (12.2 × 17.7 m), on C-Deck between the two second-class stairs | Documented [S1] |
| Sycamore panelling with carving, **mahogany dado**, mahogany furniture with tapestry, Wilton carpet | Documented [S1] |
| Large bookcase on the **forward** wall | Documented [S1], [S5] |
| Large paired side windows with silk curtains | Documented [S1] |
| Fluted white columns on mahogany pedestals, beamed white ceiling, small globe lamps, tub chairs, writing tables with shaded lamps | Documented on *Olympic* [S5], [S6] |
| Fluted white columns, armchairs, lounges and small tables, writing desks round the walls, glass-cased shelves | Documented on *Titanic* itself, in Lawrence Beesley's 1912 book [S13]. He calls the finish mahogany. The bookcase in this project has no glass |
| Room steps in on both sides near its aft end | Scaled from the C-Deck plan |
| Windows open onto an enclosed promenade, not directly onto the sea | Documented [S1] and on the plan |

**Correction for [F15](F15-integration.md):** the main plan's zone 10 says mahogany panelling. Change it to sycamore with a mahogany dado.

### Second-class stateroom

| Detail | Evidence |
| --- | --- |
| Reference is *Olympic* E89, an inner cabin on the starboard side of E-Deck with a narrow alley to its porthole | Documented [S7] |
| White panelling, exposed riveted beams, two-tier mahogany berth, floral curtain, settee, patterned floor | Documented on *Olympic* [S7] |
| Mahogany washstand with a folding basin, mirror and bottle racks | Documented on *Olympic* [S7]. The steward-filled basin is from a secondary source [S8] |
| Cabin about 2.6 × 3.0 m with an alley about 0.8 × 2.4 m | Estimate from the E-Deck plan |

### Third-class General Room

| Detail | Evidence |
| --- | --- |
| 36 ft long × 38 ft wide (11.0 × 11.6 m), aft in the poop on the **starboard** side | Documented [S1] |
| Pine panelling in **white enamel**, with teak settees, chairs and tables | Documented [S1] |
| Dark dado, exposed beams, two lengthwise girders on slim white posts, slatted double-sided settees, round portholes | Documented in the 1911 illustration [S1] |
| Side wall tapers from about 11.5 m off the centreline forward to 9.5 m aft | Scaled, and agrees with the hull model |
| Upright piano on the forward wall, patterned floor tiles, posters | Secondary source [S9]. The make is unknown, so show no maker's name |
| Dado and floor colours | Estimate. The colour in the printed plate is unreliable |

The room is on C-Deck in the 1911 plans. One passage of the British Inquiry report places it on B-Deck [S4]. Follow the plans and record the difference in the evidence note.

### Third-class cabin

| Detail | Evidence |
| --- | --- |
| Four-berth cabins at the ship's side on F-Deck aft | Documented on the F-Deck plan |
| White-painted pine, salmon-pink linoleum, washbasins for families and single women only | Secondary source [S8] |
| Cabin about 2.4 × 2.9 m with two two-tier berths | Estimate from the plan |

Build a family cabin, so that the washbasin is appropriate. Do not give it a real cabin number.

### Boiler Room 6

| Detail | Evidence |
| --- | --- |
| Four double-ended boilers side by side, each 15 ft 9 in × 20 ft (4.8 × 6.1 m) with six furnaces | Documented [S3] |
| 24 furnaces: 12 facing the aft stokehold (No. 10) and 12 facing the forward one (No. 11) | Documented [S2], [S3] |
| Eight firemen and four trimmers per watch | Documented [S2] |
| Room about 16.5 m long; stokeholds about 2.6 m aft and 2.5 m forward | Scaled from the tank-top plan |
| Coal bunkers across both ends; firemen's passage enters forward on the centreline | Documented on the plan |
| Aft watertight door is **offset to starboard**, about 1.7–3.7 m from the centreline | Scaled from the plan |
| Stoking indicator with red for stop and white for full | Documented [S2]. Blue for slow is uncertain |
| Main steam lines with shut-off valves at the bulkheads, ash ejector, fans, escape ladder, electric telegraph | Documented [S3], [S10], [S11] |
| Watertight door: ribbed cast iron, falls by gravity in 25–30 seconds, with a warning bell, clutch, hand lever and floats | Documented [S10] |
| Floor-plate height above the tank top | Uncertain. One witness said about six feet, which does not fit the model |

Two spiral stairs led from the firemen's quarters on D-Deck to a passage just above the tank top [S4], [S12]. The well-deck door is therefore a **tour shortcut**, not a real entrance. Its caption must say so.

---

## 5. Existing assets

The candidates are in `third_party_sources/3D-Titanic-Model/public/models` (MIT, commit `661b585`, ignored by git). I measured each one and rendered the main rooms at eye level.

| Asset | Triangles | Use | Why |
| --- | --- | --- | --- |
| `secondLibrary.glb` | 35,344 | Reference only | Bookcase is at the wrong end, bookcases are blank boxes, ceiling is flat, and it has crystal chandeliers |
| `thirdGeneral.glb` | 6,264 | Reference only | Full-width varnished room. The real one was white and on the starboard side |
| `boilerRooms.glb`, `br6` | 22,844 | Reference for proportions | Sparse fittings, coal shown as smooth domes, no usable door or escape ladder |
| `secondBlocks.glb`, `thirdBlocks.glb` | 52,000–634,000 per block | Reference for berth layouts | Whole decks of simple boxes, too heavy to load for one cabin |
| `bulkheads.glb` | 11,724 | No | Watertight doors are merged and cannot move |
| `entrances.glb`, `secondEntranceBoat` | 7,440 | Reference for door and window style | 13.1 m wide. The 1911 plan scales to about 5.9 m |

None has the light-map UVs or `Room_` materials that the 2B lighting needs. Fixing the layouts and adding those would take more work than building with the kit.

**Reuse from this repository**

- `interior_kit.py` for panels, mouldings, turned posts, lettering and light baking.
- From `build_grand_staircase.py`: `window`, `wall_with_windows`, `oak_door`, `dado`, `pilaster`, `column`, `settee` and `palm`. [F02](F02-interior-parts.md) moves the shared ones into the kit.
- `fittings.py`: `panel_door` and `bulkhead_lamp`.
- `scripts/world/ship_clock.gd` for any wall clock.
- `LocalOceanHorizon` with `ocean_surface.gd`.

No outside models are needed. Any texture or reference image added later needs an entry in `assets/ATTRIBUTION.md`.

---

## 6. Making the spaces distinct

| | Library | Stateroom | General Room | Cabin | Boiler Room 6 |
| --- | --- | --- | --- | --- | --- |
| Construction | Carved sycamore, columns | White panels, beams | Painted boards, posts | Painted boards, bare frames | Riveted steel |
| Day light | Soft, through the promenade | One porthole | Bright portholes | One low porthole | Fire and lamps |
| Night light | Warm shaded lamps | One lamp | Plain globes | One bare lamp | Unchanged |
| Underfoot | Carpet | Carpet | Linoleum | Linoleum | Steel |

---

## 7. Sources

- **[S1]** *The Shipbuilder*, 1911: [passenger accommodation](https://www.ggarchives.com/OceanTravel/Titanic/25-ImageLibrary/TheShipbuilder-06-PassengerAccommodation.html) and [plans](https://ggarchives.com/OceanTravel/Titanic/25-ImageLibrary/TheShipbuilder-10-Design-SpecialPlates.html)
- **[S2]** British Inquiry, [testimony of Frederick Barrett](https://www.titanicinquiry.org/BOTInq/BOTInq03Barrett01.php)
- **[S3]** British Inquiry report, [machinery](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepMach.php)
- **[S4]** British Inquiry report, [accommodation](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepAccomo.php) and [decks and bulkheads](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepTitanic.php)
- **[S5]** Royal Museums Greenwich, [*Olympic* second-class library](https://www.rmg.co.uk/collections/objects/rmgc-object-20501), photograph G10777. The museum dates it 1914, not 1911
- **[S6]** Wikimedia Commons, [second-class library photograph](https://commons.wikimedia.org/wiki/File:Titanic_%26_Olympic_2nd_Class_Library.jpg), listed as public domain
- **[S7]** Wikimedia Commons, [*Olympic* cabin E-89](https://commons.wikimedia.org/wiki/File:2nd_Class_Cabin_E-89_of_the_Olympic.jpg), listed as public domain
- **[S8]** Wikipedia, [second- and third-class facilities](https://en.wikipedia.org/wiki/Second-_and_third-class_facilities_on_the_Titanic) (secondary)
- **[S9]** Titanic Piano, [third-class piano and General Room](https://titanicpiano.blog/2012/04/06/titanics-third-class-piano-and-general-room/) (secondary)
- **[S10]** British Inquiry report, [structure and watertight doors](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepStructure.php)
- **[S11]** British Inquiry report, [electrical installation](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepElec.php)
- **[S12]** British Inquiry, [testimony of Charles Hendrickson](https://www.titanicinquiry.org/BOTInq/BOTInq05Hendrickson01.php)
- **[S13]** Lawrence Beesley, [*The Loss of the SS. Titanic: Its Story and Its Lessons*](https://www.gutenberg.org/files/6675/6675-h/6675-h.htm), 1912
