# F02: Shared interior parts and finishes

**Goal:** give the five spaces a common set of parts and materials, so that five sessions do not each invent a door or porthole.

**Needs:** entry check. **Size:** L. **Unblocks:** F05, F06, F07, F09, F10.

**Read:** [Reference](REFERENCE.md) sections 1, 2, 4 and 5. Also `interior_kit.py`, `interior_light.py`, `build_grand_staircase.py` and `build_cafe_parisien.py`.

**Owns:** `tools/blender/interior_kit.py`, `build_grand_staircase.py`, a new `tools/blender/interior_parts.py`, a new `tools/blender/build_interior_textures.py`, new finish textures, and the 2C blocks in `scripts/world/material_enhancer.gd`.

## Build

**1. Shared parts, in `interior_parts.py`**

Each takes a `Kit`, a position and a material, so that a space can restyle it.

| Part | Used by |
| --- | --- |
| Panelled door with frame, handle and sign | All |
| Porthole with ring, glass and deadlight | F05, F06, F09 |
| Exposed ceiling beam with rivets or edging | F05, F06, F07, F09 |
| Vertical boarding with visible joints | F05, F06 |
| Raised panelling and dado | F05, F07, F09 |
| Two-tier berth frame with mattress and pillow, separate from its end style | F06, F09 |
| Small washbasin unit with mirror; option for the folding type | F06, F09 |
| Ceiling globe lamp and bulkhead lamp | All |
| Fluted or plain column | F05, F07 |
| Pipe run with flanges, brackets and valve wheel | F06, F10, F11 |

Move `window`, `wall_with_windows`, `oak_door`, `dado`, `pilaster`, `column`, `settee` and `palm` from the staircase builder only where 2C reuses them. Keep the staircase's result unchanged.

**2. Finishes, in separate blocks per space**

| Block | Finishes |
| --- | --- |
| Library | `Sycamore`, `Mahogany`, `Tapestry`, `Wilton`, `Silk` |
| Stateroom | `Enamel`, `Porcelain`, `CabinCarpet`, `Floral` |
| General Room | `PinePaint`, `Dado`, `Teak`, `PatternTile` |
| Third-class cabin | `CabinPaint`, `SalmonLino`, `Blanket` |
| Boiler Room | `BoilerPlate`, `Lagging`, `ChequerPlate`, `Coal`, `Ash`, `RedLead`, `GaugeGlass` |

Separate the blocks with a comment and blank lines, so that later edits merge cleanly. Reuse existing finishes such as `White`, `Brass`, `Linen` and `Iron` where they fit. Generate textures from code, as 2B did. Avoid patterns that visibly repeat across a 17 m room.

**3. A sample sheet**

Build one small scene that shows every part and finish under day and night light. Keep it under `tests/fixtures/`, outside the shipped game.

## Test

- Rebuild the staircase with `--quick` before and after moving parts. Compare object names, vertex counts and bounds. Do not commit the quick rebuild.
- Every finish loads without a missing-finish warning.
- Parts have outward normals, no open gaps, and sensible triangle counts. Record the counts.

## Done when

- [ ] All parts and finishes appear correctly on the sample sheet, by day and night.
- [ ] The staircase comparison matches.
- [ ] All tests pass.
- [ ] The handoff note lists each function's arguments, size and triangle count, with one usage example.

**If time runs short:** finish the door, porthole, beam, berth, lamp and all finishes first. The space that needs a missing part can then build it locally.

**Not included:** furniture used by only one room.
