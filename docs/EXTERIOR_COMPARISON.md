# Exterior 3D Pipeline Comparison (Milestone 1)

This document records the Milestone 1 comparison of the two pinned MIT-licensed Titanic 3D exterior sources per [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md#L25-L35).

## Pinned Inputs

| Source | Repository | Pinned Commit | Primary Input Checksum (SHA-256) | License |
| --- | --- | --- | --- | --- |
| **Titanic-4D** | `j-about/Titanic-4D` | `ad778362dfe1ced6b4445bf96671c9a76a060f9d` | `ship-lod1.glb`: `781b3edc43bbeb1e562179f57b5d964204593c2e6e1b3e416ea831bdeb509392` | MIT |
| **3D-Titanic-Model** | `KantLex/3D-Titanic-Model` | `661b58512d0bacd36ba2c5cd9dd060f0f105cb0d` | `manifest.json`: `ca4979faeaf65cf1c2bdcad4fa4bdefa050cea9db2c86986eec879e8cfb3ff9a` | MIT |

## Empirical Findings

### 1. Godot 4.8 Direct-Import Compatibility
- **Titanic-4D (`ship-lod1.glb`)**: Encoded with `EXT_meshopt_compression` + `KHR_mesh_quantization`. Stock Godot 4.8 rejects direct import while still returning exit code `0`. Blender 5.3.1 imports cleanly and exports uncompressed glTF 2.0.
- **KantLex (`3D-Titanic-Model`)**: Modular `.glb` files encoded with `KHR_draco_mesh_compression`. Stock Godot 4.8 rejects direct import while still returning exit code `0`. Blender 5.3.1 decodes Draco cleanly and exports uncompressed glTF 2.0.

### 2. Geometry & Boat Deck Walkthrough Comparison

| Criterion | `j-about/Titanic-4D` (`ship-lod1.glb`) | `KantLex/3D-Titanic-Model` (modular exterior GLBs) |
| --- | --- | --- |
| **Intact Hull Dimensions** | `269.062 m × 28.188 m × 62.50 m` | `269.073 m × 28.41 m × 63.46 m` (`hull.glb` beam `28.33 m`) |
| **Coordinate Convention** | glTF `+X` fwd, `+Y` up, `+Z` stbd; origin at FP keel | glTF `+X` fwd, `+Y` up, `+Z` stbd; origin at midship keel (`DRAFT = 10.54 m`) |
| **Triangles (raw intact)** | `69,966` (after removing overlapping `stern-wreck`) | `~805k` raw across exterior modules (`~180k–240k` after merging & light decimation) |
| **Boat Deck & Eye-Level Detail** | No lifeboats, no railings, no portholes, no anchors/fittings, simplified massing bridge, no Marconi deckhouse | Full teak Boat Deck planking, all 16 lifeboats + 4 collapsibles + Welin davits, open Bridge & Wheelhouse with fittings, Officers' Quarters, Marconi deckhouse, gym, anchors, ventilators, masts + Crow's Nest |
| **Day / Night Readiness** | 11 flat unlit materials; no porthole geometry or emission | Dedicated `porthole_lit_*` meshes and `nightglow_*` window materials already separated for dynamic Night illumination |

## Decision & Remaining Repairs

- **Selected Exterior Source**: **`KantLex/3D-Titanic-Model` (`661b58512d0bacd36ba2c5cd9dd060f0f105cb0d`)**, normalized and optimized via `tools/blender/align_exterior_model.py` (`--source kantlex`, default).
- **Why**: At eye level on the Milestone 1 route (*Boat Deck → open Bridge → lifeboats → Marconi Room*), KantLex already delivers authentic 1:1 Boat Deck planking, Welin quadrant davits and stowed lifeboats, open Bridge wings and wheelhouse framing, Officers' Quarters, Marconi deckhouse exterior, and pre-separated nightglow window/porthole groups.
- **Normalization & Optimization Applied in `align_exterior_model.py`**:
  1. Rotate `+90°` around Blender `+Z` and translate `-10.54 m` along Blender `Z` so Godot receives `-Z` bow, `+X` starboard, `+Y` up, waterline `Y = 0.0 m`.
  2. Exclude interior-only officers' furniture clutter that isn't visible from the exterior Boat Deck and skip `entrances.glb` lower-deck furniture in M1.
  3. Join hundreds of tiny per-porthole and per-plank objects into semantic zone meshes (`Hull`, `PortholesLit`, `Superstructure`, `BoatDeck`, `Deckhouses`, `Bridge`, `Lifeboats`, `Davits`, `Funnels`, `Masts`, `Anchors`, `SternGear`, `DeckFittings`) to keep Godot draw calls low.
  4. Apply a conservative planar/collapse decimation pass on ultra-dense lifeboats (~318k → ~55k tris) and deck fittings (~140k → ~50k tris) to stay smoothly within the M1 60 FPS Apple Silicon budget while preserving crisp silhouettes.
  5. Keep `--source titanic4d` supported in `align_exterior_model.py` so `ExteriorVisualSlot` remains provably swappable at any time (including future Sketchfab CC-BY upgrades such as Glen Rhodes's model).
- **Remaining Repairs Tracked for M2+**:
  - Add fine exterior deck handrails/stanchions along A-Deck Promenade and Forecastle/Poop decks where needed for close-up inspection.
  - Tune stair runs connecting Boat Deck ↔ A-Deck Promenade ↔ Bow/Stern well decks in Milestone 2.
