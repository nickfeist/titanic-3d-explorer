# Milestone 3 plan: orchestration guide

Milestone 3 brings people and everyday life aboard, completes the 28 stories and adds six more hands-on activities. The work is split into **24 features, each sized for one session**. This file holds everything needed to build them: order, ownership, shared rules, fixed names and a brief for each feature.

**Status:** planned on 24 December 2026 and updated the same day for `main` at `21013dd`, which contains all of 2C. Work started on 24 December 2026.

| Section | Who needs it |
| --- | --- |
| [1. Before starting](#1-before-starting) | Orchestrator and user |
| [2. Features and order](#2-features-and-order) | Orchestrator |
| [3. File ownership](#3-file-ownership) | Orchestrator, and anyone who needs a file they do not own |
| [4. Working rules](#4-working-rules) | Everyone |
| [5. Fixed names and interfaces](#5-fixed-names-and-interfaces) | Everyone |
| [6. Feature briefs](#6-feature-briefs) | Whoever builds that feature |
| [7. Running an agent team](#7-running-an-agent-team) | Orchestrator |
| [8. Completion and risks](#8-completion-and-risks) | Orchestrator and user |

**Where the project stands**

| | Now | Milestone 3 target |
| --- | --- | --- |
| Stories | 8 | 28 |
| Photographs from 1909 to 1912 in the dossiers | 0. Every picture is a modern drawing | Every suitable one we can find and use |
| Working activities | 1 (bridge telegraph) | 7 |
| Routes | 1 | 2 |
| People aboard | None, and no animated or rigged models exist | Passengers and crew with simple routines |
| Log | Filters by zone | Also filters by category, and compares the three classes |

---

## 1. Before starting

### Decisions for the user

| # | Decision | Recommendation | Needed by |
| --- | --- | --- | --- |
| 1 | Approve a `milestone-3` branch, feature branches, worktrees and local commits | **Approved 24 December 2026**, local only. Later that day the user also asked other agents to take on open work and submit pull requests ([rules](#taking-on-open-work-by-pull-request)). Pushing `milestone-3` itself and merging into `main` stay separate approvals | Settled |
| 2 | How to make the people | **Decided 24 December 2026: try MPFB.** The user approved downloading the [MPFB add-on](https://extensions.blender.org/add-ons/mpfb/) for Blender (GPL tool, 43.8 MB) when F03 starts. Its page lists its asset packs as CC0 or CC-BY, so record the licence of each asset used. F03 compared it with figures built from our own scripts, which the user rejected | Settled |
| 3 | Accept or reject the look of the people | **Decided 24 December 2026: the MPFB people are accepted. Figures from our own scripts are not.** Every person aboard uses an MPFB body. Our scripts still make their clothes, textures and movements | Settled |
| 4 | Real people | Show only unnamed, representative figures. Tell named people's stories in the dossiers | F03 |
| 5 | April 14 night scenes | Show ordinary evening life at about 10:20 pm, matching the staircase clock. Do not stage the collision or evacuation | F18 |
| 6 | Photographs | **Decided 24 December 2026:** the dossiers include as many real photographs of *Titanic* as can be found, from any room. F24 may download those with clear public-domain or open-licence records. Ask about any other | Settled |

### Entry check

The orchestrator does this once and corrects this plan if anything has changed.

- [x] The user accepted 2C's pictures and sound on 24 December 2026. A macOS build from the real Godot 4.8 export templates was tested on the same day, with Milestone 3.
- [x] Create `milestone-3` from `main` at `21013dd`, which includes the fixes made after F15.
- [x] Record the number of checks passed by `sh tests/run_parallel.sh`. **The baseline is 795 passed, 0 failed**, the same as F15 reported.
- [x] Read F15's [handoff note](milestone-2c/handoffs/F15.md) and [estimates](milestone-2c/ESTIMATES.md). Its frame times show how much room is left for people.

F03's first experiments and F24's photograph search use only new files, so they could begin before 2C is accepted. Everything else should wait.

### Problems this planning found

| Problem | Fixed in |
| --- | --- |
| Three sources of the Milestone 1 stories return 404. Working pages are listed in [section 5](#sources-already-checked) | F06, F12, F13 |
| The *Olympic* staircase source (`olympic_staircase_1911`) returns 404. Commons has an [*Olympic* staircase photograph](https://commons.wikimedia.org/wiki/File:Olympic_First_Class_Staircase.jpg) that may replace it | F14 |
| The dossier shows one picture and one diagram, and has no gallery | F24 |
| `main.gd` handles only the telegraph, so no other activity can start | F01 |
| Arrow keys walk, and nothing turns the view from the keyboard. The milestone must be playable by keyboard | F01 |
| All stories are in one JSON file and all deck markers in one scene, so parallel agents would collide | F02 |
| Worktrees share one save folder, so their test runs overwrite each other | F02 |
| `story_markers.gd` requires exactly one story in each 2C room | F02 |
| Room lamps are baked into the surfaces. People and new props get no baked light | F03, F19 |
| The lookout bell is fused into `ship_detail.glb` and cannot swing | F05 |
| The exterior model has a four-bladed centre propeller. The evidence cited in the main plan supports three | F13 |

---

## 2. Features and order

**Size:** S is a short session, M a normal one, L a full one. **Lane:** *Heavy* features bake, render or model for much of the session. *Light* ones mostly write code, data or text. Only the orchestrator edits Status: *Not started*, *In progress*, *In review*, *Merged* or *Blocked*.

| ID | Feature | Needs | Size | Lane | Status |
| --- | --- | --- | --- | --- | --- |
| [F01](#f01-activity-core-and-keyboard-control) | Activity core and keyboard control | Entry check | L | Light | Merged |
| [F02](#f02-content-slots-and-test-tools) | Content slots and test tools | Entry check | L | Light | Merged |
| [F03](#f03-people-proof) | People proof, ending in a user decision | Entry check | L | Heavy | Merged |
| [F04](#f04-sound-set) | Sound set | Entry check | M | Light | Merged |
| [F05](#f05-crows-nest-bell-and-telephone) | Crow's Nest: bell and telephone, 2 stories | F01, F02 | L | Heavy | Merged |
| [F06](#f06-marconi-room-morse-key) | Marconi Room: Morse key, 1 story | F01, F02 | M | Light | Merged |
| [F07](#f07-fourth-funnel-cutaway) | Fourth funnel: cutaway, 1 story | F01, F02 | M | Heavy | Merged |
| [F08](#f08-boiler-room-watertight-door) | Boiler Room: watertight door, 1 story | F01, F02 | M | Light | Merged |
| [F09](#f09-café-menus) | Café Parisien: menus, 1 story | F01, F02 | M | Light | Merged |
| [F10](#f10-third-class-piano) | Third class: piano, 1 story | F01, F02, F04 | M | Light | Merged |
| [F11](#f11-bow-stories) | Bow: 3 stories | F02 | M | Light | Merged |
| [F12](#f12-bridge-and-promenade-stories) | Bridge and Promenade: 3 stories | F02 | M | Light | Merged |
| [F13](#f13-boat-deck-and-stern-stories) | Boat Deck and Stern: 4 stories | F02 | L | Light | Merged |
| [F14](#f14-staircase-and-second-class-stories) | Staircase and second class: 3 stories | F02 | M | Light | Merged |
| [F15](#f15-log-filters-and-class-comparison) | Log filters and class comparison | F01, F02, F24 | M | Light | Merged |
| [F16](#f16-guidance-and-second-route) | Guidance and second route | F01, F14 | M | Light | Merged |
| [F17](#f17-cast) | Cast: models and movements | F03 accepted | L | Heavy | Merged |
| [F18](#f18-routines) | Routines: how people behave | F02, F03 accepted | L | Light | Merged |
| [F19](#f19-everyday-props) | Everyday props | F02 | L | Heavy | Merged |
| [F20](#f20-life-on-deck) | Life on deck | F05, F07, F11, F12, F13, F17, F18, F19 | L | Heavy | Merged |
| [F21](#f21-life-in-first-class-and-the-marconi-room) | Life in first class and the Marconi Room | F06, F09, F14, F17, F18, F19 | M | Heavy | Merged |
| [F22](#f22-life-in-second-class-third-class-and-the-boiler-room) | Life in second class, third class and the Boiler Room | F08, F10, F14, F17, F18, F19 | L | Heavy | Merged |
| [F24](#f24-photograph-archive-and-gallery) | Photograph archive and gallery | Entry check | L | Light | Merged |
| [F23](#f23-integration-and-sign-off) | Integration and sign-off | All others | L | Heavy | Merged, awaiting the user |

```mermaid
flowchart LR
  E[Entry check] --> F01 & F02 & F03 & F04 & F24
  F01 & F02 --> ACT["Activities: F05 F06 F07 F08 F09 F10"]
  F04 --> F10
  F02 --> STO["Stories: F11 F12 F13 F14"]
  F01 & F02 & F24 --> F15
  F01 & F14 --> F16
  F02 --> F19
  F03 --> OK{User accepts the people}
  OK --> F17 & F18
  F02 --> F18
  ACT & STO --> LIFE["Life aboard: F20 F21 F22"]
  F17 & F18 & F19 --> LIFE
  LIFE & F15 & F16 --> F23
```

The diagram groups features. The table's Needs column is exact.

**Longest chain:** F03 → user decision → F17 → F20 → F23. Start F03 first and show its result early. F01 and F02 matter just as much: all the stories, activities and props wait on them.

### What can run at the same time

| Wave | Light, up to three | Heavy, up to two | Before the next wave |
| --- | --- | --- | --- |
| 1 | F01, F02, F24, then F04 | F03 | F01 and F02 merged |
| 2 | F14, F10, F13, then F08, F09, F06, F11, F12 and F15 | F19 with F05, then F07 | F14 and F19 merged |
| 2, once the people are accepted | F18 takes the next light place | F17 takes the next heavy place | F17 and F18 merged |
| 3 | F16, and anything left | F22 and F21, then F20 | All merged |
| 4 | — | F23 | — |

- Wave 2 is the big opportunity: **eleven independent features**, each with its own data, scene, script and test files. Any order works. The order shown clears the way for wave 3.
- **Limit: five agents, no more than two of them heavy.** They share one Mac with 16 GB of memory. Drop to three if tests start to time out or memory runs short.
- The wait for the user's decision about people does not hold up any story, activity or prop.
- F20 to F22 are split into one-place parts, as listed below. The user accepted F22 and this leaner way of working on 24 December 2026.

### Taking on open work by pull request

Any agent or person may take a part marked *Open* below. *Level* is the model level from the [`plan-milestone` skill](../.agents/skills/plan-milestone/SKILL.md): 1 quick, 2 standard, 3 deep. Each part is one place with its own files, so parts can run at the same time. **Read [the one-page brief](milestone-3/LIFE_BRIEF.md)**, `AGENTS.md` and your feature in section 6. Skip the rest of this plan.

| Part | Work | Level | Taken by |
| --- | --- | --- | --- |
| F20a | Life on the Boat Deck and promenade | 2 | Merged |
| F20b | Life on the stern | 2 | Merged |
| F20c | Life on the bridge, bow and Crow's Nest. No solid person fits in the nest: use a figure with no solid body, or leave it empty | 2 | Merged |
| F20d | Flags and canvas in the wind (`material_enhancer.gd`) | 3: a shader, and a shared file | Merged |
| F21a | Life on the Grand Staircase | 2 | Merged |
| F21b | Life in the Café Parisien | 2 | Merged |
| F21c | The Marconi Room operator | 2 | Merged |
| F22a | Life in the Boiler Room | 2 | Merged |
| F22b | Life in third class: General Room and cabin | 2 | Merged |
| F22c | Life in second class: library and stateroom | 2 | Merged |
| F23a | Whole-milestone tests: stories in random orders, activities with people about, keyboard-only routes, 20 visits to each room, people fading out in the full-ship orbit. Known: `Parameter "scenario" is null` seen once; a route's highlight is missed if its room loads after the route starts; Crow's Nest mast and anchor head colliders; the Boiler Room is blue for under a second on arrival by day | 3: hunts unknown faults in shared code | Merged |
| F23b | Content review: every source link opens and supports its text. Settle from sources which ensign *Titanic* flew (Blue or Red), its design, and whether it was struck at night: the model's is plain red | 3: facts shown to visitors; page checks can be 1 | Merged |
| F23c | Packaged build: photographs show, every benchmark set, HUD and map looked at again | 2 | Merged |
| F23d | Documents: IMPLEMENTATION_PLAN, INTERIOR_AND_DATA_CONTRACT (with `walkways.json` and life scenes), AGENTS, README, the skills, ATTRIBUTION, benchmark page | 2 | Merged |

1. **Claim it.** Branch from the latest `milestone-3` as `m3-<part>-<name>`, for example `m3-f21b-cafe-life`. Open a **draft** pull request at once, into `milestone-3` and never `main`, titled `M3-F21b: Life in the Café Parisien`. The earliest open draft holds the part. A draft with no commit for two days is open again.
2. **Build it** by the brief. Change only your part's files. Do not edit this plan: the orchestrator updates the table.
3. **Finish it.** Merge the latest `milestone-3`, run `sh tests/run_parallel.sh`, and mark the pull request ready. Its description gives the result, the final `TOTAL` line, each *Done when* item with its evidence, a day and an evening picture, and anything not checked.
4. **Do not merge it.** The orchestrator or the user reviews it as in section 7 and merges one at a time. Fix review comments on the same branch.

Never put secrets, personal details or paths from your own computer in a commit or pull request: the repository is public. If you cannot run rendered captures, say so, and the reviewer will make them.

### Working alone

Use this order: F03, F02, F01, F24, F04, F10, F14, F08, F09, F06, F05, F07, F13, F11, F12, F15, F16, F19, F17, F18, F22, F21, F20, F23. Start a session with: *"Build F10 from docs/MILESTONE_3_PLAN.md."*

**Useful stopping points:** after F10 one complete new activity works. After F05 to F16 every story and activity is finished, without people. That would be a releasable version if the people are delayed.

---

## 3. File ownership

Two running features must never own the same file. Where several are named, they take it in that order.

| File | Owner |
| --- | --- |
| `main.gd`, `input_router.gd`, `player_controller.gd`, `camera_rig.gd`, `game_state.gd`, `pause_settings.gd`, `project.godot` | F01 |
| `engine_telegraph.gd`, `telegraph_overlay.gd`, `fact_hotspot.gd`, new files in `scripts/interactions/core/` | F01 |
| `fact_dossier_panel.gd` | F24, then F15 |
| `data/photographs.json`, `assets/media/photographs/`, `scripts/ui/photo_library.gd` | F24 |
| `fact_database.gd`, the split of facts and sources, `locations.json`, `ship_exterior.tscn`, `marconi_room.tscn`, `grand_staircase.tscn`, `cafe_parisien.tscn`, `scenes/interiors/spaces/*.tscn` | F02 |
| `tests/run.gd`, `run_parallel.sh`, `tests/m2c/story_markers.gd`, `capture_m3.gd`, `benchmark_m3.gd` | F02, then F23 |
| `material_enhancer.gd` | F02, then F19, then F20 |
| `scripts/world/people/`, `tools/blender/people/`, `assets/models/people/` | F03. Then F17 owns the tools and models, and F18 the scripts |
| `audio_manager.gd`, `generate_sfx.py`, `assets/audio/` | F04 |
| `build_ship_detail.py`, `ship_detail.glb` | F05 |
| `captains_log.gd`, `data/classes.json` | F15 |
| `hud.gd`, `deck_map_overlay.gd`, `routes.json` | F16 |
| `build_life_props.py`, `assets/models/props/life/` | F19 |
| Shared documents and `export_benchmark.py` | F23 |
| Each set's data, story scene, activity scripts and test | The feature that builds that set |
| Each place's life scene | F20, F21 or F22 |

**Narrow exceptions**

- `assets/ATTRIBUTION.md`: any feature may add entries for assets it introduces.
- `main.gd`: F15 may add the one connection that opens the class comparison.
- An activity feature adds a missing sound by asking F04, or the orchestrator once F04 has merged.

**No feature rebuilds a finished room model or `titanic_exterior.glb`.** New objects go in separate models, placed through the slots in section 5.

If you need a file you do not own, ask its owner while they are running. After they have merged, the orchestrator assigns a small separate fix. A change to anything in section 5 goes to the orchestrator first, who tells every affected agent.

---

## 4. Working rules

### Starting

- Read `AGENTS.md`, sections 4 and 5 here, your brief, and the handoff notes of the features you need. You do not need the other briefs.
- Read `docs/INTERIOR_AND_DATA_CONTRACT.md` for stories and rooms, and `docs/SHIP_GEOMETRY_REFERENCE.md` before measuring anything on deck.
- In a new worktree, run `godot --headless --import` first.
- `third_party_sources/` is not copied into worktrees. No feature needs it.

### Sharing the Mac

Heavy graphics work and tests each have a lock. Put the right one in front of every command. It waits its turn and passes on the exit code.

```sh
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/capture_m3.gd -- --only=boiler_room
```

```sh
lockf -k /tmp/titanic-m3-test.lock sh tests/run_parallel.sh
```

- Use the **GPU lock** for bakes, renders, captures and benchmarks. Use the **test lock** for the test suite.
- One test run and one graphics job may overlap. For a **benchmark**, take both locks, GPU first, so nothing disturbs the timing.
- While working, run only your own checks, still behind the test lock: `godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=<name>`. Leave out `--fixed-fps 60` in a check that listens to sound, and put `const REAL_TIME := true` in its file. Wait with `await suite._until(condition)`, never a number of frames. Run the whole suite before handing over.
- Preview bakes with `-- --quick`. Commit a full bake once.

### Evidence

- Open and read every source you cite. Every claim needs one.
- Text marked *Lead* in this plan is **unverified**. It is a place to look, not a fact to copy.
- Prefer primary sources. Say so in the text when only a secondary one exists.
- Use the labels `documented`, `estimate`, `reconstruction` and `disputed`, with a note explaining the choice. Say when a picture shows *Olympic*.
- Show no maker's name, number or quotation that a source does not support.
- Do not copy long passages from modern books or websites. Record the rights of every image.

### Finishing

- The whole suite passes, with no fewer checks than when you started.
- You looked at captures of everything you changed, by day and by night.
- `docs/milestone-3/handoffs/FNN.md` is written, under a page, with the headings *Result*, *Checks run and their results*, *Differences from the brief*, *Notes for later features* and *Open problems*.
- Commits start with `M3-FNN:`. Never merge or edit the status table. Push only your own branch, and only for a [pull request](#taking-on-open-work-by-pull-request).

**Stop and ask when** a fixed name must change, a dependency does not behave as described, evidence contradicts the brief, or the performance budget cannot be met without dropping something the brief requires.

---

## 5. Fixed names and interfaces

These let features be built apart and still fit together.

### Content sets

F02 creates an empty file or scene for each set, so nobody edits a shared one.

| Set | Zone | Place in the game | Feature |
| --- | --- | --- | --- |
| `bow` | `bow` | Ship | F11 |
| `crows_nest` | `crows_nest` | Ship | F05 |
| `bridge` | `bridge` | Ship | F12 |
| `promenade` | `promenade` | Ship | F12 |
| `boat_deck` | `boat_deck` | Ship | F13 |
| `fourth_funnel` | `boat_deck` | Ship | F07 |
| `stern` | `stern` | Ship | F13 |
| `marconi_room` | `marconi_room` | Room | F06 |
| `grand_staircase` | `grand_staircase` | Room | F14 |
| `cafe_parisien` | `cafe_parisien` | Room | F09 |
| `second_class` | `second_class` | Library | F14 |
| `third_class` | `third_class` | General Room | F10 |
| `boiler_room` | `boiler_room` | Boiler Room | F08 |

For a set such as `boiler_room`:

| File | Contents |
| --- | --- |
| `data/facts/boiler_room.json` | Its stories, in the existing record format |
| `data/sources/boiler_room.json` | Sources its feature adds. Any story may cite any source |
| `scenes/stories/boiler_room.tscn` | Its new markers and activity |
| `scripts/interactions/mini_interactions/<activity>.gd` | Its activity, if it has one |
| `tests/m3/boiler_room.gd` | Its checks and review cameras |

`data/facts/sets.json` lists the sets in display order and does not change after F02. Existing markers stay in their current scenes. Existing stories and sources move into the set that uses them.

### Life slots

`scenes/life/<place>.tscn` holds the people and loose props of one place. F02 creates them empty.

- **On deck:** `bow`, `crows_nest`, `bridge`, `promenade`, `boat_deck`, `stern`.
- **In rooms:** `marconi_room`, `grand_staircase`, `cafe_parisien`, `second_class_library`, `second_class_stateroom`, `third_class_general_room`, `third_class_cabin`, `boiler_room`.

Every slot sits at its parent's origin. On deck, use ship coordinates and layer 1. In rooms, use the space's own coordinates and layer 2.

### New stories

These 20 IDs join the 8 existing stories. Use the marker ID `<fact_id>_marker`.

| Feature | Fact ID | Topic | Lead or trap, all to be verified |
| --- | --- | --- | --- |
| F05 | `crows_nest_lookouts` | Lookout shifts and binoculars | Fleet's testimony covers the missing glasses. Whether they would have helped is argued |
| F05 | `crows_nest_three_bells` | Three bells and the telephone | Fleet says he struck three bells first, then telephoned |
| F06 | `marconi_distress_calls` | CQD and SOS | The claim that this was the first SOS is widely repeated and doubtful |
| F07 | `fourth_funnel_dummy` | What the fourth funnel did | "Dummy" is misleading if it carried ventilation. Find which rooms it served |
| F08 | `boiler_room_watertight_doors` | Watertight doors and bulkhead heights | The inquiry's table shows which bulkheads reached D-Deck and which only E-Deck |
| F09 | `cafe_parisien_menus` | April 14 menus and provisions | Surviving menus come from particular dining rooms. Do not imply the café served them |
| F10 | `third_class_gates` | Immigration rules, gates and escape routes | The inquiry rejected claims of discrimination. Give the competing evidence |
| F11 | `bow_centre_anchor` | Centre anchor and crane | Weights quoted online vary |
| F11 | `bow_riveted_hull` | Riveted hull plates | Weak-rivet theories are modern and disputed |
| F11 | `bow_cargo_and_mail` | Forward hatch and mail | Find a primary figure for the mail |
| F12 | `bridge_captain_and_watch` | Captain Smith and the watch | Avoid the legend of his last voyage unless sourced |
| F12 | `bridge_steering_gear` | Steering gear and rudder | "Rudder too small" is a modern argument |
| F12 | `promenade_glass_screen` | A-Deck's glass screen | A late change that makes *Titanic* differ from *Olympic* |
| F13 | `boat_deck_whistle` | Ship's whistles | Sources differ on which funnels had working whistles |
| F13 | `boat_deck_gymnasium` | Gymnasium and deck exercise | The room cannot be entered, so read it from outside |
| F13 | `stern_third_class_deck` | Third-class open deck | Used for the well deck and poop |
| F13 | `stern_propellers` | Three propellers | The [Chirnside dossier](https://markchirnside.co.uk/titanic-the-three-blade-centre-propeller-dossier/) reports builder's records of a three-bladed centre screw |
| F14 | `staircase_glass_dome` | The glass dome | Most photographs show *Olympic* |
| F14 | `staircase_first_class_access` | First-class fares and access | Compare like with like: 2C used an American rate card |
| F14 | `second_class_survival` | Passenger accounts and survival by class | Take figures from the inquiry's table, and count children separately |

### Activities

| Activity ID | Story it unlocks | Moving part |
| --- | --- | --- |
| `engine_telegraph` | `bridge_engine_telegraphs` | Exists |
| `morse_key` | `marconi_distress_calls` | `Morse_Arm`, `Morse_KnobStem` and `Morse_KnobCap`, already separate |
| `lookout_bell` | `crows_nest_three_bells` | New bell and telephone |
| `dummy_funnel_cutaway` | `fourth_funnel_dummy` | New cutaway model. `Funnel4` is a separate mesh and can be hidden |
| `watertight_door` | `boiler_room_watertight_doors` | `WatertightDoorLeaf`, `WatertightDoorLever`, `WatertightDoorClutch` |
| `period_menu` | `cafe_parisien_menus` | Pages on screen |
| `piano` | `third_class_piano` | `PianoLid`. `PianoKeys` is one piece for the whole keyboard |

F01 builds the shared base, `scripts/interactions/core/mini_interaction.gd`:

| Name | Meaning |
| --- | --- |
| `class_name MiniInteraction extends Node3D`, group `mini_interaction` | Every activity. `main.gd` finds it by ID, so a new one needs no change there |
| `interaction_id`, `fact_id`, `overlay_script` | Exported settings |
| `start_interaction()` | Records the discovery at once. Nothing has to be completed |
| `end_interaction(open_dossier := false)` | Ends at any moment and leaves the prop safe |
| `replay()` | Returns to the start and plays again |
| `play_captioned_demo()` | Shows the whole activity without input |
| `handle_interaction_input(event) -> bool` | Returns true if it used the event |
| Signal `interaction_closed(open_dossier: bool)` | Hands control back |

`scripts/interactions/core/interaction_overlay.gd` supplies the panel: title, status line, space for the activity's controls, and the buttons **Replay**, **Watch demonstration**, **Read more** and **Step back [Esc]**.

**Every activity must** work by keyboard alone, by mouse alone and with sound off; show a caption for every meaningful sound; respect reduced motion; stop its sounds and timers when closed; and survive being closed at any moment.

### Sounds

F04 makes these files as `assets/audio/<key>.wav`. `AudioManager.play_sfx(key)` finds them by name, and a missing file is silent, so nobody has to wait.

`morse_dot`, `morse_dash`, `lookout_bell`, `telephone_ring`, `telephone_lift`, `door_warning_bell`, `door_lever`, `door_rumble` (loop), `door_shut`, `page_turn`, `piano_c4` to `piano_c5` (13 notes, with sharps written `piano_cs4`), `whistle_distant`, `crowd_murmur` (loop), `crockery`, `shovel_coal`, `flag_flap` (loop).

F04 adds `play_loop(key, volume_db := -12.0) -> int` and `stop_loop(id: int)`.

### People

Settled by F03. Every figure uses an MPFB body (decision 3).

| Name | Meaning |
| --- | --- |
| `scenes/people/<figure>.tscn` | One figure, facing −Z, feet at the origin. So far `woman` (first class) and `fireman` |
| Clips `stand`, `talk`, `sit`, `sit_read`, `walk`, `lean_rail`, `work` | Shared by all figures where they make sense. Seated hips are over the origin, on a seat 0.455 m high. F17 makes `talk`, `sit_read` and `lean_rail` |
| `class_name Person`, exported `figure`, `clip`, `render_layer`, `time_of_day` (`day`, `night` or `both`), `path`, `phase`, `tint` | One person placed in a life scene |
| `class_name PeopleLight` | Gives people a baked room's light, from `assets/models/people/light/`. Run `build_light_grids.py` again after rebuilding a room |
| Group `own_materials` | `MaterialEnhancer` leaves everything under this node alone. Figure scenes set it |

### Performance budget

- **Limit:** 95th-percentile frame time of 16.7 ms or less in every view on the Apple M6 at 1920 × 1080, with the shipping settings.
- **Aim:** 15 ms or less, because Milestone 4 adds more effects.
- **Known low headroom:** the Marconi desk measured 13.77 ms by day in Milestone 1.5. In F15's tests the library reached 10.85 ms and the staircase 10.79 ms. The Boiler Room and cabins stay under 8.7 ms.
- **Limits for people, measured by F03:** 25,000 triangles close up, 6,300 from 6 m and 1,600 from 18 m, and at most 4 MB per figure. Eight people visible in a room and twelve on deck.
- People add no shadow-casting lights.

### Sources already checked

Opened on 24 December 2026. All of these load.

| Topic | Page |
| --- | --- |
| Ice messages, replacing `bot_inq_ice_messages` | [botRepMessages](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepMessages.php) |
| Boats and davits, replacing `bot_inq_boats` | [botRepLSApp](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepLSApp.php) |
| Barrett in America, replacing `us_inq_barrett_bell` | [AmInq18Barrett01](https://www.titanicinquiry.org/USInq/AmInq18Barrett01.php) |
| Lookouts | Fleet, [day 4](https://www.titanicinquiry.org/USInq/AmInq04Fleet01.php) and [day 5](https://www.titanicinquiry.org/USInq/AmInq05Fleet01.php) |
| Watertight doors | [Structure](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepStructure.php): 25 to 30 seconds, warning bell, hand lever, floats |
| Bulkhead heights | [botRepWC](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepWC.php) |
| Third-class passengers | [botRep3rdClass](https://www.titanicinquiry.org/BOTInq/BOTReport/botRep3rdClass.php) |
| Numbers saved | [botRepSaved](https://www.titanicinquiry.org/BOTInq/BOTReport/botRepSaved.php) |
| Wireless operator | [Bride](https://www.titanicinquiry.org/USInq/AmInq02Bride01.php) |

A page that loads is not proof that it supports the existing text. The feature that owns each old story checks its claims again. Encyclopedia Titanica refuses automated reading, so a person must check it by hand.

---

## 6. Feature briefs

Each brief adds to sections 4 and 5. All also require a passing test suite, captures and a handoff note.

### Shared recipe for stories

F05 to F14 follow this for every story.

1. Research first. List each claim with its source in the handoff note, as 2C's F14 did.
2. Fill every field that the eight existing stories use. Write plainly, at about their length.
3. **Real photographs come first.** Check the ones F24 has linked to your story, and report any it missed. Draw a simple diagram as SVG and PNG, in the style of `boiler_room_6_plan`. Draw an archival-style plate only if no real photograph fits. Add captions, alt text and attribution.
4. Add a marker with `ApproachMarker`, `FocusTarget` and `CameraPose` to the set's story scene. Keep it at least 0.6 m from walking routes, clear of other markers, with an open sight line.
5. Reuse `check_marker()` from `tests/m2c/story_markers.gd`. It checks aiming, opening twice, one discovery, a clear camera and text fit.

### F01: Activity core and keyboard control

**Goal:** any activity can be added without touching shared code, and the whole game can be played from the keyboard.

**Build**
- The base class and overlay in section 5. Move the telegraph onto them without changing how it behaves.
- Make `main.gd` start, end and find activities by ID. Create the overlay when needed, instead of listing each in `main.tscn`.
- Let activities work inside rooms. Travel, orbit and map must not leave one running. Leaving a room ends it.
- Offer `main.can_start_interaction(id) -> bool`, so the dossier can tell whether the prop is within reach.
- Arrow keys turn the view at a comfortable, adjustable speed. WASD walks. Orbit and the telegraph keep their own arrow controls.
- Give every panel except the dossier, which F24 owns, a sensible first focus, visible focus outline and Tab order.

**Done when**
- [ ] A small sample activity in `tests/fixtures/` works on deck and in a room with no change to `main.gd`.
- [ ] The telegraph passes its existing checks.
- [ ] A test plays *Follow a Message* from start to finish using key events only.
- [ ] Closing an activity at every stage leaves one camera, free movement and no sound.

**Notes:** keep the names that `tests/run.gd` already uses, such as `telegraph_overlay` and `_on_interact_requested`. Pass the new key hints to F16, which owns the HUD. Remappable keys are in section 6 of the main plan but not in Milestone 3. List them for Milestone 4.

**If time runs short:** finish the activity core first. Keyboard turning can follow separately.

### F02: Content slots and test tools

**Goal:** eleven features can add content at once without conflicts.

**Build**
- **Merge first, on its own:** a `m3` test part that finds every file in `tests/m3/`, in the format of `tests/m2c/`, with `--only=<name>`.
- Give each worktree its own save files, for example by including a short hash of the project path. Prove it by running two worktrees at once.
- Split the data into sets, as in section 5. `FactDatabase` keeps its public functions, order and validation. Report duplicate IDs across files.
- Create every story and life scene, empty, and place them in the ship and rooms.
- Add the `own_materials` rule to `MaterialEnhancer`.
- Add `capture_m3.gd` and `benchmark_m3.gd`, modelled on the 2C versions, with `--only`.
- Loosen the checks that expect one story per room.
- Add a milestone check that reports progress, such as "8 of 28", and fails only with `--milestone-complete`.

**Done when**
- [ ] The game shows the same 8 stories in the same order, and old saves still load.
- [ ] An empty slot changes no picture, probe count or frame time.
- [ ] A packaged build finds the data in its new folders. The export filter is `data/*.json`, so test this rather than assume it.
- [ ] Two test runs in different worktrees pass at the same time.

### F03: People proof

**Goal:** find out whether convincing people are possible here, before anyone plans scenes around them.

**Build**
- Two sample figures: a first-class woman in a day dress and a fireman. They test long clothing and bare arms.
- Compare both methods in decision 2. The user has approved downloading the MPFB add-on from its official Blender page. **Ask before downloading anything else**, including separate asset packs. Check that the add-on runs from a script in Blender 5.3.1, because its page promises only "4.2 LTS and newer".
- Three clips each: `stand`, `walk` and one of `sit` or `work`.
- A way to light people that suits rooms whose lamps are baked. Test on the Boat Deck, in the library and in the Boiler Room, by day and night. Include a soft contact shadow.
- Faces: aim for calm and plausible at 2 m. Visitors should not be drawn to inspect them closer.

**Measure:** triangles, file size, frame time with 1, 8 and 12 figures, and how distance models switch.

**Done when**
- [ ] The user has captures and a short motion clip of each figure in all three places, with a clear recommendation.
- [ ] The user has decided. Record the decision here.
- [ ] The people table and limits in section 5 are final.

**If neither method convinces:** say so plainly. Offer distant figures only, or props without people, with what each costs the milestone. The main plan's *Pass when* mentions characters, so dropping them is the user's decision.

### F04: Sound set

**Goal:** every activity and scene has the sounds it needs.

**Build**
- All sounds in section 5, from `generate_sfx.py`. The existing files must stay byte-identical.
- Automatic lookup by name, plus `play_loop` and `stop_loop`.
- Several short sounds at once. The two current players would cut off piano notes, bells and footsteps.
- Piano notes that can overlap and fade naturally.

**Done when**
- [ ] Loops have no click at the join, measured as in 2C's F13.
- [ ] Six notes together do not clip, and every sound obeys its volume slider.
- [ ] A short list tells the user what to judge by ear. Agents cannot do that.

### F05: Crow's Nest bell and telephone

**Goal:** ring three bells, lift the telephone and report what you see.

**Build**
- A separate bell, clapper, rope and telephone in `lookout_bell.glb`. Remove the fused versions from `build_ship_detail.py` and rebuild it. Rebuild the staircase deck view only if its contents change.
- Three rings, then the telephone, then the captioned exchange from Fleet's testimony. Quote only what a source records, and note where accounts differ.
- Two stories: `crows_nest_lookouts` and `crows_nest_three_bells`.

**Done when**
- [ ] One, two or many rings are all accepted. The caption explains the meaning of three.
- [ ] The new bell stands where the old one did, and the view ahead stays clear.
- [ ] The way down is never blocked.

### F06: Marconi Room Morse key

**Goal:** send a message and see it decoded.

**Build**
- Tap with Space or click. Show dots, dashes and letters as they form.
- Untimed **Dot**, **Dash** and **Next letter** buttons, for visitors who cannot time a tap.
- Playable CQD and SOS examples. Move the three key parts together.
- Story `marconi_distress_calls`. Repair the source of `marconi_ice_warnings` and check its claims.

**Done when**
- [ ] Every letter and number decodes correctly in a test, by both methods.
- [ ] Holding Space, or closing halfway through, leaves no tone playing.

**Note:** this room uses its own bake, and its frame time is the tightest measured. Do not add lights.

### F07: Fourth funnel cutaway

**Goal:** look up from the deck and see what is inside Funnel 4.

**Build**
- A cutaway model of Funnel 4 beside a simplified working funnel, based on a plan or a description of the ventilation. Label anything reconstructed.
- Stand by a davit, look up, and open or close the section. Trace each path with a short label and a moving highlight. Hold the highlight still for reduced motion.
- Hide the real `Funnel4` only while the cutaway shows.
- Story `fourth_funnel_dummy`.

**Done when**
- [ ] The funnel is whole again after closing, travelling, orbiting or loading a save.
- [ ] Both sections read clearly by day and night from the standing point.

**If time runs short:** finish Funnel 4 and compare with the working funnel in the diagram.

### F08: Boiler Room watertight door

**Goal:** release the lever and watch the door fall.

**Build**
- Pull the lever, free the clutch and lower the leaf 2.06 m. Pivots and directions are in the 2C F11 handoff.
- **Real time** takes 25 to 30 seconds. A **faster replay** is labelled as such.
- A second demonstration shows closing from the bridge, with its warning bell.
- A diagram of which bulkheads reached D-Deck and which only E-Deck.
- Story `boiler_room_watertight_doors`.

**Done when**
- [ ] The leaf never passes through a visitor. It waits, or moves them clear.
- [ ] The room's exit works throughout, and the door is open again when the visitor returns.
- [ ] The door looks right in both positions. Its light was baked while it was raised.

### F09: Café menus

**Goal:** turn the pages of real menus and compare meals.

**Build**
- Commons has April 14 menus for [first-class lunch](https://commons.wikimedia.org/w/index.php?search=%22first+class+menus+of+R.M.S.TITANIC%22&ns6=1), [second-class dinner](https://commons.wikimedia.org/w/index.php?search=%22second+class+menus+of+R.M.S.TITANIC%22&ns6=1) and [third class](https://commons.wikimedia.org/w/index.php?search=%22third+class+menus+of+R.M.S.TITANIC%22&ns6=1). The scans are small, about 480 pixels wide, and two are listed as CC BY-SA. Look for better ones.
- At least three menus from different classes. State the date, class, meal and dining room of each.
- Turn pages, enlarge an item and read a full typed transcript at every text size.
- Use a scan only with a clear rights record. Otherwise set the text on a page labelled as a modern copy.
- Story `cafe_parisien_menus`.

**Done when**
- [ ] Nothing suggests that a menu from another room was used in the café.
- [ ] Every page can be read without the picture.

### F10: Third-class piano

**Goal:** play a few notes, or listen to a short tune.

**Build**
- One octave from the keyboard, mouse and screen buttons. Show each pressed key with a small separate overlay, because the model's keys are one piece.
- One short tune in the public domain, with its source. Call it illustrative unless a source records it aboard.
- Open and close `PianoLid`.
- Set `interaction_id` on `third_class_piano`, which already exists. Add the story `third_class_gates`.

**Done when**
- [ ] Notes overlap, and all stop on closing.
- [ ] The gates story gives the inquiry's finding, the evidence against it, and what is not known.

This is the best first activity: it needs no new large model and tests the whole pattern.

### F11: Bow stories

**Goal:** `bow_centre_anchor`, `bow_riveted_hull` and `bow_cargo_and_mail`.

**Place them** at the anchor crane, at a hull or bulwark plate that can be seen close up, and at the forward hatch. Choose spots at least 6 m apart, so only one is highlighted at a time.

**Done when**
- [ ] All three are reachable from the bow arrival point and from the well deck.

### F12: Bridge and Promenade stories

**Goal:** `bridge_captain_and_watch`, `bridge_steering_gear` and `promenade_glass_screen`.

- Put the steering story at the wheel, and the watch story away from the telegraph so they do not compete.
- Put the screen story where the enclosed and open promenades meet, near Z −19.5.
- Repair the source of `bridge_engine_telegraphs` and check every claim in it.

**Done when**
- [ ] Telegraph, wheel and watch markers can each be selected without confusion.

### F13: Boat Deck and Stern stories

**Goal:** `boat_deck_whistle`, `boat_deck_gymnasium`, `stern_third_class_deck` and `stern_propellers`.

- The propellers are under water. Use the diagram, and a camera pose that does not pass through the hull or sea.
- The ship model shows a four-bladed centre propeller. Explain the evidence for three in the text, and tell the user about the mismatch. Do not rebuild the model.
- Repair the source of `welin_davits_lifeboats` and check every claim in it.

**Done when**
- [ ] The new Boat Deck markers do not compete with the davits, the funnel cutaway or a door.

**If time runs short:** finish the two stern stories first.

### F14: Staircase and second-class stories

**Goal:** `staircase_glass_dome`, `staircase_first_class_access` and `second_class_survival`.

- View the dome from the upper landing, and put the access story in the A-Deck foyer.
- Replace the broken source of `staircase_clock`.
- Give survival numbers as counts and shares, by class, sex and age. Treat them soberly. Do not imply one cause.

**Done when**
- [ ] Every total matches its source, and rows add up.
- [ ] Both staircase markers are clear of the flights.

F16 and F22 wait for this feature, so start it early.

### F15: Log filters and class comparison

**Goal:** find any story quickly, and compare the three classes side by side.

**Build**
- Filter by zone and by category together. Show progress for each zone. Keep the list usable with 28 stories at the largest text size.
- A comparison ledger for fares, cabins, meals, public rooms, deck space and survival. Data goes in `data/classes.json`, each entry with source IDs.
- Links to the ledger from the second- and third-class cabin stories and the first-class access story. Show the link only if the story exists.
- In a dossier opened far from its prop, replace **Try Interactive Prop** with **Locate on map**, using F01's `can_start_interaction()`.
- A few consistent categories. The current ones are *command*, *safety*, *communication*, *design*, *daily life* and *engineering*. Publish the final list early, so story features can use it.

**Done when**
- [ ] Filters, ledger and links work by keyboard and at every text size.
- [ ] Missing evidence is shown as "not found", never as a guess.

### F16: Guidance and second route

**Goal:** visitors can follow either route and be guided to any story.

**Build**
- A second route, **Three Classes**: staircase access, library, then General Room. It uses `staircase_first_class_access`, `second_class_library_sunday` and `third_class_piano`.
- Choose, leave and resume either route at any stop. Today the map can start only *Follow a Message*.
- **Guide me** for any place or story, with written directions, exits and named shortcuts. Add a pointer on the HUD that does not depend on colour.
- Offer the second route when the first ends. Update the control hints and the welcome text.

**Done when**
- [ ] Both routes can be finished on foot, by map and by keyboard.
- [ ] A saved route resumes at the right stop, including after stories were found out of order.

`GameState.start_route(id)` already accepts any route, so `main.gd` needs no change.

### F17: Cast

**Goal:** a small cast that can fill the ship without obvious repeats.

**Build**
- About ten figures: first-class man and woman, second-class man and woman, third-class man, woman and child, steward, officer or seaman, and fireman. Add variety with hair, hats, coats and colours.
- All clips in section 5, distance models, and the scenes that hold them.
- Clothing based on dated photographs. Note what is documented and what is a reasonable guess.

**Done when**
- [ ] Feet do not slide, clothes do not tear, and loops do not jump.
- [ ] A line-up capture shows every figure by day and night.
- [ ] The figures fit F03's limits, and licences are recorded.

**If time runs short:** finish one man and one woman of each class, the steward and the fireman.

### F18: Routines

**Goal:** people behave calmly, never get in the way, and cost little.

**Build** with F03's sample figures, in a test scene:
- Stand, sit, talk, work, and stroll along a set path.
- Day and evening arrangements that change with the lighting while the visitor cannot see it, or by a short fade.
- Strollers pause or step aside when a visitor comes within about 1.2 m. They have no solid body, so they can never trap anyone.
- Standing and seated people have simple colliders, but never block a sight line to a marker or door.
- Reduced motion keeps people in place, with only slight movement.
- Distant or hidden people stop updating. People in other rooms do not exist.

**Done when**
- [ ] A shared test, `check_people()`, proves for any life scene that every walking route, door, arrival point, marker and activity stays clear with people present, at several moments.
- [ ] Twelve people fit the frame-time budget.

### F19: Everyday props

**Goal:** a set of small things that make places look used.

**Build**
- Deck: folded blankets, books, luggage, buckets, rope, mops and lamps. Interior: newspapers, letters, playing cards, crockery, coats, hats, toys, shoes, tools and lunch tins.
- Deck chairs, blankets and newspapers already exist on the ship. Check them first and add only what is missing.
- One lighting method for loose props in baked rooms. Either sample the room's light when building, or use F03's method for people. Decide with F03's results if they are ready.
- Print only real or clearly generic text. A newspaper aboard cannot report the disaster.

**Done when**
- [ ] Props sit in a finished room without glowing, floating or looking pasted in.
- [ ] The whole set is under 10 MB, and repeated items share one mesh.

### F20: Life on deck

**Goal:** the outside of the ship feels inhabited.

- **Afternoon:** strollers and readers on the promenades, third-class passengers on the well deck and poop, and officers and seamen at work.
- **Evening:** few people, because it was very cold. Lookouts in the nest and officers on the bridge.
- Flags and canvas that move with the wind, and stay nearly still on the calm night. The bridge compass card is a separate part and may turn slightly.
- Keep the staircase window view believable. It shows an empty copy of the deck, so put nobody where that view would contradict it.

**Done when**
- [ ] `check_people()` passes for all six deck places.
- [ ] People disappear cleanly in the full-ship orbit, with no popping.

**If time runs short:** finish the Boat Deck and promenade, then the stern, bridge, bow and nest.

### F21: Life in first class and the Marconi Room

**Goal:** a sociable staircase and café, and one operator at work.

- **Staircase:** a few people talking or passing through, and a steward. Leave both flights clear.
- **Café:** seated groups, crockery and quiet sound. The narrowest aisle must stay at least 0.9 m wide.
- **Marconi Room:** one operator at most, unnamed, who does not block the desk, key or ice-warning marker.

**Done when**
- [ ] `check_people()` passes, and both café and staircase meet the budget by day and night.

### F22: Life in second class, third class and the Boiler Room

**Goal:** three spaces that feel different because of who is in them.

- **Library:** readers and letter-writers. Beesley's account, already sourced in 2C, describes the Sunday afternoon.
- **General Room:** families, conversation, and people near the piano without blocking it.
- **Stateroom and cabin:** belongings, and at most one person. They are very small.
- **Boiler Room:** firemen and a trimmer working in rhythm. The room is the same by day and night. Keep people clear of the watertight door.

The folding washbasin reserved in 2C is not one of the seven activities. Leave it unless the user asks.

**Done when**
- [ ] `check_people()` passes for all five spaces, and each meets the budget.
- [ ] Side-by-side captures look clearly different in mood.

**If time runs short:** finish the General Room and Boiler Room first.

### F24: Photograph archive and gallery

**Goal:** every dossier shows as many real photographs of *Titanic* as we can find and use.

**Find**
- Start with the list below. Then search the National Museums Northern Ireland, the Public Record Office of Northern Ireland, the Library of Congress, Royal Museums Greenwich, the National Library of Ireland and the Father Browne collection.
- Include rooms that are not in the game, such as the dining saloon and staterooms. Show them with the nearest suitable story. First-class rooms go with `staircase_first_class_access`, and the gymnasium with `boat_deck_gymnasium`.
- Keep one copy of each picture: the clearest and least altered. Leave out colourised, sharpened and AI-made versions.

**Check each one**
- **Which ship?** *Olympic* is often labelled *Titanic*. Confirm every identification with a second reliable source, or by a known difference between the ships. Mark it *Titanic*, *Olympic* or *uncertain*.
- **Rights:** record the archive, photographer, date, licence and page. A public-domain label on Commons is a lead, not proof. Francis Browne lived until 1960, so his pictures may still be in copyright in some countries. Ask the user about doubtful cases.
- Use *Olympic* only where no *Titanic* photograph of that subject exists. Say so in the caption and on the picture.

**Build**
- `data/photographs.json`: ID, file, zone, the stories it belongs to, ship, date, photographer, caption, alt text, rights and page. Only this file links pictures to stories, so story features need not wait or edit it.
- A gallery in the dossier. Real photographs come first, then the drawing and diagram. Add previous and next, a count, and a full-screen view with zoom.
- **More from this place**, with every other picture from the same zone.
- A clear badge on each picture: *Photograph of Titanic*, *Photograph of Olympic* or *Modern drawing*. Do not rely on colour.
- Full keyboard use, a sensible first focus, and captions that fit at the largest text size.
- Pictures up to 2,048 pixels on the long side and 40 MB in total. Load them only when shown.

**Done when**
- [ ] Every row below is included, or left out with a written reason.
- [ ] A test proves that each picture loads, has every field, and names a real zone. Links to stories not yet written are reported, and fail only with `--milestone-complete`.
- [ ] The existing eight stories already show their photographs.
- [ ] The handoff note lists what was found, rejected and still missing for each place.

**Notes:** keep `_media_rect` and `_toggle_media_view`, which existing checks use, or ask F02 to update those checks. Space out requests to Commons. It blocked a burst of parallel searches during planning.

**If time runs short:** build the gallery with the photographs below, then search the other archives in a second session.

**Found so far.** From descriptions on Wikimedia Commons on 24 December 2026. The pictures themselves have **not** been examined, and their ship and rights are not confirmed.

| Place | Photographs found | Still to look for |
| --- | --- | --- |
| Bow | [forecastle from the Boat Deck](https://commons.wikimedia.org/wiki/File:Titanic_Forecastle_view_from_Boat_Deck.png), [starboard anchor being raised](https://commons.wikimedia.org/wiki/File:Titanic_anchor_Queenstown.png), [starboard bow](https://commons.wikimedia.org/wiki/File:Titanic_starboard_bow_by_Father_Browne.jpg) | Centre anchor, mail |
| Crow's Nest | None found | Look for mast details in the wide views |
| Bridge | [Captain Smith looking out from the bridge](https://commons.wikimedia.org/wiki/File:Titanic_and_Captain_Smith.jpg) | Wheel and telegraphs. *Olympic* may be the only choice |
| Promenade | [port side](https://commons.wikimedia.org/wiki/File:Titanic%27s_A_Deck_promenade_on_portside.png), [forward A-Deck](https://commons.wikimedia.org/wiki/File:Titanic%27s_forward_A_deck.jpg), [aft A-Deck](https://commons.wikimedia.org/wiki/File:Aft_A_deck_Titanic.jpg), [passengers on the aft promenade](https://commons.wikimedia.org/wiki/File:Passengers_of_the_RMS_Titanic.jpg) | — |
| Boat Deck | [port lifeboats](https://commons.wikimedia.org/wiki/File:Port%27s_lifeboats_on_Titanic.jpg), [outside the gymnasium](https://commons.wikimedia.org/wiki/File:Titanic_outdoor_gym.jpg), [gymnasium](https://commons.wikimedia.org/wiki/File:Titanic%27s_first_class_gymnasium.jpg), [rowing machine](https://commons.wikimedia.org/wiki/File:Titanic-gym.png), [Beesley in the gymnasium](https://commons.wikimedia.org/wiki/File:Lawrence_Beesley_in_the_Gymnasticroom.jpeg) | Whistles |
| Fourth funnel | [funnel before fitting](https://commons.wikimedia.org/wiki/File:Funnel_for_Titanic.jpg) | Confirm the ship and which funnel |
| Stern | [tail shaft, 1911](https://commons.wikimedia.org/wiki/File:Titanic%27s_propeller_shaft_installation.jpg), [stern frame](https://commons.wikimedia.org/wiki/File:Titanic_stern_under_construction.jpg) | Propellers in place, and the open deck in use |
| Marconi Room | [Harold Bride at work](https://commons.wikimedia.org/wiki/File:Titanic_Marconi_Wireless_Radio_Room.jpg), [corrected version](https://commons.wikimedia.org/wiki/File:Harold_Bride_in_the_Titanic_Marconi_Room.png) | Described there as the only known photograph. It is a double exposure |
| Grand Staircase | None found of *Titanic*. *Olympic*: [staircase](https://commons.wikimedia.org/wiki/File:Olympic_First_Class_Staircase.jpg), [second view](https://commons.wikimedia.org/wiki/File:Grand_staircase.jpg) | Any proven *Titanic* view |
| Café Parisien | [Welch's photograph](https://commons.wikimedia.org/wiki/File:Titanic_cafe_parisien.jpg), [second view](https://commons.wikimedia.org/wiki/File:1st_Class_Cafe_Parisien_Completed.jpg), [Northern Ireland archive copy](https://commons.wikimedia.org/wiki/File:Cafe_Parisien,_Titanic_%2813603621933%29.jpg) | Check whether these are the same picture |
| Second class | None found of *Titanic* | *Olympic*'s library and cabin photographs, listed in the 2C reference |
| Third class | None found of *Titanic* | Any General Room or cabin photograph |
| Boiler Room | None found of *Titanic*. *Olympic*: [boilers before fitting](https://commons.wikimedia.org/wiki/File:Olympic%27s_boilers.jpg) | *Titanic*'s own boilers or engine works |
| Rooms not in the game | [dining saloon](https://commons.wikimedia.org/wiki/File:Titanic_first_class_dinning_room.jpg), [swimming bath](https://commons.wikimedia.org/wiki/File:Titanic_Swimming_pool.png), [Verandah Café](https://commons.wikimedia.org/wiki/File:Cafe_verandah_titanic.png), [cabin A-37](https://commons.wikimedia.org/wiki/File:Titanic%27s_cabin_A-37.png), [B-57](https://commons.wikimedia.org/wiki/File:B-57_Titanic_suite.jpg), [B-58](https://commons.wikimedia.org/wiki/File:B-58.jpg), [B-59](https://commons.wikimedia.org/wiki/File:Titanic%27s_B_59_stateroom.jpg), [B-60](https://commons.wikimedia.org/wiki/File:Titanic%27s_stateroom_B-60.jpg), [B-64](https://commons.wikimedia.org/wiki/File:Titanic_B-64_suite.jpg) | Reading room, lounge, smoking room, Turkish baths |
| Whole ship | [ready for launch](https://commons.wikimedia.org/wiki/File:RMS_Titanic_ready_for_launch,_1911.jpg), [sea trials](https://commons.wikimedia.org/wiki/File:Titanic_Sea_Trials_2_April_1912.jpg), [leaving Southampton](https://commons.wikimedia.org/wiki/File:Titanic_at_Southamton.jpg), [Cherbourg](https://commons.wikimedia.org/wiki/File:Titanic_at_Cherbourg.jpg), [leaving Queenstown](https://commons.wikimedia.org/wiki/File:Titanic_leaving_Cobh.jpg) | Best single copy of each |

### F23: Integration and sign-off

**Goal:** prove the milestone as a whole, fix what does not work, and update the documents.

**Test**
- Turn on `--milestone-complete`: 28 stories, 7 activities, 2 routes.
- Find all 28 stories in at least three different random orders, saving and reloading along the way.
- Try, skip, interrupt and replay all seven activities, with people present.
- Play both routes **by keyboard only, with sound muted and captions on**.
- Travel, orbit and change the lighting during and after each activity.
- Open every source link. Record any that a person must check.
- Open every photograph in the packaged build, at every text size.
- Visit all rooms 20 times. Memory and node counts must settle.
- Benchmark every place on a quiet machine, and run a packaged macOS build.

**Review:** evidence labels, captions, alt text, credits and spelling across all 28 stories, read in one sitting for consistency.

**Document:** `IMPLEMENTATION_PLAN.md`, `INTERIOR_AND_DATA_CONTRACT.md`, `AGENTS.md`, `README.md`, both skills in `.agents/skills/`, `ATTRIBUTION.md` and a Milestone 3 benchmark page.

**Done when**
- [ ] Every item in section 8 has recorded evidence, and anything unverified is stated plainly.
- [ ] The user has captures, measurements and a list of sounds to judge.

This can fill more than one session. Do tests and performance first, then the content review, then documents.

---

## 7. Running an agent team

### Set up

- `milestone-3` is the integration branch. Only the orchestrator merges into it.
- Give each feature a worktree and a branch from the current `milestone-3`, such as `m3-f08-watertight-door`.

### Start a feature

Check that everything in its Needs column is *Merged*, then send:

```text
Build feature FNN of Milestone 3 in the Titanic 3D Explorer.

Your branch is m3-fNN-<name>, in its own worktree.
Read these first, in order:
1. AGENTS.md
2. docs/MILESTONE_3_PLAN.md: sections 4 and 5, then only your brief in section 6
3. Handoff notes in docs/milestone-3/handoffs/ for: <the features it needs>

Own only the files that section 3 gives to FNN. Use the locks in section 4.
Text marked "Lead" is unverified: check it before using it.
You may commit to your branch. Do not push, merge or edit the status table. (By pull request: push only your own branch.)
Finish by writing docs/milestone-3/handoffs/FNN.md.
Reply with the result, checks run and their output, differences from the brief, and open problems.
If you are blocked, or a fixed name must change, stop and tell me.
```

Include permission to commit only if the user has given it.

### Review and merge

An agent's report is not proof. For each feature:

1. **Scope:** the changes touch only owned files, and fixed names are intact.
2. **Brief:** every *Done when* item has evidence.
3. **Stories:** open at least two sources per story and compare them with the text. This is where a confident mistake is most likely.
4. **Appearance:** open the changed views and one or two older ones.
5. **Merge** one feature at a time, then run the import and full tests on `milestone-3`. The number of checks must not fall.
6. **Update** the status table and tell running agents about anything that affects them.

For wave 2, merge as features finish. Do not wait for the whole wave.

### If something goes wrong

| Problem | Response |
| --- | --- |
| An agent runs out of session | Continue from its branch, brief and a partial handoff note |
| Merged tests fail | Fix that before merging anything else |
| A generated model or image conflicts | Never merge it by hand. Keep the owner's builder and rebuild |
| Two markers compete for the same view | The later feature moves its marker |
| A place is over budget | First reduce people, then loose props. Ask the user before dropping a required item |
| Sources contradict this plan | Follow the better source and record the change here |

**Ask the user** about downloads, commits, pushes and pull requests, the people decision, dropping a required item, and final acceptance of pictures and sound.

---

## 8. Completion and risks

### Milestone 3 is complete when

These follow the *Pass when* line in [the main plan](IMPLEMENTATION_PLAN.md#milestone-3--bring-life-aboard-and-complete-the-historical-stories).

- [x] All 28 stories can be reached on foot with people present. *The suite walks every place's story routes with its people in place.*
- [x] All seven activities can be tried, skipped and replayed. *`activities_by_day` and `activities_by_night`.*
- [x] The Log reaches 28 unique discoveries in any order. *`random_order_a`, `_b` and `_c`, with a save and reload in each.*
- [x] Both routes work with the keyboard and captions, with sound muted. *`routes_by_keyboard`.*
- [x] Log filters, class comparison and map guidance work. *`log_and_classes` and `guidance`; the map and route display were looked at again.*
- [x] People leave paths, doors and activities clear. *`check_people()` in every `life_` set. The Crow's Nest is left empty.*
- [x] Every suitable photograph found is in the gallery, with its ship, date, photographer and rights. *26 photographs; all load in the release build. Doubtful ones are left out.*
- [x] Every story has checked sources, an evidence label and image credits. *[F23b](milestone-3/handoffs/F23b.md). It says what was not checked again, and lists 12 pages for a person to open.*
- [x] Every place meets the performance limit, and a packaged macOS build runs. *[Benchmark](M3_BENCHMARK.md): slowest 12.5 ms. The real release build opens and closes.*
- [ ] The user accepts the look and the sound. *Waiting for the user.*

The boxes in each feature above were working lists. This list, the handoff notes and the suite are the record.

### Main risks

| Risk | How the plan handles it |
| --- | --- |
| People look unconvincing. This is the largest risk, because the project has never made any | F03 tests it first, and the user decides. Nothing else depends on it until wave 3 |
| Twenty stories invite plausible errors | Every claim is sourced, leads are marked unverified, and the reviewer opens sources |
| People and props look wrong in baked light | F03 and F19 solve it once for everyone |
| People block routes or slow the game | One shared check, fixed limits, and a benchmark for each place |
| Agents wait for the shared Mac | Two separate locks, mostly light features, and no more than two heavy ones |
| Menu or tune rights are unclear | Use a labelled modern copy instead |
| A photograph of *Olympic* is passed off as *Titanic*. This mistake is common online | F24 checks each picture against a second source, and labels the ship on screen |
| Photograph rights differ between countries | F24 records the rights for each one, and the user decides doubtful cases |
| Sound cannot be judged by agents | F04 and F23 give the user a listening list |

### Not in Milestone 3

Remappable keys, spyglass, new rooms, ship motion, new sea and smoke effects, and correcting the centre propeller model.
