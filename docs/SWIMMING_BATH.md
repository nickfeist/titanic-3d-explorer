# The first-class swimming bath

What is known about *Titanic*'s swimming bath, where each part of the room comes from, and what is an estimate. The room is `swimming_bath`, built by [build_swimming_bath.py](../tools/blender/build_swimming_bath.py) after Milestone 4.

## What is known

- **Place.** Starboard side of F-Deck, immediately forward of the Turkish baths (*The Shipbuilder*, 1911). The deck plan puts it over Boiler Room 5, between two watertight bulkheads, with its door from the passage in the after wall.
- **Use.** First class only. A modern website gives women's hours as 10 to 1 and men's as 2 to 6, for one shilling or 25 cents, and says that men swam free from 6 to 9 in the morning. It names no source, and we found no notice or ticket from the ship that confirms it.
- **People.** Archibald Gracie swam here before breakfast on 14 April 1912. Joseph Wheat closed the two watertight doors beside the baths after the collision. No passenger other than Gracie is named in the room's stories.
- **Now.** The room has not been explored on the wreck, according to the same website.

## Sources

| Source | Used for |
| --- | --- |
| [*The Shipbuilder*, 1911](https://www.encyclopedia-titanica.org/passenger-accommodation.html) | Place and size: 30 by 14 feet. It describes *Olympic* and *Titanic* together |
| [Tracing of Plate V, F-Deck](https://github.com/hanscanonico/sinking_ship) | Thirteen boxes, two showers aft of them, the stair, the ash-ejector trunk and the door. The plate draws *Olympic*, and the tracing is modern |
| [Francis Browne's photograph](https://commons.wikimedia.org/wiki/File:Scheepvaart,_scheepsrampen,_SFA022806878.jpg), April 1912 | ***Titanic*'s own bath**, dry, looking forward. The main source for the look of the room |
| [Photograph of *Olympic*'s bath](https://commons.wikimedia.org/wiki/File:Swimming_pool_of_the_RMS_Olympic.jpg), published 1912 | The bath full: floor pattern, lamp holders, the clock and the sign |
| [Colour drawing by the White Star Line](https://commons.wikimedia.org/wiki/File:Olympic_%26_Titanic_1st_Class_Pool_Drawing.jpg), about 1911 | Hints for the colours of the rail, frieze and costumes |
| [Gracie, *The Truth about the Titanic*](https://www.gutenberg.org/ebooks/67584), 1913 | His swim, the attendant and the "six-foot deep tank" |
| Wheat's testimony, [day 9](https://www.titanicinquiry.org/BOTInq/BOTInq09Wheat01.php) and [day 11](https://www.titanicinquiry.org/BOTInq/BOTInq11Wheat01.php) | The two doors on F-Deck |
| [Titanic Pages](https://www.titanicpages.com/swimmingpool) and an [Encyclopedia Titanica thread](https://www.encyclopedia-titanica.org/community/threads/the-swimming-bath.17585/) | Hours, price, the sprays, how the bath was filled, and the arguments below |

## Where each part comes from

| Part | Basis |
| --- | --- |
| Bath, 9.144 × 4.267 m | *The Shipbuilder* |
| Depth forward, 4 feet 5½ inches | The sign in *Olympic*'s photograph |
| Dark doors in white posts, columns with black feet, riveted girder | *Titanic*'s photograph |
| Teak-topped handrail with two white rails, dark coping, plain wall above a ledge, white tiles | *Titanic*'s photograph |
| Four dark lines on the bottom, scale in feet, perforated pipe, stair in the forward starboard corner | *Titanic*'s photograph |
| Stiffened bulkhead, deep frames with curved knees, bare bulbs, hooks | *Titanic*'s photograph |
| Thirteen boxes, two showers, trunk, door aft | The plan |
| Hexagon floor, porcelain lamp holders, clock, sign | *Olympic*'s photograph |
| Salt and fresh water to the showers | Historians in the thread |

## Estimates

- **Height above the sea:** the floor is 1.2 m above the waterline, from the deck heights in the outside model. The bottom of the bath is therefore 0.85 to 1.12 m below the sea outside. `hollow` on `ocean_surface.gd` keeps the drawn sea out of it.
- **Every other size:** room 14.5 × 8.08 m, height 2.55 m, box pitch 0.893 m, depth aft 5 feet 4 inches (1.63 m), the walks and the rail.
- **Six portholes.** No photograph shows them all. They are 1.83 m apart, one in each second frame space, while the outside model has an even row about 2.2 m apart and a little lower.
- **Colours:** blue and white floor, blue frieze and red-brown teak. All the photographs are black and white.
- **Inside the boxes, the showers, the shelves and the after wall.** No picture shows them.
- **Clock and sign.** They are *Olympic*'s. *Titanic*'s photograph shows only a round fitting on a dark panel there.
- **People and belongings.** An attendant and one passenger by day, and nobody at night, because the hours that we have end at 6 pm. We found no bather's figure to copy, so nobody is in the water.

## Disputed

- **Size.** 30 × 14 feet in 1911; the tracing measures about 32½ × 13; one historian quotes a nominal 33½ × 15; a newspaper of 1911 gave 33 × 17.
- **Heating.** Gracie calls the water heated. A historian who looked for the heating plant found none documented. The room shows no heater, and the map does not say "heated".
- **Floor.** Later accounts call it blue and white linoleum tile. It may have been another sheet material.

## How it is built

- **Water:** `scripts/world/pool_water.gd` and `assets/materials/pool_water.gdshader`: refraction, colour by depth, moving light on the tiles and reflections. It rests with reduced motion on.
- **Light:** ten lamps and the daylight from six ports are baked by the builder, as in every room. After running it, also run `life_light.py -- swimming_bath` and `people/build_light_grids.py -- swimming_bath`, then import.
- **Door:** the after door of the first-class entrance house on the Boat Deck is a **tour shortcut**, marked as one. Passengers came down the forward Grand Staircase to F-Deck.
- **Sound:** `gen_swimming_bath_tone()` in `tools/audio/generate_sfx.py`, all synthetic.
- **Checks:** `tests/m2c/swimming_bath.gd` (the room), `tests/m3/swimming_bath.gd` (stories) and `tests/m3/life_swimming_bath.gd` (people).

- **Speed:** 8.3 to 11.5 ms a frame at 1920 × 1080 on High in the editor build (Apple M6, `tests/time_views.gd -- --only=swimming_bath`, 25 December 2026). The limit is 16.7 ms. No release build has been timed.

## The photographs

Both photographs are in the album, listed in `data/photographs.json`. *Olympic*'s is out of copyright. Browne's is public domain in the United States, but he died in 1960, so it may be in copyright in the UK and EU until the end of 2030. Milestone 3 left his pictures out for that reason. The user asked for this one on 25 December 2026 and, told of the rights, chose to keep it. That decision covers this picture only. Settle its rights before publishing the game there, or remove its record, its file and its line in `assets/ATTRIBUTION.md`, then rebuild the album.
