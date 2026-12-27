# Milestone 3 · Life aboard

**Limit:** 95th-percentile frame time of 16.7 ms or less in every view, at the shipping settings. The aim is 15 ms or less, because Milestone 4 adds more effects.

## Method

`tests/benchmark_m3.gd` visits every place with views in `tests/m3/`, by day and by night, with people moving. It makes a full turn on the spot over three seconds from each view. In rooms it also times the entry through the door. A view fails above 16.7 ms at p95 or below 60 FPS.

Computer and settings: Godot 4.8 stable, arm64 macOS release, Metal Forward+, Apple M6, 1920 × 1080 at 1× scale, 8× MSAA.

## Release measurements

CPU and GPU columns are mean rendering times in ms.

| Room and view | Light | FPS | p95 ms | CPU | GPU | Draw calls |
|---|---|---:|---:|---:|---:|---:|
| `boat_deck`, arrival | day | 100 | 11.17 | 0.20 | 9.89 | 988 |
| `boat_deck`, arrival | night | 98 | 11.30 | 0.15 | 10.10 | 523 |
| `boiler_room`, arrival | day | 120 | 8.50 | 0.53 | 6.38 | 41 |
| `boiler_room`, arrival | night | 120 | 8.50 | 0.48 | 6.34 | 41 |
| `bow`, arrival | day | 112 | 10.50 | 0.99 | 8.59 | 842 |
| `bow`, over the well | night | 111 | 10.85 | 0.78 | 8.30 | 342 |
| `bridge`, watch | day | 106 | 11.34 | 0.18 | 9.35 | 994 |
| `bridge`, watch | night | 100 | 12.50 | 0.16 | 9.89 | 668 |
| `cafe_parisien`, menus table | day | 114 | 9.63 | 0.48 | 8.58 | 125 |
| `cafe_parisien`, arrival | night | 118 | 9.28 | 0.56 | 7.36 | 95 |
| `cloth_wind`, ensign | day | 111 | 10.90 | 0.13 | 8.70 | 495 |
| `cloth_wind`, boats | night | 102 | 10.93 | 0.13 | 9.76 | 467 |
| `crows_nest`, glasses box | day | 114 | 10.50 | 0.17 | 8.45 | 883 |
| `crows_nest`, glasses box | night | 112 | 10.71 | 0.84 | 7.98 | 446 |
| `fourth_funnel`, arrival | day | 108 | 10.10 | 0.16 | 9.17 | 758 |
| `fourth_funnel`, marker | night | 115 | 10.41 | 0.10 | 8.46 | 245 |
| `grand_staircase`, arrival | day | 111 | 10.71 | 0.09 | 8.63 | 266 |
| `grand_staircase`, arrival | night | 111 | 10.72 | 0.09 | 8.70 | 246 |
| `guidance`, arrival | day | 101 | 11.04 | 0.18 | 9.81 | 986 |
| `guidance`, arrival | night | 99 | 11.16 | 0.14 | 10.08 | 529 |
| `life_boat_deck`, bench | day | 101 | 11.15 | 0.18 | 9.79 | 984 |
| `life_boat_deck`, arrival | night | 99 | 11.18 | 0.14 | 10.07 | 529 |
| `life_boiler_room`, arrival | day | 120 | 8.51 | 0.54 | 6.40 | 41 |
| `life_boiler_room`, arrival | night | 120 | 8.46 | 0.52 | 6.37 | 41 |
| `life_bow`, rail | day | 111 | 10.58 | 1.01 | 8.83 | 924 |
| `life_bow`, forecastle | night | 113 | 10.85 | 0.76 | 7.98 | 297 |
| `life_bridge`, starboard | day | 106 | 11.40 | 0.18 | 9.40 | 990 |
| `life_bridge`, starboard | night | 100 | 12.50 | 0.16 | 9.89 | 670 |
| `life_cafe_parisien`, middle tables | day | 116 | 9.49 | 0.60 | 8.40 | 126 |
| `life_cafe_parisien`, forward table | night | 117 | 9.34 | 0.59 | 7.64 | 98 |
| `life_grand_staircase`, aft balustrade | day | 112 | 10.59 | 0.10 | 8.43 | 265 |
| `life_grand_staircase`, aft balustrade | night | 112 | 10.58 | 0.10 | 8.45 | 245 |
| `life_marconi_room`, settee | day | 112 | 9.87 | 0.12 | 8.82 | 287 |
| `life_marconi_room`, window side | night | 114 | 9.89 | 0.13 | 8.49 | 384 |
| `life_promenade`, rail | day | 107 | 10.21 | 0.16 | 9.26 | 850 |
| `life_promenade`, rail | night | 115 | 10.01 | 0.10 | 8.42 | 292 |
| `life_second_class_library`, port side | day | 109 | 10.38 | 0.07 | 9.11 | 173 |
| `life_second_class_library`, port desks | night | 111 | 10.37 | 0.08 | 8.93 | 139 |
| `life_second_class_stateroom`, from door | day | 120 | 8.51 | 0.66 | 6.55 | 138 |
| `life_second_class_stateroom`, from door | night | 120 | 8.48 | 0.63 | 6.51 | 86 |
| `life_stern`, rail | day | 112 | 9.97 | 0.14 | 8.81 | 578 |
| `life_stern`, bench | night | 116 | 10.01 | 0.11 | 7.93 | 231 |
| `life_third_class_cabin`, berth aft | day | 120 | 8.53 | 0.62 | 6.20 | 87 |
| `life_third_class_cabin`, berth forward | night | 120 | 8.51 | 0.61 | 6.21 | 57 |
| `life_third_class_general_room`, evening settee | day | 113 | 10.32 | 0.07 | 8.41 | 137 |
| `life_third_class_general_room`, evening draughts | night | 113 | 10.33 | 0.08 | 8.25 | 99 |
| `log_and_classes`, arrival | day | 101 | 11.10 | 0.18 | 9.82 | 986 |
| `log_and_classes`, arrival | night | 99 | 11.20 | 0.14 | 10.10 | 528 |
| `marconi_room`, key | day | 111 | 9.81 | 0.75 | 8.90 | 221 |
| `marconi_room`, desk | night | 111 | 10.07 | 0.97 | 8.92 | 403 |
| `promenade`, screen end | day | 108 | 10.27 | 0.16 | 9.22 | 860 |
| `promenade`, arrival | night | 114 | 9.97 | 0.10 | 8.48 | 284 |
| `routines`, starboard | day | 101 | 10.62 | 0.19 | 9.84 | 972 |
| `routines`, starboard | night | 101 | 11.80 | 0.12 | 9.85 | 402 |
| `second_class`, writing desk | day | 112 | 10.25 | 0.07 | 8.74 | 157 |
| `second_class`, writing desk | night | 114 | 9.88 | 0.07 | 8.60 | 130 |
| `stern`, wake | day | 111 | 10.62 | 0.12 | 8.65 | 495 |
| `stern`, wake | night | 114 | 10.74 | 0.13 | 8.06 | 213 |
| `third_class`, piano | day | 108 | 10.33 | 0.58 | 9.20 | 151 |
| `third_class`, piano | night | 108 | 10.88 | 0.52 | 9.19 | 104 |

Measured on 24 December 2026. All 30 sets and 192 views passed. Each row is the slowest view of a set by that light.

## Review pictures

```sh
godot --headless --import
godot --script res://tests/capture_m3.gd -- --moving
# Needs the 4.8 export templates; without them, see --pack-only in tests/export_benchmark.py.
python3 tests/export_benchmark.py --driver benchmark_m3.gd
build/visual-review/Benchmark.app/Contents/MacOS/"Titanic Benchmark"
```

Pictures go to `build/visual-review/m3/`. Add `--only=<file name in tests/m3/>` for one set or place.

## For the owner's ears

Check the current mix on headphones and laptop speakers. Walk from the bow to the bridge and listen for the shelter, then compare the café with the third-class General Room and cabin. Try the boiler room with movement on to hear coal being thrown.

| Sound | Question |
|---|---|
| Morse key | Is the 500 Hz note tiring when repeated? |
| Lookout bell | Bronze, not a chime? Do three strokes ring together? |
| Telephone ring and lift | Unlike the door bell? Is the lift heard over the wind? |
| Watertight door: bell, lever, rumble, shut | Urgent without pain? Heavy enough? Bearable for 30 s over the furnaces? |
| Menu page | Paper, or just hiss? |
| Piano | Sour but pleasant, like a slightly out-of-tune upright? |
| Distant whistle | A ship, not an organ? |
| Voices | People, or a machine? This is the least certain. |
| Crockery, shovel, flag | China, coal and cloth? |

## For the owner's eyes

### Not verified

These 12 pages refuse automated checks. A person should open each and confirm the picture and its rights line.

- https://www.loc.gov/pictures/item/2001704326/
- https://www.loc.gov/pictures/item/2001704335/
- https://www.loc.gov/pictures/item/2014691299/
- https://www.loc.gov/pictures/item/2002721382/
- https://www.loc.gov/pictures/item/2002721352/
- https://www.loc.gov/pictures/item/2002721297/
- https://www.loc.gov/pictures/item/2002721350/
- https://www.loc.gov/pictures/item/2002721353/
- https://www.loc.gov/pictures/item/2002721357/
- https://www.loc.gov/pictures/item/96503948/
- https://www.loc.gov/pictures/item/90707556/
- https://www.flickr.com/photos/nationalmaritimemuseum/3837184514/

### To decide

- **Clothes:** people wear their day clothes in the evening too.
- **Red ensign:** the stern flies a plain red flag. The [evidence](milestone-3/handoffs/F23b.md#the-stern-ensign) says that *Titanic* flew a Blue Ensign with the Union in the corner, and that the flag came down at night. Nothing has been changed.

### Not tried

- The guide pointer by hand, with a mouse.
- The release build from the real templates has been opened and its contents checked, but not played through by hand.
