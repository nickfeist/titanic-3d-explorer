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

### 4. Bronze Cherub on the Grand Staircase
- **Source**: [Cherub with Torch Lamp](https://sketchfab.com/3d-models/cherub-with-torch-lamp-d12813a8eb894a79bf71c279c4a8f873) by [robloxdoge479](https://sketchfab.com/robloxdoge479), published 13 September 2025. Its page says that it was made with [Meshy](https://www.meshy.ai)'s AI tools.
- **License**: [Creative Commons Attribution 4.0](https://creativecommons.org/licenses/by/4.0/)
- **Input Checksum (SHA-256)**: `source/model.glb`: `3e7a250ba4c334039ba7a173cbe472260e87e7b4efb3f8962785ecced72a5767` (kept outside the repository, in `third_party_sources/cherub-with-torch-lamp/`; Sketchfab needs a sign-in to download it)
- **Modifications**: `tools/blender/cherub.py` cuts it from 560,864 to about 83,000 triangles, keeping the most in the face, hair and hands, and turns and scales it to fit the 1914 photograph of *Olympic*'s staircase. The square plinth is replaced by an oval plate, and the twisted part of the shaft by a plain one. The flame is a separate glass mesh. The result is `tools/blender/cherub.npz`, built into `assets/models/interiors/grand_staircase.glb`.

---

## Media & Schematic Diagrams

- `assets/media/blueprints/telegraph_schematic.svg` — Original schematic diagram created for this project illustrating twin Engine Order Telegraph orders and Engine Room acknowledgment loop (modern educational diagram).
- `assets/media/blueprints/welin_davit_schematic.svg` — Original schematic diagram created for this project illustrating Welin quadrant davit double-acting quadrant capacity vs. April 1912 stowed boat load (modern educational diagram).
- `assets/media/blueprints/marconi_wireless_schematic.svg` — Original schematic diagram created for this project illustrating the 5 kW spark-gap transmitter, Silent Cabin acoustic enclosure, and April 14 ice-warning relay flow (modern educational diagram).
- Story plates (`assets/media/archival/`): original drawings for this project, not archival photographs. Each story in `data/facts/` captions its plate. Period photographs are listed under *Milestone 3 photographs*.

---

- `assets/media/archival/staircase_clock_plate.svg`: original drawing for this project, after 1911 photographs of *Olympic*'s staircase. No photograph is bundled.
- `assets/media/archival/cafe_parisien_plate.svg`: original drawing for this project, after Robert Welch's 1912 photograph of the café (National Museums NI H1733, public domain on Wikimedia Commons). The drawing contains no photograph. A copy of Welch's picture from another archive is listed under *Milestone 3 photographs*.
- `assets/media/blueprints/staircase_section.svg` and `cafe_parisien_plan.svg`: original schematic diagrams of the reconstruction. Not to scale.

---

## Audio Assets

All 85 WAVs in `assets/audio/` are original procedural audio built by `python3 tools/audio/generate_sfx.py` with the Python standard library. No external recordings are bundled. The sea, wind and room ambiences use stereo layers. Machinery, rigging, footsteps and other close sounds use mono sources. The sounds approximate the materials and spaces on board. They are not archival reconstructions of individual instruments or machines.

## Sky, timber and surface detail

- The day sky and its clouds are computed: `tools/sky/build_sky_textures.py` makes their tables. Until Milestone 4 the game used [Kloofendal 38d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky) by Greg Zaal, sky edits by Jarod Guest, Poly Haven, CC0. It is no longer bundled, but older pictures in `docs/` show it.
- [Dark Wood](https://polyhaven.com/a/dark_wood) by Dario Barresi, Dimitrios Savva and Rico Cilliers, Poly Haven, CC0. Bundled [2K diffuse JPEG](https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/dark_wood/dark_wood_diff_2k.jpg) has SHA-256 `ff811f97ab46f1148f2753451fd9d64abf0ab9101e85922ed9f45fc3595a3cf2`. Recoloured in the deck shader and applied to the woodwork.
- **Night sky:** [Yale Bright Star Catalogue, 5th Revised Edition](http://tdc-www.harvard.edu/catalogs/bsc5.html) (preliminary version) by Dorrit Hoffleit and Wayne H. Warren Jr., Astronomical Data Center, NSSDC/ADC, 1991. Public data. The input `bsc5.dat.gz` (not bundled) has SHA-256 `0471ced07fc241e625613baa689b2fa5f4b59fd733f731003e57d2d436036cdb`. `tools/sky/build_night_sky.py` turns it into `stars.png` and `stars_sea.hdr` for the ship's place on 14 April 1912, adding Mars from the Keplerian elements published by E. M. Standish (JPL). The Milky Way in `stars_milky_way.png` is generated by the same script; no photograph is used.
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

- `assets/models/people/*.glb` (thirteen figures, five of them also without a hat) and their textures: made by `tools/blender/people/build_people.py`. Clothes, hair, tools, textures and movements are original to this project.
- **Body**: base mesh, shape targets, UV map and skeleton weights from [MPFB](https://extensions.blender.org/add-ons/mpfb/) 2.0.18, released as **CC0** by Data Collection AB, Joel Palmius and Jonas Hauquier. The add-on itself is GPL-3.0-or-later and is a build tool only; none of its code is included.
- **Input checksum (SHA-256)**: `add-on-mpfb-v2.0.18.zip`: `c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad`
- The figures are unnamed and representative. No face is modelled on a real person.

## Milestone 3 sound

`generate_sfx.py` synthesises the 28 sounds listed under *Sounds* in section 5 of `docs/MILESTONE_3_PLAN.md`: the Morse key, bells, telephone, watertight door, menu page, piano notes, whistle, voices, crockery, shovel and flag. No recording is used.

## Milestone 3 photographs

Period photographs in `assets/media/photographs/`, linked to stories only by `data/photographs.json`, which also records how each ship was identified. None is colourised, sharpened or AI-altered. The only changes are resizing and conversion to JPEG. The hash is the start of the SHA-256 of the downloaded original.

loc.gov refuses automated reading. For Library of Congress pictures the rights line comes from the copy of its catalogue record on Wikimedia Commons or from the Flickr page linked here. The Greenwich rights line also comes from Commons, which checked it on Flickr in 2014.

| File | Ship | Photographer and date | Archive | Rights | Change | Original |
| --- | --- | --- | --- | --- | --- | --- |
| `titanic_ready_for_launch.jpg` | titanic | Robert Welch, May 1911 | [Library of Congress, 2001704326](https://www.loc.gov/pictures/item/2001704326/) | No known restrictions on reproduction (Library of Congress). Welch died in 1936. | converted to JPEG | `d733c907f3050992` |
| `titanic_afloat_after_launch.jpg` | titanic | Bain News Service, 31 May 1911 | [Library of Congress, 2001704335](https://www.loc.gov/pictures/item/2001704335/) | No known restrictions on reproduction (Library of Congress). | converted to JPEG | `388c4e9bc15d43e9` |
| `titanic_leaving_southampton.jpg` | titanic | Photographer not recorded, 10 April 1912 | [National Maritime Museum, Greenwich](https://www.flickr.com/photos/nationalmaritimemuseum/3837184514/) | No known copyright restrictions (National Maritime Museum on Flickr Commons). | unchanged | `1608cf7662782b08` |
| `titanic_private_promenade.jpg` | titanic | Robert Welch, March 1912 | [Public Record Office of Northern Ireland, D1403/2/033/A](https://www.flickr.com/photos/proni/13603623123/) | No known copyright restrictions (PRONI on Flickr Commons). Welch died in 1936. | unchanged | `e30b9cf80115b465` |
| `titanic_lifeboats_april_15.jpg` | titanic | Bain News Service, perhaps after J. W. Barker, 15 April 1912 | [Library of Congress, 2014691299](https://www.loc.gov/pictures/item/2014691299/) | No known restrictions on publication (Library of Congress). | unchanged | `d12f3eae266d435a` |
| `titanic_leaving_belfast_stern.jpg` | titanic | Robert Welch, 2 April 1912 | [Public Record Office of Northern Ireland, D1403/2/029/A](https://www.flickr.com/photos/proni/13582351995/) | No known copyright restrictions (PRONI on Flickr Commons). Welch died in 1936. | unchanged | `76c40a779b82e46f` |
| `titanic_first_class_bedroom.jpg` | titanic | Robert Welch, March 1912 | [Public Record Office of Northern Ireland, D1403/2/031/A](https://www.flickr.com/photos/proni/13603621823/) | No known copyright restrictions (PRONI on Flickr Commons). Welch died in 1936. | unchanged | `ac142be4a59f7217` |
| `titanic_cafe_parisien.jpg` | titanic | Robert Welch, March 1912 | [Public Record Office of Northern Ireland, D1403/2/032/A](https://www.flickr.com/photos/proni/13603621933/) | No known copyright restrictions (PRONI on Flickr Commons). Welch died in 1936. | unchanged | `d555c498f7bf32d3` |
| `olympic_titanic_on_slipways.jpg` | both | Robert Welch, October 1910 | [Library of Congress, 2002721382](https://www.loc.gov/pictures/item/2002721382/) | No known restrictions on publication (Library of Congress). Welch died in 1936. | unchanged | `607dea6eb6e45050` |
| `belfast_slipway_uncertain.jpg` | uncertain | Photographer not recorded, About 1910 to 1911 | [National Library of Ireland](https://www.flickr.com/photos/nlireland/18073561205/) | No known copyright restrictions (National Library of Ireland on Flickr Commons). | unchanged | `561edafbae629aab` |
| `olympic_fore_deck_crows_nest.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, 2002721352](https://www.loc.gov/pictures/item/2002721352/) | No known restrictions on publication (Library of Congress). Rau died in 1920. | unchanged | `fcf0aedb152a362e` |
| `olympic_propellers.jpg` | olympic | Photographer not recorded, Probably January 1924 | [Library of Congress, lot 6668, no. 17](https://www.flickr.com/photos/127906254@N06/27899466655/) | Public Domain Mark (National Museum of the U.S. Navy); original in the Library of Congress. | resized to 2048 px | `50c3c19abb2466d6` |
| `olympic_rudder.jpg` | olympic | Photographer not recorded, About 1911 | [Library of Congress, lot 6668, no. 4](https://www.flickr.com/photos/127906254@N06/27620990280/) | Public Domain Mark (National Museum of the U.S. Navy); original in the Library of Congress. | resized to 2048 px | `a970be84fd96817d` |
| `olympic_grand_staircase.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, 2002721297](https://www.loc.gov/pictures/item/2002721297/) | No known restrictions on publication (Library of Congress). Rau died in 1920. | resized to 2048 px | `6804857d2aaf76f1` |
| `olympic_staircase_dome.jpg` | olympic | William H. Rau, 1911 | [Library of Congress, 2002721350](https://www.loc.gov/pictures/item/2002721350/) | No known restrictions on publication (Library of Congress). Rau died in 1920. | converted to JPEG | `fab700b203e31989` |
| `olympic_reception_room.jpg` | olympic | William H. Rau, 1911 | [Library of Congress, 2002721353](https://www.loc.gov/pictures/item/2002721353/) | No known restrictions on publication (Library of Congress). Rau died in 1920. | unchanged | `e07b946c54b571fb` |
| `olympic_second_class_library.jpg` | olympic | Bain News Service, About 1911 | [Library of Congress, lot 11261, no. 3](https://www.flickr.com/photos/127906254@N06/30556329924/) | Public Domain Mark (National Museum of the U.S. Navy); original in the Library of Congress. | resized to 2048 px | `85174a01aeabbe97` |
| `olympic_boilers.jpg` | olympic | Robert Welch, 1910 or 1911 | [J. Bernard Walker, An Unsinkable Titanic, 1912, page 111](https://archive.org/details/unsinkabletitani00walkrich) | Not in copyright (Internet Archive). Welch died in 1936. | resized to 2048 px | `32f1adbfa1133e97` |
| `olympic_boiler_lifted_aboard.jpg` | olympic | Robert Welch, 9 November 1910 | [The Shipbuilder, Midsummer 1911, figure 41](https://archive.org/details/the_shipbuilder_special_numbers_images_201909) | Public Domain Mark (Internet Archive). Welch died in 1936. | resized to 2048 px | `41025996773502b0` |
| `olympic_after_decks.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, 2002721357](https://www.loc.gov/pictures/item/2002721357/) | No known restrictions on publication (Library of Congress). Rau died in 1920. | unchanged | `d3851eced032cefe` |
| `olympic_boat_deck.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, cph.3a27612](https://commons.wikimedia.org/wiki/File:Wrau-olympic-deck.jpg) | Out of copyright: Rau died in 1920 (public domain on Wikimedia Commons). | resized to 2048 px | `381997b42ea86304` |
| `olympic_gymnasium.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, cph.3a27619](https://commons.wikimedia.org/wiki/File:Wrau-olympic-gymnasium.jpg) | Out of copyright: Rau died in 1920 (public domain on Wikimedia Commons). | resized to 2048 px | `fbe41900c65b77f8` |
| `olympic_verandah_cafe.jpg` | olympic | Underwood & Underwood, About 1911 | [Library of Congress, 96503948](https://www.loc.gov/pictures/item/96503948/) | No known restrictions on publication (Library of Congress). | resized to 2048 px | `d71582bfac75b292` |
| `olympic_dining_saloon.jpg` | olympic | Bain News Service, 1911 | [Library of Congress, 90707556](https://www.loc.gov/pictures/item/90707556/) | No known restrictions on publication (Library of Congress). | converted to JPEG | `e2b9c6541cf7fcf8` |
| `olympic_reading_room.jpg` | olympic | William H. Rau, June 1911 | [Library of Congress, cph.3a27610](https://commons.wikimedia.org/wiki/File:Wrau-olympic-reading-room.jpg) | Out of copyright: Rau died in 1920 (public domain on Wikimedia Commons). | resized to 2048 px | `5b4cf431cf086fd4` |
| `olympic_smoking_room.jpg` | olympic | William H. Rau, 1911 | [Library of Congress, cph.3a27621](https://commons.wikimedia.org/wiki/File:First_Class_Smoking_Room_Olympic.jpg) | Out of copyright: Rau died in 1920 (public domain on Wikimedia Commons). | resized to 2048 px | `a46ac95ac92a52fa` |
| `titanic_swimming_bath.jpg` | titanic | Francis Browne, April 1912 | [Spaarnestad Photo, SFA022806878](https://commons.wikimedia.org/wiki/File:Scheepvaart,_scheepsrampen,_SFA022806878.jpg) | Public domain in the United States (published before 1931). Browne died in 1960, so it may be in copyright until the end of 2030 where the term is life plus 70 years, as in the UK and EU. | resized to 2048 px | `166583a8e9aa3117` |
| `olympic_swimming_bath.jpg` | olympic | Photographer not recorded, 1911 | [J. Bernard Walker, An Unsinkable Titanic, 1912](https://commons.wikimedia.org/wiki/File:Swimming_pool_of_the_RMS_Olympic.jpg) | Public domain: published in 1912, and the book's author died in 1928 (Wikimedia Commons). | unchanged | `92c34e38096b2416` |

## Milestone 3 staircase and second-class stories

`dome_ironwork`, `dome_over_seven_decks`, `lowest_fares`, `first_class_stair_access`, `survival_chart` and `survival_table` in `assets/media/blueprints/` are original drawings for this project (SVG and PNG). `dome_ironwork` is a sketch after William H. Rau's 1911 photograph of *Olympic* (Library of Congress 2002721350, no known restrictions). Their figures come from the 1912 inquiries and from *The Shipbuilder* and White Star's brochure of 1911.

## Milestone 3 third class

- `assets/media/archival/third_class_gate_plate.svg`: original modern reconstruction after Edward Wilding's testimony to the British inquiry, 1912. It copies no historical picture.
- `assets/media/blueprints/third_class_ways_up.svg`: original diagram of the routes described in the British inquiry's report, 1912. Not to scale.
- The piano plays the first eight bars of "Home, Sweet Home" by Henry Bishop (1786 to 1855), used in his opera *Clari* in 1823. The notes follow song 11 of *I Hear America Singing* (C. C. Birchard & Company, Boston, 1917), listed as public domain on [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:11_Home_Sweet_Home.png), moved from E flat to C. No recording or scan is included.

## Milestone 3 Crow's Nest

- `assets/models/props/lookout_bell.glb`: original model for this project, built by `tools/blender/build_lookout_bell.py`. The shapes and sizes are estimates, and no maker's name is shown.
- `lookout_cage_plate` and `lookout_bell_plate` in `assets/media/archival/`, and `lookout_watches` and `lookout_signal` in `assets/media/blueprints/`: original modern drawings (SVG and PNG), after testimony and the report of the British inquiry, 1912. They copy no historical picture.

## Milestone 3 Boat Deck and stern stories

`third_class_open_deck_section`, `third_class_open_deck_plan`, `propellers_titanic_1912`, `centre_propeller_blades`, `whistle_set`, `whistle_funnels`, `gymnasium_machines` and `exercise_spaces` in `assets/media/blueprints/` are original drawings for this project (SVG and PNG). `welin_davit_schematic` was redrawn with corrected figures, and `welin_davits_plate` was relabelled. `whistle_set` is a simplified sketch after Fig. 71 in *The Shipbuilder* (1911). The propeller sizes and blade counts are Harland & Wolff's figures as published by Mark Chirnside. Other figures come from the 1912 British inquiry and *The Shipbuilder*.

## Milestone 3 Boiler Room

- `assets/media/archival/watertight_door_plate.svg`: original modern drawing after the British inquiry's report, 1912, and figure 21 of *The Shipbuilder*, 1911. It copies no historical picture.
- `assets/media/blueprints/watertight_bulkheads.svg`: original diagram of the table "Watertight compartments" in the British inquiry's report, 1912. Heights are not to scale.

## Milestone 3 café menus

- `assets/media/archival/three_menus_plate.svg` and `assets/media/blueprints/dining_saloons_by_class.svg` (with their PNG copies): original modern drawings for this project. They copy the dishes' names, not the look of any card.
- The menu pages in `scripts/interactions/mini_interactions/period_menu.gd` are typed from photographs of three cards dated 14 April 1912, listed as sources in `data/sources/cafe_parisien.json`. No scan, emblem or picture from a card is included, because no clear rights record was found for the scans of the second- and third-class cards.

## Milestone 3 — bridge and promenade stories (M3-F12)

All eight pictures are modern, simplified drawings made for this project in SVG, with PNG copies. None is a photograph or a builder's plan, and none is to scale.

- `assets/media/archival/bridge_telegraph_plate.svg` and `assets/media/blueprints/telegraph_schematic.svg`: redrawn. The maker's name, the "6 decks" label and the wording "archival" are gone, because no source we opened supports them.
- `assets/media/blueprints/helm_order_1912.svg`: after *A Note on Helm Orders after the Coming of Steam* (Journal of Navigation, 2013) and the British inquiry's report.
- `assets/media/blueprints/steering_gear_side.svg`: after the British inquiry's report and *The Shipbuilder* (1911).
- `assets/media/blueprints/bridge_watch_rota.svg` and `bridge_evening_timeline.svg`: from testimony to the British inquiry.
- `assets/media/blueprints/a_deck_screen_side.svg`: the length is from the British inquiry's report. The number of windows and posts is not evidence.
- `assets/media/blueprints/a_deck_boat_4.svg`: after Charles Lightoller's testimony. The figures and davit are only symbols.

## Milestone 3 fourth funnel

- `assets/models/props/fourth_funnel_cutaway.glb` is built with Blender 5.3.1 in `build_fourth_funnel.py`. Its outer plating is cut from this project's `Funnel4` mesh, which comes from the KantLex exterior model (MIT, listed above). Everything inside is an original reconstruction.
- `assets/media/blueprints/fourth_funnel_section.svg` and `assets/media/archival/fourth_funnel_plate.svg`: original modern drawings, after the text of *The Shipbuilder*, June 1911. Not to scale. No plan or photograph is copied.

## Milestone 3 Marconi Room

- `morse_key_plate` and `marconi_cabin_plate` in `assets/media/archival/`, and `marconi_distress_signs` and `marconi_wireless_schematic` in `assets/media/blueprints/`: original modern drawings for this project (SVG and PNG). `marconi_cabin_plate` and `marconi_wireless_schematic` replace earlier drawings of the same names. The two plates show this project's own model and copy no historical picture. The figures come from the 1912 British inquiry, and the code from ITU-R M.1677-1.

## Milestone 3 bow stories

`centre_anchor_parts`, `centre_anchor_stowage`, `riveted_seam`, `rivet_question`, `mail_hatch_section` and `mail_sacks_loaded` in `assets/media/blueprints/` are original drawings for this project (SVG and PNG). They copy no historical picture. Their figures come from *The Shipbuilder* (1911), the 1912 British inquiry, the Black Country Living Museum, NIST report 6118 (1998), press reports of 2008 and GG Archives.

## Milestone 3 everyday props

The props in `assets/models/props/life/` and `scenes/props/life/` are original work for this project, built with Blender 5.3.1 by `build_life_props.py`. Their patterns and printed matter come from `life_textures.py`. The newspaper has no real title, date or news, and no pattern or print copies a historical one.

## Milestone 4 fonts

From [Google Fonts](https://github.com/google/fonts/tree/main/ofl), downloaded on 25 December 2026 with the user's approval. Files are unchanged. All three use the [SIL Open Font License 1.1](https://openfontlicense.org), which is also named inside each file.

| File in `assets/ui/fonts/` | Copyright | SHA-256 |
| --- | --- | --- |
| `LibreCaslonDisplay-Regular.ttf` | 2012 The Libre Caslon Display Authors | `2340c497181e9446fcbb235e1c3780558dc62879ffe0ef47906d3f7f35cf5f35` |
| `LibreCaslonText-Variable.ttf` | 2020 The Libre Caslon Text Project Authors | `c11809dbfd5445886293d89b32bfc2584075c80e77750cf1c284113e36b8b3f4` |
| `LibreFranklin-Variable.ttf` | 2020 The Libre Franklin Project Authors | `2329f394b10ed1c71107df20fddc11e2bb1b68c1ecbb385f975b36fd64a971f8` |

## Milestone 4 album prints

`tools/ui/build_album.gd` makes the small pictures in `assets/ui/album/` for the Captain's Log. Each is a smaller copy, 760 px at most, of a photograph listed under *Milestone 3 photographs* or of a drawing made for this project. Nothing else is changed.

## Swimming bath

- `assets/models/interiors/swimming_bath.glb`, its light map, `pool_tile.png` and `bath_floor.png`: original work for this project, built by `tools/blender/build_swimming_bath.py` and `build_interior_textures.py`. Photographs were studied, and none is used in the model or its textures. Two are in the album, listed under *Milestone 3 photographs*. See [docs/SWIMMING_BATH.md](../docs/SWIMMING_BATH.md).
- `swimming_bath_section_plate`, `gracie_sunday_plate` and `deck_door_key_plate` in `assets/media/archival/`, and `swimming_bath_plan`, `gracie_way_down` and `swimming_bath_doors_plan` in `assets/media/blueprints/`: original modern drawings (SVG and PNG). They copy no historical picture.
- `assets/audio/swimming_bath_tone.wav`: synthetic, from `tools/audio/generate_sfx.py`.
