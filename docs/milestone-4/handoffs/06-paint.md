# 06 Painted steel

`ship_paint.gdshader` paints the hull, white upperworks, funnels, masts, cranes, davits and the white parts of `ship_detail`. Colours and gloss are in the `PAINTS` table of `scripts/world/finishes/paint.gd`; the marks come from `tools/paint/build_paint_texture.py`.

- **Layout:** hull strakes are measured in the source model's own height before sheer, so they follow the sheer. Length runs along the plating (`_girth_map`). Funnel plates sit between the modelled rings. Laps are 1.62 m apart, because that clears every row of portholes in the black.
- **Source:** shell plates "generally" 6 ft wide and 30 ft long, some 36 ft, about 3 million rivets, hydraulic riveting: Titanic Historical Society, <https://titanichistoricalsociety.org/?p=146>, opened for this part. Everything else is an estimate: the order of the strakes, the lap, rivet rows and pitch, deckhouse and funnel plates, and the places of scuppers and discharges.
- **White scratches:** the source model sets bands of the hull 2 cm out and left the step open, so sky and sea showed through. `close_strake_laps()` in `align_exterior_model.py` closes them. Only the `Hull` node changed. `staircase_deck_view.glb` leaves the hull out and the cutaway uses Funnel 4 only, so neither was rebuilt.
- **Copies in rooms:** the shader has the same `ship_origin` instance parameter as `deck.gdshader`, for the deck outside the staircase windows.
- **Open:** `_cover_paint()` in `fourth_funnel.gd` reads the ship's finish as a `BaseMaterial3D`. Buff and black are shader materials now, so the lifting side of Funnel 4 falls back to off-white. It should read the shader parameter `paint` when the finish is a `ShaderMaterial`.
