# Effects and finishes: one-page brief

For Milestone 4 parts seen on or around the ship. Read this page, `AGENTS.md`, and the goal in your prompt. Skip the plan and other handoff notes.

**The bar:** a modern big-studio game. Ask of each picture: would a stranger take it for a photograph at a glance? Name the worst thing in it, fix that, and look again. Real light and materials are subtle. Avoid glow on everything, strong colour, noise without a cause, and dirt on a ship ten days old.

## Your files

Only those in your prompt, plus `tests/m3/m4_<part>.gd` and `docs/milestone-4/handoffs/<part>.md` (under half a page). If shared code must change, stop and report it.

## How to plug in (from part 00)

- **Day and night:** connect to `AtmosphereController.blend_changed(t: float)`, 0 by day and 1 at night. Read `night_blend` once in `_ready`.
- **New exterior nodes:** add your scene or script to the `EFFECTS` list at the top of `scripts/world/exterior_effects.gd`. It is made once, on layer 1, and hidden in rooms.
- **Exterior finishes:** add a file in `scripts/world/finishes/` with `static func finish(src: StandardMaterial3D) -> Material`, null when the material is not yours, and list it in `scripts/world/exterior_finishes.gd`. It is asked before `MaterialEnhancer`'s own rules.
- **Quality:** `GraphicsQuality.level` is `LOW`, `MEDIUM`, `HIGH` or `ULTRA`, with the signal `level_changed`. HIGH is the shipping level and the one measured.
- **Reduced motion:** `GameState.is_reduced_motion()`, and the signal `settings_changed`.

## Rules

- 1 unit is 1 m. Bow is -Z, starboard +X, sea level y = 0. The ship stands still and the sea moves aft at 4.6 m/s in the shaders.
- By day the sun is at azimuth 47°, elevation 24°. At night there is no moon.
- Outdoors is render layer 1, rooms are layer 2. Rooms use the same sea and sky through `LocalOceanHorizon`: look at one café window if you touch either.
- Never change imported GLB materials. Never merge a generated image by hand.
- A headless run has no `RenderingDevice`. Test for null and fall back to something plain, without errors. Free every RID you make.
- Fade detail with `fwidth` before it can shimmer. Hide repeats: no pattern may be visible from orbit or the Crow's Nest.
- No downloads. Make textures with a script in `tools/` and commit both.
- History shown to visitors needs a source you have opened.

## Checking

Model your test on `tests/m3/m4_hero.gd`: `LOCATION`, `SPACE`, `VIEWS`, `func check(suite, main, space)`. Test behaviour a picture cannot show, in 3 to 8 checks.

```sh
lockf -k /tmp/titanic-m3-test.lock godot --headless --import 2>&1 | grep -E 'ERROR|Parse'
lockf -k /tmp/titanic-m3-test.lock godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_<part> 2>&1 | grep -E 'FAIL|Summary|SCRIPT ERROR'
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/capture_m3.gd -- --only=m4_<part> --moving 2>&1 | grep -E 'ERROR|error'
godot --headless --script res://tests/contact_sheet.gd -- m4_<part>      # prints the sheet's path
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/time_views.gd -- --only=m4_hero   # mean GPU ms by view
```

Orbit views are entries with a dictionary: see `m4_hero.gd`. Shader errors appear only in rendered runs, so read that output.

## Keeping it lean

- **Last step of every part:** the whole suite, about a minute: `lockf -k /tmp/titanic-m3-test.lock sh tests/run_parallel.sh 2>&1 | grep -E 'FAIL|TOTAL'`. It must end with 0 failed. Leave nothing running in the background.
- **Be quick:** run independent slow commands side by side in one call (`&` and `wait`, a log for each), such as separate test parts. At most 6 Godot test runs at once, and one graphics or Blender job, because of memory. Your own measuring scripts should finish in about a minute. Never skip or thin out a check to save time.
- Print parts of files: `grep -n`, then `sed -n`. Filter all logs.
- One contact sheet per round, at most four views. Open one full picture per round to judge fine detail. Four to six rounds is normal for a new look.
- Write a shader whole, then adjust numbers. Commit after each working step.
- Stop at your step budget with something finished, even if smaller.
- Report in under 200 words: result, final test line, GPU cost before and after, contact sheet path, open problems.
