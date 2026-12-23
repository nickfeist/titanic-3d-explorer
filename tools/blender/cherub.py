"""Sculpt the bronze putto for the centre newel as a signed distance field.

Work in figure units: standing height 1, soles at y = 0, +X the raised arm,
+Z the front. Parts are blended into one voxel field, then meshed and reduced.
A torch-bearing cherub stood here on Olympic and Titanic. The pose follows the
type, not a survey of the original casting.
"""
import math

import bpy
import numpy as np
import openvdb
from mathutils import Matrix, Vector

STEP = .0013
LO = np.array([-.43, -.045, -.25])
HI = np.array([.43, 1.16, .20])
FAR = .04


def rotation(x=0, y=0, z=0):
    return Matrix.Rotation(math.radians(y), 3, "Y") @ Matrix.Rotation(math.radians(x), 3, "X") @ Matrix.Rotation(math.radians(z), 3, "Z")


class Field:
    """A distance grid. Each part only touches the voxels around it."""

    def __init__(self):
        self.n = np.ceil((HI - LO) / STEP).astype(int)
        self.d = np.full(self.n, FAR, np.float32)
        self.frame(Matrix.Identity(4))

    def frame(self, m):
        self.m = m
        self.r = np.array(m.to_3x3())
        self.t = np.array(m.translation)

    def _window(self, centre, reach):
        a = np.clip(np.floor((centre - reach - LO) / STEP).astype(int), 0, self.n)
        b = np.clip(np.ceil((centre + reach - LO) / STEP).astype(int), 0, self.n)
        if (b <= a).any():
            return None, None
        axes = [LO[i] + STEP * np.arange(a[i], b[i], dtype=np.float32) for i in range(3)]
        return tuple(slice(a[i], b[i]) for i in range(3)), np.meshgrid(*axes, indexing="ij", sparse=True)

    def _merge(self, where, part, k, cut):
        old = self.d[where]
        if cut:
            old, part = -old, part
        if k:
            h = np.maximum(k - np.abs(old - part), 0) / k
            new = np.minimum(old, part) - h * h * k * .25
        else:
            new = np.minimum(old, part)
        self.d[where] = -new if cut else new

    def ball(self, c, r, k=.012, rot=None, cut=False):
        """Ellipsoid with radii r."""
        r = np.array([r] * 3 if np.isscalar(r) else r, float)
        centre = self.r @ np.array(c, float) + self.t
        turn = self.r @ (np.array(rot) if rot is not None else np.eye(3))
        where, g = self._window(centre, r.max() + k + 3 * STEP)
        if where is None:
            return
        p = [g[i] - centre[i] for i in range(3)]
        q = [turn[0, i] * p[0] + turn[1, i] * p[1] + turn[2, i] * p[2] for i in range(3)]
        k0 = np.sqrt(sum((q[i] / r[i]) ** 2 for i in range(3)))
        k1 = np.sqrt(sum((q[i] / r[i] ** 2) ** 2 for i in range(3)))
        self._merge(where, (k0 * (k0 - 1) / np.maximum(k1, 1e-6)).astype(np.float32), k, cut)

    def limb(self, pts, k=.012, cut=False, blade=None):
        """Chain of tapered rods through (x, y, z, radius) points, blended in as one part.

        blade=(normal, thinness) flattens the chain into a strip with round ends.
        """
        pts = np.array(pts, float)
        world = pts[:, :3] @ self.r.T + self.t
        rad = pts[:, 3]
        lo, hi = (world - rad[:, None]).min(0), (world + rad[:, None]).max(0)
        where, g = self._window((lo + hi) / 2, (hi - lo) / 2 + k + 3 * STEP)
        if where is None:
            return
        shape = tuple(w.stop - w.start for w in where)
        whole = np.full(shape, FAR, np.float32)
        off = np.array([w.start for w in where])
        n = self.r @ (np.array(blade[0], float) / np.linalg.norm(blade[0])) if blade else None
        for i in range(len(pts) - 1):
            a, b, ra, rb = world[i], world[i + 1], rad[i], rad[i + 1]
            near, g = self._window((a + b) / 2, np.abs(b - a) / 2 + max(ra, rb) + k + 3 * STEP)
            if near is None:
                continue
            ab = b - a
            p = [g[j] - a[j] for j in range(3)]
            t = np.clip(sum(p[j] * ab[j] for j in range(3)) / max(ab @ ab, 1e-9), 0, 1)
            q = [p[j] - ab[j] * t for j in range(3)]
            r = ra + (rb - ra) * t
            if blade:
                h = sum(q[j] * n[j] for j in range(3))
                flat = np.sqrt(np.maximum(sum(q[j] ** 2 for j in range(3)) - h * h, 0))
                w = r * blade[1]
                k0 = np.sqrt((flat / r) ** 2 + (h / w) ** 2)
                d = k0 * (k0 - 1) / np.maximum(np.sqrt((flat / r ** 2) ** 2 + (h / w ** 2) ** 2), 1e-6)
            else:
                d = np.sqrt(sum(c ** 2 for c in q)) - r
            own = tuple(slice(max(near[j].start, where[j].start) - off[j], min(near[j].stop, where[j].stop) - off[j]) for j in range(3))
            src = tuple(slice(own[j].start + off[j] - near[j].start, own[j].stop + off[j] - near[j].start) for j in range(3))
            whole[own] = np.minimum(whole[own], np.broadcast_to(d, [w.stop - w.start for w in near])[src])
        self._merge(where, whole, k, cut)


def smooth(points, n):
    """Catmull-Rom through points of any dimension."""
    p = [np.array(q, float) for q in points]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for j in range(n):
            t = j / n
            out.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                             + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return out + [p[-2]]


def torso(f):
    f.ball((.006, .648, -.004), (.094, .092, .073), 0)
    f.ball((-.004, .532, .016), (.092, .088, .080), .05)
    f.ball((-.012, .452, -.004), (.104, .066, .076), .04)
    for s in (-1, 1):
        f.ball((s * .047 - .012, .425, -.044), (.056, .058, .050), .018)
        f.ball((s * .044 + .006, .672, .043), (.043, .034, .024), .030)
        f.ball((s * .052 + .006, .690, -.050), (.038, .055, .024), .025)       # shoulder blades
        f.ball((s * .085, .728, -.004), (.048, .036, .042), .035)
    f.limb([(.006, .76, -.004, .043), (.010, .80, .004, .042)], .03)
    f.limb([(.006, .70, -.088, .008), (0, .60, -.084, .009), (-.008, .50, -.082, .008)], .03, cut=True)
    f.limb([(.006, .70, .082, .004), (.002, .625, .088, .004)], .022, cut=True)
    f.ball((-.004, .536, .101), (.0065, .0085, .010), .010, cut=True)
    f.limb([(-.075, .606, .066, .003), (-.004, .588, .092, .003), (.07, .606, .066, .003)], .018, cut=True)  # top of the belly


def leg(f, s, hip, knee, ankle, turn, lift=0):
    hip, knee, ankle = (np.array(p, float) for p in (hip, knee, ankle))
    mid = hip * .45 + knee * .55
    f.limb([(*hip, .068), (*mid, .058)], .03)
    f.limb([(*(mid + (0, -.004, .002)), .0565), (*(knee + (0, .012, 0)), .044)], .006)       # soft fold on the thigh
    f.ball(knee + (0, .002, .016), (.031, .030, .028), .020)
    calf = knee * .62 + ankle * .38
    f.limb([(*knee, .040), (*(calf + (s * .003, 0, -.008)), .043), (*ankle, .028)], .016)
    f.ball(ankle + (s * .022, .004, 0), (.009, .010, .010), .012)
    f.ball(ankle + (-s * .020, .008, 0), (.009, .010, .010), .012)
    # Foot, built flat and pointing to +Z, then turned.
    m = f.m
    f.frame(Matrix.Translation(ankle) @ rotation(lift, turn).to_4x4())
    f.ball((0, -.022, -.018), (.027, .030, .030), .016)
    f.limb([(0, -.012, .004, .026), (s * .002, -.032, .058, .023)], .018)
    f.ball((s * .003, -.041, .062), (.036, .014, .027), .014)
    f.ball((-s * .024, -.036, .022), (.008, .009, .026), .012, cut=True)                      # arch
    for i, (r, z) in enumerate([(.0125, .094), (.0092, .097), (.0086, .092), (.0080, .085), (.0074, .076)]):
        x = -s * (.023 - (0, .0205, .0355, .049, .0605)[i])
        f.limb([(x * .85, -.040, .066, r * .9), (x, -.0425, z, r)], .005)
        f.ball((x, -.0425 + r * .75, z + r * .55), (r * .62, r * .22, r * .5), .0025, rotation(28))
    f.frame(m)


def fingers(f, hand, s):
    """Four fingers and a thumb closed round a shaft that runs along local Y."""
    m = f.m
    f.frame(hand)
    f.ball((-s * .004, 0, -.020), (.023, .029, .014), .012)
    for i in range(4):
        y = .021 - i * .0142
        r = (.0083, .0088, .0085, .0076)[i]
        ring = [(s * .017, y, -.020), (s * .0245, y - .001, -.004), (s * .019, y - .002, .013), (s * .003, y - .002, .0205), (-s * .010, y - .001, .016)]
        f.limb([(*p, r * (1 - .05 * j)) for j, p in enumerate(ring)], .004)
    f.limb([(-s * .019, -.012, -.014, .0105), (-s * .0235, .008, .002, .0095), (-s * .013, .022, .015, .0085), (-s * .002, .027, .0205, .0078)], .008)
    f.frame(m)


def arms(f):
    # Raised arm with the torch.
    f.limb([(.092, .728, 0, .042), (.140, .765, .003, .037)], .03)
    f.limb(smooth([(.138, .764, .003, .036), (.166, .788, .008, .035), (.186, .815, .014, .031)], 4), .010)
    f.limb(smooth([(.186, .813, .014, .031), (.194, .850, .022, .0315), (.193, .890, .032, .028), (.189, .922, .040, .0215)], 4), .014)
    f.limb([(.189, .924, .040, .0215), (.184, .950, .047, .0205)], .003)                    # wrist crease
    torch = Matrix.Translation((.180, .982, .070)) @ rotation(4, -14, -5).to_4x4()
    fingers(f, torch, 1)
    # Lowered arm, gathering the drapery at the hip.
    f.limb([(-.084, .724, 0, .042), (-.134, .668, -.012, .037)], .03)
    f.limb(smooth([(-.133, .669, -.012, .036), (-.158, .634, -.019, .035), (-.174, .600, -.018, .031)], 4), .010)
    f.limb(smooth([(-.174, .602, -.018, .031), (-.174, .566, .006, .0315), (-.160, .536, .034, .027), (-.146, .513, .054, .0215)], 4), .014)
    f.limb([(-.146, .513, .054, .0215), (-.137, .500, .066, .0205)], .003)
    hand = Matrix.Translation((-.118, .481, .088)) @ rotation(20, 38, 62).to_4x4()
    fingers(f, hand, -1)
    # The torch: turned grip, ribbed cup and rim.
    f.frame(torch)
    f.limb([(0, -.190, 0, .002), (0, -.176, 0, .0105), (0, -.160, 0, .0050), (0, -.150, 0, .0110), (0, -.142, 0, .0070), (0, .048, 0, .0115)], 0)
    f.limb([(0, .052, 0, .0165), (0, .054, 0, .0165)], .003)
    f.limb([(0, .066, 0, .0110), (0, .100, 0, .0270), (0, .112, 0, .0290)], .004)
    f.ball((0, .151, 0), (.040, .026, .040), .002, cut=True)
    for i in range(14):
        a = i * math.tau / 14
        c, q = math.cos(a), math.sin(a)
        f.limb([(.013 * c, .064, .013 * q, .0028), (.0265 * c, .092, .0265 * q, .0038), (.0310 * c, .118, .0310 * q, .0030)], .002)
    ring = [(.0315 * math.cos(a), .124, .0315 * math.sin(a), .0042) for a in [i * math.tau / 28 for i in range(29)]]
    f.limb(ring, .002)
    f.frame(Matrix.Identity(4))
    return torch


def drapery(f):
    """A sash wound low round the hips, gathered in the lowered hand."""
    def around(y, grow, r, wave=0.0, phase=0.0, n=64):
        out = []
        for j in range(n + 1):
            a = math.tau * j / n
            c, s = math.cos(a), math.sin(a)
            # Rises to the hand and sags towards the raised-arm side.
            out.append((-.010 + .1085 * grow * c, y - .030 * c - .010 * max(s, 0) + wave * math.sin(2 * a + phase),
                        .001 + .0905 * grow * s, r * (1 + .28 * math.sin(2 * a + phase * 1.7))))
        return out

    for y, grow in ((.470, .985), (.452, 1.0), (.434, 1.02), (.416, 1.035), (.400, 1.045)):
        f.limb(around(y, grow, .0115), .012)
    for i in range(8):
        t = i / 7
        f.limb(around(.486 - .096 * t, 1.045 + .05 * math.sin(math.pi * t) + .015 * t, .0068, .0055, i * 1.35), .007)
    f.limb(around(.490, 1.055, .0052, .0035, .6), .004)
    f.limb(around(.386, 1.07, .0050, .0055, 7 * 1.35), .004)
    # The end falls from the hand in pleats. Alternate folds stand forward.
    n = 11
    for i in range(n):
        u = i / (n - 1) - .5
        fold = 1 if i % 2 else -1
        hem = .232 + .055 * (u + .5) + .006 * fold
        path = smooth([(-.120 + u * .022, .492, .086, .0060), (-.126 + u * .046, .440, .094 + .0025 * fold, .0066), (-.130 + u * .070, .360, .086 + .0055 * fold, .0076),
                       (-.130 + u * .088, .290 + .02 * u, .076 + .0075 * fold, .0084), (-.131 + u * .096, hem, .073 + .0085 * fold, .0080)], 6)
        f.limb(path, .0065)
    for y0, y1, w in ((.47, .36, .020), (.37, .292, .034)):
        f.limb([(-.127, y0, .088, w * .7), (-.131, y1, .076, w)], .006, blade=((0, .1, 1), .22))
    # A short second end tucked over the band.
    for i in range(5):
        u = i / 4 - .5
        fold = 1 if i % 2 else -1
        f.limb(smooth([(-.100 + u * .02, .488, .094, .006), (-.088 + u * .035, .440, .108 + .003 * fold, .0066), (-.082 + u * .050, .385 + .02 * u, .110 + .005 * fold, .0068)], 6), .006)


def head(f, m):
    f.frame(m)
    f.ball((0, .020, -.014), (.087, .087, .094), .012)
    f.ball((0, -.034, .020), (.070, .062, .066), .034)
    f.ball((0, .028, .048), (.062, .046, .036), .024)                                       # high round forehead
    for s in (-1, 1):
        f.ball((s * .040, -.043, .050), (.0320, .0290, .0270), .018)                         # full cheeks
    f.ball((0, -.0835, .0650), (.0165, .0125, .0150), .014)
    f.ball((0, -.078, .034), (.040, .018, .034), .022)
    eye = -.0125
    for s in (-1, 1):
        f.ball((s * .0315, eye + .002, .0960), (.0200, .0135, .0120), .016, cut=True)
        f.ball((s * .0315, eye, .0700), .0172, .002)
        for top, r in ((1, .0026), (-1, .0019)):
            arc = []
            for j in range(15):
                a = math.pi * j / 14
                x, y = .0172 * math.cos(a), top * (.0108 if top > 0 else .0088) * math.sin(a)
                deep = math.sqrt(max(.0178 ** 2 - x * x * .80 - y * y, 1e-6))
                arc.append((s * .0315 + x, eye + y - .0014 * s * x / .0172, .0700 + deep - .0006, r * (.6 + .4 * math.sin(a))))
            f.limb(arc, .0022)
        # Upper lid fold.
        f.limb([(s * .0315 + .0150 * q, eye + .0152 - .0042 * q * q, .0850 - .0050 * q * q, .0009) for q in np.linspace(-1, 1, 9)], .0035, cut=True)
        # Drilled iris with a raised catchlight, looking up to the flame.
        look = (s * .0315 + .0016, eye + .0012, .0868)
        f.ball(look, (.0066, .0070, .0022), .0010, cut=True)
        f.ball((look[0], look[1], look[2] - .0012), (.0034, .0036, .0036), .0008, cut=True)
        f.ball((look[0] - .0022, look[1] + .0030, .0855), (.0017, .0017, .0022), .0008)
        # Soft raised brows.
        f.limb(smooth([(s * .0135, .0125, .0900, .0016), (s * .0250, .0195, .0885, .0032), (s * .0385, .0190, .0815, .0030), (s * .0520, .0110, .0690, .0014)], 5), .011)
    # Button nose with a low bridge.
    f.limb(smooth([(0, -.002, .0835, .0060), (0, -.016, .0885, .0062), (0, -.0290, .0965, .0082)], 5), .014)
    f.ball((0, -.0300, .0985), (.0088, .0076, .0078), .004)
    for s in (-1, 1):
        f.ball((s * .0092, -.0325, .0920), (.0058, .0050, .0066), .004)
        f.ball((s * .0046, -.0375, .0965), (.0025, .0020, .0030), .002, cut=True)
    f.ball((0, -.0425, .0965), (.0024, .0052, .0026), .005, cut=True)
    # Small parted mouth, smiling at the corners.
    f.ball((0, -.0550, .0790), (.0190, .0130, .0140), .010)
    f.limb(smooth([(-.0170, -.0498, .0835, .0014), (-.0095, -.0508, .0900, .0033), (-.0040, -.0490, .0925, .0038), (0, -.0502, .0930, .0034),
                   (.0040, -.0490, .0925, .0038), (.0095, -.0508, .0900, .0033), (.0170, -.0498, .0835, .0014)], 4), .0030)
    f.limb(smooth([(-.0125, -.0560, .0862, .0020), (-.0055, -.0597, .0905, .0044), (.0055, -.0597, .0905, .0044), (.0125, -.0560, .0862, .0020)], 5), .0030)
    f.limb(smooth([(-.0190, -.0505, .0855, .0010), (-.0095, -.0542, .0935, .0014), (0, -.0545, .0965, .0018), (.0095, -.0542, .0935, .0014), (.0190, -.0505, .0855, .0010)], 5), .0012, cut=True)
    f.ball((0, -.0690, .0880), (.0110, .0030, .0050), .008, cut=True)
    for s in (-1, 1):
        f.ball((s * .0215, -.0500, .0880), (.0030, .0036, .0050), .006, cut=True)            # dimple
    # Ears.
    for s in (-1, 1):
        em = f.m
        f.frame(m @ (Matrix.Translation((s * .0865, -.018, -.002)) @ rotation(-8, s * 24, 0).to_4x4()))
        f.ball((0, 0, 0), (.0065, .0215, .0140), .004)
        f.ball((s * .0060, .001, .001), (.0050, .0150, .0085), .003, cut=True)
        rim = [(s * .0040, .0195 * math.sin(a), -.0125 * math.cos(a), .0032) for a in [math.radians(q) for q in range(-60, 171, 21)]]
        f.limb(rim, .002)
        f.ball((s * .0015, -.0185, .0035), (.0052, .0062, .0060), .003)
        f.ball((s * .0035, -.002, .0085), (.0030, .0045, .0030), .002)
        f.frame(em)

    # Hair: a soft cap, then spiral curls crowded over it.
    f.ball((0, .029, -.021), (.0900, .0880, .0945), .004)
    f.ball((0, -.018, -.055), (.074, .064, .058), .010)
    rng = np.random.default_rng(1912)
    golden = math.pi * (3 - math.sqrt(5))
    count = 190
    for i in range(count):
        y = 1 - 2 * (i + .5) / count
        r = math.sqrt(1 - y * y)
        n = np.array([r * math.cos(golden * i), y, r * math.sin(golden * i)])
        line = .50 - .42 * max(abs(n[0]) - .35, 0)                                           # hairline, lower at the temples
        front = n[2] > .12 and n[1] < line
        ear = abs(n[0]) > .70 and -.75 < n[1] < -.02 and n[2] > -.30
        if front or ear or n[1] < -.70:
            continue
        centre = np.array([0, .026, -.019]) + n * np.array([.0915, .0900, .0960])
        side = np.cross(n, [0, 1, .3])
        side /= np.linalg.norm(side)
        up = np.cross(side, n)
        a0, turn = rng.uniform(0, math.tau), rng.choice((-1, 1))
        size, high = rng.uniform(.0150, .0195), rng.uniform(.008, .014)
        pts = []
        for j in range(25):
            t = j / 24
            a = a0 + turn * t * math.tau * 1.5
            q = size * (1 - .86 * t)
            pts.append((*(centre + side * q * math.cos(a) + up * q * math.sin(a) + n * (-.001 + high * t)), .0056 - .0016 * t))
        f.limb(pts, .0024)
    # Forelocks over the brow.
    for x, y, k, s in ((-.040, .064, .85, -1), (-.013, .068, 1.05, -1), (.018, .070, 1.15, 1), (.046, .062, .85, 1)):
        pts = []
        for j in range(25):
            t = j / 24
            a = math.pi * (.9 if s > 0 else .1) - s * t * math.tau * 1.35
            q = .0180 * k * (1 - .84 * t)
            px, py = x + q * math.cos(a), y + q * math.sin(a)
            pz = -.018 + .0985 * math.sqrt(max(1 - (px / .0945) ** 2 - ((py - .024) / .098) ** 2, .05))
            pts.append((px, py, pz + .007 * t, .0062 - .0018 * t))
        f.limb(pts, .0024)
    f.frame(Matrix.Identity(4))


def wing(f, s):
    """Small spread wing: a rounded leading edge and three tiers of feathers."""
    root = np.array([s * .038, .690, -.074])
    lead = smooth([root, root + (s * .040, .062, -.030), root + (s * .100, .100, -.050), root + (s * .160, .088, -.060), root + (s * .190, .060, -.062)], 8)
    f.limb([(*p, .0185 - .0095 * i / (len(lead) - 1)) for i, p in enumerate(lead)], .012)
    back = np.array([s * .30, .05, -.95])
    back /= np.linalg.norm(back)
    tiers = [(14, .225, .0190, .0), (12, .140, .0165, .0058), (10, .078, .0140, .0112)]
    for tier, (count, length, width, off) in enumerate(tiers):
        for i in range(count):
            t = (i + .5) / count
            p = np.array(lead[int(t * (len(lead) - 1) + .5)])
            ang = math.radians(-97 + 62 * t ** 1.25)            # from hanging to swept outwards
            d = np.array([s * math.cos(ang), math.sin(ang), 0])
            bow = np.array([s * .10, -.10, 0]) * length * .35   # tips curve down
            ln = length * (.70 + .42 * math.sin(math.pi * min(t * .62 + .12, 1)))
            for face in ((1,) if tier == 0 else (1, -1)):
                lift = -face * back * off * .9 + back * .0022 * (1 if i % 2 else -1)
                path = []
                for j in range(9):
                    q = j / 8
                    c = p + d * ln * q + bow * q * q + lift * (1 - .25 * q)
                    c = c - back * ((c - p - lift) @ back)
                    path.append((*c, width * (.55 + .45 * math.sin(math.pi * min(q * .8 + .12, 1))) * (.84 + .16 * t)))
                f.limb(path, .0012, blade=(back, .19))
                f.limb([(*(np.array(c[:3]) - face * back * width * .17), .0019 - .0011 * j / 8) for j, c in enumerate(path)], .0014)


def ground(f):
    """Rocky mound underfoot."""
    rng = np.random.default_rng(7)
    f.ball((0, -.024, .010), (.160, .032, .150), .004)
    for i in range(34):
        a, r = rng.uniform(0, math.tau), .145 * math.sqrt(rng.uniform(.02, .85))
        size = rng.uniform(.018, .038)
        f.ball((r * math.cos(a), -.004 - .12 * r * r / .145, .010 + r * math.sin(a) * .92), (size * 1.2, rng.uniform(.011, .017), size), .0035,
               rotation(rng.uniform(-16, 16), rng.uniform(0, 180), rng.uniform(-16, 16)))


def sculpt(triangles=110000):
    """Return (mesh object in figure units, torch matrix)."""
    f = Field()
    torso(f)
    leg(f, -1, (-.060, .405, -.002), (-.064, .238, .012), (-.050, .058, -.012), -20)
    leg(f, 1, (.052, .405, .002), (.086, .250, .046), (.092, .070, -.004), 30, 8)
    torch = arms(f)
    wing(f, -1)
    wing(f, 1)
    drapery(f)
    head(f, Matrix.Translation((.014, .885, .014)) @ rotation(-6, 16, -6).to_4x4())
    ground(f)
    # One light pass removes voxel stepping without softening the features.
    d = f.d
    for axis in range(3):
        d = .25 * np.roll(d, 1, axis) + .5 * d + .25 * np.roll(d, -1, axis)
    grid = openvdb.FloatGrid(FAR)
    grid.copyFromArray(d)
    verts, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
    verts = verts * STEP + LO
    mesh = bpy.data.meshes.new("Cherub")
    mesh.from_pydata(verts.tolist(), [], np.concatenate([quads[:, ::-1]]).tolist() + tris.tolist())
    obj = bpy.data.objects.new("Cherub", mesh)
    bpy.context.collection.objects.link(obj)
    mod = obj.modifiers.new("Reduce", "DECIMATE")
    mod.ratio = min(1, triangles / (2 * len(quads) + len(tris)))
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    print(f"[cherub] {len(quads)} voxel faces reduced to {len(obj.data.polygons)}", flush=True)
    return obj, torch
