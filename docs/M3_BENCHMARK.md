# Milestone 3 · Life aboard

**Limit:** 95th-percentile frame time of 16.7 ms or less in every view, at the shipping settings. The aim is 15 ms or less, because Milestone 4 adds more effects.

## Method

`tests/benchmark_m3.gd` visits every place with views in `tests/m3/`, by day and by night, with people moving. It makes a full turn on the spot over three seconds from each view. In rooms it also times the entry through the door. A view fails above 16.7 ms at p95 or below 60 FPS.

Computer and settings: Godot 4.8 stable, arm64 macOS release, Metal Forward+, Apple M6, 1920 × 1080 at 1× scale, 8× MSAA.

## Release measurements

CPU and GPU columns are mean rendering times in ms.

| Room and view | Light | FPS | p95 ms | CPU | GPU | Draw calls |
|---|---|---:|---:|---:|---:|---:|
<!-- TABLE -->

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

Nobody has listened to the new sounds. Judge each, on laptop speakers too.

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
- A macOS build from the real Godot 4.8 export templates.
