"""Method B: a body from our own scripts, with no outside data. Kept for the comparison.

The body and face are blended from simple solids as a distance field, meshed, and given
weights from the distance to each bone. It returns the same thing as mpfb_body.load(),
so both methods wear the same clothes and make the same movements.
"""

import numpy as np
import openvdb

from mpfb_body import Body
from part import Part, join, smoothstep


class Field:
    def __init__(self, low, high, step):
        self.low, self.step = np.array(low, float), step
        n = np.ceil((np.array(high) - low) / step).astype(int)
        axes = [self.low[i] + step * np.arange(n[i], dtype=np.float32) for i in range(3)]
        self.p = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
        self.d = np.full(n, .2, np.float32)

    def merge(self, d, k, cut=False):
        old, new = (-self.d, d) if cut else (self.d, d)
        h = np.maximum(k - np.abs(old - new), 0) / max(k, 1e-6)
        out = np.minimum(old, new) - h * h * k * .25
        self.d = -out if cut else out

    def ball(self, c, r, k=.012, cut=False):
        q = self.p - np.array(c, np.float32)
        r = np.array([r] * 3 if np.isscalar(r) else r, np.float32)
        a = np.sqrt(((q / r) ** 2).sum(-1))
        b = np.sqrt(((q / r ** 2) ** 2).sum(-1))
        self.merge(a * (a - 1) / np.maximum(b, 1e-6), k, cut)

    def limb(self, pts, k=.012, cut=False, flat=(1, 1, 1)):
        """Rods through (x, y, z, radius) points. flat squeezes them along the axes."""
        s = np.array(flat, np.float32)
        best = np.full(self.d.shape, .5, np.float32)
        for a, b in zip(pts[:-1], pts[1:]):
            pa, pb = np.array(a[:3], np.float32), np.array(b[:3], np.float32)
            ab = pb - pa
            q = self.p - pa
            t = np.clip((q @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
            best = np.minimum(best, np.sqrt((((q - t[..., None] * ab) / s) ** 2).sum(-1)) - (a[3] + (b[3] - a[3]) * t))
        self.merge(best, k, cut)

    def part(self, name):
        d = self.d
        for axis in range(3):
            d = .25 * np.roll(d, 1, axis) + .5 * d + .25 * np.roll(d, -1, axis)
        grid = openvdb.FloatGrid(.2)
        grid.copyFromArray(d)
        v, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
        return Part(name, v * self.step + self.low, [tuple(q) for q in quads] + [tuple(t) for t in tris])


def joints(lady):
    s = 1.0 if lady else 1.055
    w = 1.0 if lady else 1.13
    j = {"Root": ((0, 0, 0), (0, 0, .1)), "pelvis": ((0, 0, .90), (0, -.01, .97)), "spine_01": ((0, -.01, .97), (0, -.01, 1.07)),
         "spine_02": ((0, -.01, 1.07), (0, -.015, 1.19)), "spine_03": ((0, -.015, 1.19), (0, -.012, 1.36)),
         "neck_01": ((0, -.008, 1.385), (0, .018, 1.475)), "head": ((0, .018, 1.475), (0, .018, 1.66))}
    for n, x in (("l", -1), ("r", 1)):
        chain = {"clavicle": ((.02, 0, 1.35), (.160 * w, -.005, 1.325)), "upperarm": ((.160 * w, -.005, 1.325), (.330 * w, -.005, 1.135)),
                 "lowerarm": ((.330 * w, -.005, 1.135), (.460 * w, .085, .985)), "hand": ((.460 * w, .085, .985), (.525 * w, .135, .890)),
                 "thigh": ((.090, 0, .885), (.115, .020, .475)), "calf": ((.115, .020, .475), (.135, -.012, .075)),
                 "foot": ((.135, -.012, .075), (.152, .110, .014)), "ball": ((.152, .110, .014), (.158, .170, .014))}
        for b, ends in chain.items():
            j[f"{b}_{n}"] = tuple((x * e[0], e[1], e[2]) for e in ends)
    j = {b: tuple(np.array(e) * s for e in ends) for b, ends in j.items()}
    up = {"pelvis": "Root", "spine_01": "pelvis", "spine_02": "spine_01", "spine_03": "spine_02", "neck_01": "spine_03", "head": "neck_01", "Root": None}
    for n in "lr":
        up.update({f"clavicle_{n}": "spine_03", f"upperarm_{n}": f"clavicle_{n}", f"lowerarm_{n}": f"upperarm_{n}", f"hand_{n}": f"lowerarm_{n}",
                   f"thigh_{n}": "pelvis", f"calf_{n}": f"thigh_{n}", f"foot_{n}": f"calf_{n}", f"ball_{n}": f"foot_{n}"})
    return j, up


def frame_body(j, lady, stocking):
    """The body without a head. stocking: smoother and without hands, to cut clothes from."""
    s = 1.0 if lady else 1.055
    f = Field((-.62, -.20, -.02), (.62, .30, 1.62), .0085)
    g = 1.0 if lady else 1.10
    f.ball((0, .008, 1.235 * s), (.128 * g, .092 * g, .150), .02)
    f.ball((0, .000, 1.045 * s), (.112 * g, .083 * g, .110), .07)
    f.ball((0, -.008, .925 * s), (.150 if lady else .146, .100, .105), .07)
    for x in (-1, 1):
        n = "l" if x < 0 else "r"
        f.ball((x * .060, .072 if lady else .058, 1.215 * s), (.058, .048, .058) if lady else (.075, .042, .055), .05)
        f.ball((x * .062, -.050, .885 * s), (.075, .068, .085), .05)
        up, lo, hand = (np.array(j[f"{b}_{n}"][0]) for b in ("upperarm", "lowerarm", "hand"))
        a = 1.0 if lady else 1.28
        f.limb([(x * .06, -.006, 1.345 * s, .044 * g), (*up, .050 * a), (*(up * .5 + lo * .5), .042 * a), (*lo, .034 * a)], .035)
        f.limb([(*lo, .035 * a), (*(lo * .72 + hand * .28), .038 * a), (*hand, .0245 * a)], .02)
        hip, knee, foot, ball = (np.array(j[f"{b}_{n}"][0]) for b in ("thigh", "calf", "foot", "ball"))
        f.limb([(*hip, .080), (*(hip * .6 + knee * .4), .070), (*knee, .049)], .04)
        f.limb([(*knee, .049), (*(knee * .70 + foot * .30 + (0, -.016, 0)), .052), (*(foot + (0, 0, .03)), .033)], .03)
        f.limb([(*(foot + (0, -.030, -.040)), .032), (*foot, .034), (*(ball + (0, 0, .020)), .030), (*(ball + (x * .004, .055, .010)), .022)], .02, flat=(1.12, 1, 1))
        if not stocking:
            along = np.array(j[f"hand_{n}"][1]) - hand
            along /= np.linalg.norm(along)
            palm = np.array([-x * .75, -.10, -.55])
            palm -= along * (palm @ along)
            palm /= np.linalg.norm(palm)
            across = np.cross(along, palm) * -x
            f.limb([(*(hand + along * .02), .021 * a), (*(hand + along * .068), .025 * a)], .02)
            for i in range(4):
                base = hand + along * .085 + across * (.027 - .0175 * i)
                tip = [base, base + along * .034 + palm * .010, base + along * .055 + palm * .028, base + along * .058 + palm * .048]
                f.limb([(*p, (.0098, .0092, .0082, .0074)[m] * (a ** .5)) for m, p in enumerate(tip)], .007)
            t = hand + along * .030 + across * .024
            f.limb([(*t, .013), (*(t + across * .022 + along * .024 + palm * .012), .0105), (*(t + across * .020 + along * .052 + palm * .020), .0085)], .012)
    f.limb([(0, -.012, 1.33 * s, .058 * g), (0, .006, 1.43 * s, .049 * g), (0, .012, 1.475 * s, .047 * g)], .05)
    f.d = np.maximum(f.d, -(f.p[..., 2] - .001))
    return f.part("tights" if stocking else "skin")


def face(j, lady):
    """Skull, jaw, lids, nose, lips and ears. Sizes are metres about the middle of the eyes."""
    top = j["head"][1][2]
    eye = top - .112
    c = np.array([0, .018, eye])
    f = Field((-.10, -.12, eye - .16), (.10, .16, top + .03), .0019)
    at = lambda x, y, z: tuple(c + (x, y, z))
    f.ball(at(0, -.012, .035), (.074, .095, .083), .01)
    f.ball(at(0, .022, -.038), (.058, .062, .068), .05)
    f.ball(at(0, .050, -.086), (.024, .026, .018) if lady else (.031, .027, .021), .035)
    f.ball(at(0, .058, .034), (.055, .030, .036), .03)
    for x in (-1, 1):
        f.ball(at(x * .038, .050, -.030), (.024, .024, .020), .03)
        f.limb([(*at(x * .048, .010, -.078), .014 if lady else .018), (*at(x * .022, .050, -.092), .013 if lady else .016)], .035)
        f.limb([(*at(x * .012, .080, .019), .006), (*at(x * .040, .068, .017), .006)], .016)
        f.ball(at(x * .031, .092, .000), (.019, .014, .013), .014, cut=True)
        f.ball(at(x * .031, .066, 0), .0156, .003)
        # An opening between the lids shows the eye behind.
        f.ball(at(x * .031, .084, -.0004), (.0125, .012, .0046 if lady else .0040), .0015, cut=True)
        f.limb([(*at(x * .019, .081, .0065), .0020), (*at(x * .031, .0845, .0085), .0022), (*at(x * .044, .075, .0055), .0020)], .004)
        f.ball(at(x * .0085, .094, -.034), (.0070, .0085, .0062), .007)
        f.ball(at(x * .0050, .097, -.0405), (.0032, .0052, .0035), .002, cut=True)
        f.ball(at(x * .074, -.004, -.012), (.006, .016, .029), .006)
        f.ball(at(x * .081, .002, -.008), (.005, .009, .017), .004, cut=True)
    f.limb([(*at(0, .078, .012), .0062), (*at(0, .092, -.012), .0068), (*at(0, .104, -.030), .0082)], .012)
    f.ball(at(0, .070, -.058), (.026, .018, .016), .020)
    z = -.0575
    f.limb([(*at(-.023, .074, z), .0025), (*at(-.009, .0870, z + .0042), .0048), (*at(0, .0885, z + .0034), .0046), (*at(.009, .0870, z + .0042), .0048), (*at(.023, .074, z), .0025)], .004)
    f.limb([(*at(-.021, .074, z - .001), .0028), (*at(0, .0860, z - .0062), .0060), (*at(.021, .074, z - .001), .0028)], .004)
    f.limb([(*at(-.022, .083, z - .0002), .0008), (*at(0, .0965, z - .0006), .0008), (*at(.022, .083, z - .0002), .0008)], .002, cut=True)
    f.limb([(0, -.004, eye - .20, .047 if lady else .055), (0, .008, eye - .075, .045 if lady else .052)], .03)
    return f.part("skin"), eye, c


def load(lady):
    j, parents = joints(lady)
    head, eye, c = face(j, lady)
    body = frame_body(j, lady, False)
    cut = eye - .135
    head = head.subset("skin", head.co[:, 2] > cut - .012)
    body = body.subset("skin", body.co[:, 2] < cut)
    tights = frame_body(j, lady, True)
    wrists = np.array([j["hand_" + s][0] for s in "lr"])
    away = np.min([np.linalg.norm(tights.co - w, axis=1) for w in wrists], 0)
    tights = tights.subset("tights", (tights.co[:, 2] < cut - .01) & (away > .03)).decimate(9000)
    from garments import ellipsoid
    eyes = [ellipsoid("eyes", c + (x * .031, .066, 0), np.array([.0143] * 3), None, 24, 14) for x in (-1, 1)]
    pieces = [head, body, tights] + eyes
    for p in pieces:
        p.uv = None
    whole = join("body", pieces)
    n = np.cumsum([0] + [len(p.co) for p in pieces])
    def span(*k):
        m = np.zeros(len(whole.co), bool)
        for i in k:
            m[n[i]:n[i + 1]] = True
        return m
    q = whole.co - c
    b = Body()
    b.whole, b.joints, b.parents = whole, j, parents
    skin = span(0, 1)
    b.masks = {"body": skin, "helper-tights": span(2), "helper-l-eye": span(3), "helper-r-eye": span(4),
               "ears": span(0) & (np.abs(q[:, 0]) > .071) & (np.abs(q[:, 2] + .012) < .032) & (np.abs(q[:, 1] + .004) < .022),
               "lips": span(0) & (((q[:, 0] / .0245) ** 2 + ((q[:, 2] + .0585) / .0100) ** 2) < 1) & (q[:, 1] > .068)}
    hand = np.min([np.linalg.norm(whole.co - np.array(j["hand_" + s][1]), axis=1) for s in "lr"], 0)
    b.masks["fingernails"] = skin & (hand < .012)
    # Weights fall off with the distance to each bone.
    names = [k for k in j if k != "Root"]
    d = np.stack([segment(whole.co, *j[k]) for k in names], 1)
    for k, name in enumerate(names):
        if name[-2:] in ("_l", "_r"):
            side = -1 if name.endswith("l") else 1
            d[:, k] += .5 * smoothstep(.0, .03, -side * whole.co[:, 0])
    w = 1 / (d + .008) ** 5
    w /= w.sum(1, keepdims=True)
    whole.weights = {name: w[:, k] for k, name in enumerate(names)}
    above = smoothstep(eye - .125, eye - .085, whole.co[:, 2])
    for name in names:
        whole.weights[name] = np.where(whole.co[:, 2] > cut, whole.weights[name] * (1 - above) + (above if name == "head" else 0), whole.weights[name])
    return b


def segment(p, a, b):
    ab = np.asarray(b) - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1)


