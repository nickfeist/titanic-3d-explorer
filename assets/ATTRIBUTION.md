# Asset Attribution & Licensing Manifest

All third-party 3D models, historical source texts, archival media, and audio assets used in **RMS Titanic 3D Explorer** are recorded here with pinned revisions, checksums, licenses, and modifications.

---

## 3D Models

### 1. Exterior Ship Geometry (Active)
- **Source**: [KantLex/3D-Titanic-Model](https://github.com/KantLex/3D-Titanic-Model)
- **Pinned Commit**: `661b58512d0bacd36ba2c5cd9dd060f0f105cb0d`
- **License**: MIT License (Copyright © 2026 KantLex)
- **Input Checksums (SHA-256)**:
  - `manifest.json`: `ca4979faeaf65cf1c2bdcad4fa4bdefa050cea9db2c86986eec879e8cfb3ff9a`
  - `hull.glb`: `2fadae1f87e4ecdcb6c815fa237eb7782820366aedb1119ce6263e198ab8b79c`
  - `structure.glb`: `12e10ce808d520670afa1ce23d944e878538723c9890d2b37f53e8968d10d310`
  - `bridge.glb`: `84b604e2b0f51ebb1bac415c64b1a54f286f46bd63eedc4d9ae0381ac2cde572`
  - `lifeboats.glb`: `710e4df991574049d74aaab6302cab22a80a11d83c9d538b58e364cb10966`
  - `grandStaircase.glb` (entrance house and dome only): `919381a0d8f0b2c4e39dfcf78ead7874a5650df88c31e472ba04f5116f298a06`
  - `deckhouses.glb`: `a698272571e5da80349c0d3142c3a715b2fdac7eed867fbf266473e17615662b`
- **Modifications**: Decompressed via Blender 5.3.1, rotated `+90°` around `+Z` and translated `-10.54 m` vertically to align with canonical Godot ship coordinates (`-Z` bow, `+X` starboard, `Y = 0` load waterline), joined into semantic mesh groups to minimize draw calls, lightly decimated dense lifeboat/fitting geometry, excluded concealed officers' interior clutter, and exported uncompressed to `assets/models/exterior/titanic_exterior.glb` via `tools/blender/align_exterior_model.py`.

### 2. Evaluated Alternate Exterior (Reference / Swappable Pipeline)
- **Source**: [j-about/Titanic-4D](https://github.com/j-about/Titanic-4D)
- **Pinned Commit**: `ad778362dfe1ced6b4445bf96671c9a76a060f9d`
- **License**: MIT License (Copyright © 2026 Jonathan About)
- **Input Checksum (SHA-256)**:
  - `public/models/ship-lod1.glb`: `781b3edc43bbeb1e562179f57b5d964204593c2e6e1b3e416ea831bdeb509392`
- **Notes**: Evaluated in Milestone 1 and supported via `tools/blender/align_exterior_model.py --source titanic4d` (removing overlapping `stern-wreck` root and exporting uncompressed). Not selected as primary exterior due to missing lifeboats, portholes, railings, and eye-level deckhouse detail.

### 3. Custom Interiors & Interactive Hero Props
- **Source**: Original procedural Blender 5.3.1 scripts in this repository (`tools/blender/build_interiors.py`, `tools/blender/build_hero_props.py`).
- **Assets**: `assets/models/interiors/marconi_room.glb`, `assets/models/props/engine_telegraph.glb`.
- **License**: Project license (original work).

---

## Media & Schematic Diagrams

- `assets/media/blueprints/telegraph_schematic.svg` — Original schematic diagram created for this project illustrating twin Engine Order Telegraph orders and Engine Room acknowledgment loop (modern educational diagram).
- `assets/media/blueprints/welin_davit_schematic.svg` — Original schematic diagram created for this project illustrating Welin quadrant davit double-acting quadrant capacity vs. April 1912 stowed boat load (modern educational diagram).
- `assets/media/blueprints/marconi_wireless_schematic.svg` — Original schematic diagram created for this project illustrating the 5 kW spark-gap transmitter, Silent Cabin acoustic enclosure, and April 14 ice-warning relay flow (modern educational diagram).
- Archival 1912 photographs (`assets/media/archival/`): Milestone 1 uses clean bundled public-domain-style archival illustration cards / verified Wikimedia public-domain photos where downloaded (each entry explicitly labeled as archival 1912 photograph, *Olympic* sister-ship reference, or modern reconstruction in `data/facts.json` and `data/sources.json`).

---

- `assets/media/archival/staircase_clock_plate.svg`: original drawing for this project, after 1911 photographs of *Olympic*'s staircase. No photograph is bundled.
- `assets/media/archival/cafe_parisien_plate.svg`: original drawing for this project, after Robert Welch's 1912 photograph of the café (National Museums NI H1733, public domain on Wikimedia Commons). The photograph is not bundled.
- `assets/media/blueprints/staircase_section.svg` and `cafe_parisien_plan.svg`: original schematic diagrams of the reconstruction. Not to scale.

---

## Audio Assets

- All Milestone 1 audio files in `assets/audio/` (`ocean_wind_loop.wav`, `marconi_room_tone.wav`, `bridge_room_tone.wav`, `footstep_teak_*.wav`, `footstep_steel_*.wav`, `footstep_carpet_*.wav`, `telegraph_bell.wav`, `telegraph_reply.wav`, `door_wood_open.wav`, `ui_chime.wav`, `ui_click.wav`) are deterministically synthesized via `tools/audio/generate_sfx.py` (original project work, zero external licensing restrictions).

## Sky, timber and surface detail

- [Kloofendal 38d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky) by Greg Zaal, sky edits by Jarod Guest, Poly Haven, CC0. Bundled [4K HDR](https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloofendal_38d_partly_cloudy_puresky_4k.hdr) has SHA-256 `257fa01e23f33197156c4d69234a89111b143f747c8f1a356846256b747d150e`. The sky shader reprojects its sun and grades the light for late afternoon.
- [Dark Wood](https://polyhaven.com/a/dark_wood) by Dario Barresi, Dimitrios Savva and Rico Cilliers, Poly Haven, CC0. Bundled [2K diffuse JPEG](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/dark_wood/dark_wood_diff_2k.jpg) has SHA-256 `ff811f97ab46f1148f2753451fd9d64abf0ab9101e85922ed9f45fc3595a3cf2`. Recoloured in the deck shader and applied to the woodwork.
- The project generates the ship fittings, sea texture and contact shading in Blender. The fittings and contact shading use the dimensions of the aligned KantLex model. Rigging, light positions and furnishings are artistic reconstructions.

## Milestone 1.5

The door assemblies, lamps, compass, telegraph scales, tackle and canvas are original procedural reconstructions built with Blender 5.3.1. The raised lettering uses Blender’s built-in font converted to mesh. The project generates the 2K roughness and weave maps with seed 1912 in `build_finishes.py`. The room irradiance and deck contact maps are generated from the project models by `bake_room.py` and `bake_deck_ao.py`. The exterior bake includes the credited KantLex model. The gallery contains in-engine captures using the sky and timber credited above.

## Milestone 2B

The Grand Staircase and Café Parisien interiors, their furniture, carvings, ironwork, clock, wicker and ivy are original procedural reconstructions built with Blender 5.3.1 in `build_grand_staircase.py` and `build_cafe_parisien.py`. The same scripts generate `staircase_floor.png`, `wicker_albedo.png`, `wicker_normal.png` and the two `*_light.png` maps. The oak and floorboards reuse the credited Dark Wood texture. The entrance house and dome on the Boat Deck come from the credited KantLex model. `generate_sfx.py` synthesises the two room tones, the marble footsteps and `ladder_climb.wav` from Milestone 2A.

## Milestone 2C shared finishes

`build_interior_textures.py` generates `sycamore.png`, `tapestry.png`, `silk.png`, `cabin_carpet.png`, `floral.png`, `pattern_tile.png`, `salmon_lino.png`, `boiler_plate.png`, `chequer_plate.png`, `chequer_plate_normal.png`, `coal.png` and `coal_normal.png`. They are original patterns with estimated colours, and copy no historical textile. Mahogany and teak reuse the credited Dark Wood texture.

## Milestone 2C sound

`generate_sfx.py` synthesises `second_class_tone.wav`, `third_class_tone.wav`, `boiler_room_tone.wav`, `footstep_linoleum_1.wav` and `footstep_linoleum_2.wav`. No recording is used.

## Milestone 2C Boiler Room 6

The hull, bunkers, boilers, furnaces, uptakes and passages are original procedural geometry built with Blender 5.3.1 in `build_boiler_room.py`, which also generates `boiler_room_light.png`. No photograph, plan or outside model is bundled.

## Milestone 2C General Room

The third-class General Room, its furniture, piano and clock are original procedural reconstructions built with Blender 5.3.1 in `build_third_class_general_room.py`, after the illustration in *The Shipbuilder*, Midsummer 1911 (Fig. 119, not bundled). The script also draws `general_room_papers.png` and bakes `third_class_general_room_light.png`. The two multilingual notices, three posters, sheet music and newspaper on that sheet are original drawings for this project. They copy no historical notice, poster, tune or newspaper, and the notices are marked as reconstructions.

## Milestone 2C second-class library

The library, its bookcase, carving and promenade are original procedural reconstructions built with Blender 5.3.1 in `build_second_class_library.py`. The same script generates `library_wilton.png`, an original leaf pattern in estimated colours that copies no historical carpet, and `second_class_library_light.png`. The promenade planks reuse the credited Dark Wood texture. The furniture, curtains, lamps and books in `parts_library.py` are original too. That script generates `library_diaper.png`, a lozenge trellis with small stars, and `library_books.png`, a sheet of plain tooled spines without lettering. The curtains reuse `silk.png`. Photographs and a colour print of *Olympic* and *The Shipbuilder* (1911) were consulted for shapes and colours only, and none is included.

## Milestone 2C second-class stateroom

The stateroom and its furniture are original procedural reconstructions built with Blender 5.3.1 in `build_second_class_stateroom.py`, which also bakes `second_class_stateroom_light.png`. Shapes follow the 1911 Bedford Lemere photograph of *Olympic* cabin E89 (Royal Museums Greenwich G10779, listed as public domain on Wikimedia Commons), which was consulted only and is not included. Cloth, carpet and wood reuse textures already credited here.

## Milestone 2C third-class cabin

The cabin, its berths and basin are original procedural reconstructions built with Blender 5.3.1 in `build_third_class_cabin.py`, which also bakes `third_class_cabin_light.png` and draws `third_class_cabin_cloth.png`. Shapes follow the Byron Company photograph of a third-class cabin on *Olympic* (Museum of the City of New York 93.1.1.14036, listed as public domain on Wikimedia Commons), which was consulted only and is not included. The blanket's stripes and White Star Line burgee are drawn for this project and copy no historical blanket.

## Milestone 2C story plates and diagrams

These are original drawings and charts made for this project, each as an SVG with a PNG copy. No photograph, plan or scan is bundled.

- `assets/media/archival/second_class_library_plate.svg`: drawn after Bedford Lemere's photograph of the library aboard *Olympic* (Royal Museums Greenwich G10777, dated 1914 by the museum). It does not show *Titanic*.
- `assets/media/archival/third_class_piano_plate.svg` and `boiler_front_plate.svg`: modern reconstructions of the rooms as built in this project. They copy no historical picture.
- `assets/media/blueprints/second_class_rates.svg`: chart of figures from a White Star rate card for *Olympic* and *Titanic*, dated January 1912 by [GG Archives](https://www.ggarchives.com/OT/Ships/Olympic.html#Rates).
- `assets/media/blueprints/third_class_berths.svg`: chart of figures from Table VI of *The Shipbuilder*, 1911, on [GG Archives](https://www.ggarchives.com/OT/Titanic/25-ImageLibrary/TheShipbuilder-06-PassengerAccommodation.html).
- `assets/media/blueprints/boiler_room_6_plan.svg`: schematic of the room as built in this project. Not to scale.

## People

- `assets/models/people/woman.glb`, `fireman.glb` and their textures: made by `tools/blender/people/build_people.py`. Clothes, hair, tools, textures and movements are original to this project.
- **Body**: base mesh, shape targets, UV map and skeleton weights from [MPFB](https://extensions.blender.org/add-ons/mpfb/) 2.0.18, released as **CC0** by Data Collection AB, Joel Palmius and Jonas Hauquier. The add-on itself is GPL-3.0-or-later and is a build tool only; none of its code is included.
- **Input checksum (SHA-256)**: `add-on-mpfb-v2.0.18.zip`: `c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad`
- The figures are unnamed and representative. No face is modelled on a real person.

## Milestone 3 sound

`generate_sfx.py` synthesises the 28 sounds listed under *Sounds* in section 5 of `docs/MILESTONE_3_PLAN.md`: the Morse key, bells, telephone, watertight door, menu page, piano notes, whistle, voices, crockery, shovel and flag. No recording is used.
