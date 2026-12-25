# Models and joins: one-page brief

For parts G1 to G7. Read this page, `AGENTS.md`, `.agents/skills/blender-pipeline/SKILL.md` and the goal in your prompt. Skip the plan. Look up sizes in `docs/SHIP_GEOMETRY_REFERENCE.md` before measuring anything.

**The bar:** every object survives being looked at from 50 cm. Round things are round, edges catch the light, and things that touch are really joined: bolted, lashed or standing on something.

## Rules

- **Sizes and shapes** come from evidence or existing models. Note anything estimated in your handoff. Never add a famous detail that has no source.
- **Round parts:** at 50 cm no straight edge may show in the outline. About 64 sides for a 0.7 m ring, 24 for a 5 cm pipe. Sweep one continuous curve, never a chain of short cylinders.
- **Edges:** bevel 2 to 6 mm, with smooth shading and weighted normals. Turnings are lathed profiles.
- **Joins:** a part may enter another only where a real one would, by less than 2 cm, and with a flange, bracket or weld to show for it. Nothing hangs in the air. Leave 5 mm between faces that would flicker.
- **Triangles:** at most 400,000 more for the whole ship. Repeat one mesh as linked copies. Give anything smaller than 1 m its own node group so part 19 can hide it far away.
- **Names stay.** Material names choose the finish, node names are used by scripts and tests. Check with `grep -rn '<name>' scripts scenes tests` before changing one.
- **Walking routes stay clear.** Solid shapes come from `deck_collider_builder.gd`, not the model. If an object moves, report the collider that must follow.
- `fittings.py` has the pivot rule in `AGENTS.md`, point 1. Read it.
- After a rebuild also run what depends on it: `bake_deck_ao.py` (forward Boat Deck), `build_deck_view.py`, and `build_fourth_funnel.py` when Funnel 4 changes.
- **People use these:** keep each bench's and deck chair's place and seat height (0.43 m for benches), and the rail height that people lean on (0.98 m). Run the `life_*` tests for those decks.
- **From the source model:** deck chairs and cowl vents come in with `titanic_exterior.glb`. Replace them in `align_exterior_model.py` at the same places, and keep the vents inside their colliders (`Vent` in `deck_collider_builder.gd`).
- **Boats:** the covers sway by boat position, listed in both `build_ship_detail.py` and `cloth_wind.gdshader`. Keep the two the same.
- No downloads.

## Checking

```sh
B="lockf -k /tmp/titanic-m3-gpu.lock blender --background --factory-startup --python-exit-code 1 --python"
$B tools/blender/<script>.py 2>&1 | grep -E 'Error|Traceback|WARN' ; $B tools/blender/find_clipping.py
lockf -k /tmp/titanic-m3-test.lock godot --headless --import 2>&1 | grep -E 'ERROR|Parse'
lockf -k /tmp/titanic-m3-test.lock godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=m4_<part> 2>&1 | grep -E 'FAIL|Summary|SCRIPT ERROR'
lockf -k /tmp/titanic-m3-test.lock godot --headless --script res://tests/run.gd -- --part=walk 2>&1 | grep -E 'FAIL|Summary'
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/capture_m3.gd -- --only=m4_<part>
godot --headless --script res://tests/contact_sheet.gd -- m4_<part>      # prints the sheet's path
```

After moving or enlarging anything, run every `tests/m3/` file for that deck, not only your own: a moved capstan once blocked the walk to two stories. After the last model change, write the counts again with `find_clipping.py -- --json=docs/milestone-4/clipping.json` and lower the limits in `m4_clipping.gd`, never raise them.

Keep scratch files in a folder of your own, named after your part.

Your `tests/m3/m4_<part>.gd` follows `tests/m3/m4_hero.gd` and holds close-up views, 0.5 to 2 m from the objects.

## Keeping it lean

- **Last step of every part:** the whole suite, about a minute: `lockf -k /tmp/titanic-m3-test.lock sh tests/run_parallel.sh 2>&1 | grep -E 'FAIL|TOTAL'`. It must end with 0 failed. Leave nothing running in the background.
- **Be quick:** run independent slow commands side by side in one call (`&` and `wait`, a log for each), such as separate test parts. At most 6 Godot test runs at once, and one graphics or Blender job, because of memory. Your own measuring scripts should finish in about a minute. Never skip or thin out a check to save time.
- Filter all logs. Print parts of files.
- One contact sheet per round. Fix by class of object, not one at a time.
- Commit after each working step. Stop at the step budget with something finished.
- Report in under 200 words: result, final test line, clipping count before and after, triangles added, contact sheet path, open problems.
- After any rebuild of the exterior, rerun `tools/windows/build_window_table.gd` (see `handoffs/07.md`), or panes show the wrong rooms. Then rerun `tools/blender/bake_ship_light.py` (95 s, see `handoffs/08-bounce.md`). And `tools/ui/build_chart.py`, which draws the chart from the model.
