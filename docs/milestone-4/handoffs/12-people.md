# 12 People seen up close

- **Weakest before:** fixed flat eyes; chalky skin without pores; hair cut out like a helmet; faces that never moved; rubbery cloth and identical twins.
- **Eyes** are drawn in `person.gdshader` from the shape of the eyeball, not from the texture: iris behind a clear front, lids, lashes, shade. A blink is the lid drawn over the ball, so no figure needed rebuilding. Men's lids are raised 0.13 rad at most.
- **`PersonFace`** turns neck, head and fingers after the clip and puts them back before the next frame. It runs only on the closest model within 6 m, never at LOW. Six of ten people notice a visitor within 4 m with a clear line of sight; readers and workers never do. Limits are at the top of the file.
- **Reduced motion:** blinks stay; glances, wandering eyes, speech and wind in skirts do not.
- **Twins:** `Person.LOOKS`, by order in the life scene: cloth, hair, skin, jaw, and another colour of scarf or tie. Uniforms keep their cloth.
- **Data:** `tools/blender/people/build_close.py`. Run it after rebuilding a figure.
- **Pictures:** `tests/m3/m4_people.gd` makes its own people in `capture()`; its one VIEWS entry is only their place.
- **Open:** hat ribbons and men's coats do not move in the wind. Lamp shadows on faces at night still have ragged edges, which come from the shadow map. Collar corners and lapels are coarse from one metre; that needs a rebuild.
