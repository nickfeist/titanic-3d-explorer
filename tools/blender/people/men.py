"""The men of the cast in tailored clothes, on MPFB bodies. Unnamed and representative.

Each entry in MEN is one figure: its body (macro, details), its paint (style) and how its
clothes are cut (cut). README.md lists what is documented and what is assumed.
"""
import numpy as np

import garments as g
import mpfb_body
import paint
import tailor as t
from paint_cast import CastPainter
from part import borrow_weights, join, rigid

FACE = {"l-eye-height2-decr": .30, "r-eye-height2-decr": .30}
WHITE = dict(asian=.05, caucasian=.90, african=.05)
MEN = dict(
    first_class_man=dict(
        macro=dict(gender=1, age=.80, muscle=.50, weight=.60, height=.58, proportions=.55, race=WHITE),
        details={**FACE, "head-square": .25, "nose-hump-incr": .25, "l-eye-bag-incr": .5, "r-eye-bag-incr": .5, "chin-width-incr": .2, "l-cheek-volume-incr": .2, "r-cheek-volume-incr": .2},
        style=dict(skin=(222, 172, 148), blush=(204, 112, 98), lips=(168, 104, 94), hair=(122, 116, 108), shine=(176, 170, 162), iris=(88, 104, 116), brow=.75, rough=.50, beard=.10,
                   stubble=(150, 134, 124), cloth=(52, 54, 60), weave="stripe", waistcoat=(52, 54, 60), shirt=(230, 227, 219), tie=(74, 30, 38), tie_stripe=(112, 92, 62),
                   trouser=(52, 54, 60), hat=(28, 27, 28), buttons=(30, 28, 28)),
        cut=dict(hat="bowler", manner="lapel", moustache=.032, chain=True, hair=dict(thick=.0095, temple=.012, brow=.070, sweep=.003), collar=dict(height=.052, fold=0)),
    ),
    second_class_man=dict(
        macro=dict(gender=1, age=.50, muscle=.52, weight=.46, height=.50, proportions=.55, race=WHITE),
        details={**FACE, "head-oval": .35, "nose-scale-vert-decr": .10, "chin-width-decr": .15, "mouth-angles-up": .15, "nose-width1-decr": .2},
        style=dict(skin=(224, 176, 150), blush=(208, 122, 104), lips=(172, 104, 94), hair=(92, 60, 36), shine=(150, 106, 66), iris=(82, 92, 70), brow=.65, rough=.50, beard=.07,
                   stubble=(158, 128, 110), cloth=(112, 94, 72), weave="tweed", waistcoat=(112, 94, 72), shirt=(230, 227, 219), tie=(46, 62, 58), trouser=(112, 94, 72),
                   hat=(104, 88, 68), buttons=(64, 46, 34)),
        cut=dict(hat="cap", hair=dict(thick=.0115, sweep=.007, parting=.035), collar=dict(height=.044, fold=.036)),
    ),
    third_class_man=dict(
        macro=dict(gender=1, age=.56, muscle=.62, weight=.44, height=.46, proportions=.45, race=dict(asian=.10, caucasian=.82, african=.08)),
        details={**FACE, "head-rectangular": .20, "nose-width2-incr": .25, "l-cheek-volume-decr": .3, "r-cheek-volume-decr": .3, "chin-prominent-incr": .2},
        style=dict(skin=(208, 158, 130), blush=(190, 104, 86), lips=(160, 96, 84), hair=(40, 31, 27), shine=(88, 70, 56), iris=(76, 56, 40), brow=.85, rough=.48, beard=.16,
                   stubble=(116, 94, 84), cloth=(70, 66, 62), weave="serge", worn=.45, waistcoat=(84, 72, 58), vest_weave="tweed", shirt=(196, 190, 176), shirt_stripe=(116, 124, 144),
                   trouser=(66, 60, 52), trouser_weave="tweed", crease=False, hat=(74, 72, 72), scarf=(108, 52, 46), spots=(206, 190, 166), buttons=(38, 32, 28)),
        cut=dict(hat="cap", scarf=True, moustache=.028, hair=dict(thick=.0125), jacket=dict(ease=.021, sleeve=.015, shape=.2, padding=.003, length=.06),
                 trousers=dict(ease=.016, flare=.030, slack=.08, folds=.35, sole=.011, shaft=.18)),
    ),
    steward=dict(
        macro=dict(gender=1, age=.46, muscle=.50, weight=.42, height=.47, proportions=.60, race=WHITE),
        details={**FACE, "head-oval": .20, "chin-width-decr": .20, "nose-hump-decr": .2, "l-cheek-volume-incr": .15, "r-cheek-volume-incr": .15, "mouth-angles-up": .1},
        style=dict(skin=(228, 180, 156), blush=(212, 122, 106), lips=(176, 104, 96), hair=(56, 38, 27), shine=(116, 84, 58), iris=(80, 98, 112), brow=.70, rough=.50, beard=.06,
                   stubble=(152, 130, 118), cloth=(222, 219, 209), rough_cloth=.80, breast=True, pockets=False, waistcoat=None, shirt=(230, 227, 219), tie=(22, 22, 24), trouser=(36, 37, 42),
                   trouser_weave="serge", hat=(30, 32, 40), buttons=(196, 160, 82), button_rough=.28),
        cut=dict(hat=None, manner="behind", hair=dict(thick=.0095, parting=.032, sweep=.004), collar=dict(height=.046, fold=.034), white=True,
                 jacket=dict(length=.0, ease=.014, cutaway=.0), button=-.110, rows=[(0, 5, .058)]),
    ),
    officer=dict(
        macro=dict(gender=1, age=.58, muscle=.58, weight=.48, height=.55, proportions=.60, race=WHITE),
        details={**FACE, "head-square": .30, "chin-prominent-incr": .25, "nose-hump-incr": .15, "l-cheek-volume-decr": .15, "r-cheek-volume-decr": .15},
        style=dict(skin=(214, 162, 136), blush=(196, 104, 88), lips=(162, 98, 88), hair=(70, 50, 34), shine=(128, 94, 62), iris=(84, 108, 124), brow=.80, rough=.48, beard=.09,
                   stubble=(136, 114, 102), cloth=(34, 37, 50), waistcoat=(34, 37, 50), shirt=(230, 227, 219), tie=(18, 18, 20), trouser=(34, 37, 50), hat=(32, 35, 48), uniform=True,
                   buttons=(202, 164, 82), button_rough=.26, lace=(14, 14, 16), lace_rough=.38, stripes=1),
        cut=dict(hat="officer", manner="behind", hair=dict(thick=.0095), collar=dict(height=.046, fold=.034), button=-.150, neck=.052, edge=.058,
                 jacket=dict(length=.05, ease=.017, cutaway=.0), lapel=dict(width=.080, peak=.05), rows=[(-.062, 4, .078), (.062, 4, .078)]),
    ),
)
for name, spec in MEN.items():
    paint.STYLE[name] = dict(spec["style"], painter=CastPainter, rosy=.65, lady=False)

BUDGET = dict(skin=6900, eyes=200, front=560, collar=560, tie=300, jacket=5000, lapel=1300, buttons=420, cuffs=420, trousers=2700, shoes=1000, hair=1700,
              moustache=220, felt=900, hatband=300, cap=900, peak=420, badge=100, scarf=900, book=180, tray=700, chain=200)


def make(name, b=None):
    spec = MEN[name]
    cut, style = spec["cut"], spec["style"]
    b = b or mpfb_body.load(spec["macro"], spec["details"])
    c = t.Cutter(b)
    w, j = c.size, c.j
    parts = dict(skin=c.skin, eyes=c.eyes)
    legs, shoes, rise = t.trousers(c, **cut.get("trousers", {}))
    button = c.neck[2] + cut.get("button", -.185) * w
    neckline = cut.get("neck", .062) * w
    coat = t.coat(c, legs, button, neckline, **{"cutaway": .05, **cut.get("jacket", {})})
    tree = coat.tree()
    lapel = t.lapels(c, coat, button, neckline, **cut.get("lapel", {}))
    shirt = t.front(c, "front", button - .05, neckline + .014 * w)
    shirt = t.in_opening(c, shirt, button, neckline)
    inner = shirt.tree()
    rows = cut.get("rows", [(0, 3, .098)])
    places = [(x * w, button - (.012 + k * gap) * w) for x, count, gap in rows for k in range(count)]
    size = .0095 if "rows" in cut else .0085
    buttons = t.buttons(tree, places, size, source=coat)
    parts.update(front=shirt, jacket=coat.copy(), lapel=lapel, buttons=buttons, cuffs=t.cuffs(c), trousers=legs, shoes=shoes)
    parts["jacket"].hem(.006)
    if cut.get("scarf"):
        zs = c.neck[2] + .016
        scarf = g.neckerchief(t.neck_ring(c, zs, np.arange(72) / 72 * g.TAU), zs)
        parts["scarf"] = borrow_weights(scarf, c.whole, smooth=8, bones=("neck_01", "spine_03", "head"))
    else:
        parts["collar"] = t.collar(c, **cut.get("collar", {}))
        both = join("both", [shirt, parts["collar"]])
        parts["tie"] = t.tie(c, both.tree(), c.neck[2] - .006 * w, button - .03)
        del inner
    hair, scalp, centre = t.crop(c, **cut.get("hair", {}))
    parts["hair"] = hair
    lips = c.whole.subset("lips", c.masks["lips"])
    if cut.get("moustache"):
        upper = lips.co[:, 2].max()
        lip_y = c.skin.co[(np.abs(c.skin.co[:, 0]) < .012) & (np.abs(c.skin.co[:, 2] - upper - .006) < .005)][:, 1].max()
        parts["moustache"] = g.moustache(np.array([0, lip_y - .001, upper + .0035]), cut["moustache"])

    loose, frame = {}, None
    if cut.get("hat"):
        at, ring = t.head_ring(c, hair, .060)
        if cut["hat"] == "bowler":
            hat, band, frame = t.round_hat(at, ring, t.crown_height(hair, at) + .030, tilt=4, brim=.038, name="felt", trim="hatband")
            loose = dict(felt=hat, hatband=band)
        elif cut["hat"] == "cap":
            hat, frame = g.flat_cap(at - (0, 0, .004), ring, 8)
            top = t.crown_height(hair, at)
            low = hat.co[:, 2] < at[2] + .012      # Raise the crown over the hair, which stays whole beneath it
            hat.co[:, 2] = np.where(low, hat.co[:, 2], at[2] + .012 + (hat.co[:, 2] - at[2] - .012) * max(1, (top + .004) / .066))
            loose = dict(cap=rigid(hat, "head"))
        else:
            hat, peak, badge, frame = t.peaked_cap(at, ring, rise=max(.056, t.crown_height(hair, at) - .004), tilt=-1)
            loose = dict(cap=hat, peak=peak, badge=badge)
    parts.update(loose)
    tools = {}
    if name == "steward":
        parts["tray"] = t_tray()
        tools["work"] = ["tray"]
    else:
        parts["book"] = open_book()
        tools["sit_read"] = ["book"]
    marks = dict(eye=c.eye, neck=c.neck, waist=c.waist, size=w, button=button, vest=button + .055 * w, edge=cut.get("edge", .012) * w, sleeve=c.wrist, hat=frame,
                 eyes=[c.eyes.co[c.eyes.co[:, 0] * s > 0].mean(0) for s in (-1, 1)], lips=lips, mouth=float(np.median(lips.co[:, 2])), nails=c.whole.subset("n", c.masks["fingernails"]),
                 nose=nose(c), hair_pole=scalp.p, hair_centre=centre, ears=c.whole.subset("ears", c.masks["ears"]), wrists=c.wrists, ankle=j["foot_l"][0][2],
                 knees=[j["calf_" + s][0] for s in "lr"])
    joints, parents = dict(j), dict(b.parents)
    joints["prop"], parents["prop"] = (np.zeros(3), np.array([0, .3, 0])), "Root"
    del style
    return dict(parts=parts, joints=joints, parents=parents, rise=rise, marks=marks, skirt=None, loose={"Hat": list(loose)} if loose and cut["hat"] != "officer" else {}, tools=tools, manner=cut.get("manner", "sides"))


def nose(c):
    co = c.skin.co
    return co[np.argmax(np.where((np.abs(co[:, 0]) < .02) & (np.abs(co[:, 2] - c.eye + .03) < .04), co[:, 1], -1))]


def open_book():
    """Two curved leaves and a cover. The reader's side faces +Z, and the top of the page +Y."""
    x = np.linspace(-1, 1, 17)
    rows = 3
    u = np.abs(x)
    top, under = [], []
    for v in np.linspace(-1, 1, rows):
        z = .013 * np.sin(np.minimum(u * 1.25, 1) * np.pi) * (u < .8) + .010 * (1 - u) * 0 + .006 * u
        top.append(np.column_stack([x * .114, np.full(17, v * .084), z + .003]))
        under.append(np.column_stack([x * .114, np.full(17, v * .084), .010 * u ** 2 - .006]))
    leaves = t.slab("book", np.vstack(top), np.vstack(under), rows, 17)
    top = [np.column_stack([x * .121, np.full(17, v * .091), .010 * u ** 2 - .006]) for v in np.linspace(-1, 1, rows)]
    under = [q - (0, 0, .003) for q in top]
    return rigid(join("book", [leaves, t.slab("book", np.vstack(top), np.vstack(under), rows, 17)]), "prop")


def t_tray():
    n = 32
    a = np.arange(n) / n * g.TAU
    ring = lambda r, z, x=0., y=0.: np.column_stack([x + r * np.cos(a), y + r * np.sin(a), np.full(n, z)])
    dish = g.loft("tray", [ring(.150, -.004), ring(.166, .010), ring(.170, .012), ring(.166, .013), ring(.150, .002), ring(.060, .002)], True, True)
    pot = g.loft("tray", [ring(r, z, -.050, .030) for r, z in ((.030, .003), (.044, .016), (.052, .040), (.048, .066), (.034, .084), (.030, .088), (.028, .092), (.012, .100), (.008, .108))], True, True)
    cup = g.loft("tray", [ring(r, z, .066, -.030) for r, z in ((.050, .005), (.060, .010), (.030, .009), (.022, .012), (.036, .036), (.041, .056), (.038, .056), (.030, .020))], True, True)
    spout = g.ellipsoid("tray", np.array([-.108, .030, .058]), np.array([.022, .008, .010]), np.array([[.8, 0, .6], [0, 1, 0], [-.6, 0, .8]]), 12, 8)
    p = join("tray", [dish, pot, cup, spout])
    p.uv = None
    return rigid(p.outward(), "prop")
