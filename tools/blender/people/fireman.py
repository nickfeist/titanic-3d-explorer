"""Fireman (stoker) in a sleeveless vest, dungarees and heavy boots, on an MPFB body.
Unnamed and representative."""
import numpy as np

import garments as g
import mpfb_body
from part import borrow_weights, drape, join, noise, smoothstep
from tailor import share_legs

MACRO = dict(gender=1, age=.62, muscle=.74, weight=.44, height=.47, proportions=.45,
             race=dict(asian=.05, caucasian=.90, african=.05))
DETAILS = {"head-rectangular": .25, "nose-hump-incr": .30, "nose-width2-incr": .20, "l-eye-bag-incr": .35, "r-eye-bag-incr": .35,
           "l-eye-height2-decr": .30, "r-eye-height2-decr": .30, "l-cheek-volume-decr": .25, "r-cheek-volume-decr": .25}


def make(b=None):
    b = b or mpfb_body.load(MACRO, DETAILS)
    whole, m, j = b.whole, b.masks, b.joints
    skin = whole.subset("skin", m["body"])
    tights = whole.subset("tights", m["helper-tights"])
    eyes = whole.subset("eyes", m["helper-l-eye"] | m["helper-r-eye"])
    tree = skin.tree()
    co, neck = whole.co, j["neck_01"][0]
    eye = eyes.co[:, 2].mean()
    ear = whole.subset("ears", m["ears"]).co
    arm = sum(whole.weights[k] for k in whole.weights if k[:-2] in ("upperarm", "lowerarm", "hand"))
    waist = j["spine_01"][0][2] + .005

    # --- Vest: a loose knitted singlet, open at the neck and arms ---
    fine = tights.subdivide(1)
    q, arm_f = fine.co, sum(fine.weights[k] for k in fine.weights if k[:-2] in ("upperarm", "lowerarm", "hand"))
    front = smoothstep(-.02, .06, q[:, 1])
    low_neck = np.hypot(q[:, 0] / .088, (q[:, 2] - neck[2] - .020) / (.080 + .060 * front)) > 1
    shoulder_z = j["upperarm_l"][0][2]
    side = np.abs(q[:, 0]) < .150 + .06 * smoothstep(shoulder_z - .06, shoulder_z - .13, q[:, 2])
    keep = (q[:, 2] > waist - .10) & (arm_f < .5) & low_neck & side
    singlet = g.wrap("singlet", fine, keep, .010, tree, relax=14, gap=.006)
    borrow_weights(singlet, whole, smooth=4)
    singlet.smooth_rim(40)
    z = singlet.co[:, 2]
    pin = np.maximum(smoothstep(shoulder_z + .012, shoulder_z + .030, z), smoothstep(waist - .02, waist - .05, z))
    singlet = drape(singlet, [skin], np.maximum(pin, .015), frames=26, slack=.075, stiffness=8, bend=.12, gravity=.8)
    singlet.smooth_rim(14)
    singlet = singlet.subdivide(1)
    singlet.keep_outside(tree, .0025).hem(.005)

    # --- Dungarees: wide legs that break over the boots ---
    ankle = j["foot_l"][0][2]
    q, arm_f = fine.co, sum(fine.weights[k] for k in fine.weights if k[:-2] in ("upperarm", "lowerarm", "hand"))
    legs = (q[:, 2] < waist + .035) & (q[:, 2] > ankle + .035) & (arm_f < .1)
    down = smoothstep(j["thigh_l"][0][2], ankle, q[:, 2])
    seat = g.bump(q[:, 2] - j["thigh_l"][0][2] - .02, .10)
    trousers = g.wrap("trousers", fine, legs, .016 + .034 * down + .008 * seat, tree, relax=24, gap=.012)
    borrow_weights(trousers, whole, smooth=6)
    z = trousers.co[:, 2]
    # A little extra length, so that the cloth settles in folds at the knee and boot.
    pin = np.maximum(smoothstep(waist - .015, waist + .010, z), .008)
    trousers = drape(trousers, [skin], pin, frames=30, slack=.09, stiffness=9, bend=.35, gravity=.9)
    trousers.smooth_rim(20)
    trousers = trousers.subdivide(1)
    trousers.keep_outside(tree, .004)
    trousers.keep_outside(singlet.tree(), .003)
    singlet = singlet.subset("singlet", singlet.co[:, 2] > waist - .022)   # What is tucked in would only poke through
    boots, rise = [], 0
    for s in "lr":
        p, rise = g.boot("shoes", tights, j, s, .20, heel=.020, sole=.012, ease=.012, toe=.016)
        boots.append(p.outward())
        # Level the hem: lower behind the heel, higher over the instep.
        rim = np.unique(trousers.boundary())
        mine = np.sign(trousers.co[:, 0]) == np.sign(j["foot_" + s][0][0])
        rim = rim[mine[rim] & (trousers.co[rim][:, 2] < ankle + .15)]
        c = trousers.co[rim].mean(0)
        at = np.arctan2(trousers.co[:, 1] - c[1], trousers.co[:, 0] - c[0])
        order = rim[np.argsort(at[rim])]
        old = np.interp(at, at[order], trousers.co[order, 2], period=g.TAU)
        new = .046 + .034 * (np.sin(at) + 1) / 2
        top = ankle + .20
        t = ((trousers.co[:, 2] - old) / (top - old)).clip(0, 1)
        z = np.where(mine & (trousers.co[:, 2] < top), new + (top - new) * t, trousers.co[:, 2])
        trousers.co[:, 2] = z
        trousers.keep_outside(p.tree(), .005)
    trousers.relax(2, .3)
    trousers.hem(.008)
    middle = fine.co[(np.abs(fine.co[:, 0]) < .014) & (fine.co[:, 2] > j["calf_l"][0][2])]
    share_legs(trousers, middle[:, 2].min(), .05, .05)

    belt_z = waist + .012
    waistband = trousers.co[(np.abs(trousers.co[:, 2] - belt_z) < .05)]
    belt = g.band("belt", waistband, np.linspace(belt_z - .019, belt_z + .019, 6), .0035 + .0025 * np.sin(np.linspace(0, np.pi, 6)))
    belt.hem()
    borrow_weights(belt, whole, smooth=6)

    # --- Neckerchief ---
    a = np.arange(72) / 72 * g.TAU
    zs = neck[2] + .018
    ring = g.body_ring(tights.co[np.abs(tights.co[:, 0]) < .078], zs, a, .012)
    scarf = g.neckerchief(ring, zs)
    borrow_weights(scarf, whole, smooth=8, bones=("neck_01", "spine_03", "head"))

    # --- Short hair, cap and moustache ---
    fronty = lambda q: skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - q) < .008)][:, 1].max()
    backy = lambda q: skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - q) < .008)][:, 1].min()
    ear_top, ear_y = ear[:, 2].max(), ear[:, 1].mean()
    wide = np.abs(skin.co[skin.co[:, 2] > eye][:, 0]).max() - .012
    brow = eye + .064
    line = [(0, fronty(brow), brow)]
    for s in (-1, 1):
        line += [(s * .034, fronty(brow) - .010, brow), (s * .058, ear_y + .062, eye + .044), (s * .068, ear_y + .036, eye + .012),
                 (s * wide, ear_y + .030, eye - .026), (s * wide, ear_y + .021, eye - .028), (s * wide, ear_y + .014, ear_top - .008),
                 (s * wide, ear_y - .014, ear_top - .014),
                 (s * .066, ear_y - .032, ear[:, 2].min() + .010), (s * .032, backy(eye - .085) + .006, eye - .088)]
    line.append((0, backy(eye - .085), eye - .092))
    centre = np.array([0, ear_y + .012, eye + .02])
    scalp = g.Scalp(skin, centre, (0, -.60, .80), line)
    hair = scalp.shell(lambda s, b, d: (.0085 + .0025 * noise(d * 14, 1.0, 4)) * smoothstep(1.0, .86, s) - .002 * smoothstep(.93, 1, s), around=132, along=34, ragged=.05)
    top = hair.co[hair.co[:, 2] > eye + .045]
    ring = (np.abs(top[:, 0]).max() + .003, (top[:, 1].max() - top[:, 1].min()) / 2 + .002)
    cap, frame = g.flat_cap(np.array([.002, (top[:, 1].max() + top[:, 1].min()) / 2, eye + .055]), ring, 8)
    g.tuck(hair, frame)
    lips = whole.subset("lips", m["lips"]).co
    upper = lips[:, 2].max()
    lip_y = skin.co[(np.abs(skin.co[:, 0]) < .012) & (np.abs(skin.co[:, 2] - upper - .006) < .005)][:, 1].max()
    tash = g.moustache(np.array([0, lip_y - .001, upper + .0035]))

    wood, blade = g.shovel()
    parts = dict(skin=skin, eyes=eyes, singlet=singlet, trousers=trousers, belt=belt, scarf=scarf, hair=hair, cap=cap, moustache=tash,
                 shoes=join("shoes", boots), wood=wood, blade=blade)
    marks = dict(eye=eye, brow=brow, neck=neck, waist=waist, eyes=[eyes.co[eyes.co[:, 0] * s > 0].mean(0) for s in (-1, 1)], lips=whole.subset("lips", m["lips"]), mouth=float(np.median(lips[:, 2])),
                 nails=whole.subset("n", m["fingernails"]), nose=skin.co[np.argmax(np.where((np.abs(skin.co[:, 0]) < .02) & (np.abs(skin.co[:, 2] - eye + .03) < .04), skin.co[:, 1], -1))],
                 hair_pole=scalp.p, hair_centre=centre, ears=whole.subset("ears", m["ears"]), wrists=[j["hand_" + s][0] for s in "lr"], ankle=ankle, belt=belt_z, knees=[j["calf_" + s][0] for s in "lr"])
    joints, parents = dict(j), dict(b.parents)
    joints["prop"], parents["prop"] = (np.zeros(3), np.array([0, .3, 0])), "Root"
    return dict(parts=parts, joints=joints, parents=parents, rise=rise, marks=marks, skirt=None)
