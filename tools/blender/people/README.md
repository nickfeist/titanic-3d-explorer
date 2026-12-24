# People

`build_people.py` makes the figures in `assets/models/people/`. `Person` (`scripts/world/people/person.gd`) puts one in a scene.

## Rebuild

The body comes from the MPFB add-on, kept in a private Blender folder so that your own Blender setup does not change.

- MPFB 2.0.18, GPL-3.0-or-later. File `add-on-mpfb-v2.0.18.zip`, 45,956,992 bytes, from `extensions.blender.org`.
- SHA-256 `c075b3e9b94b8e5556a5f03f4653602d02ea306de08126e8f55ed6dee28a2dad`
- Used from it: the base mesh, its body shape targets, its UV map and its `game_engine` skeleton. The mesh and weight files say they are CC0. No MPFB code is in the game, and no asset packs are needed.

```sh
export BLENDER_USER_RESOURCES=/a/new/empty/folder        # keep it outside the repository
blender --background --factory-startup --command extension install-file -r user_default -e add-on-mpfb-v2.0.18.zip
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py -- woman fireman
```

Add `--quick` for a preview; never commit one. Each figure takes about 40 seconds. `show.py` renders a finished figure in any clip.

| File | What it does |
| --- | --- |
| `mpfb_body.py` | Body shape and skeleton, from MPFB. Every figure uses it: the user chose MPFB bodies and ruled out bodies made only by our scripts |
| `garments.py`, `part.py` | Clothes, hats, hair and tools, with cloth simulation |
| `woman.py`, `fireman.py` | One figure: body shape, clothes and landmarks |
| `clips.py` | Movements. Feet and hands are placed exactly, so feet do not slide |
| `paint.py`, `finish.py` | Colour, detail baked from the fine model, distance models, export |
| `build_light_grids.py` | Light for people in finished rooms (below) |

## Light in finished rooms

Room lamps are baked into the room's own surfaces and give only highlights at run time, so anything new would look unlit. The method, which suits loose objects as well as people:

1. `build_light_grids.py` reads a room's baked light and fits, for a coarse grid of points, how much daylight and lamplight arrives and from which side. It writes `assets/models/people/light/<space>.png` and `grids.json`. It changes no room. **Run it again for a space after rebuilding that room.** All seven baked rooms have one. The Marconi Room has live lamps and needs none.
2. `person.gdshader` reads the grid at each point of the surface (`baked = true`) and puts it in `IRRADIANCE`. Room lamps then add highlights only, and the sun still adds light. On deck `baked` is false and every light is live.
3. `PeopleLight._light(material, lighting)` sets the grid on a material. The material has the `room_surface` mark, so `RoomLighting` drives day, night and firelight on it together with the room. `PeopleLight.lighting_for(node)` finds the room's `RoomLighting`.
4. Shade under a thing is a soft `Decal` (`contact_shadow.png`) on the room's render layer, facing the floor only. See `Person._ground()`.

Set the `own_materials` group in the scene, so `MaterialEnhancer` leaves the material alone.

A thing that never moves can instead be baked with vertex colours like the furniture. The grid is for things that move, or are added without rebuilding the room.

## Documented and assumed

Unnamed, representative people; no face is modelled on a real person. The clothes follow general 1910 to 1912 fashion: a narrow ankle-length skirt with an overskirt, high net collar and wide hat; and a stokehold hand's singlet, neckerchief, cap and dungarees. No single garment is copied from a source, so colours, trims and patterns are assumed.
