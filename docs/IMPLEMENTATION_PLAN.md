# RMS Titanic 3D Explorer — Implementation Plan

An interactive 1:1 scale 3D historical exploration experience of RMS *Titanic* built in **Godot 4.8 (GDScript)** with a repeatable **Blender 5.3.1** asset pipeline, running natively on macOS (Apple Silicon, Forward+ renderer).

---

## 1. Locked Design Decisions

| Area | Decision |
| --- | --- |
| **Engine & Toolchain** | Godot 4.8 (GDScript, Forward+ renderer) + Blender 5.3.1 Python asset pipeline |
| **Exploration Scope** | Full walkable 269m exterior (Forecastle/Bow, Boat Deck, A-Deck Promenade, Poop Deck/Stern, Crow's Nest) + **7 iconic interiors** (Open Bridge/Wheelhouse, Marconi Wireless Room, Grand Staircase, Café Parisien, **2nd Class Library & Stateroom**, **3rd Class General Room & Cabin**, and Boiler Room #6) |
| **3D Exterior Pipeline** | Pull & evaluate the MIT-licensed GitHub repos (`j-about/Titanic-4D` / `KantLex/3D-Titanic-Model`) right away to skip the proxy step, normalized into our canonical 1:1 269m frame via Blender 5.3 — while keeping `ExteriorVisualSlot` cleanly swappable for a Sketchfab CC-BY `.glb` later if desired |
| **Interior Transitions** | **Hybrid**: open, seamless walkthrough into the Bridge/Wheelhouse; authentic interactive doors (smooth crossfade + wooden/steel door SFX) for the 6 enclosed interiors, with windows synced to live ocean/sky |
| **Atmosphere & Lighting** | Toggleable **Late-Afternoon North Atlantic Day** and **Starry Moonless Night of April 14, 1912** (glowing portholes, warm deck lamps, lit Grand Staircase dome) |
| **Navigation & Camera** | First-person exploration (`WASD` + mouse look) + instant toggle (`V` / `Tab`) to **360° Exterior Ship Orbit View** + **Fast-Travel Deck Map** (`M`) |
| **Fact Discovery UX** | Subtle diegetic glowing brass/amber beacons + proximity highlight & floating title pill (`[E]` / Click to Inspect) |
| **Fact Engagement** | **28 curated historical facts** in data-driven JSON; **Edwardian Archival Dossiers** with bundled 1912 public-domain photos & custom blueprint diagrams; **7 tactile 3D mini-interactions**; collectible **Captain's Log** (`J`) saved locally |
| **Audio & Soundscape** | Full atmospheric soundscape (wind/waves muffled indoors, distant steam hum, surface-aware footsteps) + tactile SFX (telegraph bell, Morse tones, Crow's Nest bell, furnace roar, doors, UI) with volume sliders |

---

## 2. Researched Exterior 3D Models & Canonical Coordinate Architecture

We researched open-source and Creative Commons Titanic 3D models so we can **skip the throwaway proxy hull** and align a real exterior model directly in Milestone 1:

### Vetted Open-Source / CC Exterior Candidates
| Candidate | Source & License | Format / Pipeline | Strengths & Trade-Offs |
| --- | --- | --- | --- |
| **`j-about/Titanic-4D`** | [GitHub](https://github.com/j-about/Titanic-4D) — **MIT License** | Automated headless Blender pipeline → `ship-lod1.glb` | Zero login/account friction; historically reconstructed from 1912 datasets; directly inspectable & customizable in our local Blender 5.3 *(starting source in M1)* |
| **`KantLex/3D-Titanic-Model`** | [GitHub](https://github.com/KantLex/3D-Titanic-Model) — **MIT License** | Blender script pipeline (`scripts/blender/`) + 1:1 historical layout | True 1:1 scale based on 1912 British Inquiry dimensions; clean modular deck geometry; zero licensing restrictions *(starting candidate in M1)* |
| **RMS Titanic – Game Ready** *(by Glen Rhodes / `glenwrhodes`)* | [Sketchfab](https://sketchfab.com/3d-models/rms-titanic-game-ready-adc905ceb48e48dfb5c20a5d0295f301) — **CC BY 4.0** | Direct `.glb` download (~578k tris, PBR metal/roughness) | **Top Sketchfab upgrade candidate**: already 1:1 real-world scale (269m / 882ft) with PBR materials & CC BY 4.0 license; requires Sketchfab download + attribution in `ATTRIBUTION.md` |
| **RMS Titanic 1912** *(by `Renan_1912` / `nailtonrenan0`)* | [Sketchfab](https://sketchfab.com/3d-models/rms-titanic-1912-fe1019b8f4bf46eea28cdb7a866f05e0) — *(verify CC badge on download)* | Direct `.glb` / source download | Strong 1912 historical exterior recreation; requires Sketchfab download, license verification, and Blender normalization |
| **Other Sketchfab CC-BY Options** | [RMS Titanic (`f0a6aa63…`)](https://sketchfab.com/3d-models/titanic-f0a6aa63294f45a2bf330c28502b2b67), `RMS_ Titanic` (`minipuft123`, ~587k tris), `RMS Titanic (Remake)` (`mixmamo.studio`, ~582k tris) — **CC BY 4.0** | Direct `.glb` / `.obj` download | Additional fallback CC-BY options if needed |

> [!TIP]
> Regardless of which exterior model we select, keeping `ExteriorVisualSlot` decoupled from `WalkableCollisionLayer` means we can start immediately with the chosen exterior `.glb` *and* still swap or upgrade it anytime with zero gameplay rework.

### Canonical Ship Frame (`1 Godot unit = 1.0 meter`)
- **Origin `(0, 0, 0)`**: Midship, centerline, at the **design waterline** (draft ~10.5m below, Boat Deck ~18.5m above).
- **Axes**:
  - `-Z`: **Forward (Bow)** (`z ≈ -134.5m` at stem tip)
  - `+Z`: **Aft (Stern)** (`z ≈ +134.5m` at stern rail)
  - `+X`: **Starboard** (`x ≈ +14.1m` max half-beam)
  - `-X`: **Port** (`x ≈ -14.1m` max half-beam)
  - `+Y`: **Up** (Keel `y ≈ -10.5m`, Boat Deck `y ≈ +18.5m`, Funnel tops `y ≈ +38.0m`, Crow's Nest `y ≈ +31.0m`)

### Swappable Exterior Contract
```mermaid
flowchart TD
    ShipRoot["ShipRoot (canonical 269m frame)"]
    ShipRoot --> VisualSlot["ExteriorVisualSlot (normalized MIT or CC-BY .glb)"]
    ShipRoot --> WalkableDeck["WalkableCollisionLayer (hand-tuned deck planes, stairs & invisible railings)"]
    ShipRoot --> OpenBridge["OpenBridgeAssembly (walkable Wheelhouse & Bridge Wings)"]
    ShipRoot --> DoorPortals["InteriorDoorPortals (6 deckhouse/hatch entry triggers)"]
    ShipRoot --> Hotspots["FactHotspotAnchors (canonical XYZ positions & look targets)"]
    ShipRoot --> ShipLights["NightLightingRig (deck lamps, mast lights, porthole emitters)"]
    VisualSlot -.-> MIT["MIT GitHub .glb (Titanic-4D / 3D-Titanic-Model)"]
    VisualSlot -.-> CCBY["Sketchfab CC-BY .glb (cleaned via Blender script)"]
```

- **`tools/blender/align_exterior_model.py`**: A dedicated Blender 5.3 script that normalizes the chosen `.glb`/`.blend` Titanic model to the exact 269.1m length, 28.2m beam, `-Z` bow orientation, and waterline origin `Y = 0`, separates emissive porthole/window materials so Day/Night toggling lights them cleanly, applies LOD/decimation if over triangle budget (~150k–250k tris target), and exports `assets/models/exterior/titanic_exterior.glb`.
- **Collision Independence**: Walkable floors, stairways, ladders (e.g., to the Crow's Nest), and safety railings live in a dedicated invisible collision scene (`scenes/ship/deck_colliders.tscn`) aligned to canonical deck heights so player navigation stays silky-smooth regardless of exterior mesh topology.

---

## 3. Project Structure & Scene Architecture

```text
titanic-3d-explorer/
├── project.godot
├── tools/
│   ├── blender/
│   │   ├── align_exterior_model.py      # Normalizes chosen MIT/CC-BY exterior .glb to canonical 269m frame
│   │   ├── build_interiors.py           # Generates all 7 modular 3D interiors (.glb)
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
│   ├── facts.json                       # All 28 curated historical facts, metadata, coordinates & media refs
│   └── locations.json                   # Fast-travel waypoints, deck zones, interior portal definitions
├── scripts/
│   ├── autoload/
│   │   ├── game_state.gd                # Discovered facts, current zone, Day/Night state, user:// persistence
│   │   ├── fact_database.gd             # Loads & validates facts.json and locations.json
│   │   └── audio_manager.gd             # Ambient bus (indoor low-pass filter), footsteps, tactile SFX
│   ├── player/
│   │   ├── player_controller.gd         # First-person CharacterBody3D (WASD, sprint, head-bob, raycast)
│   │   ├── orbit_camera.gd              # 360° exterior ship orbit camera with smooth transition
│   │   └── camera_rig.gd                # State machine: FIRST_PERSON | ORBIT | INSPECT_FOCUS | UI_LOCKED
│   ├── world/
│   │   ├── atmosphere_controller.gd     # Smooth Day <-> April 14 Night sky, sun/starfield, fog & ship lights
│   │   ├── ocean_surface.gd             # Animated North Atlantic ocean shader + subtle wake/bow foam
│   │   ├── interior_manager.gd          # Loads/activates enclosed interior rooms & manages fade transitions
│   │   └── zone_tracker.gd              # Area3D triggers for zone HUD banner & audio surface/muffle profile
│   ├── interactions/
│   │   ├── fact_hotspot.gd              # Glowing brass beacon, proximity highlight, focus camera & inspect trigger
│   │   ├── door_portal.gd               # Exterior <-> Interior transition trigger with fade & door SFX
│   │   └── mini_interactions/           # Telegraph, Marconi Morse, Crow's Nest Bell, Dummy Funnel, Boiler Door, Menu
│   └── ui/
│       ├── hud.gd                       # Minimal reticle, zone badge, proximity pill, Day/Night & control hints
│       ├── fact_dossier_panel.gd        # Edwardian archival card (text, specs, 1912 photo, diagram, interaction CTA)
│       ├── captains_log.gd              # Collectible progress journal grouped by zone & category
│       ├── deck_map_overlay.gd          # Stylized side-profile & deck plan fast-travel map
│       └── pause_settings.gd            # Mouse sensitivity, invert Y, head-bob, audio sliders, controls guide
└── scenes/
    ├── main.tscn                        # Root scene wiring world, ship, interiors, player, ocean & UI
    ├── ship/                            # Exterior ship assembly, colliders, open Bridge, lighting rig
    ├── interiors/                       # 6 enclosed interior scenes (placed in isolated below-water slots)
    └── ui/                              # All HUD and overlay scenes
```

### Interior Placement & Synced Window Strategy
- **Open Bridge & Wheelhouse**: Lives directly in-place on the exterior Boat Deck (`y ≈ +18.5m`, `z ≈ -72m`) — zero fade transition, seamless walkthrough onto both Bridge Wings and into the glass-walled Wheelhouse.
- **6 Enclosed Interiors** (Marconi Wireless Room, Grand Staircase, Café Parisien, 2nd Class Library & Stateroom, 3rd Class General Room & Cabin, Boiler Room #6):
  - Instanced cleanly inside isolated spatial pockets (e.g., far offset along `Y = -200m` or toggled `visible` + collision layers) so they never clip through the imported exterior hull mesh.
  - **Window Sync**: Café Parisien's tall arched windows, the 2nd Class Library windows, and the Grand Staircase glass dome share the exact same `WorldEnvironment` (Day sunlit sky / April 14 starry night) and receive a lightweight ocean horizon plane outside the windows, keeping time-of-day immersion seamless indoors!
  - **Door Transitions**: Approaching a deckhouse door highlights `[E] Enter Grand Staircase (Boat Deck)` → triggers a 0.35s dark crossfade, plays a period wooden/brass door SFX, swaps the player transform and audio indoor-muffle bus, and displays the room title banner.

---

## 4. Exploration Zones, 7 Interiors & 28 Curated Historical Facts

### Exterior Zones + 7 Interiors (Full Ship Social & Engineering Spectrum)
1. **Forecastle & Bow (`Bow`)**: Anchor cranes, capstans, forward cargo hatch, iconic prow railing overlooking the Atlantic.
2. **Crow's Nest (`CrowsNest`)**: Fast-travel or climbable mast access (~31m above waterline) with lookout perspective toward the horizon.
3. **Open Bridge & Wheelhouse (`Bridge`)**: Seamless Boat Deck walkthrough — wooden ship's wheel, binnacle compass, twin brass engine order telegraphs, bridge wings, watertight door indicator panel.
4. **Boat Deck & Funnels (`BoatDeck`)**: 4 iconic tilted buff-and-black funnels (including the 4th dummy funnel), Welin quadrant davits & wooden lifeboats, officers' quarters deckhouse.
5. **A-Deck Promenade (`Promenade`)**: Enclosed forward & open aft teak promenade deck with Edwardian deck chairs and life-rings.
6. **Poop Deck & Stern (`Stern`)**: Third-class open deck space, docking bridge, stern flagstaff, cargo cranes, rudder/propeller facts below.
7. **Marconi Wireless Room (`MarconiRoom`)** *(Interior — Command/Comms)*: Spark-gap transmitter, silent cabin acoustic booth, brass Morse straight key, Marconi logbook & ice-warning telegram stack.
8. **Grand Staircase (`GrandStaircase`)** *(Interior — 1st Class)*: Signature wrought-iron & glass dome, carved English oak balustrades, *"Honour and Glory Crowning Time"* clock centerpiece, bronze cherub lamp.
9. **Café Parisien (`CafeParisien`)** *(Interior — 1st Class)*: Sunlit French sidewalk-café aesthetic on B-Deck with wicker chairs, climbing ivy trellises, large ocean-view windows, and period menu artifacts.
10. **Second-Class Library & Stateroom Suite (`SecondClass`)** *(Interior — 2nd Class, C-Deck)*: Sycamore & mahogany wall paneling, crimson/green Wilton carpet, glass-fronted bookcases, writing tables with brass lamps, plus an adjacent open 2-berth mahogany stateroom with fold-down washbasin showcasing why *Titanic*'s 2nd Class rivaled other liners' 1st Class.
11. **Third-Class General Room & Emigrant Cabin (`ThirdClass`)** *(Interior — 3rd Class, D/F-Deck)*: Bright white-enameled pine bulkheads, teak benches, communal dining tables, an upright piano, multilingual ship notices, and an adjoining 4-berth pipe-frame cabin with washbasin — highlighting both the surprisingly modern 1912 steerage accommodations and the stark architectural barriers separating classes.
12. **Boiler Room #6 (`BoilerRoom`)** *(Interior — Engineering)*: Towering Scotch marine boilers, glowing furnace grates, coal bunkers, pressure gauges, and a heavy vertical **watertight bulkhead door** with hydraulic drop mechanism.

### 7 Signature Tactile 3D Mini-Interactions
Each mini-interaction lives on a hero prop directly tied to a historical fact and works right in 3D space:
1. **Bridge Engine Order Telegraph** *(Bridge)*: Drag/click brass lever between *Full Ahead*, *Stop*, and *Full Astern* — animated twin brass dial needle swings, authentic double-ring brass bell chimes, and subtle engine vibration responds.
2. **Marconi Wireless Morse Key** *(Marconi Room)*: Press/hold `Space` or click the brass key to tap out real spark-gap audio tones; includes a quick interactive prompt to transmit `CQD` or `SOS` with live decoded Morse readout.
3. **Crow's Nest Lookout Bell** *(Crow's Nest)*: Pull the lanyard to strike the bronze bell 3 times (*"Iceberg, right ahead!"* maritime signal) with resonant ringing SFX and historical lookout context.
4. **4th Funnel Architectural Cutaway Toggle** *(Boat Deck)*: Toggle an interactive cutaway overlay on Funnel #4 showing why it was a "dummy" funnel (aesthetics + galley/smoking-room ventilation) rather than connected to boiler furnaces.
5. **Watertight Bulkhead Door Test** *(Boiler Room #6)*: Pull the alarm/release lever to sound the warning klaxon and watch the heavy steel watertight door rumble shut, paired with a blueprint schematic showing why the bulkheads only reached E-Deck.
6. **Café Parisien Period Menu & Deck Spyglass** *(Café Parisien / Bow)*: Inspect an authentic April 14, 1912 menu artifact with interactive page flip, or look through a mounted brass telescope on the Bridge Wing/Promenade (zoomed FOV + subtle brass vignette).
7. **Third-Class General Room Piano & Passenger Class Ledger** *(3rd Class / 2nd Class)*: Play a short period folk melody on the Third-Class upright piano (synthesized Edwardian upright chords) and compare authentic 1st vs. 2nd vs. 3rd class ticket prices, cabin layouts, and survival statistics in an interactive ledger view.

### Curated 28-Fact Distribution (`data/facts.json`)
- **Bow & Forecastle (3)**: 15-ton Center Anchor & Crane, Riveted Steel Hull Plates, The Forward Cargo Hatch (Renault motorcar & mail).
- **Crow's Nest (2)**: Missing Binoculars & Lookout Shifts, Three-Bell Warning Signal *(interactive)*.
- **Bridge & Wheelhouse (3)**: Engine Order Telegraphs *(interactive)*, Captain Smith & Officer Watch, Steering Gear & Rudder Scale.
- **Boat Deck & Funnels (4)**: The 4th Dummy Funnel *(interactive cutaway)*, Welin Quadrant Davits & 20 Lifeboats (1,178 capacity vs. ~2,224 aboard), The Ship's Whistle (heard 11 miles away), Gymnasium & First-Class Stroll.
- **Promenade & Stern (3)**: Enclosed A-Deck Glass Screen (last-minute modification), Third-Class Poop Deck Experience, Triple-Screw Propellers (two 3-blade wing + one 4-blade center).
- **Marconi Wireless Room (2)**: Spark-Gap Radio & 1912 Ice Warnings, From CQD to SOS *(interactive Morse key)*.
- **Grand Staircase (3)**: Wrought-Iron & Glass Dome, *"Honour and Glory Crowning Time"* Clock, First-Class Ticket Cost & Social Class Divisions.
- **Café Parisien (2)**: A First at Sea (French Sidewalk Café), April 14 Dining Menus & Provisions *(interactive menu)*.
- **2nd Class Library & Stateroom (2)**: *"Better Than Most Ships' First Class"* (£12 fare, mahogany cabins, dedicated library & elevator), Second-Class Passengers & the Grim Survival Divide (teachers, clergy, engineers — including Father Thomas Byles & Lawrence Beesley).
- **3rd Class General Room & Cabin (2)**: Revolutionary 1912 Emigrant Quarters (private 2–6 berth cabins, fresh bread & roast beef, multilingual notices & General Room piano *(interactive)*), Steerage Gates & Escape Labyrinth (US immigration quarantine segregation vs. the locked-gates myth).
- **Boiler Room #6 (2)**: 29 Scotch Boilers & 600 Tons of Coal/Day, Watertight Compartments & Bulkhead Heights *(interactive door)*.

---

## 5. Visuals, Atmosphere & Audio Pipeline

### Day / Night Atmosphere Controller (`atmosphere_controller.gd`)
- **Day Mode (Default)**: Warm golden late-afternoon sun (`~22°` elevation), crisp North Atlantic `PhysicalSkyMaterial`, gentle sunlit turquoise-navy ocean swells, soft ambient breeze, subtle funnel smoke wisps rising from Funnels 1–3 (and *not* Funnel 4!).
- **Night Mode (April 14, 1912)**: Smooth 1.2s transition to a moonless, ultra-clear North Atlantic starfield sky, glassy calm dark ocean with specular ship-light reflections, glowing warm tungsten (`2700K`) deck lamps, illuminated porthole rows along the hull, and softly lit Grand Staircase glass dome.
- **Ocean Shader**: Custom Godot spatial shader using multi-octave Gerstner/scrolling normal waves, Fresnel horizon reflection, subtle stern propeller wake, and calm-sea damping when toggled to Night Mode.

### Audio Architecture (`audio_manager.gd`)
- **Godot Audio Buses**: `Master` → `Ambient`, `SFX`, `UI`.
- **Dynamic Indoor Muffling**: Entering an enclosed interior smoothly automates a `AudioEffectLowPassFilter` (e.g., `18000 Hz → 900 Hz`) and volume dip on the `OceanWind` loop while fading in room-specific tone (warm hushed reverberance in the Grand Staircase, faint electrical hum in Marconi Room, low furnace/boiler rumble in Boiler Room #6).
- **Surface-Aware Footsteps**: Raycast checks collider metadata (`surface = "teak" | "steel" | "marble" | "carpet"`) to trigger matching step SFX.
- **Asset Sourcing**: Clean procedural Python synthesizer (`tools/audio/generate_sfx.py`) for deterministic tones (Morse spark buzz, brass telegraph chime, bell harmonics, furnace rumble, ocean surf noise shaping) supplemented by CC0 audio files where realistic foley shines, all tracked in `assets/ATTRIBUTION.md`.

---

## 6. Data Schema, Persistence & UI Design

### `data/facts.json` Schema
```json
{
  "id": "fourth_funnel_dummy",
  "title": "The Fourth 'Dummy' Funnel",
  "zone": "boat_deck",
  "category": "engineering",
  "headline_stat": "19m tall • 0 boilers connected",
  "summary": "Short 2-3 sentence hook shown at the top of the Edwardian dossier.",
  "body": "Detailed historical story paragraphs...",
  "did_you_know": "Fun scale or historical comparison callout.",
  "anchor_position": [0.0, 21.5, 42.0],
  "focus_camera_offset": [10.0, 4.0, 12.0],
  "archival_image": "res://assets/media/archival/funnels_1912.jpg",
  "archival_caption": "RMS Titanic's four funnels during fitting-out in Belfast, 1912 (Public Domain).",
  "blueprint_diagram": "res://assets/media/blueprints/funnel_cutaway.svg",
  "interaction_id": "dummy_funnel_cutaway"
}
```

### UI Aesthetic & Controls
- **Edwardian Archival Theme**: Deep navy (`#0E1726`), warm parchment cream (`#F4ECD8`), brushed brass borders (`#C8A252`), serif headings paired with crisp legible body typography.
- **Controls**:
  - `WASD` + Mouse: Walk & look (`Shift` to brisk-walk)
  - `E` / Left-Click: Inspect highlighted fact, use door, or engage tactile interaction
  - `V` or `Tab`: Toggle First-Person ↔ 360° Exterior Ship Orbit View (scroll zoom + drag orbit)
  - `N`: Toggle Day ↔ Night (April 14, 1912)
  - `M`: Open Fast-Travel Deck Map (clickable silhouette pins for exterior decks & all 7 interiors)
  - `J`: Open Captain's Log (tracks `X / 28` discovered facts with filters by zone/category)
  - `Esc`: Pause / Settings (mouse sensitivity, invert Y, head-bob toggle, audio sliders, reset discovery progress)
- **Persistence**: Saves discovered fact IDs, unlocked mini-interactions, and user settings to `user://titanic_explorer_save.json`.

---

## 7. Phased Build Roadmap & Verification Plan

### Milestone 1 — Exterior Model Integration & Playable Vertical Slice (No Proxy Needed!)
- Initialize Godot 4.8 project (`Forward+`), folder layout, autoloads, and input map.
- Clone and evaluate the **MIT-licensed GitHub Titanic repos** (`j-about/Titanic-4D` and `KantLex/3D-Titanic-Model`), pick the sharpest exterior mesh, log attribution in `assets/ATTRIBUTION.md`, and run `tools/blender/align_exterior_model.py` in Blender 5.3 to normalize scale (`269.1m`), waterline origin, and night-emissive portholes into `assets/models/exterior/titanic_exterior.glb` (keeping `ExteriorVisualSlot` swappable for a Sketchfab CC-BY `.glb` later).
- Build North Atlantic ocean shader, Day/Night `atmosphere_controller.gd`, `player_controller.gd` (first-person), `orbit_camera.gd` (360° orbit toggle), and canonical `deck_colliders.tscn` tuned directly to the real exterior model.
- Implement the core `fact_hotspot.gd` beacon + proximity highlight + Edwardian `fact_dossier_panel.gd` with 3 sample facts to validate the full exploration loop.

### Milestone 2 — 7 Iconic Interiors & Door Portal System
- Write `tools/blender/build_interiors.py` & `build_hero_props.py` to craft high-atmosphere interiors and props for all **7 interiors**:
  1. Open Bridge & Wheelhouse (integrated seamlessly on Boat Deck)
  2. Marconi Wireless Room
  3. Grand Staircase (1st Class — dome, oak stairs, clock centerpiece, cherub lamp)
  4. Café Parisien (1st Class — wicker tables, ivy trellises, ocean windows)
  5. Second-Class Library & Stateroom Suite (2nd Class — mahogany paneling, bookshelves, 2-berth cabin)
  6. Third-Class General Room & Emigrant Cabin (3rd Class — pine benches, upright piano, 4-berth cabin)
  7. Boiler Room #6 (Engineering — Scotch boilers, glowing furnaces, watertight bulkhead door)
- Wire `door_portal.gd` and `interior_manager.gd` with smooth crossfade transitions, synced Day/Night window lighting, and Fast-Travel Deck Map (`M`).

### Milestone 3 — Full 28 Historical Facts, Archival Media & 7 Tactile Mini-Interactions
- Author all 28 historical entries in `data/facts.json` with accurate coordinates and camera focus offsets across exterior decks and all 7 interiors.
- Bundle verified public-domain 1912 Wikimedia archival photos + generate clean bespoke SVG/PNG blueprint schematics (cross-section, bulkhead profile, funnel cutaway, 1st/2nd/3rd class layout & lifeboat capacity charts).
- Implement all 7 tactile 3D mini-interactions (Engine Telegraph, Marconi Morse Key, Crow's Nest Bell, 4th Funnel Cutaway, Boiler Room Watertight Door, Café Menu / Brass Spyglass, 3rd-Class Piano & Class Comparison Ledger) and the persistent Captain's Log (`J`).

### Milestone 4 — Atmospheric Soundscape, Polish & End-to-End Verification
- Generate/integrate ambient North Atlantic wind/waves, distinct room tones (including 1st/2nd/3rd class ambiance and Boiler Room rumble), surface-aware footsteps, and tactile SFX with indoor low-pass filtering and volume controls.
- Polish UI transitions, onboarding hint banner, Pause/Settings menu, and performance profiling (target solid 60 FPS on Apple Silicon).

### Verification Plan
1. **Blender Export & Asset Sanity Checks**: Headless Blender script runs (`blender --background --python ...`) verifying exit code `0`, canonical bounding box (`269.1m ± 0.5m` length), and valid `.glb` outputs.
2. **Godot Headless Script & Data Validation**: Run Godot CLI (`godot --headless --quit`) plus a GDScript self-test suite verifying zero parse/runtime errors, all 28 `facts.json` entries resolve valid media paths & zone IDs, and save/load round-trips cleanly.
3. **Interactive Visual & Gameplay Walkthrough**: Launch the Godot app natively on macOS to verify First-Person walking, collisions across all decks, 360° Orbit toggle, Day ↔ Night visual transitions, all 6 door portals + Open Bridge, all 7 tactile interactions, audio muffling, and Captain's Log persistence.
