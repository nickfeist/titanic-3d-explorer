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
blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py -- woman fireman girl
```

Add `--quick` for a preview; never commit one. Each figure takes about 40 seconds. `show.py` renders a finished figure in any clip.

| File | What it does |
| --- | --- |
| `mpfb_body.py` | Body shape and skeleton, from MPFB. Every figure uses it: the user chose MPFB bodies and ruled out bodies made only by our scripts |
| `garments.py`, `part.py` | Clothes, hats, hair and tools, with cloth simulation |
| `woman.py`, `fireman.py` | One figure each: body shape, clothes and landmarks |
| `men.py`, `women.py` | The rest of the cast, one entry for each figure: `first_class_man`, `second_class_man`, `third_class_man`, `steward`, `officer`; `second_class_woman`, `third_class_woman`, `girl`, and a second woman for each class, `<class>_class_woman_2` |
| `tailor.py`, `paint_cast.py` | Coats, collars, ties, hats and hair cut to the body, and their cloth |
| `clips.py` | Movements. Feet and hands are placed exactly, so feet do not slide |
| `paint.py`, `finish.py` | Colour, detail baked from the fine model, distance models, export |
| `build_close.py` | Maps and face measurements for the view from one metre (below) |
| `build_light_grids.py` | Light for people in finished rooms (below) |

Each figure is one mesh for each of three distances, as `Person` expects, plus things in the hands: `Tool` shows at `work`, and `Tool_sit_read` while reading. The three class men have a second model, `<figure>_bare.glb`, and a scene of the same name, without the hat. It shares the figure's textures, so use it indoors.

`woman_bare` and `second_class_woman_bare` are the same for the women's hats, but are built by their own names (`-- woman_bare`), which leaves the finished `woman` and `second_class_woman` untouched. Their textures have no hair under the hat, so `tailor.hair_without_hat()` covers the crown with a mirrored copy of the hair below it. The build stops if its layout differs from the finished model's. After rebuilding either woman, rebuild her `_bare` too.

`finish.slim()` drops keys that a smooth line can replace and stores turns in 16 bits, and prints the largest error in degrees. The walk keeps all 30 keys a second.

`lean_rail` puts both hands on a rail .98 m high, .40 m ahead of the figure's origin: the ship's teak handrails stand .93 to 1.00 m above the deck. The `girl` has no `lean_rail`, because the rail is at her chin.

`tests/m3/cast.gd` measures the limits, foot slide, loops and stretched cloth of every figure. `tests/capture_cast.gd` takes the review pictures.

## Seen from one metre

`build_close.py` lays each finished figure out again, stops if it no longer fits the model, and writes `assets/models/people/close/`: a map for each figure (kind of stuff, scale, hairline, thin flesh), `faces.json` (eyes, lids, mouth, nose) and two small reliefs. No figure is changed. It takes about 20 seconds a figure. **Run it again for a figure after rebuilding it.** It needs MPFB, like `build_people.py`.

`person.gdshader` draws eyes, pores, hairs and weave from these within 6 m. `PersonFace` (`scripts/world/people/person_face.gd`) blinks, glances, talks and turns the head. The numbers of the kinds are in both the script and the shader.

## Light in finished rooms

Room lamps are baked into the room's own surfaces and give only highlights at run time, so anything new would look unlit. The method, which suits loose objects as well as people:

1. `build_light_grids.py` reads a room's baked light and fits, for a coarse grid of points, how much daylight and lamplight arrives and from which side. It writes `assets/models/people/light/<space>.png` and `grids.json`. It changes no room. **Run it again for a space after rebuilding that room.** All seven baked rooms have one. The Marconi Room has live lamps and needs none.
2. `person.gdshader` reads the grid at each point of the surface (`baked = true`) and puts it in `IRRADIANCE`. Room lamps then add highlights only, and the sun still adds light. On deck `baked` is false and every light is live.
3. `PeopleLight._light(material, lighting)` sets the grid on a material. The material has the `room_surface` mark, so `RoomLighting` drives day, night and firelight on it together with the room. `PeopleLight.lighting_for(node)` finds the room's `RoomLighting`.
4. Shade under a thing is a soft `Decal` (`contact_shadow.png`) on the room's render layer, facing the floor only. See `Person._ground()`.

Set the `own_materials` group in the scene, so `MaterialEnhancer` leaves the material alone.

A thing that never moves can instead be baked with vertex colours like the furniture. The grid is for things that move, or are added without rebuilding the room.

## Documented and assumed

Unnamed, representative people; no face is modelled on a real person. Every cut below was seen in dated pictures or descriptions; **every colour, pattern and trim is assumed**, because the photographs are black and white or were coloured later.

| Figure | Seen in a dated source | Assumed |
| --- | --- | --- |
| `woman` | General fashion of 1910 to 1912, no single source | The whole dress |
| `first_class_man`, `second_class_man` | Lounge suits with waistcoat, stiff high collar and tie, bowler, cloth cap, moustache: saloon stewards in their own clothes, 27 April 1912 [1] | That passengers of these classes dressed alike; stripes and tweed |
| `third_class_man` | Dark jackets, caps, neckerchiefs and mufflers: crew, *Power*, 30 April 1912 [1] | That emigrant men dressed like working crew |
| `steward` | White single-breasted jacket: rescued stewards, *The Sailor's Magazine*, May 1912 [1] | Tie, number of buttons, tray and china |
| `officer` | Navy double-breasted jacket with eight brass buttons, black sleeve lace, turned-down collar, black tie, cap with badge [2] | One stripe for a junior officer; the badge is only a small wreath and pennant |
| `second_class_woman` | None opened for this suit | Tailored jacket and skirt, high collar and brimmed hat |
| `woman_bare`, `second_class_woman_bare` | General fashion of the time, no single source | Hair swept back to a low knot |
| `first_class_woman_2` | General fashion of the time, no single source | Everything: plum dress with a tunic over the skirt, lace yoke, high collar, brooch, grey hair. About 57 |
| `second_class_woman_2` | General fashion of the time, no single source | Everything: blue dress with a pale yoke, bow, belt, hair in a high knot. About 24 |
| `third_class_woman_2` | General fashion of the time, no single source | Everything: checked blouse, dark skirt, apron, parted hair. About 48 |
| `third_class_woman` | Pale high-necked blouse, narrow dark tie, dark skirt: *The Literary Digest*, 4 May 1912 [3] | Stripe and belt buckle |
| `girl` | Long-sleeved yoked dress with a belt, hair ribbon, boots: the same picture [3] | Check, plait, black stockings. About 7 years old |
| `fireman` | Open shirts, caps and mufflers: surviving firemen, *Power*, 30 April 1912 [1] | Singlet and dungarees |

1. GG Archives, [officers and crew](https://www.ggarchives.com/OT/Titanic/25-ImageLibrary/Topic-OfficersAndCrew.html)
2. [titanicofficers.com, article 3](https://www.titanicofficers.com/article_03.html). It contradicts itself on the shape of a junior officer's stripe
3. GG Archives, [passengers](https://www.ggarchives.com/OT/Titanic/25-ImageLibrary/Topic-Passengers.html)

Pictures were only looked at. None was downloaded, copied or used as a texture.
