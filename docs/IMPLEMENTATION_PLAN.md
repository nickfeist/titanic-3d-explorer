# RMS Titanic 3D Explorer — Implementation Plan

An interactive 1:1 scale 3D historical exploration experience of RMS *Titanic* built in **Godot 4.8 (GDScript)** with a repeatable **Blender 5.3.1** asset pipeline, running natively on macOS (Apple Silicon, Forward+ renderer).

---

## 1. Locked Design Decisions

| Area | Decision |
| --- | --- |
| **Engine & Toolchain** | Godot 4.8 (GDScript, Forward+ renderer) + Blender 5.3.1 Python asset pipeline |
| **Exploration Scope** | Full walkable 269m exterior (Forecastle/Bow, Boat Deck, A-Deck Promenade, Poop Deck/Stern, Crow's Nest) + **7 iconic interiors** (Open Bridge/Wheelhouse, Marconi Wireless Room, Grand Staircase, Café Parisien, **2nd Class Library & Stateroom**, **3rd Class General Room & Cabin**, and Boiler Room #6) |
| **3D Exterior Pipeline** | Compare two MIT projects on the same Boat Deck route. Publish an uncompressed GLB and check landmark alignment before each swap into `ExteriorVisualSlot`. |
| **Interior Transitions** | Seamless Bridge and Wheelhouse. Six enclosed scenes use doors, short fades and local window views synchronized with the exterior sky and sea. |
| **Atmosphere & Lighting** | Toggleable **Late-Afternoon North Atlantic Day** and **Starry Moonless Night of April 14, 1912** (glowing portholes, warm deck lamps, lit Grand Staircase dome) |
| **Navigation & Camera** | First-person exploration (`WASD` + mouse look) + instant toggle (`V` / `Tab`) to **360° Exterior Ship Orbit View** + **Fast-Travel Deck Map** (`M`) |
| **Fact Discovery UX** | Subtle brass markers, one visible target at a time, optional guided routes and a marker-free mode. Inspect with `E` or click. |
| **Fact Engagement** | **28 historical facts** in JSON, Edwardian archival dossiers with photographs and diagrams, **7 tactile interactions** and a local **Captain’s Log** (`J`) |
| **Audio & Soundscape** | Full atmospheric soundscape (wind/waves muffled indoors, distant steam hum, surface-aware footsteps) + tactile SFX (telegraph bell, Morse tones, Crow's Nest bell, furnace roar, doors, UI) with volume sliders |

---

## 2. Researched Exterior 3D Models & Canonical Coordinate Architecture

### Exterior candidates and import findings

| Candidate | Useful starting material | Work to budget |
| --- | --- | --- |
| [j-about/Titanic-4D](https://github.com/j-about/Titanic-4D/blob/main/docs/ASSETS.md) · MIT | One generated `ship-lod1.glb` with section, funnel and mast nodes. Start here for the orbit view. | Remove the overlapping `stern-wreck` root. Supply lifeboats and lights separately. The bridge is approximate and the materials lack textures and emission. Check the view at eye level. |
| [KantLex/3D-Titanic-Model](https://github.com/KantLex/3D-Titanic-Model/blob/main/docs/DEVELOPMENT.md) · MIT | [Modular GLBs](https://github.com/KantLex/3D-Titanic-Model/blob/main/public/models/manifest.json) include the hull, bridge, lifeboats, staircase, café and other rooms. | Assemble the required parts, inspect the source app’s procedural details and preserve useful metadata. Compare the rooms with the planned layouts before building replacements. |
| [Glen Rhodes](https://sketchfab.com/3d-models/rms-titanic-game-ready-adc905ceb48e48dfb5c20a5d0295f301) and [Renan_1912](https://sketchfab.com/3d-models/rms-titanic-1912-fe1019b8f4bf46eea28cdb7a866f05e0) | Alternate exteriors if the first two fail the walking test. | Verify download availability, license and attribution for the exact asset before use. Run the same conversion and checks. |

**Local compatibility test.** Stock Godot 4.8 rejected Titanic-4D’s `ship-lod1.glb` (Meshopt and quantization) and KantLex’s `bridge.glb` (Draco). Godot returned exit code 0 despite both failed imports. Blender 5.3.1 read both files. After removing the wreck and re-exporting without compression, Godot instantiated nine ship mesh nodes and three bridge mesh nodes. Materials, alignment, traversal and frame time still need review.

**Selection rule.** Pin each source revision. Record the input checksum, license text, attribution and modifications in `assets/ATTRIBUTION.md`. Keep source downloads outside Godot’s import tree. Compare the same orbit, railing, bridge doorway and night views. Pick the model that passes the route and performance checks in section 7 with the least repair. If neither is ready, use a small playable Boat Deck section while repairing the exterior.

### Canonical Ship Frame (`1 Godot unit = 1.0 meter`)
- **Origin `(0, 0, 0)`**: Midship, centerline, at the **design waterline** (draft ~10.5m below, Boat Deck ~18.5m above).
- **Axes**:
  - `-Z`: **Forward (Bow)** (`z ≈ -134.5m` at stem tip)
  - `+Z`: **Aft (Stern)** (`z ≈ +134.5m` at stern rail)
  - `+X`: **Starboard** (`x ≈ +14.1m` max half-beam)
  - `-X`: **Port** (`x ≈ -14.1m` max half-beam)
  - `+Y`: **Up**. Measure local deck heights, mast platforms and funnels from the aligned model and check against plans.

Both tested sources use +X forward, +Y up and +Z starboard in glTF. Map those directions to −Z, +Y and +X respectively in Godot. Titanic-4D measures from the forward perpendicular at the keel. Recenter from hull endpoints and subtract the draft. Verify the final transform in Godot after Blender’s axis conversion.

### Swappable Exterior Contract
```mermaid
flowchart TD
    ShipRoot["ShipRoot (canonical 269m frame)"]
    ShipRoot --> VisualSlot["ExteriorVisualSlot (normalized MIT or CC-BY .glb)"]
    ShipRoot --> WalkableDeck["WalkableCollisionLayer (hand-tuned deck planes, stairs & invisible railings)"]
    ShipRoot --> OpenBridge["OpenBridgeAssembly (walkable Wheelhouse & Bridge Wings)"]
    ShipRoot --> DoorPortals["InteriorDoorPortals (6 deckhouse/hatch entry triggers)"]
    ShipRoot --> Hotspots["Named approach, focus and camera markers"]
    ShipRoot --> ShipLights["NightLightingRig (deck lamps, mast lights, porthole emitters)"]
    VisualSlot -.-> MIT["MIT GitHub .glb (Titanic-4D / 3D-Titanic-Model)"]
    VisualSlot -.-> CCBY["Sketchfab CC-BY .glb (cleaned via Blender script)"]
```

1. **Normalize once.** In `tools/blender/align_exterior_model.py`, apply a per-source rotation, uniform scale and translation. Measure length between stem and stern, beam at the hull and waterline from the documented draft. Exclude rigging, davits and props. Investigate discrepancies before scaling individual axes. Export `assets/models/exterior/titanic_exterior.glb` without mesh compression, preserving node names and required metadata.
2. **Fit the walking route.** Store colliders in `scenes/ship/deck_colliders.tscn`. Follow local deck slopes, use ramps for stair runs, and block railings and deckhouses. Remove any duplicate bridge shell where the walkable assembly joins the hull. Keep separate detail levels for close-up fittings and distant orbit views.
3. **Validate every swap.** Maintain ship-space reference markers for deck landings, bridge thresholds, portal doors, rails and funnel bases. Check walk surfaces against the visible deck within 5 cm at sampled points, verify player capsule clearance and test prompt visibility from the approach side. Fix the adapter or affected placements before accepting a new exterior.

---

## 3. Project Structure & Scene Architecture

```text
titanic-3d-explorer/
├── project.godot
├── tools/
│   ├── blender/
│   │   ├── align_exterior_model.py      # Normalizes chosen MIT/CC-BY exterior .glb to canonical 269m frame
│   │   ├── build_interiors.py           # Adapts or generates the seven room assemblies
│   │   └── build_hero_props.py          # Telegraph, Helm, Marconi Desk, Bell, Boiler, Piano, Bookcase
│   └── audio/
│       └── generate_sfx.py              # Synthesizes clean WAVs (Morse, telegraph, bell, piano, wind, hum, UI)
├── assets/
│   ├── models/
│   │   ├── exterior/                    # Normalized titanic_exterior.glb (from chosen MIT or CC-BY source)
│   │   ├── interiors/                   # wheelhouse, marconi, grand_staircase, cafe_parisien, second_class, third_class, boiler_room_6
│   │   └── props/                       # Interactive hero objects & period furniture
│   ├── materials/                       # PBR teak wood, riveted steel, white enamel, brass, marble, ocean shader
│   ├── audio/                           # Ambient loops, footsteps, tactile SFX (WAV/OGG)
│   └── media/
│       ├── archival/                    # Public-domain 1912 Wikimedia photos (with attribution manifest)
│       └── blueprints/                  # Clean SVG/PNG schematic diagrams (cross-sections, funnel cutaway)
├── data/
│   ├── facts.json                       # IDs, marker references, sources, media and interactions
│   ├── locations.json                   # Zones, ship positions, scene IDs, spawns and paired portals
│   ├── routes.json                      # Optional tours referencing facts and locations
│   └── sources.json                     # Citations, page numbers and evidence notes
├── scripts/
│   ├── autoload/
│   │   ├── game_state.gd                # Discovered facts, current zone, Day/Night state, user:// persistence
│   │   ├── fact_database.gd             # Loads and validates facts, locations, routes and sources
│   │   └── audio_manager.gd             # Filtered OceanWind bus, footsteps, tactile SFX
│   ├── player/
│   │   ├── player_controller.gd         # First-person CharacterBody3D (WASD, brisk walk, head-bob, raycast)
│   │   ├── orbit_camera.gd              # 360° exterior ship orbit camera with smooth transition
│   │   └── camera_rig.gd                # Walk, orbit, inspection and restoration of the prior view
│   ├── world/
│   │   ├── atmosphere_controller.gd     # Smooth Day <-> April 14 Night sky, sun/starfield, fog & ship lights
│   │   ├── ocean_surface.gd             # Animated North Atlantic ocean shader + subtle wake/bow foam
│   │   ├── interior_manager.gd          # Loads/activates enclosed interior rooms & manages fade transitions
│   │   └── zone_tracker.gd              # Area3D triggers for zone HUD banner & audio surface/muffle profile
│   ├── interactions/
│   │   ├── fact_hotspot.gd              # Glowing brass beacon, proximity highlight, focus camera & inspect trigger
│   │   ├── door_portal.gd               # Exterior <-> Interior transition trigger with fade & door SFX
│   │   └── mini_interactions/           # Telegraph, Morse, bell, cutaway, door, menu and piano
│   └── ui/
│       ├── input_router.gd              # Focus, action priority, pointer capture and transition lock
│       ├── hud.gd                       # Reticle, zone badge, captions, contextual hints and route guidance
│       ├── fact_dossier_panel.gd        # Edwardian archival card (text, specs, 1912 photo, diagram, interaction CTA)
│       ├── captains_log.gd              # Collectible progress journal grouped by zone & category
│       ├── deck_map_overlay.gd          # Stylized side-profile & deck plan fast-travel map
│       └── pause_settings.gd            # Mouse sensitivity, invert Y, head-bob, audio sliders, controls guide
├── tests/                               # Headless asset, content, travel and persistence checks
├── export_presets.cfg                   # macOS export including data files and referenced media
└── scenes/
    ├── main.tscn                        # Root scene wiring world, ship, interiors, player, ocean & UI
    ├── ship/                            # Exterior ship assembly, colliders, open Bridge, lighting rig
    ├── interiors/                       # 6 enclosed room scenes, one active at a time
    └── ui/                              # All HUD and overlay scenes
```

### Interior placement and travel

- **Bridge.** Keep the Bridge, Wheelhouse and both wings in ship space. Measure their thresholds before authoring props. Crossing the doorway changes the audio mix without a fade.
- **Enclosed rooms.** Keep the ship loaded. Instantiate one room at a time under `InteriorRoot` with local coordinates, a separate render layer (Layer 2 vs. Layer 1 exterior) and a separate physics layer (switching `PlayerController.collision_mask` so local-origin rooms never collide with exterior hull/deck colliders). Exclude the exterior ocean, hull and exterior lights from the room view, exclude the room from exterior cameras and lights, and switch the shared `DirectionalLight3D.light_cull_mask` between Layer 1 (outdoors) and Layer 2 (indoors) during fades so exterior geometry cannot cast shadows into enclosed rooms. Disable inactive collisions, triggers, processing and audio. Share time of day, sun direction, sky and sea parameters with a local horizon outside the windows. Set its apparent height and orientation per room. Check the dome and café at both times of day.
- **Doors and map travel.** Route both through `interior_manager.gd`. Resolve and preload the destination before fading. Block duplicate travel requests. Lock movement, fade to black over 0.35 s, activate the destination and place the capsule at a clear spawn facing into the room. Clear velocity, update the zone and audio, then fade in. On failure restore the previous pose and controls with a retry option.
- **Finding the way back.** Each room has a named exit and an exterior return marker facing away from the door. Map arrivals also use this exit. Show the real deck and nearest landmark on arrival. Where the tour skips corridors or connects rooms on different decks, label the shortcut and show the change on the map.

---

## 4. Exploration Zones, 7 Interiors & 28 Historical Facts

### Twelve exploration zones
1. **Forecastle & Bow (`bow`)**: Anchor cranes, capstans, forward cargo hatch, iconic prow railing overlooking the Atlantic.
2. **Crow's Nest (`crows_nest`)**. Offer a short climb inside the foremast or an instant ascent to the lookout. Provide an equally clear way down. Check the platform height and ladder access against the [British inquiry’s description of the mast](https://titanicinquiry.org/BOTInq/BOTReport/botRepStructure.php).
3. **Open Bridge & Wheelhouse (`bridge`)**: Seamless Boat Deck walkthrough — wooden ship's wheel, binnacle compass, twin brass engine order telegraphs, bridge wings, watertight door indicator panel.
4. **Boat Deck & Funnels (`boat_deck`)**: 4 iconic tilted buff-and-black funnels (including the 4th dummy funnel), Welin quadrant davits & wooden lifeboats, officers' quarters deckhouse.
5. **A-Deck Promenade (`promenade`)**: Enclosed forward & open aft teak promenade deck with Edwardian deck chairs and life-rings.
6. **Poop Deck & Stern (`stern`)**: Third-class open deck space, docking bridge, stern flagstaff, cargo cranes, rudder/propeller facts below.
7. **Marconi Wireless Room (`marconi_room`)** *(Interior — Command/Comms)*: Spark-gap transmitter, silent cabin acoustic booth, brass Morse straight key, Marconi logbook & ice-warning telegram stack.
8. **Grand Staircase (`grand_staircase`)** *(Interior — 1st Class)*: Signature wrought-iron & glass dome, carved English oak balustrades, *"Honour and Glory Crowning Time"* clock centerpiece, bronze cherub lamp.
9. **Café Parisien (`cafe_parisien`)** *(Interior — 1st Class)*: Sunlit French sidewalk-café aesthetic on B-Deck with wicker chairs, climbing ivy trellises, large ocean-view windows, and period menu artifacts.
10. **Second-Class Library & Stateroom (`second_class`)**. Visit the C-Deck library with sycamore panelling above a mahogany dado, a large bookcase and writing tables. House the library and representative two-berth stateroom (with fold-down washbasin) inside the same enclosed scene separated by an opaque partition and a short labeled shortcut door indicating the deck change.
11. **Third-Class General Room & Emigrant Cabin (`third_class`)**. Explore the aft General Room, piano and multilingual notices. House the General Room and representative four-berth cabin inside the same enclosed scene separated by an opaque partition and a short labeled shortcut door, showing the descent on the map. Verify each deck against [accommodation records](https://titanicinquiry.org/BOTInq/BOTReport/botRepAccomo.php) and deck plans before placing markers.
12. **Boiler Room #6 (`boiler_room`)**. Explore the boilers, glowing grates, coal bunkers, gauges and a vertically sliding watertight door.

### Seven signature interactions

Visitors can operate each prop before opening the full dossier. Each interaction offers a replay, an immediate exit and a captioned demonstration. Discovery credit never requires precise timing or completing a challenge.

| Location and prop | Visitor action and historical payoff |
| --- | --- |
| Bridge · `engine_telegraph` | Move the lever with a drag or arrow keys, hear the bell, then see a separate acknowledgment from the engine room. The order and reply explain the crew’s roles. Keep the ship’s motion unchanged. |
| Marconi Room · `morse_key` | Tap with Space or click. Display dots, dashes and decoded text. Offer untimed dot/dash buttons and a playable CQD or SOS example. |
| Crow’s Nest · `lookout_bell` | Ring three times for an object ahead, then use the telephone to identify the iceberg. Play the captioned exchange described in [Frederick Fleet’s testimony](https://www.titanicinquiry.org/USInq/AmInq05Fleet01.php). |
| Boat Deck · `dummy_funnel_cutaway` | Stand beside a davit, look up and toggle a section through Funnel 4. Trace ventilation paths and compare them with a working funnel. |
| Boiler Room #6 · `watertight_door` | Release the local lever and watch the gravity-driven door close. Offer real time (25–30 seconds) or a labeled accelerated replay. Show the warning bell for bridge operation and the varying D/E watertight limits. Keep the exit usable. [Door operation](https://titanicinquiry.org/BOTInq/BOTReport/botRepStructure.php) and [bulkhead heights](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepTitanic.php) |
| Café Parisien · `period_menu` | Turn pages, enlarge an item and compare meals. Identify the actual date, class and dining venue of each menu. |
| Third-Class General Room · `piano` | Play a few notes or listen to a short, sourced period melody. Identify it as an illustrative selection unless the performance is documented. |

The passenger-class comparison ledger belongs in the Captain’s Log, linked from the cabin dossiers. Keep the optional spyglass for a later release. Neither adds a required interaction.

### Proposed 28-fact distribution (`data/facts.json`)

| Zone | Count | Dossier topics |
| --- | ---: | --- |
| Bow | 3 | Center anchor and crane · Riveted hull plates · Forward cargo hatch and mail |
| Crow’s Nest | 2 | Lookout shifts and binoculars · Three-bell warning and telephone |
| Bridge | 3 | Engine orders · Captain Smith and the watch · Steering gear and rudder |
| Boat Deck | 4 | Fourth funnel · Davits and lifeboat capacity · Ship’s whistle · Gymnasium and deck exercise |
| Promenade | 1 | A-Deck glass screen and the change to the original design |
| Stern | 2 | Third-class open deck · Three propellers and the [evidence for the center screw](https://markchirnside.co.uk/titanic-the-three-blade-centre-propeller-dossier/) |
| Marconi Room | 2 | Spark-gap radio and ice warnings · CQD and SOS |
| Grand Staircase | 3 | Glass dome · *Honour and Glory Crowning Time* clock · First-class fares and access |
| Café Parisien | 2 | French sidewalk café design · April 14 menus and provisions |
| Second class | 2 | Cabins, library and fares · Passenger accounts and survival by class |
| Third class | 2 | Emigrant cabins, common spaces and piano · Immigration rules, gates and evidence about escape routes |
| Boiler Room #6 | 2 | Boilers and coal consumption · Watertight doors and bulkhead heights |

---

## 5. Visuals, Atmosphere & Audio Pipeline

### Day / Night Atmosphere Controller (`atmosphere_controller.gd`)
- **Day mode (default)** uses a warm late-afternoon sun, a photographic HDR sky for lighting and reflections, gentle Atlantic swells and smoke drifting aft from funnels 1–3.
- **Night Mode (April 14, 1912)**: Smooth 1.2s transition to a moonless, ultra-clear North Atlantic starfield sky, glassy calm dark ocean with specular ship-light reflections, glowing warm tungsten (`2700K`) deck lamps, illuminated porthole rows along the hull, and softly lit Grand Staircase glass dome.
- **Ocean Shader**: Custom Godot spatial shader using multi-octave Gerstner/scrolling normal waves, Fresnel horizon reflection, subtle stern propeller wake, and calm-sea damping when toggled to Night Mode.

### Audio Architecture (`audio_manager.gd`)
- **Godot audio buses.** Route `OceanWind` through its own filtered bus into `Ambient`. Send room tone directly to `Ambient`. Route `Ambient`, `SFX` and `UI` to `Master`.
- **Dynamic Indoor Muffling**: Entering an enclosed interior smoothly automates an `AudioEffectLowPassFilter` (e.g., `18000 Hz → 900 Hz`) and volume dip on the `OceanWind` loop while fading in room-specific tone (warm hushed reverberance in the Grand Staircase, faint electrical hum in Marconi Room, low furnace/boiler rumble in Boiler Room #6).
- **Surface-Aware Footsteps**: Raycast checks collider metadata (`surface = "teak" | "steel" | "marble" | "carpet" | "linoleum"`) to trigger matching step SFX.
- **Asset Sourcing**: Clean procedural Python synthesizer (`tools/audio/generate_sfx.py`) for deterministic tones (Morse spark buzz, brass telegraph chime, bell harmonics, furnace rumble, ocean surf noise shaping) supplemented by CC0 audio files where realistic foley shines, all tracked in `assets/ATTRIBUTION.md`.

---

## 6. Data Schema, Persistence & UI Design

### Content and placement

Use permanent snake_case IDs throughout. Author each hotspot as a named scene anchor with separate child markers for the reachable interaction point, the object to frame and the preferred camera pose. Resolve these locally after instancing the scene. A visitor can inspect a funnel from the deck even when the camera target is far above them. Fall back to the current view if the focus camera would clip through geometry.

This sample `data/facts.json` record uses illustrative source and asset references.

```json
{
  "id": "fourth_funnel_dummy",
  "title": "The Fourth 'Dummy' Funnel",
  "zone": "boat_deck",
  "category": "engineering",
  "anchor_id": "funnel_4_starboard",
  "summary": "Only three funnels carried exhaust from the boilers. What did the fourth do?",
  "body": "Follow the ventilation paths in the cutaway and compare them with the adjacent funnel.",
  "source_ids": ["funnel_ventilation_plan"],
  "evidence": "documented",
  "blueprint_diagram": "res://assets/media/blueprints/funnel_cutaway.svg",
  "interaction_id": "dummy_funnel_cutaway"
}
```

- **Locations.** Each `locations.json` record maps a zone ID to a scene, deck, real ship position, safe arrival marker and optional paired door IDs. Use ship positions for the map, including when the active room uses local coordinates.
- **Historical review.** Treat the 28 topics as an editorial outline. For each entry, link `source_ids` to title, author or institution, URL or archive reference and page or testimony number in `sources.json`. Distinguish documented details, estimates, reconstructions and disputed claims. Note competing accounts in the dossier. Verify figures, passenger stories and layouts before release.
- **Media.** Optional photos and diagrams need captions, alt text and a rights record in `assets/ATTRIBUTION.md`. Identify photographs of *Olympic* and modern reconstructions explicitly. A missing image should leave the full text readable.
- **Routes.** Each `routes.json` entry lists ordered fact IDs with an optional short direction to the next landmark. Reuse the same facts, locations and discovery state in free exploration and tours.

### First visit and discovery

Open with a live exterior view of the ship. Offer **Explore freely** or **Follow a Message**, a short optional walk from the bridge telegraph past the lifeboats to the Marconi Room. Both choices begin on the Boat Deck facing the Bridge. Teach one action at a time. After the first discovery, offer to open the Log or continue walking. Let visitors leave and resume a route at any stop.

1. **Notice.** Select one nearby, unobstructed target by aim and distance. Keep it selected until another clearly wins. Occlude markers behind walls and across decks. Offer subtle, high-contrast or hidden markers while retaining the aimed prompt.
2. **Try.** Show a short question and the action, such as “Where does this order go?” and **Move lever**. Let the animation and sound answer it. Offer **Read more** for the full archival dossier.
3. **Remember.** Log a fact once when the visitor opens its short explanation or starts the interaction. Fade its marker, keep it replayable and offer the next landmark. Show zone progress and a **Locate on map** action in the Log.

### Controls and comfort

Keep navy (`#0E1726`), parchment (`#F4ECD8`), brass (`#C8A252`) and serif headings. Use high-contrast body text, adjustable text size, captions, remappable actions and a reduced-motion option that disables head-bob and camera flights.

| Input | Behavior |
| --- | --- |
| WASD, mouse or arrows, Shift | Walk, look and brisk-walk. Offer sensitivity, invert Y and head-bob settings. |
| E or click | Use the single highlighted target. Consume the event once so opening a panel cannot activate a button underneath. |
| V or Tab | Toggle exterior orbit from walking, including indoors. Freeze the player and preserve room, pose and facing. Use a short fade when switching from indoors, sharing `interior_manager.gd`’s render/sun-layer handoff so orbit shows Exterior Layer 1 cleanly and restores Interior Layer 2 on return. Drag or use arrows to orbit, wheel or +/− to zoom. Tab moves focus in panels. |
| N | Change day/night in walk or orbit. Retain the chosen lighting on return. |
| M | Show current deck, facing, exits, accessible connections and next stop. Choose **Guide me** or **Travel here**. A completed trip returns to walking at the destination. |
| J | Open the Captain’s Log, filter by zone or category, revisit dossiers and compare classes. |
| Esc | Close the top panel, leave the active interaction, return from orbit or open Pause, in that order. |

**Input ownership.** During a transfer, ignore repeated actions. Otherwise the top panel takes priority over the active prop, then the camera. Freeze walking and release pointer capture in panels. Restore prior focus and mouse mode on close. Cancel held inputs on focus loss. Include **Return to safe spot** in Pause.

**Persistence.** Version `user://titanic_explorer_save.json`. Store discovered IDs, interaction progress, route stop, last safe waypoint, lighting and settings. Derive counts from known IDs. Validate a temporary file, back up the previous good save and atomically replace it with the new one. Handle missing or corrupt saves and retired IDs. Confirm progress reset separately and preserve preferences.

---

## 7. Phased Build Roadmap & Verification Plan

**Milestone 2A complete.** Full 269m bow-to-stern exterior exploration, A-Deck Promenade, Well Decks, Crow's Nest ascent/descent, and all six exterior stair runs passed the expanded 179-check verification suite and matched Day/Night visual review (incorporating all Milestone 1.5 materials and fittings; see [Milestone 1.5 benchmark](M15_VISUAL_BENCHMARK.md) and [matched captures](m15/index.html)).

**Milestone 2B complete.** The Grand Staircase (Boat Deck and A-Deck) and Café Parisien are reachable on foot and by map. The suite now runs 248 checks, and both rooms hold more than 105 FPS on the target Mac. See the [room benchmark](M2B_ROOMS_BENCHMARK.md). The flight to B-Deck is roped off, and the remaining staircase and café stories belong to Milestone 3.

**Milestone 2C built and verified, awaiting the user's acceptance of how the rooms look.** The second-class library and stateroom, third-class General Room and cabin, and Boiler Room 6 are reachable on foot and by map, which completes all seven interiors. The suite now runs 795 checks. See the [measurements and open points](milestone-2c/handoffs/F15.md) and the [estimates and reconstructions](milestone-2c/ESTIMATES.md). The sound has been measured but not yet judged by ear.

| Milestone | Focus | What visitors can experience |
| --- | --- | --- |
| 1 | First complete visit | Walk from the Boat Deck to the Bridge and Marconi Room, interact and save discoveries. |
| 1.5 | Visual benchmark | Inspect the existing route at arm’s length in daylight and at night. |
| **2A** | **Full exterior (complete)** | **Walk bow to stern, explore A Deck and reach the Crow’s Nest.** |
| **2B** | **First class (complete)** | **Visit the Grand Staircase and Café Parisien.** |
| **2C** | **Passenger and engineering spaces (built, awaiting acceptance)** | **Explore second and third class and Boiler Room #6, completing all seven interiors.** |
| **3** | **Life aboard and historical storytelling (built, awaiting the user's review)** | Encounter passengers and crew, try seven interactions and discover 28 stories. |
| **4** | **Cinematic polish, optimisation and release (built, awaiting the user's review)** | Explore the complete ship at a sustained 60 FPS on the target Mac. |

**Added after Milestone 4: the first-class swimming bath.** An eighth interior on F-Deck with three stories, which makes 31. See [its sources and estimates](SWIMMING_BATH.md).

### Milestone 1 — Prove one complete visit

- Set up Godot 4.8 Forward+, Blender 5.3.1, input actions, export preset and a repeatable import test. Compare the two exterior pipelines using section 2. Record the chosen source and remaining repairs.
- Build the Boat Deck → open Bridge → lifeboats → Marconi Room route with one working door pair, the telegraph, three sourced facts, a basic Log and map, and representative lighting, ocean and sound. Include orbit, night and reduced motion from the start.
- **Pass when** a first-time visitor can find the telegraph, send an order, discover the davits, enter Marconi, inspect an ice warning, orbit and return to the same spot, then exit and reopen the Log after restarting. Check the three discoveries persist without duplicates. Measure the route in a native macOS build before expanding.

### Milestone 1.5 — Set the visual benchmark (complete)

Use the [existing visual upgrade and performance measurements](M1_PERF_BASELINE.md#visual-upgrade) as the starting point. The current build includes an HDR sky, animated sea, rigging, deck contact shading, local reflections and revised door materials. The close-range pass covers the fittings, instruments, boats and lighting below.

- **Model the details visitors touch.** Refine recessed door panels, hinges, locks, signage, glazed windows, lifeboat covers and tackle. Bevel exposed edges and add engraved scales, needles and working mechanisms to bridge instruments. Check each fitting against the walking path and inspection camera.
- **Give each material a distinct finish.** Use high-resolution maps for timber, enamel, brass, fabric and glass. Align grain with each piece of joinery. Keep caulked seams and plugs on deck boards. Limit wear to plausible handling marks, fine scratches and small variations in paint and varnish.
- **Light the Marconi Room as the interior reference.** Test baked indirect light for day and night, soft contact shadows and daylight through the window. Balance tungsten fixtures and exposure across the doorway. Compare the results with the current lighting at the same camera positions.
- **Make the work reusable.** Keep common materials, hardware, lamps and fittings in the Blender and Godot pipelines. Record real-world dimensions, texture scale, source credits and which contact maps need rebaking when geometry moves.
- **Pass when** matched day and night captures of the Boat Deck, lifeboats, Bridge and both sides of the Marconi door show correct materials, convincing contact shadows and no visible clipping, flicker or floating fittings. Walk the route, operate the telegraph, use the door and return from orbit. Meet the performance target below before starting 2A.

### Milestone 2A — Connect the exterior (complete)

- Complete the forecastle, bow, A-Deck Promenade, well decks, stern, stair runs and Crow’s Nest. Fit railings, deck furniture, ventilation equipment, drainage channels, pipes and mooring gear to the hull. Reuse the Milestone 1.5 materials and fittings.
- Match walking surfaces to the ship’s changing deck heights. Show every shortcut and deck change on the map, including the ascent and descent at the foremast.
- **Pass when** visitors can travel bow to stern in both directions, reach and leave the lookout and return to each exterior waypoint by map. Check every stair landing and rail at eye level, then inspect the silhouette and level-of-detail changes through a full orbit.

### Milestone 2B — Build the Grand Staircase and Café Parisien (complete)

- Build the Grand Staircase first. Use carved oak, individual balusters, wrought iron, a translucent glass dome, the clock and cherub lamp to establish the standard for the larger interiors. Compare daylight through the dome with the evening lighting.
- Apply that standard to Café Parisien, including woven wicker, ivy trellises, table settings and ocean views. Adapt verified geometry where suitable and build missing pieces with the shared room kit (`interior_kit.py`, `interior_light.py`) and `build_hero_props.py`.
- **Pass when** both spaces are reachable on foot and by map. Test both door pairs in both directions, inspect the staircase from each landing and verify that the dome, café windows and ocean follow day/night changes, including after orbit.

### Milestone 2C — Complete the passenger and engineering spaces (built, awaiting acceptance)

- Build the second-class library and stateroom, third-class General Room and cabin, and Boiler Room #6. Distinguish the spaces through construction, furniture, lighting and sound. Label shortcuts between rooms on different decks.
- **Pass when** all seven interiors are reachable by map and on the intended walking routes. Test all six door pairs in both directions, the seamless Bridge, fast travel between rooms, failed loads, window views and recovery from a blocked spawn.

### Milestone 3 — Bring life aboard and complete the historical stories (built, awaiting the user's review)

- Dress the ship with luggage, deck chairs, folded blankets, newspapers, crockery and crew supplies. Animate clocks, instruments, flags and canvas. Introduce period-appropriate passengers and crew with ambient routines that leave paths, doors and interaction points clear.
- Finish the 28 dossiers, media, seven interactions, class comparison, map guidance and Log filters. Add a second optional route comparing the Grand Staircase, library and General Room. Review evidence labels, captions and source credits.
- **Pass when** every fact is reachable with characters present, all seven activities can be tried, skipped and replayed, and the Log reaches 28 unique discoveries in any order. Verify the same route using keyboard controls and captions with audio muted.

Built and merged. The [plan](MILESTONE_3_PLAN.md) and [handoff notes](milestone-3/handoffs/) hold the detail.

- **What exists:** 28 stories and seven activities (engine telegraph, Morse key, lookout bell and telephone, fourth funnel cutaway, watertight door, menus, piano). Two routes, *Follow a Message* and *Three Classes*, and Guide Me with a pointer to every place and story. Log filters and a class comparison. 26 period photographs (8 of *Titanic*, 16 of *Olympic*, 1 of both, 1 uncertain). Passengers and crew with MPFB bodies and [routines](milestone-3/LIFE_BRIEF.md), loose everyday props, a flying ensign and stirring boat covers, and 28 new sounds.
- **What the suite checks:** all 28 stories in three fixed orders, with saving and reopening. All seven activities with people present, tried by key, skipped, replayed and interrupted. Both routes by keyboard with the sound off. Every life scene clear of walks, doors, arrival points and markers. 20 visits to every room with settled node and memory counts.
- **Measured:** frame times are recorded in the [Milestone 3 benchmark](M3_BENCHMARK.md). The photographs take 15.6 MB and the everyday props 7.48 MB.
- **Left out:** the Crow's Nest and the third-class cabin have no people. There is no Marconi Room photograph, because none found has clear rights.
- **Not verified:** nobody has listened to the new sounds or tried the pointer by hand with a mouse. 12 photograph pages refuse automated checks. A release build from the real templates opens, holds everything and meets the limit; nobody has played it through by hand.
- **Open for the user:** people wear the same clothes by day and in the evening. The stern ensign is plain red, but the [evidence](milestone-3/handoffs/F23b.md#the-stern-ensign) points to a Blue Ensign. Dates appear in two styles.
- **Sign-off:** awaiting the user's review.

### Milestone 4 — Cinematic polish, optimisation and release (built, awaiting the user's review)

Built in the parts of the [plan](MILESTONE_4_PLAN.md): a simulated sea, wake and spray, moving clouds, the true stars, smoke, lamps, bounced light, painted steel, rooms behind windows, closer people, light and air in rooms, placed sound, ship motion, a new interface with changeable keys and controller buttons, and four quality levels. Photo mode was dropped by the user. See the [release measurements](M4_BENCHMARK.md) and [before and after](milestone-4/after/).

**Left:** a person has to listen to the sound, play the release build by hand, try a real controller, and watch a new visitor take the short tour. One title cross-fade misses 60 FPS, and the first start takes about 35 seconds. The rest is in [known issues](KNOWN_ISSUES.md).

The original goals were:


- Compare spectral ocean waves, bow spray, propeller wash and ship-light reflections with the existing sea shader. Test volumetric clouds, atmospheric scattering, light shafts and wind-driven funnel smoke in daylight and on the calm, moonless night. Keep effects that improve the view within the frame budget. Make subtle ship motion optional and disable it with reduced motion.
- Finish room tones, surface footsteps, muffling, volume controls, atmospheric detail and night legibility. Use emissive surfaces for distant windows and reserve shadow-casting lights for nearby fixtures. Profile again after each major visual change.
- **Pass when** a clean macOS export passes the checks below. Observe a new visitor taking the short tour without coaching. Record missed prompts, wrong turns and failed attempts to return, then adjust placement or instructions and repeat.

### Verification plan

Run the relevant checks from Milestone 1 onward. Follow the [asset build order](../README.md#reproducible-asset-pipeline--verification) when regenerating geometry, textures or contact shading. The native capture script writes screenshots and a timing report to `build/visual-review/`.

```sh
godot --headless --import
godot --headless --script res://tests/run.gd
godot --script res://tests/capture_m1_review.gd
godot --script res://tests/capture_m15.gd -- --motion
```

| Check | Acceptance criteria |
| --- | --- |
| Clean asset build | Use pinned inputs and a fresh output directory. Fail on Python exceptions, canceled exports, missing files or invalid geometry. Check 269.1 ± 0.5 m hull length, 28.2 m beam, bow orientation, waterline, expected nodes, unique intact stern and sampled deck alignment. |
| Godot import | Check the import log for failed assets. Load and instantiate each required scene, assert nonempty meshes and required materials, and fail the test process on errors. A zero importer exit code alone is insufficient. |
| Data and saves | Validate unique IDs, source and media links, zone/anchor pairs, travel destinations, route stops and interaction handlers. Test duplicate discovery, save migration, corrupt files, reset and relaunch. Require three facts and one interaction in M1, then 28 and seven in M3. |
| Playable routes | Check capsule clearance, ground contact, line of sight and exits. Repeatedly open and dismiss panels, orbit from a room, change lighting and fast-travel. Confirm a single active camera, correct input focus, audio and safe return. |
| Packaged macOS build | Include `data/*.json` and dynamically referenced media in the [export preset](https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html#resource-options). Launch outside the source tree, open a dossier with a photo and diagram, play audio, save and relaunch. |
| Visual quality | Keep matched day and night views for each milestone. Inspect stationary frames and moving footage for texture seams, flicker, light leaks, abrupt detail changes and camera clipping. Review close-ups, room transitions and full-ship orbit. |
| Performance | Target **Apple M6 Mac**, 1920 × 1080 internal resolution, Forward+ release build with SSAO, SSR, SSIL, 4K directional shadows and 8× MSAA. Sustain ≥60 FPS (ideally 90–120 FPS) with 95th-percentile frame time ≤16.7 ms during warmed-up walks, night orbit and the busiest interior. Record hardware, resolution, CPU/GPU time, draw calls, memory and cold door-load delays separately. Report fixed-camera measurements separately from traversal and transitions. Investigate regressions before increasing detail. |
