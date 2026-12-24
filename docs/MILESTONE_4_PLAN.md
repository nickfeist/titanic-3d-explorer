# Milestone 4 plan: make it look like a big-studio game

Goal: every view of the ship should hold up beside a modern big-budget game, and still run at 60 FPS or better on the Apple M6. Written 24 December 2026 from `main` at `e29d95f`.

Work follows [`run-milestone`](../.agents/skills/run-milestone/SKILL.md). Agents read their brief, not this plan.

## What holds the picture back today

Seen in fresh captures from this commit, worst first.

| Weakness | Where it shows | Answer |
| --- | --- | --- |
| The sea is three sine waves and a repeating texture. It streaks at a distance and has no whitecaps | Every outdoor view | Part 01 |
| The ship floats on the sea without pushing it: a thin foam line, no bow wave or spray | Orbit, bow, stern | Part 05 |
| Parts cut into each other: Funnel 4's pipes pass through its casing and end in mid-air, benches stand inside other benches, life preservers pass through rails. **Reported by the user** | Boat Deck, well decks, stern | Parts G1, G2 |
| Deck objects are coarse: life preservers are 32 straight blocks, dials have corners, benches, deck chairs, vents, railings, cranes and lifeboats are plain shapes. **Reported by the user** | Every deck | Parts G3 to G7 |
| The menus look like a web game: bordered cards, pill buttons, a default font, long lists, hints that never leave. **Reported by the user** | Every menu and the walking view | Parts U1 to U5 |
| Anything in shade is flat grey: promenade ceiling, deckhouse sides, under boats | Every deck | Part 08 |
| Hull, deckhouses and funnels are plain colour, and funnels are too orange | Orbit, well decks | Part 06 |
| Windows are flat teal by day and flat yellow by night | Every deckhouse | Part 07 |
| Stars are blurred dots at random. Night is an even blue, and the horizon is a hard line | Every night view | Parts 02, 03 |
| The sky is a still photograph | Every day view | Part 02 |
| No light in the air: no shafts, haze, mist or dust | Rooms, lamps, boiler room | Parts 04, 11 |
| Lamps cast no shadows | Night decks | Part 10 |
| The camera is a fixed box on rails. The ship never moves | Everywhere | Part 13 |

**Frame budget.** The slowest view now takes 12.5 ms at the 95th percentile, and the GPU about 10 ms. The limit is 16.7 ms. All new effects together may add 4 ms outdoors and 3 ms in rooms. Part 19 also aims to win time back.

## Decisions

| # | Decision | Answer |
| --- | --- | --- |
| 1 | Stop for approval after the first look? | **No. The user said on 24 December 2026 to keep going.** The orchestrator judges the look and shows it at the end |
| 2 | Download the Yale Bright Star Catalogue (`bsc5.dat.gz`, 590 KB, tdc-www.harvard.edu) | **Approved 24 December 2026.** The user also approved Libre Caslon Display, Libre Caslon Text and Libre Franklin (416 KB, Google Fonts) on 25 December. No other download is approved |
| 3 | History faults to fix | **Stern flag only.** Evening clothes stay on the known issues list |
| 4 | Branches | Local `milestone-4` and part branches. Pushing, pull requests and merging into `main` need the user's own yes |
| 5 | Models | Haiku, Sonnet and Opus. Nothing dearer |
| 7 | Interface | **A full redesign, asked for by the user:** a modern menu system in keeping with 1912 |
| 6 | Night | Moonless, as the witnesses said. Starlight and ship's lamps only, but a visitor must still see the way |

## Shared rules

- `AGENTS.md`, [EFFECT_BRIEF](milestone-4/EFFECT_BRIEF.md) for parts seen on the ship, [GEOMETRY_BRIEF](milestone-4/GEOMETRY_BRIEF.md) for models, [UI_BRIEF](milestone-4/UI_BRIEF.md) for the interface, [SYSTEM_BRIEF](milestone-4/SYSTEM_BRIEF.md) for camera, sound, menus and tools.
- Part 00 adds the slots that let later parts work without sharing files. If a part needs a shared file changed, it reports that instead.
- Every effect has a cheaper form at lower quality levels, and stands still with reduced motion.
- Locks: `/tmp/titanic-m3-test.lock` and `/tmp/titanic-m3-gpu.lock`, as before.

## Parts

In order of effect on the picture, so that stopping early still leaves a finished game. Levels: 2 is Sonnet, 3 is Opus. The four numbers score openness, cost of a mistake, who catches it, and how much must be held in mind.

| Part | Result | Needs | Files it owns | Level and score | Steps | Check | Taken by |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **00 Groundwork** | Quality levels, a day/night signal, a hook for exterior finishes, hero views, one-command contact sheets, a quick timing tool | none | `scripts/autoload/graphics_quality.gd`, `exterior_finishes.gd`, slots in `atmosphere_controller.gd`, `material_enhancer.gd`, `main.gd`, `tests/contact_sheet.gd`, `tests/time_views.gd`, `tests/m3/m4_hero.gd` | 3 (1+2+0+2) | 45 | Suite; pictures unchanged | Merged 24 Dec |
| **G1 Clipping finder** | A tool that lists every pair of ship parts that cut into each other, hang in the air or stand twice, with position and size, and a sorted list of what to fix | 00 | `tools/blender/find_clipping.py`, `docs/milestone-4/CLIPPING.md` | 3 (2+0+1+1), raised because others rely on it | 40 | It finds the four faults already seen | Merged 25 Dec. 416 faults listed |
| **G2 Clean joins** | Funnels, casings, pipes, benches and rails meet properly. Rails at davits are left to G6, and the cutters, oars and falls to G5 | G1 | `align_exterior_model.py`, `build_ship_detail.py`, `build_fourth_funnel.py` | 3 (1+1+1+2) | 60 | G1's tool; `fourth_funnel` checks | Merged 25 Dec. Doubled 5 to 0, cut 165 to 111, hanging 93 to 35 |
| **G3 Seats and life preservers** | Three finished models used everywhere: a life preserver with canvas, lashings and grab line; a bench with cast-iron scrolled ends, shaped slats and bolts; a folding steamer chair with bent arms, cane or slatted seat, footrest and cushion | G2 | `tools/blender/deck_seats.py`, calls in `build_ship_detail.py`, `build_hero_props.py`, `align_exterior_model.py` | 3 (1+1+2+1) | 60 | G1's tool; people on seats; close-up views | Merged 25 Dec. 104 chairs, 54 benches, 18 rings; flicker 152 to 84 |
| **G7 Vents and small fittings** | Cowl vents with flared, rolled mouths, dark throats, handles and bolted collars; mushroom vents with real caps; bollards, hawsers, dials and binnacles that stay round at arm's length | G3 | `tools/blender/deck_fittings.py`, calls in the same three scripts | 3 (1+1+2+1) | 55 | G1's tool; close-up views | Merged 25 Dec. 140 fittings replaced |
| **G4 Fine deck machinery** | **Cranes first:** built-up jib, cab, winch, sheaves, wire and hook. Then capstans, windlass, anchor gear and stairs, with bevels and fastenings. The number of cranes stays as it is | G3 | `tools/blender/deck_machinery.py`, `align_exterior_model.py` | 3 (1+1+2+1) | 60 | G1's tool; close-up views | Merged 25 Dec. Cut 27 to 18 |
| **G5 Lifeboats** | Overlapping hull planks, keel, gunwales, thwarts, oars, rudder, grab lines, fitted covers, chocks, davits and falls, on every boat and at its present place | G4 | `tools/blender/lifeboats.py`, calls in `align_exterior_model.py` and `build_ship_detail.py`, `cloth_wind.gdshader` | 3 (1+1+2+2) | 60 | G1's tool; `cloth_wind`; close-up views | Merged 25 Dec. Cut 18 to 4, hanging 33 to 17 |
| **G6 Railings** | Turned stanchions with ball joints and bolted feet, round rails that run on without gaps, a shaped teak top rail with scarf joints, proper corners, gates and stair handrails. Same lines and height as now. Also makes the cowl vents and bridge telegraphs solid | G3 | `tools/blender/railings.py`, rail calls in `build_ship_detail.py`, `deck_collider_builder.gd` | 3 (1+1+1+2) | 50 | G1's tool; `walk`; people at rails; close-up views | Merged 25 Dec. Cut 108 to 27 |
| **01 Ocean** | A simulated sea (wave spectrum on the GPU) with whitecaps, sun glitter, light through crests, and no repeats or streaks to the horizon. Nearly flat at night | 00 | `ocean_*` shaders, `ocean_surface.gd`, `scripts/world/ocean/` | 3 (2+1+2+2) | 60 | `m4_ocean`: wave height by time, headless fallback, rooms' sea | Merged 25 Dec. At most 1.2 ms |
| **02 Day sky** | Drifting layered clouds with depth and lit edges, real air colour, a soft horizon, cloud shadows on the sea | 00 | `atlantic_sky.gdshader`, `scripts/world/sky/` | 3 (2+1+2+1) | 55 | `m4_sky`: sun direction agrees with the light | Merged 25 Dec. About 0.6 ms. Old panorama to be deleted in 20 |
| **03 Real night** | The true stars and Milky Way for 41°46′N 50°14′W at 10:20 pm ship's time, sharp and faintly twinkling, reflected in calm water | 02 | `night_sky.gdshaderinc`, `tools/sky/`, `assets/textures/stars*` | 3 (1+2+1+1) | 45 | `m4_stars`: Polaris at 41.8° altitude, due north of the ship's heading | Merged 25 Dec. At most 0.2 ms. Blue fill light on the ship left to 04 |
| **04 Light and lens** | Film-like grade for each place and time, eye adaptation, contact shadows, bounced occlusion, thin sea haze with shafts, better glow | 01, 02 | `scripts/world/look/`, `assets/looks/`, rendering section of `project.godot` | 3 (2+1+2+1) | 50 | `m4_look`: exposure limits, no fog leaks between layers | Merged 25 Dec. Worst view 11.2 ms. 19 decides on 4x MSAA with SMAA (saves about 1 ms, see handoff 04) |
| **05 Ship in the water** | Bow wave, spray, foam along the plates, spreading wake and boiling propeller wash | 01 | `scripts/world/ship_wash.gd`, `ship_wash*` shaders and textures | 3 (2+1+2+1) | 55 | `m4_wash`: off in rooms, still with reduced motion | Merged 25 Dec. At most 0.6 ms |
| **06 Painted steel** | Overlapping plates, rivet rows, faint buckling, rust and salt streaks, a wet waterline, correct buff | 00 | `ship_paint.gdshader`, `scripts/world/finishes/paint.gd` | 3 (2+1+2+0) | 50 | `m4_paint`: every painted surface covered, none twice | Merged 25 Dec. No slower |
| **07 Windows** | Rooms with depth behind the glass, curtains, some lamps out, varied warm light, sky in the panes | 00 | `ship_window.gdshader`, `finishes/windows.gd` | 3 (2+1+1+1) | 45 | `m4_windows`: lit share by day and night | Merged 25 Dec. No slower. After any exterior rebuild, rerun `tools/windows/build_window_table.gd` |
| **08 Bounced light** | Soft shade and warm deck bounce over the whole ship, from a baked 3D light map | 06, G4 to G7 | `tools/blender/bake_ship_light.py`, `ship_light.gdshaderinc`, its texture, `deck.gdshader` | 3 (2+1+2+2) | 60 | `m4_shade`: probe points under cover darker than open deck | Merged 25 Dec. At most 0.25 ms. Rebake after exterior, lamp or paint changes: handoff 08 |
| **09 Smoke, steam and breath** | Lit, rolling funnel smoke with a shadow side; steam wisps; breath in the freezing night | 02 | `funnel_smoke.gdshader`, `scripts/world/air/` | 3 (2+0+2+1) | 45 | `m4_air`: three working funnels only | Merged 25 Dec. LOW, MEDIUM and ULTRA smoke not yet viewed (part 19) |
| **10 Deck lamps** | Shadows from the nearest lamps, shaped pools, glare around bulbs, side and masthead lights | 04 | `scripts/world/deck_lamps.gd` | 3 (1+1+1+2) | 45 | `m4_lamps`: at most 4 shadowed lamps, no pops | Merged 25 Dec. At most 0.93 ms, at night. Places of the side lights are estimates |
| **11 Rooms** | Shafts and dust under the dome, boiler room embers, steam and heat shimmer, true reflections in polished floors | 04 | `scripts/world/room_air/`, room scenes' lighting nodes | 3 (1+1+2+2) | 60 | `m4_rooms`: each room's effects on layer 2 only | Merged 25 Dec. Staircase 12.9, General Room 12.3, Marconi 12.1 ms: trim in part 19 |
| **12 People up close** | Living skin and eyes, cloth sheen, glances, blinking | 04 | `scripts/world/people/`, people shaders | 3 (2+1+2+0) | 50 | `m4_people`, existing people checks | Merged 25 Dec. After rebuilding a figure, rerun `tools/blender/people/build_close.py` |
| **13 Camera and ship motion** | Weighted walk and look, eased orbit, a gentle roll, an opening flight over the ship | 00 | `scripts/player/`, `scripts/world/ship_motion.gd`, `title_flight.gd` | 3 (2+2+1+2) | 55 | `m4_camera`: reduced motion removes all of it; one active camera | Merged 25 Dec. No flight, as the title has an opening. Not yet felt by hand |
| **14 Settings and keys** | Quality choice, resolution scale, remappable keys, controller-friendly focus | U2 | `pause_settings.gd`, `scripts/ui/key_bindings.gd` | 2 (1+2+0+1) | 45 | `m4_settings`: save, clash, reset | Merged 25 Dec. Controller and full screen not tried by hand |
| **16 Flag, birds and rigging** | Blue Ensign at 4.57 × 2.29 m by day and a bare staff at night, a few gulls astern, moving lines | 00 | `scripts/world/ensign.gd`, `sea_birds.gd`, flag art | 2 (1+1+1+1) | 40 | `m4_flag`, `cloth_wind` | Merged 25 Dec. Loose rope ends left out |
| **17 Sound** | Echo suited to each room, sea and wind placed in space, hull creaks, gusts, steps by surface | 13 | `audio_manager.gd`, `generate_sfx.py`, new sounds | 2 (1+1+2+0) | 45 | `m4_sound` | Merged 25 Dec. Checked by measurement only: nobody has listened |
| **U1 Design language** | The new look proved on one full-screen page: type, colour, paper, brass, focus rule, sliders, switches, tabs, key pictures, motion and menu sounds, as a kit the other pages use | 00 | `scripts/ui/kit/`, `edwardian_theme.gd`, `tools/ui/`, `assets/ui/` | 3 (2+2+2+1) | 60 | `m4_ui_kit`: contrast, focus, text scale | Merged 25 Dec. Kit and Settings page |
| **U2 Title and ship's menu** | A title screen over the live ship, with Continue, Begin, Guided walks, Settings and Quit. One pause hub that joins map, log and settings | U1 | `scripts/ui/title_screen.gd`, `ship_menu.gd`, welcome code in `hud.gd`, `input_router.gd` | 3 (2+2+1+2) | 60 | `m4_title`; `systems`; one step back from everywhere | Merged 25 Dec. Title, opening, hub, credits |
| **U3 Chart** | The map as a full-screen builder's drawing to pan and zoom. Places are marked on the ship, and one sheet tells about the chosen place | U2 | `deck_map_overlay.gd`, its art | 3 (2+1+2+1) | 60 | `m4_chart`; `guidance`; `deck_map` | Merged 25 Dec. After changing the ship or rooms, rerun `tools/ui/build_chart.py` |
| **U4 Log and stories** | The log as an album of photographs that fills up. Each story as a folio: large picture, fine reading page, evidence mark. One date style | U2 | `captains_log.gd`, `class_ledger.gd`, `fact_dossier_panel.gd`, `photo_viewer.gd` | 3 (2+1+2+1) | 60 | `m4_folio`; `log_and_classes`; `photographs` | Merged 25 Dec. After adding photographs, rerun `tools/ui/build_album.gd` |
| **U5 On-screen display and activities** | A clear screen while walking: place names as a brief title card, one prompt at a time, hints that leave, matching activity panels and doorway changes | U1 | `hud.gd`, `guide_pointer.gd`, activity overlays | 3 (1+2+1+2) | 60 | `m4_display`; `routes_by_keyboard`; `activity_core` | Merged 25 Dec. The dark shade behind notices and the pointer shows on white walls: part 14 |
| **19 Speed** | Detail levels, hidden-object culling, no first-view stutter, shared drawing of repeated chairs, benches and rings (the chair row takes 1,640 draw calls), lower memory, tuned quality levels | 01 to 12 | import settings, `scripts/world/detail_levels.gd`, `graphics_quality.gd` | 3 (2+1+0+2) | 60 | Release timing of every view | Merged 25 Dec. Memory and the stateroom mirror not done. 4x MSAA rejected: the aerial breaks up |
| **20 Release** | Release build timed and checked, documents, known issues, before-and-after page | all | `docs/`, `tests/benchmark_m4.gd` | 2 (0+1+1+1) | 40 | *Done when* below | Merged 25 Dec. One title cross-fade at 18.1 ms: see `M4_BENCHMARK.md` |

**Dropped by the user on 25 December:** part 15, photo mode. With 90% of the weekly limit used, the order is now 12, 13, 16, 19, 20, then 17.

**Running order:** 00, G1 to G7, U1, U2, 01 to 04, then U3 to U5 between the remaining parts. One part at a time, so the G parts can take turns with the same builder scripts. Parts 06 and 07 may run beside each other if time is short.

## Done when

1. The whole suite passes with no fewer checks than the starting count.
2. In the release build, at 1920 × 1080 on the Apple M6, every view and one long walk hold 60 FPS, with the 95th percentile at 16.7 ms or less. Shader stutter on first sight stays below 50 ms.
3. Matched day and night pictures of the 12 hero views show a clear gain over `docs/milestone-4/before/`, with no flicker, seams, leaks or tiling.
4. Reduced motion stops ship motion, camera flights, spray, birds and flicker.
5. Known issues are up to date. Things nobody saw or heard are named as unchecked.

The implementation plan also asks for a new visitor to be watched taking the short tour. Only the user can arrange that.

## Risks

| Risk | Response |
| --- | --- |
| Too many effects for the budget | Each part reports its cost from `tests/time_views.gd`. Over 1.5 ms needs a cheaper form before merging |
| GPU simulation is absent when tests run headless | Every GPU effect has a plain fallback, and tests use it |
| Rooms share the sea and sky shaders | Parts 01 and 02 check the café and library windows |
| Effects look good apart and garish together | Part 04 comes early. The orchestrator compares hero views after each merge |
| The plan's limit runs out | Order is by effect. Stop between parts, never inside one |
| Ship motion makes visitors unwell | Under 0.6° of roll, slow, optional, off with reduced motion |

## Estimate

Twenty-seven level 3 parts at 1 to 1.5 million weighted tokens and four level 2 parts at 0.4 to 0.6 million: **about 29 to 43 million**. Milestones 2C and 3 used about 104 million together. On 24 December the first 1.4 million moved the weekly limit from 68% to 69%, so the plan may fit before it renews on 29 December, but only just.
