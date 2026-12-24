"""The other women of the cast and the girl, on MPFB bodies. Unnamed and representative.

Each entry in WOMEN is one figure, as in men.py. README.md lists what is documented and what is assumed.
"""
import numpy as np

import garments as g
import mpfb_body
import paint
import tailor as t
from men import WHITE, nose, open_book
from paint_cast import CastPainter
from part import borrow_weights, bump, drape, join, loft, noise, rigid, smoothstep

SMILE = {"l-eye-height2-decr": .34, "r-eye-height2-decr": .34}
WOMEN = dict(
    second_class_woman=dict(
        macro=dict(gender=0, age=.62, muscle=.45, weight=.50, height=.52, proportions=.58, cupsize=.44, firmness=.50, race=WHITE),
        details={**SMILE, "head-round": .20, "chin-width-decr": .10, "nose-hump-decr": .2, "l-cheek-volume-incr": .20, "r-cheek-volume-incr": .20, "mouth-angles-up": .15},
        style=dict(skin=(224, 180, 156), blush=(210, 124, 110), lips=(174, 98, 90), hair=(98, 62, 36), shine=(168, 118, 72), iris=(76, 92, 74), brow=.55, rough=.50,
                   cloth=(74, 86, 74), weave="serge", waistcoat=None, shirt=(230, 226, 214), collar=(230, 226, 214), tie=(92, 40, 44), skirt=(74, 86, 74), hat=(56, 50, 44), hat_rough=.86,
                   band=(118, 58, 52), buttons=(40, 34, 30), pockets=False, breast=False),
        cut=dict(suit=True, hat=dict(brim=.085, curl=.022, band=.036, tilt=7), hem=.105, flare=(.152, .134, .138)),
    ),
    third_class_woman=dict(
        macro=dict(gender=0, age=.48, muscle=.50, weight=.50, height=.46, proportions=.48, cupsize=.48, firmness=.55, race=dict(asian=.08, caucasian=.86, african=.06)),
        details={**SMILE, "head-oval": .15, "nose-width2-incr": .10, "chin-prominent-incr": .1},
        style=dict(skin=(216, 168, 142), blush=(204, 112, 96), lips=(170, 98, 88), hair=(50, 34, 26), shine=(108, 78, 54), iris=(78, 62, 46), brow=.65, rough=.50,
                   cloth=(206, 200, 186), dress=(206, 200, 186), pattern="stripe", line=(118, 124, 146), collar=(222, 217, 204), skirt=(64, 58, 60), skirt_weave="serge", belt=(38, 30, 27),
                   tie=(30, 30, 34)),
        cut=dict(hem=.125, flare=(.165, .138, .132), full=.85, tie=True),
    ),
    first_class_woman_2=dict(
        macro=dict(gender=0, age=.76, muscle=.40, weight=.62, height=.47, proportions=.45, cupsize=.55, firmness=.35, race=WHITE),
        details={**SMILE, "head-square": .25, "head-fat-incr": .30, "nose-scale-vert-incr": .25, "nose-curve-convex": .25, "chin-jaw-drop-incr": .15, "mouth-scale-horiz-incr": .15, "mouth-angles-up": .20,
                 "l-eye-bag-incr": .4, "r-eye-bag-incr": .4},
        style=dict(skin=(226, 186, 166), blush=(208, 128, 118), lips=(168, 100, 94), hair=(138, 134, 129), shine=(214, 210, 203), iris=(92, 104, 112), brow=.40, rough=.54,
                   cloth=(98, 42, 66), dress=(98, 42, 66), collar=(230, 221, 200), yoke="lace", bow=(186, 150, 84), skirt=(74, 32, 52), tunic=(98, 42, 66), border=(196, 172, 128), belt=(46, 24, 38), buckle=False),
        cut=dict(tunic=True, hem=.095, flare=(.176, .158, .140), throat="brooch", full=1.2, knot=.9, pole=(0, -.86, .32), wave=.0016),
    ),
    second_class_woman_2=dict(
        macro=dict(gender=0, age=.47, muscle=.46, weight=.40, height=.61, proportions=.62, cupsize=.42, firmness=.60, race=WHITE),
        details={**SMILE, "head-invertedtriangular": .30, "chin-width-decr": .25, "nose-point-up": .25, "nose-scale-vert-decr": .25, "l-cheek-bones-incr": .30, "r-cheek-bones-incr": .30,
                 "mouth-scale-horiz-decr": .10, "mouth-upperlip-volume-incr": .15, "mouth-angles-up": .20},
        style=dict(skin=(234, 192, 170), blush=(220, 134, 116), lips=(186, 104, 94), hair=(138, 62, 28), shine=(216, 128, 70), iris=(84, 116, 140), brow=.50, rough=.50,
                   cloth=(46, 68, 104), dress=(46, 68, 104), collar=(232, 227, 212), yoke=True, bow=(28, 30, 40), skirt=(46, 68, 104), belt=(32, 28, 32)),
        cut=dict(hem=.115, flare=(.162, .148, .146), ease=.008, throat="bow", full=.95, knot=.95, pole=(0, -.62, .78), parting=.55),
    ),
    third_class_woman_2=dict(
        macro=dict(gender=0, age=.68, muscle=.52, weight=.66, height=.36, proportions=.38, cupsize=.56, firmness=.40, race=dict(asian=.04, caucasian=.92, african=.04)),
        details={**SMILE, "head-round": .35, "head-fat-incr": .20, "nose-width2-incr": .30, "nose-point-width-incr": .30, "chin-width-incr": .20, "l-cheek-volume-incr": .30, "r-cheek-volume-incr": .30, "mouth-angles-up": .20},
        style=dict(skin=(220, 170, 144), blush=(206, 108, 92), lips=(170, 100, 88), hair=(146, 116, 74), shine=(204, 172, 118), iris=(96, 112, 116), brow=.45, rough=.52,
                   cloth=(132, 60, 44), dress=(132, 60, 44), pattern="check", collar=(120, 54, 40), skirt=(52, 60, 74), skirt_weave="serge", apron=(202, 195, 178), belt=(202, 195, 178), buckle=False),
        cut=dict(hem=.130, flare=(.172, .150, .150), full=.55, knot=.80, parting=.75),
    ),
    girl=dict(
        macro=dict(gender=0, age=.17, muscle=.45, weight=.50, height=.50, proportions=.50, cupsize=.1, firmness=.5, race=WHITE),
        details={"mouth-angles-up": .10, "l-eye-height2-decr": .45, "r-eye-height2-decr": .45, "l-eye-height1-decr": .25, "r-eye-height1-decr": .25, "l-eye-scale-decr": .15, "r-eye-scale-decr": .15, "head-round": .35, "head-fat-incr": .25,
                 "l-cheek-volume-incr": .35, "r-cheek-volume-incr": .35, "mouth-scale-horiz-decr": .35, "mouth-upperlip-volume-decr": .5, "mouth-lowerlip-volume-decr": .5, "nose-scale-depth-decr": .15},
        style=dict(young=True, skin=(230, 186, 164), blush=(222, 142, 124), lips=(204, 132, 120), hair=(134, 94, 56), shine=(192, 148, 96), iris=(86, 106, 118), brow=.30, rough=.50,
                   cloth=(126, 58, 56), dress=(126, 58, 56), pattern="check", collar=(226, 220, 206), yoke=True, skirt=(126, 58, 56), skirt_weave="check", belt=(48, 36, 32), bow=(222, 214, 198),
                   stocking=(34, 31, 32)),
        cut=dict(child=True, full=.34, flare=(.112, .108, .110)),
    ),
)
for name, spec in WOMEN.items():
    paint.STYLE[name] = dict(spec["style"], painter=CastPainter, rosy=.65, lady=True)

BUDGET = dict(skin=7200, eyes=200, blouse=4000, front=500, collar=520, tie=300, jacket=4600, lapel=1200, buttons=260, cuffs=420, skirt=3000, belt=360, hair=2700,
              tunic=2600, felt=1300, hatband=400, shoes=900, stockings=900, bow=420, book=180)


def make(name, b=None):
    spec = WOMEN[name]
    cut = spec["cut"]
    b = b or mpfb_body.load(spec["macro"], spec["details"])
    c = t.Cutter(b)
    w, j = c.size, c.j
    k = w * 1.75 / 1.68 if cut.get("child") else 1.0       # Against a grown woman
    print(f"{name}: {c.skin.co[:, 2].max():.3f} m tall without shoes")
    parts = dict(skin=c.skin, eyes=c.eyes)
    knee = j["calf_l"][0][2]
    waist = j["spine_01"][1][2] + (.030 if cut.get("suit") else .035) * k
    hem = cut.get("hem", knee - .115 * k)
    torso = c.tights.co[(sum(c.tights.weights[n] for n in c.tights.weights if n[:-2] in ("upperarm", "lowerarm", "hand")) < .3)]
    f = cut["flare"]
    skirt = g.Skirt(torso, j, hem, lambda z: np.interp(z, [hem, knee, waist - .15 * k], f))
    folds = pleats(waist, hem, k) if cut.get("child") else gores(waist, hem)
    parts["skirt"] = skirt.cloth("skirt", waist - (.16 if cut.get("tunic") else 0), hem, ease=cut.get("ease", 0.), folds=folds, along=70)
    if cut.get("tunic"):       # A second, shorter skirt over the first
        parts["tunic"] = skirt.cloth("tunic", waist, knee - .02, ease=.012, folds=folds, along=56).hem(.008)

    if cut.get("suit"):
        button = c.neck[2] - .215 * w
        neckline = .056 * w
        coat = t.coat(c, parts["skirt"], button, neckline, length=.030, ease=.010, sleeve=.009, shape=.92, padding=.002, cutaway=.045, last=-.05)
        parts["lapel"] = t.lapels(c, coat, button, neckline, width=.066)
        shirt = t.in_opening(c, t.front(c, "front", button - .05, neckline + .014 * w, ease=.004), button, neckline, .012)
        places = [(0, button - (.012 + i * .075) * w) for i in range(3)]
        parts.update(front=shirt, buttons=t.buttons(coat.tree(), places, .0095, source=coat), cuffs=t.cuffs(c, low=-.022, ease=.003))
        parts["jacket"] = coat.copy()
        parts["jacket"].hem(.006)
        parts["collar"] = t.collar(c, height=.042, fold=0, ease=.006, dip=.012)
        both = join("both", [shirt, parts["collar"]])
        parts["tie"] = t.tie(c, both.tree(), c.neck[2] - .004 * w, button - .03, wide=.026, knot=.014)
    else:
        button = c.neck[2] - .2 * w
        parts["blouse"] = blouse(c, waist, k)
        parts["collar"] = t.collar(c, height=.030 if cut.get("child") else .036, fold=.017 if cut.get("child") else 0, ease=.0045, dip=.010)
        parts["belt"] = belt(c, parts["blouse"], waist, k)
        if cut.get("throat"):
            parts["bow"] = throat(c, parts["collar"], cut["throat"])
        if cut.get("tie"):
            both = join("both", [parts["blouse"], parts["collar"]])
            parts["tie"] = t.tie(c, both.tree(), c.neck[2] - .006 * w, waist + .03, wide=.024, knot=.013)

    hair, scalp, centre, knot_at = t.updo(c.skin, c.eye, c.ear, knot=0 if cut.get("child") else cut.get("knot", 1), full=cut.get("full", 1.0), rise=-.007 if cut.get("child") else 0,
                                             nape=.78 if cut.get("child") else 1, **{n: cut[n] for n in ("pole", "parting", "wave") if n in cut})
    marks = dict(eye=c.eye, neck=c.neck, waist=waist, size=w, button=button, vest=button, edge=.012 * w, sleeve=c.wrist, hem=hem, knee=knee, tunic=knee - .02,
                 eyes=[c.eyes.co[c.eyes.co[:, 0] * s > 0].mean(0) for s in (-1, 1)], nails=c.whole.subset("n", c.masks["fingernails"]), nose=nose(c), hair_pole=scalp.p, hair_centre=centre,
                 ears=c.whole.subset("ears", c.masks["ears"]), wrists=c.wrists, knees=[j["calf_" + s][0] for s in "lr"], shoulder=c.shoulder)
    marks["lips"] = c.whole.subset("lips", c.masks["lips"])
    marks["mouth"] = float(np.median(marks["lips"].co[:, 2]))
    if cut.get("child"):
        tail, bow = plait(c, scalp, centre, k)
        hair = join("hair", [hair, tail])
        parts["bow"] = bow
    else:
        marks["knot"] = knot_at
    loose, takes_off = {}, None
    if cut.get("hat"):
        h = dict(cut["hat"])
        at, ring = t.head_ring(c, hair, .066)
        ring = (min(ring[0], .092), min(ring[1], .106))
        hat, band, frame = t.round_hat(at, ring, .092, brim=h["brim"], tilt=h["tilt"], curl=h["curl"], band=h["band"], name="felt", trim="hatband", taper=1.06)
        takes_off = dict(hat=("felt", "hatband"), hair=hair.copy(), scalp=scalp, knot=knot_at)
        g.tuck(hair, frame, .95)
        marks["hat"] = frame
        parts.update(felt=hat, hatband=band)      # Pinned to hair that is pressed to fit it, so it stays on
    parts["hair"] = hair

    shoes, rise = [], 0
    for s in "lr":
        p, rise = g.boot("shoes", c.tights, j, s, .15 * k if cut.get("child") else .16, heel=.012 if cut.get("child") else .024, sole=.005, ease=.005, toe=.006 if cut.get("child") else .015)
        shoes.append(p.outward())
    parts["shoes"] = join("shoes", shoes)
    if cut.get("child"):
        legs = c.tights.subset("stockings", (c.tights.co[:, 2] < hem + .10 * k) & (c.tights.co[:, 2] > .06))
        legs.uv = None
        legs.co += legs.normals() * .0022
        borrow_weights(legs, c.whole, smooth=2)
        parts["stockings"] = legs.subdivide(1)
    parts["book"] = open_book()
    joints, parents = dict(j), dict(b.parents)
    for n, ends in skirt.bones().items():
        joints[n] = ends
        parents[n] = "pelvis" if "_a" in n else n.replace("_b", "_a")
    joints["prop"], parents["prop"] = (np.zeros(3), np.array([0, .3, 0])), "Root"
    return dict(parts=parts, joints=joints, parents=parents, rise=rise, marks=marks, skirt=skirt, loose=loose, tools={"sit_read": ["book"]}, k=k, takes_off=takes_off)


def throat(c, collar, kind):
    """A brooch or a small ribbon bow, over the place where the collar meets in front."""
    near = collar.co[(np.abs(collar.co[:, 0]) < .012) & (collar.co[:, 1] > c.neck_y)]
    z = near[:, 2].min() + .012
    at = np.array([0, near[np.abs(near[:, 2] - z) < .010][:, 1].max() + .002, z])
    if kind == "brooch":
        p = g.ellipsoid("bow", at, np.array([.0150, .0055, .0115]), None, 24, 10)
    else:
        loops = [g.ellipsoid("bow", at + (0, .002, 0), np.array([.0075, .0070, .0085]), None, 12, 8)]
        for s in (-1, 1):
            tilt = np.array([[.96, 0, .26 * s], [0, 1, 0], [-.26 * s, 0, .96]])
            loops.append(g.ellipsoid("bow", at + (s * .024, 0, .002), np.array([.025, .0065, .0145]), tilt, 18, 10, lambda q, s=s: .5 + .7 * np.abs(s * q[:, 0] + .35).clip(0, 1)))
            loops.append(g.ellipsoid("bow", at + (s * .012, 0, -.024), np.array([.0085, .0030, .024]), np.array([[.95, 0, -.30 * s], [0, 1, 0], [.30 * s, 0, .95]]), 12, 8))
        p = join("bow", loops)
    p.uv = None
    return borrow_weights(p.outward(), c.whole, smooth=6)


def gores(waist, hem):
    """A plain skirt of a few panels, which falls in shallow folds."""
    def f(b, z):
        fall = smoothstep(waist - .10, hem, z)
        q = np.column_stack([np.cos(b) * 2.2, np.sin(b) * 2.2, np.full(len(b), z * .7)])
        return (np.sin(b * 8 + noise(q, 1.0, 17) * 4) * .55 + np.sin(b * 13 + 2) * .25) * .012 * fall
    return f


def pleats(waist, hem, k):
    def f(b, z):
        fall = smoothstep(waist - .022 * k, waist - .10, z)       # From under the belt
        s = np.sin(b * 20)
        return .0055 * k * fall * np.sign(s) * np.abs(s) ** .6 + .0016 * (1 - fall) * np.sin(b * 34) * smoothstep(waist - .010 * k, waist - .040 * k, z)
    return f


def blouse(c, waist, k):
    """A loose shirt with long sleeves, gathered into the belt and the cuffs."""
    co, w = c.whole.co, c.size
    arm = c.arms(c.whole)
    ease = (.009 + .007 * arm + .007 * bump(co[:, 2] - waist - .06 * k, .06 * k) * (1 - arm)) * k ** .5
    ease = ease * (1 - .75 * smoothstep(c.neck[2] - .02, c.neck[2] + .03, co[:, 2]) * (np.abs(co[:, 0]) < .08 * k))
    p = g.wrap("blouse", c.whole, c.masks["helper-tights"] & (co[:, 2] > waist - .035 * k), ease, c.tree, relax=14, gap=.006)
    borrow_weights(p, c.whole, smooth=3)
    p = p.subdivide(1)
    z = p.co[:, 2]
    arms = c.arms(p)
    pin = np.maximum(smoothstep(c.neck[2] - .05 * k, c.neck[2] - .01, z) * (np.abs(p.co[:, 0]) < .09 * k), smoothstep(waist + .02, waist - .005, z))
    pin = np.maximum(pin, smoothstep(-.055 * k, -.035 * k, c.wrist(p.co)))
    pin = np.maximum(pin, .02 * (1 - arms))
    p = drape(p, [c.skin], pin, frames=26, slack=.050 if k == 1 else .022, stiffness=9, bend=.25, gravity=.5)
    p.smooth_rim(10)
    p = p.subdivide(1)
    p.keep_outside(c.tree, .003)
    ax = np.abs(p.co[:, 0])
    rise = .012 + .018 * smoothstep(.040 * k, -.005, p.co[:, 1] - c.neck_y)       # Up under the collar at the sides and behind
    p = p.cut(np.minimum(c.neck[2] + rise * w - np.where(ax < .10 * k, p.co[:, 2], -9), .004 - c.wrist(p.co)))
    return p.hem(.004)


def belt(c, cloth, waist, k):
    near = cloth.co[(np.abs(cloth.co[:, 0]) < .19 * k) & (c.arms(cloth) < .3)]
    zs = np.linspace(waist - .022 * k, waist + .020 * k, 6)
    p = g.band("belt", near, zs, .0055 + .002 * np.sin(np.linspace(0, np.pi, 6)))
    p.hem(.008)
    borrow_weights(p, c.whole, smooth=6)
    rise = smoothstep(waist - .012 * k, waist + .018 * k, p.co[:, 2])       # Its lower edge moves with the skirt
    p.weights = {n: v * rise for n, v in p.weights.items()}
    p.weights["pelvis"] = p.weights.get("pelvis", 0) + 1 - rise
    return p


def plait(c, scalp, centre, k):
    """A plait down the back of the neck, and the ribbon that ties the hair above it."""
    back = c.skin.co[np.abs(c.skin.co[:, 0]) < .03]
    behind = lambda z: back[np.abs(back[:, 2] - z) < .012][:, 1].min()
    top, low = c.eye - .026 * k, c.shoulder[2] - .100 * k
    zs = np.linspace(top, low, 34)
    ys = np.array([behind(z) for z in zs])
    ys = np.minimum.accumulate(ys)       # It hangs clear of the hollow of the neck
    ys = np.convolve(np.pad(ys, 4, "edge"), np.ones(9) / 9, "valid") - np.interp(np.arange(34), [0, 9, 33], [.008, .016, .026]) * k
    a = np.arange(20) / 20 * g.TAU
    rings = []
    for i, (z, y) in enumerate(zip(zs, ys)):
        u = i / 33
        r = .0185 * k * (1 - .42 * u) * min(1, .55 + u * 6) * (1 if u < .93 else .7)
        swell = 1 + .17 * np.abs(np.sin(u * np.pi * 7 + a * 1.0)) - .05
        rings.append(np.column_stack([1.2 * r * np.cos(a) * swell, y + r * np.sin(a) * swell, np.full(20, z)]))
    tail = loft("hair", rings, True, True).outward()
    down = smoothstep(c.neck[2] + .06 * k, c.neck[2] - .02 * k, tail.co[:, 2])
    tail.weights = {"head": 1 - down, "spine_03": down}
    tail.uv = None
    at = np.array([0, ys[2] - .034 * k, zs[2]])
    loops = []
    for s in (-1, 1):
        turn = np.array([[.95, 0, .30 * s], [0, 1, 0], [-.30 * s, 0, .95]])
        loops.append(g.ellipsoid("bow", at + (s * .042 * k, 0, .012 * k), np.array([.044, .013, .026]) * k, turn, 20, 12,
                                 lambda q, s=s: (.45 + .75 * np.abs(s * q[:, 0] + .35).clip(0, 1)) * (1 + .06 * np.sin(q[:, 2] * 9))))
        loops.append(g.ellipsoid("bow", at + (s * .022 * k, .002, -.040 * k), np.array([.013, .004, .036]) * k, np.array([[.93, 0, -.36 * s], [0, 1, 0], [.36 * s, 0, .93]]), 12, 8))
    loops.append(g.ellipsoid("bow", at - (0, .006 * k, 0), np.array([.012, .013, .014]) * k, None, 12, 8))
    bow = join("bow", loops)
    bow.uv = None
    return tail, rigid(bow, "head")
