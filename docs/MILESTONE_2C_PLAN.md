# Milestone 2C plan: orchestration guide

Milestone 2C adds second class, third class and Boiler Room 6 after 2B is finished. The work is split into **15 features, each sized for one session**. An orchestrator can run them with a team of agents, or you can start any ready feature on its own.

| Document | Who reads it |
| --- | --- |
| This guide | The orchestrator, or you when choosing the next feature |
| [Reference](milestone-2c/REFERENCE.md) | Everyone. It holds working rules, fixed names, door positions, evidence and sources |
| [Feature briefs](#2-features) | Whoever builds that feature |
| `milestone-2c/handoffs/FNN.md` | Written by each finished feature for those that follow |

**What visitors get:** five new spaces, three deck doors and two labelled passages between decks.

| Room | Main space | Second space | Way in |
| --- | --- | --- | --- |
| `second_class` | Library, C-Deck | Two-berth stateroom, E-Deck | New entrance house, aft Boat Deck |
| `third_class` | General Room, C-Deck | Four-berth cabin, F-Deck | Poop bulkhead, aft well deck |
| `boiler_room` | Both stokeholds, tank top | None | Forecastle bulkhead, forward well deck |

**Decisions already made**

- Build all rooms new with the 2B tools. The KantLex interiors are size references only.
- Give each space its own scene, model and light bake. Library and stateroom can then be built at the same time.
- Leave playing the piano, closing the watertight door and folding the basin to Milestone 3. 2C only exports the moving parts.

---

## 1. Entry check

The orchestrator does this once, before any feature starts. If something has changed, correct the reference and briefs first.

**Checked on 23 December 2026 at commit `afb46c1`, in a clean clone.** Every item passes, so F01, F02, F03 and F13 can start.

- [x] 2B is committed. Its tests, captures and benchmark pass.
- [x] `sh tests/run_parallel.sh` passes on a clean checkout: **248 checks**, 0 failed.
- [x] These still work as described:
  - `Kit` and `Frame` in `interior_kit.py`, and `finish()` with `--quick` in `interior_light.py`
  - `ROOM_FINISHES` in `material_enhancer.gd`
  - `RoomLighting` with `live_sun`, and `RoomColliders`
  - The `rooms` test part, `capture_m2b.gd` and `benchmark_m2b.gd`
- [x] 2B room measurements, from a release build on Apple M6 at 1920 × 1080:

  | Room | Triangles | File size | Worst p95 frame time |
  | --- | ---: | ---: | ---: |
  | Grand Staircase | 742,279 | 36.1 MB | 11.03 ms |
  | Café Parisien | 441,616 | 23.4 MB | 9.56 ms |

- [x] On 23 December 2026 the user approved creating `milestone-2c`, feature branches and worktrees, and committing to them locally. Pushing, pull requests and merging into `main` still need approval.
- [x] A `milestone-2c` branch exists, made from `afb46c1`.

**Known issues that do not block the first features**

- The Godot 4.8 export templates are not installed. F15 needs them for the packaged macOS build.
- `export_benchmark.py --pack-only` says to run the pack with `--main-pack`, but the release engine refuses that option. Until the templates are installed, copy an earlier `Benchmark.app`, replace the `.pck` in its `Contents/Resources`, and run `codesign --force --deep -s -` on the copy. F15 should correct the script's note.
- The first staircase entry had one 494 ms frame. The second entry's longest was 11.3 ms.

---

## 2. Features

**Size:** S is a short session, M a normal one, and L a full one. Only the orchestrator edits the Status column. Use *Not started*, *In progress*, *In review*, *Merged* or *Blocked*.

| ID | Feature | Needs | Size | Status |
| --- | --- | --- | --- | --- |
| [F01](milestone-2c/F01-room-travel.md) | Safe room travel and multi-space rooms | Entry check | L | Merged |
| [F02](milestone-2c/F02-interior-parts.md) | Shared interior parts and finishes | Entry check | L | Merged |
| [F03](milestone-2c/F03-deck-entrances.md) | Deck entrances | Entry check | M | Merged |
| [F04](milestone-2c/F04-walkable-skeleton.md) | Walkable skeleton of every room | F01 | L | Merged |
| [F05](milestone-2c/F05-general-room.md) | Third-class General Room | F02, F04 | L | Merged |
| [F06](milestone-2c/F06-third-class-cabin.md) | Third-class cabin | F02, F04 | M | Merged |
| [F07](milestone-2c/F07-library-structure.md) | Library structure | F02, F04 | L | Merged |
| [F08](milestone-2c/F08-library-furnishing.md) | Library furnishing | F07 | L | Merged |
| [F09](milestone-2c/F09-stateroom.md) | Second-class stateroom | F02, F04 | M | Merged |
| [F10](milestone-2c/F10-boiler-structure.md) | Boiler Room structure and firelight | F02, F04 | L | Merged |
| [F11](milestone-2c/F11-boiler-machinery.md) | Boiler Room machinery and detail | F10 | L | Merged |
| [F12](milestone-2c/F12-deck-map.md) | Deck map below the waterline | F04 | S | Merged |
| [F13](milestone-2c/F13-sound.md) | Room sound and footsteps | Entry check | S | Merged |
| [F14](milestone-2c/F14-stories.md) | One sourced story per room | F05, F08, F11 | M | Merged |
| [F15](milestone-2c/F15-integration.md) | Full verification and documentation | All others | L | Merged |

```mermaid
flowchart LR
  E[Entry check] --> F01 & F02 & F03 & F13
  F01 --> F04
  F04 --> F05 & F06 & F07 & F09 & F10 & F12
  F02 --> F05 & F06 & F07 & F09 & F10
  F07 --> F08
  F10 --> F11
  F05 & F08 & F11 --> F14
  F03 & F06 & F09 & F12 & F13 & F14 --> F15
```

**Longest chain:** F01 → F04 → F07 → F08 → F14 → F15. The F10 → F11 route has the same length. Start F01 first and keep these chains moving.

### Suggested order

| Wave | Start | Merge before the next wave |
| --- | --- | --- |
| 1 | F01, F02, F03 | F01, F02 |
| 2 | F04, F13 | F04 |
| 3 | F07, F10, F05 | F07, F10 |
| 4 | F08, F11, then F09, F06 and F12 as places free up | F05, F08, F11 |
| 5 | F14, and anything left | All |
| 6 | F15 | — |

**Run no more than three agents at once.** Every bake, test and capture takes turns on one Mac, so a fourth agent would mostly wait.

---

## 3. File ownership

Two running features must never own the same file. Generated models and images cannot be merged, so one feature owns each.

| File | Owner |
| --- | --- |
| `interior_manager.gd`, `atmosphere_controller.gd`, `door_portal.gd`, `room_colliders.gd`, `main.gd` | F01 |
| `room_lighting.gd` | F01, then F10 |
| `interior_kit.py`, `build_grand_staircase.py` | F02 |
| `build_hero_props.py`, `boat_deck_details.glb`, `deck_collider_builder.gd` | F03 |
| `ship_exterior.tscn`, the three room scenes, `run_parallel.sh`, `capture_m2c.gd`, `benchmark_m2c.gd` | F04 |
| `tests/run.gd` | F01, then F04, then F15 |
| Each space's five files | The feature that builds the space |
| `deck_map_overlay.gd` | F12 |
| `audio_manager.gd`, `generate_sfx.py` | F13 |
| `facts.json`, `sources.json`, new media | F14 |
| Shared documents, `export_benchmark.py` | F15 |

**Three shared files have narrower rules**

| File | Rule |
| --- | --- |
| `material_enhancer.gd` | F02 adds a separate block of finishes per space. After that, a space feature may adjust values only in its own block |
| `locations.json` | F04 adds the records. A main-space feature may then adjust only its own record's `spawn_position`, `spawn_yaw_deg` and `fallback_spawns`. F12 may adjust map label fields. F14 may adjust descriptions |
| `assets/ATTRIBUTION.md` | Any feature may add an entry for an asset it introduces |

If a feature needs a change to a file it does not own, choose one:

1. The owner is still running: ask the owner to make the change.
2. The owner has merged: assign a small, separate fix, merge it, then update the waiting feature.
3. It changes a fixed name or interface: update the reference and tell every affected agent before anyone continues.

---

## 4. Running an agent team

### Set up

- `milestone-2c` is the integration branch. The orchestrator is the only one who merges into it.
- Give each feature its own worktree and branch from the current `milestone-2c`. Name branches `m2c-f05-general-room`, with a hyphen after `m2c`.
- Commit messages start with the feature ID, such as `F05: Build third-class General Room`.

### Start a feature

Check that everything in its Needs column is *Merged*, then send this:

```text
Build feature FNN of Milestone 2C in the Titanic 3D Explorer.

Your branch is m2c-fNN-<name>, in its own worktree.
Read these first, in order:
1. AGENTS.md
2. docs/milestone-2c/FNN-<name>.md (your brief)
3. The sections of docs/milestone-2c/REFERENCE.md that the brief lists
4. Handoff notes for: <the features it needs>

Edit only the files listed under "Owns" in the brief.
Use the lock in REFERENCE.md section 1 for every bake, test, capture and benchmark.
You may commit to your branch. Do not push, merge or edit the status table.
Finish by writing docs/milestone-2c/handoffs/FNN.md.
Reply with the result, checks run and their output, differences from the brief, and open problems.
If you are blocked, or a fixed name must change, stop and tell me instead of working around it.
```

Include the approval to commit only if the user has given it.

### Review and merge

An agent's report is not proof. For each finished feature:

1. **Scope:** the diff touches only owned files, and fixed names are unchanged.
2. **Brief:** each *Done when* item has evidence.
3. **Appearance:** open the captures for the changed views, plus one or two older ones. Compare them with the 2B rooms and the source photographs.
4. **Merge** into `milestone-2c`, one feature at a time.
5. **Check the merged result:** run the import and full tests on `milestone-2c`. The number of checks must not fall.
6. **Update** the status table, then tell running agents about any change that affects them.

If the merged tests fail, fix that before merging anything else. Return a problem to the agent that built the feature while it still has the context.

### If something goes wrong

| Problem | Response |
| --- | --- |
| An agent runs out of session | Its next session starts from the brief, its branch and a partial handoff note. Every brief has a stopping point that leaves the project working |
| Conflict in a generated model or image | Never merge it by hand. Keep the owner's builder changes and rebuild |
| Room is over the performance budget | Its builder reduces hidden geometry first. Ask the user before removing a required feature |
| Evidence contradicts the plan | Prefer the primary source, record the change in the reference, and tell the user if it changes what visitors see |

### Ask the user

Bring these to the user rather than deciding them: approval to commit, push or open a pull request; dropping or replacing a required item; a visible departure from the evidence; and final acceptance of how each room looks.

---

## 5. Building one feature on its own

1. Pick a feature whose Needs are all *Merged*. F01, F02, F03 and F13 need only the entry check.
2. Start a session with: *"Build F05 from docs/milestone-2c/F05-general-room.md."*
3. The session follows the brief and the working rules in the reference.
4. Review the result, then set its status to *Merged* once it is on `milestone-2c`.

To work through everything alone, use this order: F01, F02, F03, F04, F06, F05, F09, F07, F08, F10, F11, F12, F13, F14, F15. The small cabin comes first because it tests the new parts at low cost.

**Useful stopping points**

- After **F04**, every room can be walked in plain form.
- After **F05 and F06**, third class is complete apart from its sound, map and story.
- After **F08 and F09**, so is second class.
- After **F11**, so is the Boiler Room.

---

## 6. 2C is complete when

F15 proves each point, and the user accepts the captures. The evidence is in the [F15 handoff](milestone-2c/handoffs/F15.md). **The user has not yet accepted the captures or listened to the sound.**

- [x] All seven interiors can be reached by map and on foot.
- [x] All six door pairs work in both directions, and the Bridge remains seamless.
- [x] Travel between rooms, failed loads and blocked arrival points all behave safely.
- [x] Window views are correct by day and night.
- [x] Each room meets the [performance budget](milestone-2c/REFERENCE.md#performance-budget-per-room).
- [ ] The packaged macOS build includes and runs the new rooms. *Partly proven: the content runs in a reused release engine. A build from the Godot 4.8 export templates is untested, because they are not installed.*
- [x] Shared documentation matches the result.

---

## 7. Known risks

| Risk | Where it is settled |
| --- | --- |
| Positions scaled from 1911 plans may be about 5% off | F04 freezes them after a check for better plans |
| The aisle between the boilers may feel tight | F04 tests it before any detail is built |
| Ceiling heights and some colours are estimates | Labelled in each builder. F15 collects them |
| Three rooms add about 100 MB of generated models | Full bakes are committed once per space |
| Encyclopedia Titanica blocks automated reading | A person can check cabin details by hand |
