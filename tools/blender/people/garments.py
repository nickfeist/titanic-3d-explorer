"""Hair, hats, clothes and boots shared by both methods. Each function returns a fine Part."""
import math

import numpy as np
from mathutils import Matrix, Vector
from mathutils.geometry import convex_hull_2d

from part import Part, bump, join, loft, noise, rigid, smoothstep

TAU = 2 * math.pi


def hull_radius(points, angles):
    """Distance from the origin to the convex outline of 2D points, along each angle."""
    ring = points[convex_hull_2d([Vector(p) for p in points])]
    out = np.zeros(len(angles))
    e = np.roll(ring, -1, 0) - ring
    for k, a in enumerate(angles):
        d = np.array([math.cos(a), math.sin(a)])
        den = d[0] * e[:, 1] - d[1] * e[:, 0]
        den[np.abs(den) < 1e-9] = 1e-9
        t = (ring[:, 0] * e[:, 1] - ring[:, 1] * e[:, 0]) / den
        s = (ring[:, 0] * d[1] - ring[:, 1] * d[0]) / den
        good = t[(t > 0) & (s >= -1e-6) & (s <= 1 + 1e-6)]
        out[k] = good.max() if len(good) else 0
    return out


def body_ring(cloud, z, angles, slab=.02):
    near = cloud[np.abs(cloud[:, 2] - z) < slab]
    c = np.array([0, (near[:, 1].min() + near[:, 1].max()) / 2])
    return hull_radius(near[:, :2] - c, angles), c


# --- Hair ---
class Scalp:
    """Hair as a shell around the skull. Strands run from the hairline to a pole at the back."""

    def __init__(self, head, centre, pole, line):
        """head: skin Part. pole: direction of the crown. line: hairline points on the skin."""
        self.tree, self.c = head.tree(), np.array(centre)
        p = np.array(pole, float)
        self.p = p / np.linalg.norm(p)
        side = np.array([1., 0, 0])
        self.u = side - self.p * side.dot(self.p)
        self.u /= np.linalg.norm(self.u)
        self.v = np.cross(self.p, self.u)
        d = np.array(line) - self.c
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        a = np.arccos(np.clip(d @ self.p, -1, 1))
        b = np.arctan2(d @ self.v, d @ self.u) % TAU
        o = np.argsort(b)
        self.b, self.a = np.r_[b[o] - TAU, b[o], b[o] + TAU], np.tile(a[o], 3)

    def limit(self, b):
        a = np.interp(b % TAU, self.b, self.a)
        for _ in range(3):
            a = .25 * np.roll(a, 1) + .5 * a + .25 * np.roll(a, -1)
        return a

    def direction(self, a, b):
        a, b = np.asarray(a)[..., None], np.asarray(b)[..., None]
        return np.cos(a) * self.p + np.sin(a) * (np.cos(b) * self.u + np.sin(b) * self.v)

    def skin(self, d):
        """Distance to the outermost skin along a direction."""
        hit = self.tree.ray_cast(Vector(self.c + d * .4), Vector(-d))
        return .4 - hit[3] if hit[0] is not None else .09

    def shell(self, thickness, around=120, along=34, ragged=0.0):
        """thickness(s, b, d) in metres, s from 0 at the pole to 1 at the hairline."""
        b = np.arange(around) / around * TAU
        edge = self.limit(b)
        if ragged:
            edge = edge + ragged * (noise(np.stack([b * 9, b * 0, b * 0], -1), 1.0, 5) - .5)
        dirs, steps = [], []
        for k in range(along + 1):
            s = max(.02, 1 - (1 - k / along) ** 1.35)
            dirs.append(self.direction(edge * s, b))
            steps.append(np.full(around, s))
        # Even out the skull first, so that ears do not print through the hair.
        raw = np.array([[self.skin(x) for x in d] for d in dirs])
        soft = raw.copy()
        for _ in range(6):
            soft = .5 * soft + .125 * (np.roll(soft, 1, 1) + np.roll(soft, -1, 1)
                                       + np.vstack([soft[:1], soft[:-1]]) + np.vstack([soft[1:], soft[-1:]]))
        near_edge = smoothstep(.8, 1, np.array(steps))
        table = soft * (1 - near_edge) + np.minimum(raw, soft) * near_edge
        pts = [self.c + d * (table[k] + thickness(steps[k], b, d))[:, None] for k, d in enumerate(dirs)]
        return rigid(loft("hair", pts[::-1], close_end=True), "head")


def ellipsoid(name, centre, radii, turn=None, around=28, along=16, shape=None):
    turn = np.eye(3) if turn is None else np.array(turn)
    b = np.arange(around) / around * TAU
    rings = []
    for k in range(1, along):
        th = math.pi * k / along
        d = np.stack([np.sin(th) * np.cos(b), np.sin(th) * np.sin(b), np.full(around, -np.cos(th))], -1)
        scale = np.reshape(shape(d), (-1, 1)) if shape else 1.0
        rings.append(d * scale * radii @ turn.T + centre)
    return loft(name, rings, True, True)


# --- Cloth from the body ---
def wrap(name, source, keep, ease, tree, relax=8, gap=.004):
    """A close garment: chosen faces moved outwards by `ease`, with the anatomy evened out."""
    used = sorted({v for f in source.faces if all(keep[v] for v in f) for v in f})
    p = source.subset(name, keep)
    p.uv = None
    p.co += p.normals() * np.reshape(ease[used] if np.ndim(ease) else ease, (-1, 1))
    p.relax(relax, .5)
    return p.keep_outside(tree, gap)


def band(name, cloud, heights, ease, around=96, slab=.012, folds=None):
    """A belt or sash that follows the body's outline. heights and ease: one value for each ring."""
    b = np.arange(around) / around * TAU
    rings = []
    for z, e in zip(heights, ease):
        r, c = body_ring(cloud, z, b, slab)
        r = r + e + (folds(b, z) if folds is not None else 0)
        rings.append(np.stack([c[0] + r * np.cos(b), c[1] + r * np.sin(b), np.full(around, z)], -1))
    return loft(name, rings)


# --- Skirt with its own bones ---
class Skirt:
    """A tube round both legs. Its bones keep it clear of them in every pose (see clips.py)."""
    COUNT = 12

    def __init__(self, cloud, joints, hem, flare):
        """flare(z) is the distance of the cloth from a leg's centre line below the hips."""
        self.hem, self.flare, self.cloud = hem, flare, cloud
        self.hip = .5 * (joints["thigh_l"][0] + joints["thigh_r"][0])[2] + .02
        self.legs = [[joints["thigh_" + s][0], joints["calf_" + s][0], joints["foot_" + s][0]] for s in "lr"]
        self.knee = self.legs[0][1][2]

    def leg_centres(self, z):
        out = []
        for hip, knee, foot in self.legs:
            a, b = (hip, knee) if z > knee[2] else (knee, foot)
            out.append((a + (b - a) * np.clip((z - a[2]) / (b[2] - a[2]), 0, 1.2))[:2])
        return np.array(out)

    @staticmethod
    def around_legs(centres, b, sharp=26.0):
        """The centre each point of the ring belongs to: the leg that lies furthest that way."""
        d = np.stack([np.cos(b), np.sin(b)], -1)
        w = np.exp(np.clip(sharp * (d @ centres.T), -40, 40))
        return (w / w.sum(1, keepdims=True)) @ centres, d

    def ring(self, z, b, ease=0.0):
        """Below the hips the tube stands off the legs. Above them it follows the body."""
        mid, d = self.around_legs(self.leg_centres(min(z, self.hip)), b)
        low = mid + d * (self.flare(z) + ease)
        low[:, 1] -= .012
        if z <= self.hip - .12:
            return low
        r, c = body_ring(self.cloud, z, b)
        high = c + d * (r + .009 + ease)[:, None]
        t = smoothstep(self.hip - .12, self.hip + .03, z)
        return low * (1 - t) + high * t

    def cloth(self, name, top, bottom, around=168, along=64, ease=0.0, folds=None, hem_shape=None):
        b = np.arange(around) / around * TAU
        d = np.stack([np.cos(b), np.sin(b)], -1)
        # The outline at every 2 cm, evened out from top to bottom.
        zs = np.linspace(self.hem - .12, top + .02, 64)
        table = np.stack([self.ring(z, b, ease) for z in zs])
        for _ in range(12):
            table[1:-1] = .5 * table[1:-1] + .25 * (table[2:] + table[:-2])
        rings, col = [], np.arange(around)
        for k in range(along + 1):
            z0 = top + (bottom - top) * k / along
            z = np.full(around, z0)
            if hem_shape is not None:
                z = z + hem_shape(b) * smoothstep(.35, 1, k / along)
            t = ((z - zs[0]) / (zs[1] - zs[0])).clip(0, 62.999)
            i, f = t.astype(int), (t % 1)[:, None]
            p = table[i, col] * (1 - f) + table[i + 1, col] * f
            if folds is not None:
                p = p + d * folds(b, z)[:, None]
            rings.append(np.column_stack([p, z]))
        part = loft(name, rings[::-1])
        self.weigh(part, np.tile(b, along + 1))
        return part

    def bones(self):
        """{bone: (head, tail)}: an upper and a lower bone at COUNT angles."""
        out = {}
        b = np.arange(self.COUNT) / self.COUNT * TAU
        pts = [np.column_stack([self.ring(z, b), np.full(self.COUNT, z)]) for z in (self.hip, self.knee, self.hem)]
        for k in range(self.COUNT):
            out[f"skirt_a{k:02d}"] = (pts[0][k], pts[1][k])
            out[f"skirt_b{k:02d}"] = (pts[1][k], pts[2][k])
        return out

    def weigh(self, part, b):
        z = part.co[:, 2]
        t = (b % TAU) / TAU * self.COUNT
        i = np.floor(t).astype(int) % self.COUNT
        f = t - np.floor(t)
        f = f * f * (3 - 2 * f)
        up = smoothstep(self.hip + .07, self.hip - .07, z)
        low = smoothstep(self.knee + .11, self.knee - .11, z)
        w = {"pelvis": 1 - up}
        for k in range(self.COUNT):
            here = np.where(i == k, 1 - f, 0) + np.where((i + 1) % self.COUNT == k, f, 0)
            w[f"skirt_a{k:02d}"] = here * up * (1 - low)
            w[f"skirt_b{k:02d}"] = here * up * low
        part.weights = w


# --- Boots ---
def boot(name, stocking, joints, side, shaft, heel=.022, sole=.010, ease=.007, toe=.012):
    """From a smooth foot, with a welted sole and a block heel. The sole's underside is below z = 0:
    returns the part and how far the figure must rise to stand on it."""
    ankle, ball = joints["foot_" + side][0], joints["ball_" + side][0]
    p = stocking.subset(name, (np.sign(stocking.co[:, 0]) == np.sign(ankle[0])) & (stocking.co[:, 2] < shaft))
    p.weights, p.uv = {}, None
    p.co += p.normals() * ease
    p.relax(3, .4)
    p = p.subdivide(1)
    fwd = p.co[:, 1] - ankle[1]
    length = fwd.max()
    p.co[:, 1] += toe * smoothstep(length * .72, length, fwd)
    p.co[:, 2] = p.co[:, 2].clip(0)
    flat = p.co[p.co[:, 2] < .045][:, :2]
    outline = flat[convex_hull_2d([Vector(q) for q in flat])]
    closed = np.vstack([outline, outline[:1]])
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(closed, axis=0), axis=1))]
    t = np.linspace(0, run[-1], 41)[:-1]
    ring = np.stack([np.interp(t, run, closed[:, k]) for k in (0, 1)], -1)
    if np.sum(ring[:, 0] * np.roll(ring[:, 1], -1) - np.roll(ring[:, 0], -1) * ring[:, 1]) < 0:
        ring = ring[::-1]
    c = ring.mean(0)
    y = ring[:, 1] - ankle[1]
    ring[:, 0] = c[0] + (ring[:, 0] - c[0]) * (1 - .22 * bump(y - length * .30, .045))

    def level(z, grow):
        return np.column_stack([c + (ring - c) * (1 + grow), np.full(40, z)])
    sole_part = loft(name, [level(-sole, 0), level(-sole, .035), level(.006, .035), level(.006, 0)], close_start=True)
    back = ring[y < length * .20]
    hc = np.array([ankle[0] + (c[0] - ankle[0]) * .4, back[:, 1].min() + .032])
    a = np.arange(24) / 24 * TAU
    shape = np.stack([np.cos(a) * .030, np.minimum(np.sin(a) * .033, .024)], -1)
    heel_part = loft(name, [np.column_stack([hc + shape * g, np.full(24, z)]) for g, z in ((.94, -sole - heel), (1, -sole + .001))], close_start=True)
    whole = join(name, [p, sole_part, heel_part])
    y = whole.co[:, 1] - ankle[1]
    bend = ball[1] - ankle[1]
    toes = smoothstep(bend - .02, bend + .03, y)
    calf = smoothstep(ankle[2] + .015, ankle[2] + .065, whole.co[:, 2])
    whole.weights = {"calf_" + side: calf, "foot_" + side: (1 - calf) * (1 - toes), "ball_" + side: (1 - calf) * toes}
    return whole, sole + heel


# --- Hats ---
def lady_hat(centre, tilt, head_ring):
    """A wide hat of about 1912 with a soft crown, a ribbon and a silk rosette."""
    turn = np.array(Matrix.Rotation(math.radians(tilt), 3, "X") @ Matrix.Rotation(math.radians(4), 3, "Y"))
    n = 96
    b = np.arange(n) / n * TAU
    d = np.stack([np.cos(b), np.sin(b)], -1)
    wave = .011 * np.sin(2 * b + .5) + .005 * np.sin(3 * b + 1.9)
    oval = np.sqrt((np.cos(b) * head_ring[0]) ** 2 + (np.sin(b) * head_ring[1]) ** 2)

    def ring(r, z, w=0.0):
        return np.column_stack([d * np.reshape(r, (-1, 1)), z + w * wave]) @ turn.T + centre

    def brim(t):
        return oval + (.205 - oval) * t
    rings = [ring(oval * .97, .002)]
    rings += [ring(brim(t), .004 - .016 * t ** 2, t * t) for t in np.linspace(.12, 1, 9)]
    rings.append(ring(brim(1.012), -.009, 1))
    rings += [ring(brim(t), .010 - .016 * t ** 2, t * t) for t in np.linspace(1, .06, 9)]
    for g, z in [(1.0, .012), (1.05, .035), (1.075, .062), (1.02, .086), (.86, .103), (.6, .112), (.3, .115)]:
        rings.append(ring(oval * g * (1 + .018 * np.sin(5 * b + z * 40) * smoothstep(.03, .09, z)), z))
    hat = loft("hat", rings, close_end=True)
    trim = [loft("ribbon", [ring(oval * 1.03, .010), ring(oval * 1.075 + .003 * np.sin(9 * b), .020),
                            ring(oval * 1.095 + .003 * np.sin(7 * b + 1), .040), ring(oval * 1.07, .054)])]
    # Overlapping petals of folded silk at the figure's left front.
    at0 = np.array([-.093, .070, .052])
    nrm = np.array([-.78, .55, .30])
    nrm /= np.linalg.norm(nrm)
    s = np.cross(nrm, [0, 0, 1])
    s /= np.linalg.norm(s)
    t = np.cross(s, nrm)
    for layer, (count, out, size) in enumerate(((7, .036, .026), (5, .023, .021), (3, .010, .014))):
        for k in range(count):
            ang = k * TAU / count + layer * .6
            ray = s * math.cos(ang) + t * math.sin(ang)
            c = at0 + ray * out + nrm * (.006 + .009 * layer)
            m = np.stack([ray, np.cross(nrm, ray), nrm], 1)
            trim.append(ellipsoid("ribbon", c @ turn.T + centre, np.array([size, size * .85, .008]), turn @ m, 14, 8,
                                  lambda q, k=k: 1 + .10 * np.sin(5 * np.arctan2(q[:, 1], q[:, 0]) + k)))
    return rigid(hat, "head"), rigid(join("ribbon", trim), "head"), (centre, turn, head_ring)


def tuck(hair, frame, share=.93):
    """Press hair inside the crown of a hat, so that none comes through it."""
    centre, turn, (cx, cy) = frame
    q = (hair.co - centre) @ turn
    a = np.arctan2(q[:, 1], q[:, 0])
    oval = np.sqrt((np.cos(a) * cx) ** 2 + (np.sin(a) * cy) ** 2) * share
    r = np.hypot(q[:, 0], q[:, 1]).clip(1e-6)
    over = smoothstep(-.016, .0, q[:, 2])
    q[:, :2] *= (1 - over * (1 - np.minimum(1, oval / r)))[:, None]
    q[:, 2] = np.minimum(q[:, 2], .06)
    hair.co = q @ turn.T + centre


def flat_cap(centre, head_ring, tilt=0):
    """A soft cloth cap: a full crown that sags over the band, and a short stiff peak."""
    turn = np.array(Matrix.Rotation(math.radians(tilt), 3, "X"))
    n = 84
    b = np.arange(n) / n * TAU
    d = np.stack([np.cos(b), np.sin(b)], -1)
    cx, cy = head_ring
    oval = np.sqrt((np.cos(b) * cx) ** 2 + (np.sin(b) * cy) ** 2)
    front = smoothstep(-.4, 1, np.sin(b))
    rings = [np.column_stack([d * (oval * g)[:, None], np.full(n, z)]) for g, z in ((.96, -.006), (1.0, -.006), (1.015, .004), (1.03, .012))]
    for g, z in ((1.10, .015), (1.17, .021), (1.205, .030), (1.195, .040), (1.12, .050), (.98, .058), (.80, .064), (.58, .068), (.35, .070), (.13, .071)):
        q = np.column_stack([d * g * 2.6, np.full(n, z * 25)])
        lump = 1 + .06 * (noise(q, 1.0, 3) - .5)
        sag = -.022 * front * smoothstep(.75, 1.2, g) + .010 * (1 - front) + .010 * (noise(q, 1.4, 9) - .5)
        rings.append(np.column_stack([d * (oval * g * lump)[:, None] + (0, .016 * g), z + sag * smoothstep(1.02, 1.12, g + (z > .02))]))
    crown = loft("cap", rings, close_end=True)
    crown.uv = None
    m, rows = 33, 6
    a = np.linspace(math.radians(24), math.radians(156), m)
    base = np.sqrt((np.cos(a) * cx) ** 2 + (np.sin(a) * cy) ** 2)
    reach = .056 * np.sin((a - a[0]) / (a[-1] - a[0]) * math.pi).clip(0) ** .55
    grid = []
    for face in (0, 1):
        for k in range(rows):
            t = k / (rows - 1)
            r = base + reach * t
            grid.append(np.column_stack([np.cos(a) * r, np.sin(a) * r, .004 - .020 * t ** 1.4 - .010 * np.cos(a) ** 2 * t - face * .004]))
    faces = []
    for face in (0, 1):
        o = face * rows * m
        for k in range(rows - 1):
            for i in range(m - 1):
                q = (o + k * m + i, o + (k + 1) * m + i, o + (k + 1) * m + i + 1, o + k * m + i + 1)
                faces.append(q if face == 0 else q[::-1])
    k = rows - 1
    faces += [(k * m + i, rows * m + k * m + i, rows * m + k * m + i + 1, k * m + i + 1) for i in range(m - 1)]
    cap = join("cap", [crown, Part("cap", np.vstack(grid), faces)])
    cap.co = cap.co @ turn.T + centre
    return rigid(cap, "head"), (centre, turn, head_ring)


def neckerchief(ring, z):
    """A sweat cloth rolled round the neck and knotted in front. ring: (radii, centre) of 72 angles."""
    n, m = 72, 14
    b = np.arange(n) / n * TAU
    r, c = ring
    rings = []
    for j in range(m):
        a = j / m * TAU
        thick = .0125 * (1 + .35 * noise(np.column_stack([np.cos(b) * 3, np.sin(b) * 3, np.ones(n)]), 1.0, 8)) * (1 + .12 * np.sin(5 * a + 7 * b))
        out = r + .007 + thick * np.cos(a)
        front = np.sin(b)
        zz = z + thick * 1.25 * np.sin(a) - .022 * smoothstep(-.2, 1, front) + .010 * smoothstep(.2, 1, -front)
        rings.append(np.column_stack([c[0] + np.cos(b) * out, c[1] + np.sin(b) * out, zz]))
    pieces = [loft("scarf", rings + [rings[0]])]
    base = np.array([0, c[1] + r[n // 4] + .016, z - .024])
    pieces.append(ellipsoid("scarf", base + (.004, .008, 0), np.array([.017, .013, .015]), None, 18, 10,
                            lambda q: 1 + .12 * np.sin(q[:, 0] * 9 + q[:, 2] * 5)))
    ang = np.arange(12) / 12 * TAU
    for side, length, lean in ((-1, .085, .30), (1, .070, .42)):
        rows = []
        for u in np.linspace(0, 1, 9):
            w = .010 + .020 * u
            mid = base + np.array([side * (.006 + lean * length * u), .010 - .010 * u, -.008 - length * u])
            wob = .005 * math.sin(u * 5 + side) + .004 * np.cos(ang * 2 + u * 4)
            rows.append(np.column_stack([mid[0] + np.cos(ang) * w, mid[1] + np.sin(ang) * .0035 + wob, mid[2] - side * np.cos(ang) * w * .4]))
        pieces.append(loft("scarf", rows[::-1], True, True))
    return join("scarf", pieces)


def moustache(lip, width=.030):
    """A trimmed, drooping moustache above the upper lip."""
    a = np.arange(12) / 12 * TAU
    halves = []
    for side in (-1, 1):
        rows = []
        for u in np.linspace(0, 1, 12):
            thick = .0065 * (1 - .72 * u ** 1.6)
            tall = .0088 * (1 - .55 * u ** 1.3)
            mid = np.array([side * (.001 + width * u), -.0165 * u ** 1.8, .0015 - .009 * u ** 1.7])
            rows.append(np.column_stack([np.full(12, mid[0]), mid[1] + np.cos(a) * thick, mid[2] + np.sin(a) * tall]))
        halves.append(loft("moustache", rows if side > 0 else rows[::-1], True, True))
    p = join("moustache", halves).outward()
    p.co += lip
    return rigid(p, "head")


def shovel():
    """A fireman's short shovel along +Y. The hands hold it at y = 0 (handle) and near y = .6."""
    a = np.arange(14) / 14 * TAU

    def rod(p0, p1, r0, r1, steps=4):
        p0, p1 = np.array(p0, float), np.array(p1, float)
        d = (p1 - p0) / np.linalg.norm(p1 - p0)
        s = np.cross(d, [0, 0, 1.])
        s /= np.linalg.norm(s)
        t = np.cross(s, d)
        return loft("wood", [p0 + (p1 - p0) * u + (r0 + (r1 - r0) * u) * (np.cos(a)[:, None] * s + np.sin(a)[:, None] * t)
                             for u in np.linspace(0, 1, steps)], True, True)
    wood = join("wood", [rod((0, .02, 0), (0, .80, 0), .0165, .019), rod((-.055, -.005, 0), (.055, -.005, 0), .014, .014),
                         rod((-.05, 0, 0), (-.008, .10, 0), .010, .012), rod((.05, 0, 0), (.008, .10, 0), .010, .012)])
    rows, cols = 12, 13
    co, faces = [], []
    for face in (0, 1):
        for i in range(rows):
            v = i / (rows - 1)
            w = .125 + .012 * v if v > .12 else .06 + .55 * v
            for j in range(cols):
                u = j / (cols - 1) * 2 - 1
                co.append((u * w, .80 + .34 * v - .03 * u * u * v,
                           .045 * abs(u) ** 3 * (1 - .75 * v) - .022 * math.sin(v * 2.2) - .003 * face))
    o = rows * cols
    for face in (0, 1):
        for i in range(rows - 1):
            for j in range(cols - 1):
                q = tuple(face * o + k for k in (i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j))
                faces.append(q if face == 0 else q[::-1])
    rim = ([i * cols for i in range(rows)] + [(rows - 1) * cols + j for j in range(1, cols)]
           + [i * cols + cols - 1 for i in range(rows - 2, -1, -1)] + [j for j in range(cols - 2, 0, -1)])
    for i in range(len(rim)):
        p, q = rim[i], rim[(i + 1) % len(rim)]
        faces.append((p, o + p, o + q, q))
    return rigid(wood.outward(), "prop"), rigid(Part("blade", co, faces).outward(), "prop")
