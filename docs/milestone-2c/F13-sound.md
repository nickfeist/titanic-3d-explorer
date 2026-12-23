# F13: Room sound and footsteps

**Goal:** give each new room its own sound.

**Needs:** entry check. It can be merged at any time, but the full check needs F04. **Size:** S.

**Read:** [Reference](REFERENCE.md) sections 1, 2 and 6. Also `scripts/autoload/audio_manager.gd` and `tools/audio/generate_sfx.py`.

**Owns:** `scripts/autoload/audio_manager.gd`, `tools/audio/generate_sfx.py`, and new files in `assets/audio/`.

## Build

| Profile | Room tone | Ocean |
| --- | --- | --- |
| `second_class` | Quiet, carpeted hush with a faint clock | Low and heavily muffled |
| `third_class` | Wooden room with faint engine vibration and creaks | Muffled, slightly stronger |
| `boiler_room` | Furnace roar with a slow fan and pump rhythm | Almost silent |

- Profile names must match the location IDs exactly. `InteriorManager` passes the ID straight through.
- Add each tone to the list of looping sounds.
- Add linoleum footsteps under the surface name `linoleum`. Reuse `carpet` and `steel`.
- Keep the Boiler Room comfortable at the default volume. It should be the loudest room, without drowning out captions or prompts.
- Generate everything from code, so that rebuilding gives identical files. Do not change existing sounds.
- Add a furnace door or shovel sound only if it is convincing.

## Check

- Listen to each loop for at least two full cycles. There must be no click or obvious pattern.
- Enter and leave each room and check the fades, including between rooms.
- Walk on carpet, linoleum and steel.
- Mute and change each volume slider.
- If F04 is not merged yet, call `set_environment_profile` directly from a test. Note that the walk-through check remains for F15.

A person should judge the final sound by ear. Say in the handoff note whether that has happened.

## Done when

- [ ] All three profiles and the new footsteps work.
- [ ] Rebuilding the audio leaves existing files unchanged.
- [ ] All tests pass.

**Not included:** speech, music or the piano (Milestone 3).
