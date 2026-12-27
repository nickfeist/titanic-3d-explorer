# Known issues

What is wrong, uncertain or unchecked at the end of Milestone 4 (25 December 2026). No issue here stops a visit: every story, activity, route and room can be reached and finished.

When you fix one, delete its row. Add new ones with the place, the time of day and what you saw.

## To decide

| Issue | Detail | Suggestion |
| --- | --- | --- |
| **No evening clothes** | People wear the same clothes by day and at about 10:20 pm. | Evening dress needs new figures. |
| **Two date and time styles** | "April 14, 1912" and "14 April 1912"; "9:30 pm" and "9.40 p.m.". Some are drawn into pictures. | Choose one style, then redraw those pictures. |
| **Rights of one photograph** | Browne's picture of the swimming bath may be in copyright in the UK and EU until the end of 2030. | Settle it before publishing there, or [take it out](SWIMMING_BATH.md#the-photographs). |
| **Doubtful photographs left out** | Their rights or origins are unclear, so there is no Marconi Room photograph. | Decide on each one listed in [F24](milestone-3/handoffs/F24.md). |

## Seen in the game

| Place | Issue |
| --- | --- |
| Swimming bath | Its six portholes are 1.83 m apart. The ports on the hull outside are about 2.2 m apart and a little lower. |
| Swimming bath | It has not been timed in a release build. |
| Boiler Room 6 | A faint blue tint may show on the boilers for a moment on arrival. It was much stronger before Milestone 3's final checks. |
| Fourth funnel | The ship's guy wires cross in front of the open section. They do not hide its labels. |
| Aft well-deck stairs | A visitor passes very close to the end of the visible handrail. |
| Rooms with loose props | A prop on a sharp edge of light can look slightly too bright or too dark. |
| Seated people | Their knees reach a little past their solid box, so a visitor can come very close to them. |
| Photograph viewer | The Southampton picture is only 500 × 333, so it is soft in full screen. |
| First start | On a new computer, or after an update of the game or macOS, the title takes about 12 seconds, and the progress line stands still for 5 of them. Some doors take 1 to 2 seconds the first time. A copy run from source, or built without Apple's Metal toolchain, takes about 55 seconds. |
| Title | One of the three cross-fades runs below 60 FPS (see the [benchmark](M4_BENCHMARK.md)). The picture that fades out is drawn at half resolution, so it looks a little soft. |
| Very large screens | Full screen at 7680 × 2160 runs at about 13 FPS at `ULTRA` unless a lower resolution or a narrower shape is chosen (see the [benchmark](M4_BENCHMARK.md#very-large-screens)). |
| Title to ship | One frame of up to 53 ms as the title gives way to the ship. |
| Second-Class Stateroom | The mirror is dark, tinted glass, but shows no reflection of the room. |
| Hull | Two spots at the ship's ends where black and red plates overlap by up to 3 mm may flicker. `find_clipping.py` counts 70 against a limit of 68; the saved `clipping.json` still says 68. Rebuilding the exterior does not cure it. |
| Hull, starboard bow | A thin white bar hangs over the gilt line near z -95. Needs the exterior rebuilt. |
| Ship view from high abeam, day | The far end of the smoke breaks into faint upright streaks. |
| Staircase windows | Fittings on the deck outside do not take the baked bounced light. Lamp fittings and glass do not take it anywhere. |
| Deck lamps | The side lights do not tint the water. Lamps over doors cast no shadows. |
| Windows of rooms | The ship's own wash does not show on the sea outside. |
| People, close to | Hat ribbons and men's coats do not move in the wind. Collars and lapels are coarse from one metre. Lamp shadows on faces have ragged edges at night. |
| Whole game | Forcing the game to quit printed a small memory-leak warning. Memory settles during play. |

The Crow's Nest and the third-class cabin have no people. This is deliberate.

## Where the ship differs from the evidence

| Part | In the game | Evidence |
| --- | --- | --- |
| Centre propeller | Four blades | The builder's records say three |
| Whistles | On three funnels | The inquiry report lists two |
| Bow anchor | About 12 ft long, too far aft, with no crane or well | 18 ft 6 in, with a crane and a well |
| Forward well deck | Four cranes | Two |
| Gymnasium house | Shorter than 44 ft | 44 ft |
| Engine telegraphs | One, beside the wheelhouse, marked "Chadburn" | Several, in front of it. The maker is not confirmed |
| A-Deck screen | A plain wall on the inside | It had windows |
| Watertight door | Two racks | A 1911 photograph shows one |
| Side lights, masthead lights and wall lamps | Places partly estimated; no stern light | No plan in the repository shows them |
| Smoke, steam, gulls | Amount, colour and places are estimates | No source |
| Passages between decks | Short cuts through doors | The real stairs are not built |

Room sizes, colours and furniture that are estimates are listed in the [Milestone 2C estimates](milestone-2c/ESTIMATES.md).

## Not checked

- **Sound:** the revised mix has been sampled from Godot’s headless mixer. A listening pass on speakers and headphones in the packaged game remains, especially for the synthetic crowd in the café and third-class General Room. There is a [listening list](M3_BENCHMARK.md#for-the-owners-ears).
- **Movement:** nobody has felt the walk, the camera flights or the ship's slow motion by hand.
- **Controller:** the buttons were tested with made-up input only, never with a real controller.
- **Playing by hand:** no full playthrough of the release build has been recorded, the path on the floor has not been followed with a mouse, and no new visitor has been watched on the short tour.
- **Quality levels:** only `HIGH` was timed in the release build. The others were timed in the editor build.
- **Skylights:** the two lit skylights of the source model were never judged by eye.
- **Other computers:** speed was measured on one Mac (Apple M6, 1920 × 1080).
- **Photograph pages:** [12 pages](M3_BENCHMARK.md#not-verified) refuse automated checks. A person should confirm each picture and its rights.
- **Sources:** some were not opened a second time in the final review, including the menu cards, the cargo list and most room tables. [F23b](milestone-3/handoffs/F23b.md#not-checked-again) has the full list.
