"""Colour, roughness and fine relief for every texel of a figure, from its place on the body.

Everything is drawn from positions in metres, so seams in the layout do not show and no
picture is copied. Colours are 0 to 255 as they appear on screen.
"""
import math

import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree

from part import bump, fbm, noise, smoothstep

# Share of a distant model that each part keeps, against its share of the closest one.
FAR_SHARE = dict(lapel=.7, collar=.7, tie=.7, buttons=.35, cuffs=.7, front=.7, hatband=.6, badge=.6, skin=1.15, eyes=.5, frill=.35, ribbon=.55, moustache=.8, scarf=.7, sash=.7, belt=.7)
# Parts that Person.tint dyes. Skin, hair, linen, leather and trimmings keep their colour.
DYED = ("bodice", "skirt", "overskirt", "tunic", "trousers", "jacket", "lapel", "blouse")
STYLE = dict(
    woman=dict(skin=(226, 184, 162), blush=(214, 128, 116), lips=(178, 98, 92), hair=(64, 40, 25), shine=(142, 98, 62), iris=(86, 104, 98), brow=.62, rough=.50),
    fireman=dict(skin=(198, 146, 120), blush=(178, 92, 76), lips=(156, 92, 80), hair=(44, 33, 26), shine=(96, 74, 56), iris=(84, 70, 52), brow=.85, rough=.43, beard=.30, grime=1.0),
)


def rgb(*c):
    return np.array(c, np.float32)


def mix(a, b, t):
    t = np.clip(np.asarray(t, np.float32), 0, 1)
    return a + (b - a) * (t[..., None] if np.ndim(t) else t)


def distance(points, cloud, within=.05):
    """Metres to the nearest of a set of points, or to the surface of a Part, worked out only near it."""
    out = np.full(len(points), 9.0, np.float32)
    co = getattr(cloud, "co", cloud)
    lo, hi = co.min(0) - within, co.max(0) + within
    near = np.nonzero(((points > lo) & (points < hi)).all(1))[0]
    if co is not cloud:
        tree = cloud.tree()
        for i in near:
            hit = tree.find_nearest(Vector(points[i].tolist()))
            out[i] = hit[3] if hit[0] is not None else 9
        return out
    tree = KDTree(len(co))
    for i, c in enumerate(co):
        tree.insert(c, i)
    tree.balance()
    for i in near:
        out[i] = tree.find(Vector(points[i].tolist()))[2]
    return out


def tone(p, scale, amount, seed=0, octaves=3):
    return 1 + amount * 2 * (fbm(p, scale, octaves, seed) - .5)


def dirt(p, scale, seed, start=.52, end=.70):
    return smoothstep(start, end, fbm(p, scale, 4, seed))


COAL = rgb(44, 39, 36)


class Painter:
    def __init__(self, marks, who):
        self.m, self.who = marks, who
        self.s = STYLE[who]
        self.lady = self.s.get("lady", "woman" in who)

    def skin(self, p, n):
        m, s = self.m, self.s
        c = np.tile(rgb(*s["skin"]), (len(p), 1))
        c *= tone(p, .035, .045, 1)[:, None] * tone(p, .004, .035, 2, 2)[:, None]
        c = mix(c, c * rgb(1.04, .93, .90), smoothstep(.4, .75, fbm(p, .022, 3, 5)) * .7)
        x, y, z = p.T
        eye, ax = m["eye"], np.abs(x)
        bare = .30 if s.get("young") else 1.0       # A child's face has little shade round the eyes and pale lips
        face = (y > m["ears"].co[:, 1].max()) & (z > eye - .13)
        nose = m["nose"]
        rough = np.full(len(p), s["rough"], np.float32)
        h = .00006 * noise(p, .0011, 7) + .00005 * noise(p, .0022, 8)
        rose = np.exp(-(((ax - .040) / .017) ** 2 + ((z - eye + .040) / .017) ** 2)) * face
        rose += .75 * np.exp(-((p - nose) ** 2).sum(1) / .012 ** 2)
        rose += .8 * smoothstep(.010, .002, distance(p, m["ears"], .015)) * (ax > .06)
        c = mix(c, rgb(*s["blush"]), rose * (.36 if self.lady else .40) * s.get("rosy", 1))
        eyes = np.array(m["eyes"])
        r = m.get("eye_radius", .0147)
        d_eye = np.min([np.linalg.norm(p - e, axis=1) for e in eyes], 0) - r
        near = np.min([np.hypot(x - e[0], (z - e[2]) * 1.35) for e in eyes], 0)
        c = mix(c, c * rgb(.84, .76, .76), smoothstep(.024, .010, near) * face * (.55 if self.lady else .75) * bare)
        # Lid margins and lashes, heavier above.
        above = smoothstep(-.001, .0015, z - eyes[0][2])
        lash = smoothstep(.0030, .0013, d_eye) * face
        c = mix(c, rgb(46, 30, 24), lash * (.45 + .45 * above) * (1 if self.lady else .7) * (.45 + .55 * bare))
        crease = np.exp(-((z - eyes[0][2] - .0105 + 9 * (np.minimum(np.abs(x - eyes[0][0]), np.abs(x - eyes[1][0]))) ** 2) / .0013) ** 2) * (near < .017) * face
        c = mix(c, c * .62, crease * .65 * bare)
        # Brows: short hairs that sweep outwards.
        for e in eyes:
            u = (ax - .0115) / .038
            line = eyes[0][2] + (.0195 if self.lady else .0175) + (.0065 if self.lady else .0035) * np.sin(np.clip(u * 1.15, 0, 1.25) * math.pi * .62) - .0040 * u
            wide = (.0027 if self.lady else .0040) * smoothstep(-.02, .18, u) * (1 - .72 * smoothstep(.45, 1.02, u))
            body = smoothstep(1.35, .55, np.abs(z - line) / np.maximum(wide, 1e-5)) * (u > -.02) * (u < 1.04)
            hairs = noise(np.stack([(x * np.sign(e[0]) - (z - line) * 1.3), y * 0, z * .35], -1), .0009, 21)
            mine = (np.sign(x) == np.sign(e[0])) * face
            c = mix(c, rgb(*s["hair"]) * .95, body * mine * np.clip(.35 + 1.1 * hairs, 0, 1) * s["brow"])
        # Lips
        lips = m["lips"].co
        mid = m["mouth"]
        d = distance(p, m["lips"], .008)
        on = smoothstep(.0011, .0001, d) * face
        c = mix(c, rgb(*s["lips"]) * tone(p, .0025, .06, 9, 2)[:, None], on * (.80 if self.lady else .50) * bare)
        seam = np.exp(-((z - mid - .0002 * np.cos(x * 180)) / .0011) ** 2) * (ax < lips[:, 0].max() * 1.02) * smoothstep(.005, .001, d) * face
        c = mix(c, rgb(86, 40, 36), seam * .75 * (.5 + .5 * bare))
        rough = np.where(on > .5, .42, rough)
        c = mix(c, c * rgb(1.10, 1.02, 1.0), smoothstep(.003, .0008, distance(p, m["nails"], .01)) * .8)
        if s.get("beard"):   # A shaved or unshaven jaw
            jaw = face * smoothstep(eye - .036, eye - .052, z + .25 * (ax - .02).clip(0)) * smoothstep(eye - .150, eye - .118, z) * (1 - on)
            jaw *= 1 - .8 * np.exp(-((z - mid - .014) / .012) ** 2 - (ax / .030) ** 2) * 0
            c = mix(c, rgb(*s.get("stubble", (112, 92, 82))), jaw * (s["beard"] + s["beard"] * noise(p, .0012, 31)))
        if s.get("grime"):   # Coal dust and wiped sweat
            arm = smoothstep(.20, .50, ax)
            grime = dirt(p, (.10, .10, .13), 41, .42, .80) * (.26 + .24 * arm) + .10 * dirt(p, .012, 42, .50, .80)
            grime += .55 * np.exp(-((z - eye - .052 - .1 * x) / .008) ** 2) * dirt(p, .03, 43, .40, .6) * face
            grime += .45 * np.exp(-(((x - .044) / .013) ** 2 + ((z - eye + .040) / .016) ** 2)) * face
            palm = np.min([np.linalg.norm(p - w, axis=1) for w in m["wrists"]], 0)
            grime += .34 * smoothstep(.26, .02, palm)
            grime *= 1 - .75 * smoothstep(.022, .008, near) * face
            c = mix(c, COAL * 1.25, np.clip(grime, 0, .60))
            rough = rough + .10 * np.clip(grime, 0, 1)
            h = h + .0006 * smoothstep(.55, .72, fbm(p * (1, 1, .5), .035, 2, 46)) * arm * .5
        return c, rough, h, .85 * np.ones(len(p), np.float32)

    def eyes(self, p, n):
        eyes = np.array(self.m["eyes"])
        which = (np.abs(p[:, 0] - eyes[0][0]) > np.abs(p[:, 0] - eyes[1][0])).astype(int)
        q = p - eyes[which]
        # Both look at a point some metres ahead, a little below level.
        ahead = np.array([[.012, 1, -.03], [-.012, 1, -.03]], np.float32)[which]
        ahead /= np.linalg.norm(ahead, axis=1, keepdims=True)
        side = q - (q * ahead).sum(1, keepdims=True) * ahead
        r = np.linalg.norm(side, axis=1)
        front = (q * ahead).sum(1) > 0
        a = np.arctan2(side[:, 2], side[:, 0])
        c = np.tile(rgb(222, 212, 202), (len(p), 1))
        c = mix(c, rgb(202, 150, 138), smoothstep(.007, .013, r) * .5)
        iris = rgb(*self.s["iris"]) * (1 + .5 * (noise(np.stack([np.cos(a) * 9, np.sin(a) * 9, r * 60], -1), 1., 3) - .5))[:, None]
        iris = mix(iris, iris * 1.35, smoothstep(.0052, .0026, r))
        iris = mix(iris, rgb(24, 22, 22), smoothstep(.0050, .0062, r) * .8)
        c = mix(c, iris, smoothstep(.0066, .0059, r) * front)
        c = mix(c, rgb(12, 10, 10), smoothstep(.0028, .0023, r) * front)
        # A small soft reflection of the sky keeps the eye alive where few lamps shine.
        spot = np.exp(-(((side[:, 0] + .0017) ** 2 + (side[:, 2] - .0020) ** 2) / .0010 ** 2))
        c = mix(c, rgb(235, 238, 240), spot * front * .85)
        c = c * (1 - .42 * smoothstep(.0015, .0075, side[:, 2]))[:, None]
        return c, np.full(len(p), .16, np.float32), np.zeros(len(p), np.float32), np.full(len(p), .3, np.float32)

    def hair(self, p, n):
        m, s = self.m, self.s
        pole, q = m["hair_pole"], p - m["hair_centre"]
        side = np.cross(pole, [1., 0, 0])
        side /= np.linalg.norm(side)
        other = np.cross(side, pole)
        b = np.arctan2(q @ side, q @ other)
        length = np.linalg.norm(q, axis=1)
        a = np.arccos(np.clip(q @ pole / length, -1, 1))
        lock = np.stack([np.cos(b) * 11, np.sin(b) * 11, a * 1.4], -1)
        fine = np.stack([np.cos(b) * 62, np.sin(b) * 62, a * 3.0], -1)
        if "knot" in m:   # The knot is coiled the other way.
            k = p - m["knot"]
            on = (np.linalg.norm(k, axis=1) < .062) & (k @ pole > -.012)
            ang = np.arctan2(k @ side, k @ other)
            rad = np.linalg.norm(k - (k @ pole)[:, None] * pole, axis=1)
            turn = rad * 260 + ang * 1.0
            lock[on] = np.stack([turn * .55, k @ pole * 150, ang * .3], -1)[on]
            fine[on] = np.stack([turn * 3.2, k @ pole * 700, ang * .8], -1)[on]
        big, small = noise(lock, 1., 3), noise(fine, 1., 4)
        c = mix(rgb(*s["hair"]) * .72, rgb(*s["shine"]), np.clip(big * .50 + small * .62 - .30, 0, 1))
        if s.get("grime"):
            c = mix(c, COAL, .25)
        return c, .50 + .14 * small, .0010 * big + .00055 * small, np.zeros(len(p), np.float32)

    def moustache(self, p, n):
        s = self.s
        strands = noise(np.stack([np.abs(p[:, 0]) + p[:, 2] * .55, p[:, 1] * .2, p[:, 2] * .15], -1), .0011, 6)
        c = mix(rgb(*s["hair"]) * 1.15, rgb(*s["shine"]) * 1.25, strands * 1.1 - .15)
        return c, np.full(len(p), .90, np.float32), .0006 * strands, np.zeros(len(p), np.float32)

    # --- The woman's clothes ---
    CLOTH, IVORY, NAVY = rgb(106, 116, 133), rgb(226, 214, 190), rgb(38, 42, 62)

    def wool(self, p, colour=None, seed=0):
        c = np.tile(self.CLOTH if colour is None else colour, (len(p), 1))
        c = c * tone(p, .09, .05, 51 + seed)[:, None] * tone(p, .0022, .07, 52, 2)[:, None]
        h = .00016 * noise(p, (.0018, .0018, .0030), 53)
        return c, np.full(len(p), .86, np.float32), h

    def lace(self, p, u, v):
        """Small flowers on a net, in the garment's own two directions."""
        cell = .0165
        iu, iv = np.round(u / cell), np.round(v / cell - .5 * (np.round(u / cell) % 2))
        du = u - iu * cell
        dv = v - (iv + .5 * (iu % 2)) * cell
        r, a = np.hypot(du, dv), np.arctan2(dv, du)
        flower = smoothstep(.0062, .0050, r / (.72 + .28 * np.abs(np.cos(2.5 * a)))) * smoothstep(.0009, .0017, r)
        net = np.maximum(np.abs(np.sin((u + v) * math.pi / .0042)), np.abs(np.sin((u - v) * math.pi / .0042))) ** 5
        thread = np.maximum(flower, net * .75)
        return mix(rgb(176, 150, 134), self.IVORY * tone(p, .003, .04, 55, 2)[:, None], thread), thread

    def bodice(self, p, n):
        m = self.m
        c, rough, h = self.wool(p)
        x, y, z = p.T
        ax = np.abs(x)
        neck = m["neck"]
        back = smoothstep(-.01, .02, y - neck[1])
        # Lace yoke and high collar, edged with braid.
        edge = np.minimum((z - (neck[2] - .118 + 1.25 * ax)) * .62, .1)
        edge = np.where(back > .5, edge, z - neck[2] - .010)
        edge = np.maximum(edge, np.where(ax < .075, z - neck[2] - .016, -1))
        edge = np.where(ax > .10, -1, edge)
        u = np.where(back > .5, x, x) + 0
        lace, thread = self.lace(p, u, z)
        yoke = smoothstep(-.0005, .0008, edge)
        c = mix(c, lace, yoke)
        h = h * (1 - yoke) + yoke * .0005 * thread
        braid = smoothstep(.0052, .0042, np.abs(edge + .004))
        c = mix(c, self.NAVY * 1.15, braid)
        h = h + braid * (.0009 + .0003 * np.sin((x + z) * 2600))
        # Covered buttons down the front.
        gap = .021
        k = np.round((z - m["waist"]) / gap)
        r = np.hypot(x, z - m["waist"] - k * gap)
        button = smoothstep(.0050, .0044, r) * (y > neck[1]) * (edge < -.012)
        c = mix(c, self.NAVY * 1.2, button)
        h = h + .0016 * button * np.sqrt(np.clip(1 - (r / .005) ** 2, 0, 1))
        c = mix(c, c * .72, smoothstep(.0016, .0004, np.abs(ax - .0085)) * (y > neck[1]) * (edge < -.008) * .8)
        # Lace cuffs
        wrist = np.min([np.linalg.norm(p - w, axis=1) for w in m["wrists"]], 0)
        cuff = smoothstep(.084, .083, wrist)
        lace2, t2 = self.lace(p, y * 1.1, wrist)
        c = mix(c, lace2, cuff)
        h = h * (1 - cuff) + cuff * .0005 * t2
        line = smoothstep(.0042, .0034, np.abs(wrist - .088))
        c, h = mix(c, self.NAVY * 1.15, line), h + .0008 * line
        return c, rough, h, np.zeros(len(p), np.float32)

    def skirt(self, p, n):
        c, rough, h = self.wool(p, self.CLOTH * .90, 3)
        for k in range(4):       # Rows of tucks above the hem
            d = p[:, 2] - self.m["hem"] - .040 - .020 * k
            c = mix(c, c * .70, np.exp(-((d + .0030) / .0020) ** 2) * .8)
            h = h + .0011 * smoothstep(.004, .0, np.abs(d))
        c = mix(c, c * rgb(.86, .84, .82), smoothstep(self.m["hem"] + .05, self.m["hem"], p[:, 2]) * .5)
        return c, rough, h, np.zeros(len(p), np.float32)

    def overskirt(self, p, n):
        c, rough, h = self.wool(p)
        d = distance(p, self.m["over_rim"], .05) if "over_rim" in self.m else np.full(len(p), 9.)
        braid = smoothstep(.0150, .0142, d) * smoothstep(.0025, .0035, d)
        c = mix(c, self.NAVY * 1.15, braid)
        h = h + .0008 * braid * (1 + .4 * np.sin((p[:, 0] + p[:, 1] + p[:, 2]) * 1800))
        thin = smoothstep(.0225, .0218, d) * smoothstep(.0190, .0197, d)
        c = mix(c, self.NAVY * 1.15, thin)
        return c, rough, h, np.zeros(len(p), np.float32)

    def sash(self, p, n):
        c = np.tile(self.NAVY * 1.1, (len(p), 1)) * tone(p, (.05, .05, .005), .16, 57)[:, None]
        return c, np.full(len(p), .46, np.float32), .0011 * noise(p, (.09, .09, .0055), 58), np.zeros(len(p), np.float32)

    def frill(self, p, n):
        c = np.tile(self.IVORY, (len(p), 1)) * tone(p, .003, .08, 59)[:, None]
        return c, np.full(len(p), .85, np.float32), .0002 * noise(p, .0015, 60), np.zeros(len(p), np.float32)

    def hat(self, p, n):
        centre, turn, _ = self.m["hat"]
        q = (p - centre) @ turn
        r = np.hypot(q[:, 0], q[:, 1])
        run = np.where((q[:, 2] > .02) & (r < .125), q[:, 2] + (.13 - r) * .8, r)
        braid = np.abs(np.sin(run * math.pi / .0062))
        ang = np.arctan2(q[:, 1], q[:, 0])
        plait = .5 + .5 * np.sin(ang * 260 + np.floor(run / .0062) * math.pi)
        c = np.tile(self.NAVY * 1.05, (len(p), 1)) * (.68 + .40 * braid ** .6 + .16 * plait)[:, None] * tone(p, .05, .08, 61)[:, None]
        return c, np.full(len(p), .60, np.float32), .0009 * braid ** .6 + .00025 * plait, np.zeros(len(p), np.float32)

    def ribbon(self, p, n):
        c = np.tile(rgb(158, 104, 106), (len(p), 1)) * tone(p, .012, .12, 62)[:, None]
        return c, np.full(len(p), .48, np.float32), .0003 * noise(p, (.002, .002, .012), 63), np.zeros(len(p), np.float32)

    def shoes(self, p, n):
        sole = smoothstep(.0075, .0050, p[:, 2])
        c = np.tile(rgb(34, 28, 26) if self.lady else rgb(46, 38, 33), (len(p), 1)) * tone(p, .02, .12, 64)[:, None]
        c = mix(c, rgb(40, 31, 24), sole)
        rough = np.full(len(p), .34 if self.lady else .58, np.float32)
        h = .0003 * fbm(p, .004, 2, 65)
        ankle = self.m.get("ankle")
        if ankle is not None:
            dust = dirt(p, .03, 66, .40, .68)
            c = mix(c, rgb(86, 78, 70), dust * .45)
            rough = rough + .22 * dust
            h = h + .0014 * noise(p, (.05, .010, .010), 67) * smoothstep(.10, .05, p[:, 2])
        return c, rough + sole * .2, h, np.zeros(len(p), np.float32)

    # --- The fireman's clothes ---
    def coal(self, p, c, amount, seed):
        smears = dirt(p, (.09, .09, .13), seed, .38, .80) * .60 + .20 * dirt(p, .014, seed + 1, .50, .80)
        return mix(c, COAL, np.clip(smears * amount, 0, .85))

    def singlet(self, p, n):
        m = self.m
        a = np.arctan2(p[:, 1] - m["neck"][1] + .01, p[:, 0])
        rib = .5 + .5 * np.sin(a * 210)
        c = np.tile(rgb(168, 160, 144), (len(p), 1)) * (.90 + .13 * rib)[:, None] * tone(p, .05, .07, 71)[:, None]
        x, y, z = p.T
        wet = np.exp(-(x / .055) ** 2 - ((z - m["neck"][2] + .19) / .10) ** 2) + .8 * np.exp(-((np.abs(x) - .165) / .035) ** 2 - ((z - m["neck"][2] + .20) / .07) ** 2)
        wet = smoothstep(.32, .60, wet + .35 * (fbm(p, .03, 3, 72) - .5))
        c = mix(c, c * rgb(.68, .64, .58), wet * .85)
        c = self.coal(p, c, .85, 73)
        return c, .88 - .22 * wet, .00055 * rib + .0002 * noise(p, .002, 74), np.zeros(len(p), np.float32)

    def trousers(self, p, n):
        c = np.tile(rgb(62, 65, 72), (len(p), 1)) * tone(p, .07, .09, 75)[:, None]
        twill = .5 + .5 * np.sin((p[:, 2] + (p[:, 0] + p[:, 1]) * .8) * math.pi * 2 / .0045)
        c = c * (.94 + .10 * twill)[:, None]
        knee = np.min([np.linalg.norm((p - k) * (1, 1, .55), axis=1) for k in self.m["knees"]], 0)
        c = mix(c, rgb(104, 106, 110), smoothstep(.13, .03, knee) * smoothstep(.0, .06, p[:, 1]) * (.25 + .5 * fbm(p, .02, 3, 76)))
        ends = smoothstep(self.m["ankle"] + .16, self.m["ankle"], p[:, 2])
        c = self.coal(p, c, .80 + .3 * ends, 77)
        c = mix(c, rgb(92, 84, 76), dirt(p, .02, 79, .55, .75) * .30)
        seam = np.exp(-((p[:, 1] - self.m["knees"][0][1] + .02) / .0014) ** 2) * (np.abs(n[:, 0]) > .75)
        c = mix(c, c * .66, seam * .8)
        # The fly and front pockets
        x, z = p[:, 0], p[:, 2] - self.m["belt"]
        front = n[:, 1] > .2
        fly = np.exp(-((x - .012) / .0012) ** 2) * (z > -.17) * front
        pocket = np.exp(-((np.abs(x) - .105 - .30 * (z + .03).clip(-.13, 0) * -1) / .0016) ** 2) * (z < -.02) * (z > -.15) * front
        c = mix(c, c * .60, np.maximum(fly, pocket) * .8)
        return c, np.full(len(p), .90, np.float32), .00022 * twill - .0007 * (seam + fly + pocket), np.zeros(len(p), np.float32)

    def belt(self, p, n):
        c = np.tile(rgb(74, 48, 32), (len(p), 1)) * tone(p, .02, .16, 81)[:, None]
        x, z = np.abs(p[:, 0]), np.abs(p[:, 2] - self.m["belt"])
        box = np.maximum(x / .023, z / .0165)
        front = p[:, 1] > .03
        buckle = smoothstep(1.02, .98, box) * smoothstep(.70, .74, box) * front
        c = mix(c, rgb(150, 122, 72), buckle)
        h = .0004 * fbm(p, .006, 2, 82) + .0016 * buckle
        return self.coal(p, c, .5, 83), .55 - .2 * buckle, h, np.zeros(len(p), np.float32)

    def scarf(self, p, n):
        c = np.tile(rgb(124, 48, 42), (len(p), 1)) * tone(p, .02, .14, 84)[:, None]
        c = mix(c, rgb(150, 92, 78), smoothstep(.62, .75, fbm(p, .035, 3, 85)) * .35)
        return self.coal(p, c, .65, 86), np.full(len(p), .88, np.float32), .0013 * noise(p, (.014, .014, .006), 87) + .0002 * noise(p, .002, 88), np.zeros(len(p), np.float32)

    def cap(self, p, n):
        c = np.tile(rgb(76, 70, 62), (len(p), 1)) * tone(p, .0026, .30, 91, 2)[:, None] * tone(p, .03, .08, 92)[:, None]
        return self.coal(p, c, .6, 93), np.full(len(p), .92, np.float32), .0004 * noise(p, .0026, 91), np.zeros(len(p), np.float32)

    def wood(self, p, n):
        grain = noise(p * (1, .06, 1), .0030, 94)
        c = mix(rgb(96, 72, 48), rgb(150, 118, 82), grain)
        grip = np.minimum(np.abs(p[:, 1] - .38), np.abs(p[:, 1]))
        c = mix(c, c * .55, smoothstep(.12, .02, grip) * .7)
        return self.coal(p, c, .5, 95), .62 - .12 * grain, .0004 * grain, np.zeros(len(p), np.float32)

    def blade(self, p, n):
        c = np.tile(rgb(64, 62, 62), (len(p), 1)) * tone(p, .02, .22, 96)[:, None]
        worn = smoothstep(1.02, 1.13, p[:, 1] + .03 * noise(p, .02, 97))
        c = mix(c, rgb(150, 148, 144), worn * .8)
        c = mix(c, rgb(98, 66, 46), dirt(p, .025, 98, .58, .74) * .4)
        return c, .52 - .16 * worn, .0004 * fbm(p, .008, 3, 99), np.zeros(len(p), np.float32)

    def book(self, p, n):
        """An open book: x across, y towards the top of the page, z out of it."""
        x, y, z = p.T
        page = (np.abs(x) < .118) & (np.abs(y) < .087)
        c = np.tile(rgb(96, 34, 32), (len(p), 1)) * tone(p, .01, .12, 161)[:, None]
        paper = np.tile(rgb(226, 214, 188), (len(p), 1)) * tone(p, .03, .03, 162)[:, None]
        u = np.abs(x)
        row = np.abs((y + .003) % .0060 - .003)
        words = noise(np.stack([x * 1., np.floor(y / .0060) * .02, y * 0], -1), .0035, 163) > .30
        text = (row < .0011) * (u > .016) * (u < .100) * (np.abs(y) < .068) * words * (z > 0)
        paper = mix(paper, rgb(92, 84, 76), text * .75)
        paper = mix(paper, paper * .72, smoothstep(.012, .0, u))
        c = mix(c, paper, page * (n[:, 2] > -.3) * 1.)
        return c, np.full(len(p), .78, np.float32), np.zeros(len(p), np.float32), np.zeros(len(p), np.float32)


def slopes(maps, h):
    """Relief drawn as heights, turned into slopes along the texture's two directions."""
    ids, where = maps["id"], maps["where"]
    out = []
    for axis in (1, 0):
        nxt = lambda a: np.roll(a, -1, axis)
        step = np.linalg.norm(nxt(where) - where, axis=-1)
        same = (nxt(ids) == ids) & (ids > 0) & (step > 1e-6) & (step < .008)
        s = np.where(same, (nxt(h) - h) / np.maximum(step, 1e-6), 0)
        out.append(np.clip(s, -1.2, 1.2))
    return out


def paint(maps, names, marks, who):
    painter = STYLE[who].get("painter", Painter)(marks, who)
    ids = maps["id"]
    shape = ids.shape
    colour = np.zeros(shape + (4,), np.float32)
    rough, h = np.full(shape, .8, np.float32), np.zeros(shape, np.float32)
    for k, name in enumerate(names):
        on = ids == k + 1
        if not on.any():
            continue
        c, r, height, skin = getattr(painter, name)(maps["where"][on].astype(np.float64), maps["facing"][on])
        colour[on, :3] = np.clip(c / 255, 0, 1)
        # Never clear: WebP throws away the colour under clear texels. Person.tint dyes only .25.
        colour[on, 3] = np.where(skin > .01, .25 + .75 * skin, .25 if name in DYED else .40)
        rough[on], h[on] = r, height
    # Dust and wear gather in the folds.
    ao = maps["ao"]
    colour[..., :3] *= (1 - .30 * (1 - ao) ** 1.2)[..., None]
    sx, sy = slopes(maps, h)
    n = maps["relief"].copy()
    n[..., 0] -= sx
    n[..., 1] -= sy
    n /= np.linalg.norm(n, axis=-1, keepdims=True).clip(1e-6)
    relief = np.stack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, ao, np.clip(rough, .05, 1)], -1)
    return colour, relief.astype(np.float32)
