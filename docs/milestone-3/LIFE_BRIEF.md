# Placing people: one-page brief

For F20, F21 and F22. Read this page, `AGENTS.md`, and your place's goal in the [plan](../MILESTONE_3_PLAN.md#6-feature-briefs). You do not need the rest of the plan or the other handoff notes.

## Your files, and only these

- `scenes/life/<place>.tscn`: people and loose props. It is already in the game, at its parent's origin.
- `tests/m3/life_<place>.gd`: your checks and review cameras.
- `docs/milestone-3/handoffs/FNNx.md`: under half a page.
- `tests/fixtures/keep_clear.gd`: only to add a place that must stay clear.

Change nothing else. If a script, model or room needs a change, stop and report it.

## Rules

- **People:** only the figures below, which have MPFB bodies and faces. Make no other body, not even for the distance. They are unnamed and stand for no real person.
- **Time:** by day, an afternoon at sea. By night, April 14 at about 10:20 pm: ordinary evening life. Never show the collision or the evacuation.
- **Numbers:** at most 12 people visible at once on deck, 8 in a room, 1 in a cabin or the Marconi Room. Fewer is often better.
- Someone's clothes and work must suit the place and class. A historical claim needs a source you have opened.

## A person

Instance `scenes/people/<figure>.tscn` and set: `clip`, `render_layer` (**1 on deck, 2 in rooms**), `time_of_day` (`both`, `day`, `night`), `phase` (seconds, different for each neighbour), `tint` (slight), and `path` for walkers. They face -Z. Feet are at y = 0. A seated person's hips are over the origin.

| Figure | Clips besides `stand`, `talk`, `walk` |
| --- | --- |
| `first_class_man`, `second_class_man`, `third_class_man` (each also `_bare`: no hat, for indoors) | `sit`, `sit_read`, `lean_rail` |
| `woman` (First Class, hat), `second_class_woman` (hat), each also `_bare` (no hat, for indoors); `third_class_woman`, `officer` | `sit`, `sit_read`, `lean_rail` |
| `first_class_woman_2` (grey hair, plum), `second_class_woman_2` (auburn hair, blue), `third_class_woman_2` (fair hair, apron): no hats. Use them so that no two women in one view are alike | `sit`, `sit_read`, `lean_rail` |
| `girl` | `sit`, `sit_read` |
| `steward` | `work` (tray) |
| `fireman` | `work` (shovel), `lean_rail` |

- **Walkers** need a `Path3D` at least 1.2 m long, open or closed. They take 0.35 m each side of it, are not solid, and wait for visitors.
- **Rails:** `lean_rail` fits a rail 0.98 m high, 0.40 m ahead of the figure.
- **Seated** legs reach up to 0.36 m to each side and 0.65 m ahead. Leave that room.
- **Props:** `scenes/props/life/` or `assets/models/props/life/`; sizes are in [F19's note](handoffs/F19.md). No colliders. Never add lights.
- Positions already tried: `tests/fixtures/f18_people.gd`.

## Checking

Your test follows `tests/m3/boiler_room.gd`: `LOCATION`, `SPACE`, `VIEWS`, and `func check(suite, main, space)`. Its heart is one line:

```gdscript
await preload("res://tests/fixtures/people_checks.gd").check_people(suite, main, space.get_node("Life"))
```

```sh
lockf -k /tmp/titanic-m3-test.lock godot --headless --fixed-fps 60 --script res://tests/run.gd -- --part=m3 --only=life_<place>
lockf -k /tmp/titanic-m3-gpu.lock godot --script res://tests/capture_m3.gd -- --only=life_<place> --moving
```

Without `lockf`, run one Godot at a time. Move people until the check passes. Never weaken the check.

## Keeping it lean

- Read parts of files: `grep -n`, then `sed -n`. Do not print whole scripts, scenes or test logs. Filter tests with `grep -E 'FAIL|Summary|ERROR'`.
- Join captures into **one contact sheet** per round and open that. Open a single picture only to judge a fault. Three rounds should be enough.
- Run only your own test while working. Whoever merges runs the whole suite.
- Stop when *Done when* is met. Commit after each working step, so that someone else could continue.
- Report in under 200 words: result, final test line, contact sheet path, open problems.
