# Camera, sound, menus and tools: one-page brief

For Milestone 4 parts that are systems, not surfaces. Read this page, `AGENTS.md`, and the goal in your prompt. Skip the plan and other handoff notes.

**The bar:** it should feel made by a big studio. Movement has weight and eases in and out. Nothing snaps, pops or blocks the visitor. Every choice is remembered.

## Your files

Only those in your prompt, plus `tests/m3/m4_<part>.gd` and `docs/milestone-4/handoffs/<part>.md` (under half a page). If other shared code must change, stop and report it.

## What to build on

- **Settings:** `GameState.settings`, defaults in `_default_settings()`, `set_setting(key, value, persist)`, signal `settings_changed`. Unknown keys from old saves must do no harm.
- **Quality:** `GraphicsQuality.level` (`LOW`, `MEDIUM`, `HIGH`, `ULTRA`) and `level_changed`.
- **Day and night:** `AtmosphereController.blend_changed(t)`.
- **Panels and keys:** `scripts/ui/input_router.gd` owns input. `Esc` closes the top panel first. Copy how `captains_log.gd` opens, takes focus and closes.
- **Cameras:** `camera_rig.gd` keeps exactly one active `Camera3D`. Never set `current` yourself.
- **Travel:** `interior_manager.gd` locks controls during a transfer. Do nothing while it is busy.
- **Style:** navy `#0E1726`, parchment `#F4ECD8`, brass `#C8A252`, serif headings, text scale 0.9 to 1.3.

## Rules

- Reduced motion removes movement that the visitor did not cause. Captions cover sounds that matter.
- Everything works by keyboard alone.
- Old saves open. New settings have safe defaults.
- No downloads. Sounds come from `tools/audio/generate_sfx.py`.

## Checking

As in `tests/m3/log_and_classes.gd` for panels and `sound_set.gd` for sound (which needs `REAL_TIME`).

```sh
lockf -k /tmp/titanic-m3-test.lock godot --headless --import 2>&1 | grep -E 'ERROR|Parse'
lockf -k /tmp/titanic-m3-test.lock godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_<part> 2>&1 | grep -E 'FAIL|Summary|SCRIPT ERROR'
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/capture_m3.gd -- --only=m4_<part> --moving 2>&1 | grep -E 'ERROR|error'
godot --headless --script res://tests/contact_sheet.gd -- m4_<part>      # prints the sheet's path
```

Also run the older parts your change could break: `--part=systems`, `--part=walk`, or a named file in `tests/m3/`.

## Keeping it lean

- **Last step of every part:** the whole suite, about a minute: `lockf -k /tmp/titanic-m3-test.lock sh tests/run_parallel.sh 2>&1 | grep -E 'FAIL|TOTAL'`. It must end with 0 failed. Leave nothing running in the background.
- **Be quick:** run independent slow commands side by side in one call (`&` and `wait`, a log for each), such as separate test parts. At most 6 Godot test runs at once, and one graphics or Blender job, because of memory. Your own measuring scripts should finish in about a minute. Never skip or thin out a check to save time.
- Print parts of files: `grep -n`, then `sed -n`. Filter all logs.
- One contact sheet per round, at most four views, three rounds.
- Commit after each working step. Stop at your step budget with something finished.
- Report in under 200 words: result, final test line, contact sheet path, what nobody has heard or felt, open problems.
