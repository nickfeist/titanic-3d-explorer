# Known issues

What is wrong, uncertain or unchecked at the end of Milestone 3 (24 December 2026). No issue here stops a visit: every story, activity, route and room can be reached and finished.

When you fix one, delete its row. Add new ones with the place, the time of day and what you saw.

## To decide

| Issue | Detail | Suggestion |
| --- | --- | --- |
| **The stern flag is wrong** | It is plain red with no Union, which is not a British ensign, and it flies at night. It is 3.2 × 1.6 m, and the likely size is 4.57 × 2.29 m. | Fly a Blue Ensign by day and leave the staff bare at night. See the [evidence](milestone-3/handoffs/F23b.md#the-stern-ensign). |
| **No evening clothes** | People wear the same clothes by day and at about 10:20 pm. | Evening dress needs new figures. |
| **Two date and time styles** | "April 14, 1912" and "14 April 1912"; "9:30 pm" and "9.40 p.m.". Some are drawn into pictures. | Choose one style, then redraw those pictures. |
| **Doubtful photographs left out** | Their rights or origins are unclear, so there is no Marconi Room photograph. | Decide on each one listed in [F24](milestone-3/handoffs/F24.md). |

## Seen in the game

| Place | Issue |
| --- | --- |
| Boiler Room 6 | A faint blue tint may show on the boilers for a moment on arrival. It was much stronger before Milestone 3's final checks. |
| Boiler Room 6 | While the watertight door moves, its racks slide past pinions that do not turn. |
| Fourth funnel | The ship's guy wires cross in front of the open section. They do not hide its labels. |
| Aft well-deck stairs | A visitor passes very close to the end of the visible handrail. |
| Rooms with loose props | A prop on a sharp edge of light can look slightly too bright or too dark. |
| Seated people | Their knees reach a little past their solid box, so a visitor can come very close to them. |
| Photograph viewer | The Southampton picture is only 500 × 333, so it is soft in full screen. |
| Whole game | Orbit, zoom and activity keys cannot be changed yet. Remappable keys are planned for Milestone 4. |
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
| Passages between decks | Short cuts through doors | The real stairs are not built |

Room sizes, colours and furniture that are estimates are listed in the [Milestone 2C estimates](milestone-2c/ESTIMATES.md).

## Not checked

- **Sound:** nobody has judged the new sounds by ear. The voices are the least certain. There is a [listening list](M3_BENCHMARK.md#for-the-owners-ears).
- **Playing by hand:** no full playthrough of the release build has been recorded, and the guide pointer has not been tried with a mouse.
- **Other computers:** speed was measured on one Mac (Apple M6, 1920 × 1080).
- **Photograph pages:** [12 pages](M3_BENCHMARK.md#not-verified) refuse automated checks. A person should confirm each picture and its rights.
- **Sources:** some were not opened a second time in the final review, including the menu cards, the cargo list and most room tables. [F23b](milestone-3/handoffs/F23b.md#not-checked-again) has the full list.

## Reported by the user on 24 December 2026

Being fixed in [Milestone 4](MILESTONE_4_PLAN.md), parts G1 to G7.

| Place | Issue |
| --- | --- |
| Deck chairs | They are not solid, so a visitor can walk through them |
| Lifeboats | The standard boats are shorter than the real ones, so their falls slant about 25 degrees |
| On-screen display and activities | Still look like a web game. To be redesigned in part U5 |
| Grand Staircase | Worst frame on entering rose from 21 to 41 ms with part 11 (one run). To be looked at in part 19 |
| Second-Class Stateroom | The mirror looks blank. To be looked at in part 19 |
| Hull | Two spots at the ship's ends where black and red plates overlap by up to 3 mm may flicker. `find_clipping.py` counts 70 against a limit of 68; the saved `clipping.json` still says 68 |
| Hull, starboard bow | A thin white bar hangs over the gilt line near z -95 |
| Title screen | A cross-fade draws the ship twice: about 54 frames a second for 2.4 s. For part 19 |
