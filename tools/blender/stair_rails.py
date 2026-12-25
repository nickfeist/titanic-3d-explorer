"""Balustrades, newels and columns of the Grand Staircase.

A Rail is a line on plan with a height at every point, so one set of parts serves
the level gallery, the raking flights and the curved foot of the main flight. Parts
are drawn as (s, v, d): along the plan, up, and out from the middle. Uprights stay
plumb on a slope and the ironwork is sheared, as the smiths made it.

The patterns are read from William Rau's 1911 photograph of Olympic's gallery and a
photograph of the whole stair published in 1914 (both Wikimedia Commons, public domain).
"""
import math

import numpy as np
from mathutils import Matrix

import carving
from interior_kit import UP, Frame, Kit, V

OAK, D_OAK, IRON, GILT = "Room_Oak", "RoomV_Oak", "RoomV_Iron", "RoomV_Gilt"
FRIEZE, HAND, TOP = .735, .835, .92                      # heights above the rail's own line

HANDRAIL = [(-.050, 0), (-.064, .010), (-.070, .022), (-.094, .030), (-.102, .046), (-.094, .062), (-.068, .074), (-.034, .082), (0, .085)]
HANDRAIL += [(-d, v) for d, v in reversed(HANDRAIL[:-1])]
BOARD = [(-.044, 0), (-.058, .004), (-.058, .016), (-.046, .022), (-.046, .084), (-.054, .090), (-.054, .102)]
BOARD += [(-d, v) for d, v in reversed(BOARD)]


def string(low):
    """Moulded oak under the ironwork, down to `low`."""
    side = [(-.058, low), (-.058, .018), (-.080, .030), (-.080, .056), (-.066, .068), (-.062, .100), (-.074, .110), (-.074, .126), (-.050, .142)]
    return side + [(-d, v) for d, v in reversed(side)]


def lay(k, mat, shape, fn, flip=False, layer=None):
    """Add a carving, given as (vertices, faces, ...), through fn: (n, 3) array to (n, 3) array."""
    pts = np.asarray(fn(np.asarray(shape[0], float)))
    if shape[1] and flip:
        faces = [tuple(reversed(f)) for f in shape[1]]
    else:
        faces = shape[1]
    verts = [tuple(p) for p in pts.tolist()]
    uvs = [[(verts[i][1] / 2.3, (verts[i][0] + verts[i][2] * .6) / 1.16) for i in f] for f in faces]
    k._store(k.detail if layer is None else layer, mat, verts, faces, uvs, True)


def leaf_run(length, height, count):
    """Running oak leaves in pairs with a berry between, as (vertices, faces, None). Low in triangles,
    because it is repeated by the hundred. Starts at x = 0 and is centred on y = 0."""
    verts, faces = [], []
    edge = [(0, 0), (.20, .30), (.34, .20), (.50, .46), (.62, .30), (.80, .36), (1, 0), (.80, -.36), (.62, -.30), (.50, -.46), (.34, -.20), (.20, -.30)]
    w = length / count

    def leaf(x, y, way, ln, wide, lift):
        base, c, s = len(verts), math.cos(way), math.sin(way)
        for a, b in edge:
            u, v = a * ln, b * wide
            verts.append((x + u * c - v * s, y + u * s + v * c, .0015 + lift * .35 * math.sin(math.pi * a)))
        for a in (.28, .68):
            verts.append((x + a * ln * c, y + a * ln * s, lift))
        n = len(edge)
        for i in range(n):
            j = (i + 1) % n
            spine = base + n + (0 if (edge[i][0] + edge[j][0]) / 2 < .48 else 1)
            faces.append((base + j, spine, base + i))
        faces.append((base + 3, base + n, base + n + 1))
        faces.append((base + 9, base + n + 1, base + n))

    for i in range(count):
        x = w * i
        for s in (-1, 1):
            leaf(x + w * .06, s * height * .05, s * .62, w * 1.02, height * .42, height * .17)
        leaf(x + w * .30, 0, 0, w * .86, height * .36, height * .26)
        r = height * .085
        for s in (-1, 1):
            b = len(verts)
            cx, cy = x + w * .10, s * height * .40
            verts.extend([(cx + r * math.cos(a), cy + r * math.sin(a), .001) for a in [q * math.tau / 5 for q in range(5)]] + [(cx, cy, r * 1.3)])
            faces.extend([(b + q, b + (q + 1) % 5, b + 5) for q in range(5)])
    out = []
    v = np.array(verts)
    for f in faces:                                      # all face the viewer
        a, b, c = v[list(f)]
        out.append(tuple(f) if np.cross(b - a, c - a)[2] > 0 else tuple(reversed(f)))
    return v, out, None


def on_wall(k, mat, shape, f, u, v, d=0.0, su=1.0, sv=1.0, sd=1.0, mirror=False):
    """Fix a relief to a drawing plane, with its origin at (u, v)."""
    o, a, b, n = (np.array(q, float) for q in (f.at(u, v, d), f.u, f.v, f.n))
    side = -1 if mirror else 1
    turned = np.dot(np.cross(a, b), n) < 0
    lay(k, mat, shape, lambda p: o + p[:, :1] * su * side * a + p[:, 1:2] * sv * b + p[:, 2:] * sd * n, mirror != turned)


def stand(k, mat, shape, p, scale=1.0, yaw=0.0):
    c, s, o = math.cos(yaw) * scale, math.sin(yaw) * scale, np.array(p, float)
    lay(k, mat, shape, lambda q: o + np.stack([q[:, 0] * c + q[:, 2] * s, q[:, 1] * scale, q[:, 2] * c - q[:, 0] * s], 1))


class Rail:
    def __init__(self, pts):
        self.p = np.array(pts, float)
        step = np.linalg.norm(np.diff(self.p[:, [0, 2]], axis=0), axis=1)
        self.s = np.r_[0, np.cumsum(step)]
        self.length = self.s[-1]
        t = np.gradient(self.p[:, [0, 2]], self.s, axis=0)
        t /= np.linalg.norm(t, axis=1)[:, None]
        self.n = np.stack([-t[:, 1], t[:, 0]], 1)        # t x UP
        self.straight = len(pts) == 2

    def map(self, q):
        """(s, v, d) rows to points."""
        q = np.asarray(q, float)
        s = np.clip(q[:, 0], 0, self.length)
        over = q[:, 0] - s
        x, y, z = (np.interp(s, self.s, self.p[:, i]) for i in range(3))
        nx, nz = (np.interp(s, self.s, self.n[:, i]) for i in range(2))
        ln = np.hypot(nx, nz)
        nx, nz = nx / ln, nz / ln
        return np.stack([x + nx * q[:, 2] + nz * over, y + q[:, 1], z + nz * q[:, 2] - nx * over], 1)

    def at(self, s, v=0.0, d=0.0):
        return V(*self.map([(s, v, d)])[0])

    def turn(self, s):
        """Axes of an upright at s, as columns: along, up, out."""
        a, b = self.at(max(s - .01, 0)), self.at(min(s + .01, self.length))
        t = V(b.x - a.x, 0, b.z - a.z).normalized()
        return Matrix((t, UP, t.cross(UP))).transposed()

    def cuts(self, s0, s1, step):
        return np.linspace(s0, s1, max(2, math.ceil((s1 - s0) / step) + 1))


def along(k, mat, rail, profile, s0, s1, v=0.0, step=None):
    """Run a closed (d, v) profile along the rail, with plumb ends."""
    rings = []
    for s in rail.cuts(s0, s1, step or (.42 if rail.straight else .09)):
        rings.append([V(*p) for p in rail.map([(s, v + b, a) for a, b in profile])])
    k._loft(mat, rings, True, False)


def wrought(k, rail, pts, w=.011, t=.018, closed=False, mat=IRON, d=0.0):
    """Flat bar bent through (s, v) points. w may be a list."""
    p = np.array(pts, float)
    if closed:
        way = np.roll(p, -1, 0) - np.roll(p, 1, 0)
    else:
        way = np.gradient(p, axis=0)
    way /= np.maximum(np.linalg.norm(way, axis=1), 1e-9)[:, None]
    m = np.stack([-way[:, 1], way[:, 0]], 1)
    w = np.broadcast_to(np.asarray(w, float), len(p))[:, None] / 2
    rows = [np.c_[p + m * w * a, np.full(len(p), d + t / 2 * b)] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    world = [rail.map(r) for r in rows]
    k._loft(mat, [[V(*world[j][i]) for j in range(4)] for i in range(len(p))], True, closed)


def curl(c, r, start, sense, turns=1.45, n=24, eye=.20):
    """Points of a scroll that winds inwards from radius r."""
    out = []
    for i in range(n):
        t = i / (n - 1)
        a, q = start + sense * turns * math.tau * t, r * (1 - (1 - eye) * t ** .8)
        out.append((c[0] + q * math.cos(a), c[1] + q * math.sin(a)))
    return out


def lead(p, way, scroll, n=9, pull=.42):
    """A stem that leaves p in direction `way` and runs smoothly into a scroll."""
    a, d = np.array(p, float), np.array(scroll[0])
    end = d - np.array(scroll[1])
    end /= np.linalg.norm(end)
    way = np.array(way, float) / np.hypot(*way)
    far = np.linalg.norm(d - a) * pull
    b, c = a + way * far, d + end * far
    t = np.linspace(0, 1, n, endpoint=False)[:, None]
    return [tuple(q) for q in a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3] + list(scroll)


def panel(k, rail, s0, s1, v0, v1, carved, faces=(1, -1), swag=True):
    """Iron scrolls round a gilt medallion, with a narrow bay and a smaller medallion at
    each end. Short panels keep only an end bay."""
    w, h = s1 - s0, v1 - v0
    mid = s0 + w / 2
    pin = lambda x, y: (s0 + x, v0 + y)
    bar = lambda pts, **kw: wrought(k, rail, [pin(x, y) for x, y in pts], **kw)
    steps = max(2, int(w / (.5 if rail.straight else .09)))

    def level(y, a=0.0, b=w):
        n = max(2, math.ceil(steps * (b - a) / w) + 1)
        bar([(a + (b - a) * i / (n - 1), y) for i in range(n)], w=.010)

    def gilt(name, x, y, d=.008, **kw):
        for face in faces:
            size = kw.get("size", 1.0)
            lay(k, GILT, carved[name], lambda q: rail.map(np.stack([s0 + x + face * q[:, 0] * size, v0 + y + q[:, 1] * size, face * (d + q[:, 2] * size)], 1)))

    def oval(x, y, rx, ry, name, n=26):
        bar([(x + rx * math.cos(a), y + ry * math.sin(a)) for a in [i * math.tau / n for i in range(n)]], w=.010, closed=True)
        gilt(name, x, y, .003)

    def end_bay(a, b):
        for x in (a, b):
            bar([(x, 0), (x, h)], w=.010)
        x = (a + b) / 2
        if b - a > .13:
            rx = min(.050, (b - a) / 2 - .018)
            oval(x, h / 2, rx + .010, .098, "small_oval")
            for q in (-1, 1):                            # the loops that hang it
                y = h / 2 + q * .098
                bar([(x + .017 * math.cos(t), y + q * .019 + .017 * math.sin(t)) for t in [i * math.tau / 10 for i in range(10)]], w=.007, closed=True)
                bar([(x, y + q * .036), (x, h / 2 + q * h / 2)], w=.008)
        else:
            for y in (.30, .5, .70):
                bar([(x + (b - a) * .30 * math.cos(t), h * y + .04 * math.sin(t)) for t in [i * math.tau / 12 for i in range(12)]], w=.007, closed=True)
        for y in (.034, h - .034):
            for x in ((a, b) if b - a > .13 else (x,)):
                gilt("rosette", x, y)

    level(.006)
    level(h - .006)
    for y in (.062, h - .062):
        if w < .62:
            level(y)
    if w < .62:
        end_bay(.012, w - .012)
        return
    if w > 3.2:                                          # a long bow repeats the pattern
        side = (w - 2.0) / 2
        for a, b, hung in ((s0, s0 + side, False), (s0 + side, s1 - side, swag), (s1 - side, s1, False)):
            panel(k, rail, a, b, v0, v1, carved, faces, hung)
        return
    bay = min(.215, w * .17)
    end_bay(.012, bay)
    end_bay(w - bay, w - .012)
    for a, b in ((0, bay), (w - bay, w)):
        for y in (.062, h - .062):
            level(y, a, b)
    # The middle: a medallion under a bow, and scrolls that curl against the end bays.
    c, half = w / 2, w / 2 - bay
    oval(c, h * .50, .070, .116, "oval", 30)
    if swag:
        gilt("swag", c, h - .038, .012, size=min(1.0, half / .52, (h - .07) / .42))
    gilt("rosette", c, .040, .008, size=1.5)
    taper = lambda pts: [.016 - .009 * i / (len(pts) - 1) for i in range(len(pts))]
    big, mid_r, small = min(.118, half * .22), min(.088, half * .165), min(.068, half * .13)
    for m in (-1, 1):
        flip = lambda pts: [(c + m * x, y) for x, y in pts]
        edge = half - .018
        # Along the foot and up into the largest curl.
        foot = lead((half * .16, .118), (1, -.55), curl((edge - big, .056 + big), big, -math.pi / 2, 1, 1.6, 26), 9, .40)
        # Down beside the garland from the bow, to meet it.
        fall = lead((.050, h - .085), (.62, -1), [(half * .56, .064), (half * .62, .058)], 10, .45)
        # Over the top, with a curl at each end.
        x1, x0 = edge - mid_r, half * .47
        outer = curl((x1, h - .040 - mid_r), mid_r, math.pi / 2, -1, 1.5, 22)
        inner = curl((x0, h - .046 - small), small, math.pi / 2, 1, 1.4, 20)
        over = list(reversed(inner)) + outer
        # A short sprig that ties the two together.
        tie = lead((half * .60, .060), (.10, 1), curl((half * .60 + small * .8, h * .40), small * .62, math.pi, -1, 1.2, 14), 5)
        for pts in (foot, fall, tie):
            bar(flip(pts), w=taper(pts))
        bar(flip(over), w=[.008 + .007 * math.sin(math.pi * i / (len(over) - 1)) for i in range(len(over))])
        for x, y in ((edge - big, .056 + big), (x1, h - .040 - mid_r), (x0, h - .046 - small)):
            k.ball(GILT, rail.at(mid + m * x, v0 + y), .012, 6)
        # Key pattern along the foot.
        a, step = .075, .062
        while a + step < half * .60:
            bar(flip([(a, .006), (a, .044), (a + step * .72, .044), (a + step * .72, .022), (a + step * .36, .022)]), w=.0065, t=.012)
            a += step


def leaves(k, rail, shape, length, s0, s1, v, d, faces=(1, -1)):
    """Repeat a carved run of `length` along the rail, squeezed to fit."""
    n = max(1, round((s1 - s0) / length))
    size = (s1 - s0) / n / length
    for face in faces:
        for i in range(n):
            a = s0 + (s1 - s0) * (i + (0 if face > 0 else 1)) / n
            lay(k, D_OAK, shape, lambda q: rail.map(np.stack([a + face * q[:, 0] * size, v + q[:, 1], face * (d + q[:, 2])], 1)))


def upright(k, rail, s, carved, low=0.0, w=.150):
    """Square oak post between two iron panels, with a carved drop on each face."""
    top = HAND + .004
    m = rail.turn(s)
    k.box(D_OAK, rail.at(s, (low + top) / 2), (w, top - low, w), .006, m, .3)
    k.box(D_OAK, rail.at(s, .075), (w + .036, .15, w + .036), .012, m)
    k.box(D_OAK, rail.at(s, .715), (w + .020, .022, w + .020), .008, m)
    for face in (-1, 1):
        f = Frame(rail.at(s, 0, face * w / 2), m.col[0] * face, m.col[2] * face)
        drop(k, f, w - .034, .175, .690, carved)


def drop(k, f, w, v0, v1, carved):
    """Fruit and flowers on a ribbon, in a moulded frame."""
    k.sweep(D_OAK, [f.at(-w / 2, v0), f.at(w / 2, v0), f.at(w / 2, v1), f.at(-w / 2, v1)],
            [(-.008, 0), (-.007, .006), (0, .010), (.007, .006), (.008, 0)], f.n, True, step=.5)
    shape = carved["drop"]                               # .11 wide and .62 high
    on_wall(k, D_OAK, shape, f, 0, v1 - .012, -.004, min(1.25, (w - .016) / .112), (v1 - v0 - .024) / .62, min(1.15, w / .110))


def balustrade(k, rail, s0, s1, posts, carved, low=0.0, swag=True, faces=(1, -1), fine=True, hand=True):
    """Oak string and handrail with iron panels between the posts, from s0 to s1."""
    along(k, D_OAK, rail, string(low), s0, s1)
    along(k, D_OAK, rail, BOARD, s0, s1, FRIEZE)
    if hand:
        along(k, D_OAK, rail, HANDRAIL, s0, s1, HAND)
    if fine:
        leaves(k, rail, carved["frieze"], .30, s0, s1, FRIEZE + .053, .045, faces)
    stops = [s0 + .004] + [q for s in posts for q in (s - .075, s + .075)] + [s1 - .004]
    for a, b in zip(stops[::2], stops[1::2]):
        panel(k, rail, a, b, .140, FRIEZE + .004, carved, faces, swag)
    for s in posts:
        upright(k, rail, s, carved, min(low, 0) * .5)


def pier(k, p, w, h, carved, drops=(0, 90, 180, 270), urn=False, yaw=0.0):
    """Newel or column pedestal: panelled square block with a moulded base and cap. `h` includes the cap."""
    x, y, z = p
    m = Matrix.Rotation(math.radians(yaw), 3, "Y")
    k.box(D_OAK, (x, y + h / 2, z), (w, h - .02, w), .006, m, .3)
    for a, b, more in ((0, .125, .070), (.125, .150, .050), (.150, .172, .024), (h - .108, h - .090, .018), (h - .060, h - .040, .044), (h - .040, h, .082)):
        k.box(D_OAK, (x, y + (a + b) / 2, z), (w + more, b - a, w + more), min(.010, (b - a) * .4), m)
    for angle in drops:
        f = Frame((x, y, z), m @ Matrix.Rotation(math.radians(angle), 3, "Y") @ V(1, 0, 0), m @ Matrix.Rotation(math.radians(angle), 3, "Y") @ V(0, 0, 1))
        drop(k, Frame(f.at(0, 0, w / 2), f.u, f.n), min(w - .050, .165), .205, h - .135, carved)
    if urn:
        stand(k, D_OAK, carved["urn"], (x, y + h - .002, z), .92, math.radians(yaw))


def shaft(k, x, z, y0, y1, carved, r=.094):
    """Smooth round column with a moulded base and a carved capital. Give y0 the top of its pedestal."""
    cap = r * .86
    head = cap * 2.6
    k.box(D_OAK, (x, y0 + .021, z), (r * 2.75, .040, r * 2.75), .006)
    k.lathe(D_OAK, (x, y0 + .040, z), [(r * 1.34, 0), (r * 1.40, .014), (r * 1.34, .030), (r * 1.18, .036), (r * 1.13, .046), (r * 1.20, .058), (r * 1.22, .068), (r * 1.14, .078), (r * 1.03, .084), (r, .104)], 28)
    h = y1 - y0 - head
    k.lathe(D_OAK, (x, y0, z), [(r, .140)] + [(r * (1 - .14 * t ** 1.6), .14 + (h - .13) * t) for t in (.2, .4, .6, .8, 1)], 28)
    stand(k, D_OAK, carved["capital"], (x, y1 - head - .002, z), cap / .1)
