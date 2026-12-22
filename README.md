# RMS Titanic 3D Explorer

An interactive 1:1 scale 3D historical exploration experience of RMS *Titanic* built in **Godot 4.8 (GDScript, Forward+)** with a reproducible **Blender 5.3.1** asset pipeline.

See [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) for the full design and milestone roadmap, [docs/EXTERIOR_COMPARISON.md](docs/EXTERIOR_COMPARISON.md) for the Milestone 1 exterior source evaluation, and [docs/M1_PERF_BASELINE.md](docs/M1_PERF_BASELINE.md) for native Apple Silicon performance measurements.

## Quick Start (macOS)

```sh
# Launch directly in Godot 4.8
godot --path .
```

### Controls
- **WASD / Arrows + Mouse**: Walk & look (`Shift` to brisk-walk)
- **E / Left-Click**: Inspect highlighted fact, operate prop, or open deckhouse door
- **V / Tab**: Toggle 360° Exterior Ship Orbit View (works from indoors too!)
- **N**: Toggle Late-Afternoon North Atlantic Day ↔ Starry Night of April 14, 1912
- **M**: Open Fast-Travel Deck Map
- **J**: Open Captain's Log
- **Esc**: Close panel / step back from interaction / return from orbit / Pause & Comfort Settings

## Reproducible Asset Pipeline & Verification

```sh
# 1. Align & export uncompressed exterior GLB (default: KantLex MIT source; also supports --source titanic4d)
blender --background --factory-startup --python-exit-code 1 --python tools/blender/align_exterior_model.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_interiors.py
blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_hero_props.py

# 2. Synthesize deterministic WAV audio assets
python3 tools/audio/generate_sfx.py

# 3. Import assets & run automated headless verification suite (73 checks)
godot --headless --import
godot --headless --script res://tests/run.gd

# 4. Export standalone macOS .app (requires Godot 4.8.stable export templates installed)
godot --headless --export-release "macOS" build/RMS_Titanic_3D_Explorer.app
```
