"""First-class woman in a day dress of about 1912, on an MPFB body. Unnamed and representative."""
import numpy as np

import garments as g
import mpfb_body
from men import open_book
from part import borrow_weights, drape, join, noise, smoothstep
from tailor import updo

MACRO = dict(gender=0, age=.56, muscle=.42, weight=.47, height=.60, proportions=.62, cupsize=.46, firmness=.55,
             race=dict(asian=.05, caucasian=.90, african=.05))
DETAILS = {"mouth-angles-up": .22, "head-oval": .35, "l-eye-height2-decr": .36, "r-eye-height2-decr": .36,
           "chin-width-decr": .15, "nose-scale-vert-decr": .18, "l-cheek-volume-incr": .25, "r-cheek-volume-incr": .25}


def tights_mask(m):
    return m["helper-tights"]


def make(b=None):
    b = b or mpfb_body.load(MACRO, DETAILS)
    whole, m, j = b.whole, b.masks, b.joints
    skin = whole.subset("skin", m["body"])
    tights = whole.subset("tights", m["helper-tights"])
    eyes = whole.subset("eyes", m["helper-l-eye"] | m["helper-r-eye"])
    tree = skin.tree()
    parts = {"skin": skin, "eyes": eyes}
    eye = eyes.co[:, 2].mean()
    head_top = skin.co[:, 2].max()
    ear = whole.subset("ears", m["ears"]).co

    # --- Bodice: a loose blouse gathered into a raised waist, with a high lace collar ---
    waist = j["spine_01"][1][2] + .055
    neck = j["neck_01"][0]
    co = whole.co
    arm = sum(whole.weights[k] for k in whole.weights if k[:-2] in ("upperarm", "lowerarm", "hand"))
    ease = .009 + .006 * arm + .006 * g.bump(co[:, 2] - waist - .06, .06) * (1 - arm)
    ease = ease * (1 - .75 * smoothstep(neck[2] - .02, neck[2] + .03, co[:, 2]) * (np.abs(co[:, 0]) < .08))
    bodice = g.wrap("bodice", whole, m["helper-tights"] & (co[:, 2] > waist - .03), ease, tree, relax=14, gap=.007)
    borrow_weights(bodice, whole, smooth=3)
    bodice = bodice.subdivide(1)
    height = bodice.co[:, 2]
    arms = sum(bodice.weights.get(k, 0) for k in ("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"))
    pin = np.maximum(smoothstep(neck[2] - .05, neck[2] - .01, height) * (np.abs(bodice.co[:, 0]) < .09),
                     smoothstep(waist + .02, waist - .005, height))
    wrist = np.min([np.linalg.norm(bodice.co - j["hand_" + s][0], axis=1) for s in "lr"], axis=0)
    pin = np.maximum(pin, smoothstep(.055, .035, wrist))
    pin = np.maximum(pin, .02 * (1 - arms))
    bodice = drape(bodice, [skin], pin, frames=26, slack=.055, stiffness=9, bend=.25, gravity=.5)
    bodice.smooth_rim(10)
    bodice = bodice.subdivide(1)
    bodice.keep_outside(tree, .003).hem()

    # --- Skirt and shorter overskirt ---
    hem = .115
    knee = j["calf_l"][0][2]
    torso = co[(tights_mask(m)) & (arm < .3)]
    skirt = g.Skirt(torso, j, hem, lambda z: np.interp(z, [hem, knee, .85], [.158, .132, .118]))

    def flutes(b, z, deep=1.0, seed=0):
        fall = smoothstep(waist - .02, hem, z) * deep
        q = np.column_stack([np.cos(b) * 2.6, np.sin(b) * 2.6, np.full(len(b), z * .8)])
        wander = noise(q, 1.0, 11 + seed) * 5
        fold = np.sin(b * 9 + wander) * .5 + np.sin(b * 14 + wander * 1.7 + 1) * .3
        gather = np.sin(b * 34 + wander * 2) * .0022 * g.bump(z - waist, .07) * (1 - smoothstep(-.1, .8, np.sin(b)) * .6)
        return fold * .013 * fall + gather
    under = skirt.cloth("skirt", waist - .16, hem, folds=flutes, along=60)
    # The overskirt crosses in front and is caught up at one side.
    drop = knee - .03
    over = skirt.cloth("overskirt", waist, drop, ease=.012, along=56, folds=lambda b, z: flutes(b, z),
                       hem_shape=lambda b: .085 * np.cos(b - 1.0) + .012 * np.sin(5 * b))
    rim = over.co[np.unique(over.boundary())]
    over_rim = rim[rim[:, 2] < waist - .2]
    at = np.argsort(np.arctan2(over_rim[:, 1], over_rim[:, 0]))
    over_rim = np.vstack([over_rim[at], over_rim[at[:1]]])
    over_rim = np.stack([np.interp(np.linspace(0, len(at), 1600), np.arange(len(at) + 1), over_rim[:, k]) for k in range(3)], 1)
    over.hem(.008)
    under.hem(.008)
    sash = g.band("sash", bodice.co[np.abs(bodice.co[:, 0]) < .19], np.linspace(waist - .034, waist + .040, 9),
                  .0065 + .004 * np.sin(np.linspace(0, np.pi, 9)),
                  folds=lambda b, z: .0014 * np.sin(z * 520 + 2.2 * np.sin(b * 2)))
    borrow_weights(sash, whole, smooth=6)
    # Its lower edge moves with the skirt, which hangs from the hips, so neither cuts through the other.
    rise = smoothstep(waist - .012, waist + .034, sash.co[:, 2])
    sash.weights = {k: w * rise for k, w in sash.weights.items()}
    sash.weights["pelvis"] = sash.weights.get("pelvis", 0) + 1 - rise

    # --- Lace frill at the top of the collar ---
    rim = bodice.co[np.unique(bodice.boundary())]
    rim = rim[(rim[:, 2] > neck[2]) & (np.abs(rim[:, 0]) < .09)]
    top = rim[:, 2].max()
    a = np.arange(120) / 120 * g.TAU
    c = np.array([0, rim[:, 1].mean()])
    at = np.arctan2(rim[:, 1] - c[1], rim[:, 0]) % g.TAU
    o = np.argsort(at)
    at, rim = at[o], rim[o]
    r = np.interp(a, at, np.hypot(rim[:, 0], rim[:, 1] - c[1]), period=g.TAU)
    ring_z = np.interp(a, at, rim[:, 2], period=g.TAU)
    for _ in range(4):
        r, ring_z = ((np.roll(q, 1) + 2 * q + np.roll(q, -1)) / 4 for q in (r, ring_z))
    frill = [np.column_stack([c + np.column_stack([np.cos(a), np.sin(a)]) * (r + e + .0022 * k * np.sin(a * 30))[:, None], ring_z + dz])
             for k, (e, dz) in enumerate(((.001, -.008), (.0025, -.001), (.0045, .005), (.0075, .010)))]
    frill = g.loft("frill", frill)
    borrow_weights(frill, whole, smooth=2)

    # --- Hair: swept up and back over the ears into a low knot ---
    hair, scalp, centre, knot_at = updo(skin, eye, ear)

    # --- Hat and shoes ---
    ear_y, brow = ear[:, 1].mean(), eye + .058
    ring = (np.abs(hair.co[hair.co[:, 2] > eye + .055][:, 0]).max() - .006, .099)
    hat, ribbon, frame = g.lady_hat(np.array([0, ear_y + .008, eye + .060]), 11, ring)
    free = hair.copy()
    g.tuck(hair, frame)
    shoes, rise = [], 0
    for s in "lr":
        p, rise = g.boot("shoes", tights, j, s, .16, heel=.026, sole=.005, ease=.005, toe=.018)
        shoes.append(p.outward())
    parts.update(bodice=bodice, skirt=under, overskirt=over, sash=sash, frill=frill, hair=hair, hat=hat, ribbon=ribbon, shoes=join("shoes", shoes))
    marks = dict(eye=eye, brow=brow, neck=neck, waist=waist, hem=hem, knee=knee, eyes=[eyes.co[eyes.co[:, 0] * s > 0].mean(0) for s in (-1, 1)],
                 lips=whole.subset("lips", m["lips"]), mouth=float(np.median(whole.subset("lips", m["lips"]).co[:, 2])), nails=whole.subset("n", m["fingernails"]), nose=skin.co[np.argmax(np.where(np.abs(skin.co[:, 0]) < .02, skin.co[:, 1], -1) * (np.abs(skin.co[:, 2] - eye + .03) < .04))],
                 hair_pole=scalp.p, hair_centre=centre, knot=knot_at, ears=whole.subset("ears", m["ears"]), collar=top, over_rim=over_rim, hat=frame, shoulder=j["upperarm_l"][0], wrists=[j["hand_" + s][0] for s in "lr"])
    joints, parents = dict(j), dict(b.parents)
    for k, ends in skirt.bones().items():
        joints[k] = ends
        parents[k] = "pelvis" if "_a" in k else k.replace("_b", "_a")
    parts["book"] = open_book()
    joints["prop"], parents["prop"] = (np.zeros(3), np.array([0, .3, 0])), "Root"
    return dict(parts=parts, joints=joints, parents=parents, rise=rise, marks=marks, skirt=skirt, tools={"sit_read": ["book"]},
                takes_off=dict(hat=("hat", "ribbon"), hair=free, scalp=scalp, knot=knot_at))
