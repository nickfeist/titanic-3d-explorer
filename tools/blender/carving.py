"""Sculpt carved ornament as signed distance fields: the parts of the Grand
Staircase that a carver or founder made by hand.

A Field is a voxel grid. Rods, ellipsoids and blades are blended into it, then it
is meshed and reduced. Reliefs lie in the XY plane with +Z towards the viewer and
their back cut off flat at z = 0. Everything is in metres.

The clock panel is traced from William Rau's 1911 photograph of Olympic
(Wikimedia Commons, public domain). R() turns a pixel of an enlarged crop into
metres, so the figures keep their real proportions. Depth is judged by eye.
"""
import hashlib
import inspect
import math
import os
import sys

import bpy
import numpy as np
import openvdb
from mathutils import Matrix

FAR = .04
DRAFT = 1.45 if "--draft" in sys.argv else 1.0           # coarser voxels, for checking shapes
CACHE = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "build", "carving"))


def sculpted(make, *args, **kw):
    """make(*args), as (vertices, faces). Kept in build/carving until this file or the arguments change."""
    source = b"".join(open(f, "rb").read() for f in sorted({__file__, inspect.getsourcefile(make)}))
    key = hashlib.sha1(source + repr((make.__name__, args, sorted(kw.items()), DRAFT)).encode()).hexdigest()[:16]
    path = os.path.join(CACHE, f"{make.__name__}-{key}.npz")
    if not os.path.exists(path):
        out = make(*args, **kw)
        obj, extra = out if isinstance(out, tuple) else (out, None)
        faces = [tuple(p.vertices) for p in obj.data.polygons]
        os.makedirs(CACHE, exist_ok=True)
        part = f"{path}.{os.getpid()}.npz"
        np.savez(part, v=np.array([v.co for v in obj.data.vertices]), n=np.array([len(q) for q in faces]), f=np.concatenate(faces),
                 extra=np.array(extra) if extra is not None else np.zeros(0))
        os.replace(part, path)
        bpy.data.objects.remove(obj, do_unlink=True)
    data = np.load(path)
    cuts = np.cumsum(data["n"])[:-1]
    return data["v"], [tuple(int(i) for i in q) for q in np.split(data["f"], cuts)], data["extra"]


def rotation(x=0, y=0, z=0):
    return Matrix.Rotation(math.radians(y), 3, "Y") @ Matrix.Rotation(math.radians(x), 3, "X") @ Matrix.Rotation(math.radians(z), 3, "Z")


def smooth(points, n):
    """Catmull-Rom through points of any dimension."""
    p = [np.array(q, float) for q in points]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        out += [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                for t in np.arange(n) / n]
    return out + [p[-2]]


class Field:
    """A distance grid. Each part only touches the voxels around it."""

    def __init__(self, lo, hi, step):
        step *= DRAFT
        self.lo, self.step = np.array(lo, float), step
        self.n = np.ceil((np.array(hi, float) - self.lo) / step).astype(int)
        self.d = np.full(self.n, FAR, np.float32)
        self.frame(Matrix.Identity(4))

    def frame(self, m):
        self.m = m
        self.size = m.to_scale()[0]                       # one scale for all axes
        self.r = np.array(m.to_3x3())
        self.t = np.array(m.translation)

    def _window(self, centre, reach):
        a = np.clip(np.floor((centre - reach - self.lo) / self.step).astype(int), 0, self.n)
        b = np.clip(np.ceil((centre + reach - self.lo) / self.step).astype(int), 0, self.n)
        if (b <= a).any():
            return None, None
        axes = [self.lo[i] + self.step * np.arange(a[i], b[i], dtype=np.float32) for i in range(3)]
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
        r = r * self.size
        turn = self.r / self.size @ (np.array(rot) if rot is not None else np.eye(3))
        where, g = self._window(centre, r.max() + k + 3 * self.step)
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
        rad = pts[:, 3] * self.size
        lo, hi = (world - rad[:, None]).min(0), (world + rad[:, None]).max(0)
        where, _ = self._window((lo + hi) / 2, (hi - lo) / 2 + k + 3 * self.step)
        if where is None:
            return
        whole = np.full(tuple(w.stop - w.start for w in where), FAR, np.float32)
        off = np.array([w.start for w in where])
        n = self.r / self.size @ (np.array(blade[0], float) / np.linalg.norm(blade[0])) if blade else None
        for i in range(len(pts) - 1):
            a, b, ra, rb = world[i], world[i + 1], rad[i], rad[i + 1]
            near, g = self._window((a + b) / 2, np.abs(b - a) / 2 + max(ra, rb) + k + 3 * self.step)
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

    def block(self, lo, hi, k=.002, cut=False, edge=.002):
        """Axis-aligned box with softened edges."""
        lo, hi = np.array(lo, float), np.array(hi, float)
        c, h = (lo + hi) / 2, (hi - lo) / 2 - edge
        where, g = self._window(c, (hi - lo) / 2 + k + 3 * self.step)
        if where is None:
            return
        q = [np.abs(g[i] - c[i]) - h[i] for i in range(3)]
        out = np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q))
        part = out + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - edge
        self._merge(where, part.astype(np.float32), k, cut)

    def mirror(self):
        """Join the field with its reflection in x = 0. The grid must be symmetrical."""
        self.d = np.minimum(self.d, self.d[::-1])

    def mesh(self, name, triangles, back=None, soften=1):
        """Object in the field's axes. back: cut everything behind this z off flat."""
        d = self.d
        # A light pass removes voxel stepping without softening the features.
        for _ in range(soften):
            for axis in range(3):
                d = .25 * np.roll(d, 1, axis) + .5 * d + .25 * np.roll(d, -1, axis)
        if back is not None:
            z = self.lo[2] + self.step * np.arange(self.n[2], dtype=np.float32)
            d = np.maximum(d, back - z[None, None, :])
        d = d.copy()
        for axis in range(3):
            edge = [slice(None)] * 3
            for at in (0, -1):
                edge[axis] = at
                d[tuple(edge)] = FAR
        grid = openvdb.FloatGrid(FAR)
        grid.copyFromArray(d.astype(np.float32))
        verts, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata((verts * self.step + self.lo).tolist(), [], quads.tolist() + tris.tolist())
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        mod = obj.modifiers.new("Reduce", "DECIMATE")
        mod.ratio = min(1, triangles / max(1, 2 * len(quads) + len(tris)))
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        print(f"[carving] {name}: {len(quads)} voxel faces reduced to {len(obj.data.polygons)}", flush=True)
        return obj


# --- Leaves, fruit and flowers -------------------------------------------------------

def leaf(f, p, way, length, width, z=.006, lift=.006, curl=.0, k=.0012, rib=True):
    """Pointed leaf lying on a relief. way: degrees from +x. lift raises the middle."""
    a = math.radians(way)
    pts = []
    for j in range(9):
        t = j / 8
        b = a + curl * t
        x = p[0] + length * t * math.cos((a + b) / 2)
        y = p[1] + length * t * math.sin((a + b) / 2)
        pts.append((x, y, z + lift * math.sin(math.pi * min(t * 1.1, 1)), max(width * math.sin(math.pi * (t * .86 + .10)) ** .8, .0012)))
    f.limb(pts, k, blade=((0, 0, 1), .30))
    if rib:
        f.limb([(x, y, zz + r * .31, max(.0009, width * .07)) for x, y, zz, r in pts[:-1]], .0010, cut=True)


def acanthus(f, spine, width, lobes=5, k=.0014, face=(0, 0, 1), thin=.24):
    """Lobed leaf along a list of (x, y, z) points: blades fan out from a raised rib."""
    s = [np.array(p, float) for p in smooth(spine, 6)]
    n = np.array(face, float) / np.linalg.norm(face)
    m = len(s) - 1
    f.limb([(*p, max(width * .34 * (1 - .75 * i / m), .0014)) for i, p in enumerate(s)], k, blade=(n, .5))
    for i in range(lobes):
        t = (i + .35) / (lobes + .1)
        j = int(t * m)
        d = s[min(j + 1, m)] - s[max(j - 1, 0)]
        d /= max(np.linalg.norm(d), 1e-9)
        out = np.cross(n, d)
        size = width * (.62 + .55 * math.sin(math.pi * (t * .8 + .1)))
        for q in (-1, 1):
            way = out * q * .82 + d * .62
            pts = [(*(s[j] + way * size * e - n * size * .22 * e * e), size * (.10 + .20 * math.sin(math.pi * (.2 + .75 * e)))) for e in (0, .3, .6, .85, 1)]
            f.limb(pts, k, blade=(n, thin * 1.6))
    f.limb([(*(p + n * width * .13), max(width * .05, .0008)) for p in s[:-2]], .001)


def rosette(f, p, r, petals=5, high=.35, k=.0008):
    """Open flower with two rings of petals and a round heart."""
    for ring, (dist, size, z, shift) in enumerate(((.62, .40, high * .30, 0), (.34, .29, high * .55, .5))):
        for i in range(petals):
            a = math.tau * (i + shift) / petals + .3
            f.ball((p[0] + r * dist * math.cos(a), p[1] + r * dist * math.sin(a), p[2] + r * z), (r * size, r * size * .86, r * high * .52), k, rotation(0, 0, math.degrees(a)))
            f.ball((p[0] + r * dist * 1.06 * math.cos(a), p[1] + r * dist * 1.06 * math.sin(a), p[2] + r * (z + high * .52)), (r * size * .52, r * size * .4, r * high * .20), k, rotation(0, 0, math.degrees(a)), cut=True)
    f.ball((p[0], p[1], p[2] + r * high * .85), (r * .17, r * .17, r * high * .5), k)


def fruit(f, rng, p, r, kind):
    """One fruit or bunch of a carved festoon."""
    x, y, z = p
    if kind == 0:                                        # apple with its eye
        f.ball((x, y, z), (r, r * .94, r * .92), .0010)
        f.ball((x + r * .25, y - r * .35, z + r * .88), (r * .16, r * .16, r * .22), .0012, cut=True)
    elif kind == 1:                                      # pear
        a = rng.uniform(0, math.tau)
        f.limb([(x, y, z, r * .92), (x + r * .85 * math.cos(a), y + r * .85 * math.sin(a), z, r * .55), (x + r * 1.35 * math.cos(a), y + r * 1.35 * math.sin(a), z, r * .34)], .0010)
    elif kind == 2:                                      # grapes
        for _ in range(9):
            a, q = rng.uniform(0, math.tau), r * math.sqrt(rng.uniform(0, 1))
            f.ball((x + q * math.cos(a), y + q * math.sin(a) * 1.1, z + (r - q) * .5), r * .34, .0006)
    elif kind == 3:                                      # pomegranate
        f.ball((x, y, z), r, .0010)
        a = rng.uniform(0, math.tau)
        for j in range(5):
            b = math.tau * j / 5
            f.limb([(x + r * .85 * math.cos(a), y + r * .85 * math.sin(a), z + r * .3, r * .15),
                    (x + r * (1.35 * math.cos(a) + .25 * math.cos(b)), y + r * (1.35 * math.sin(a) + .25 * math.sin(b)), z + r * .35, r * .06)], .0006)
    else:                                                # flower
        rosette(f, (x, y, z - r * .1), r * 1.2)


def festoon(f, path, r, seed=1, count=None, leaves=1.0, z=.0):
    """Fruit, flowers and leaves along (x, y, scale) points."""
    rng = np.random.default_rng(seed)
    s = np.array(smooth(path, 10))
    lens = np.r_[0, np.cumsum(np.linalg.norm(np.diff(s[:, :2], axis=0), axis=1))]
    total = lens[-1]
    count = count or max(3, int(total / (r * .86)))
    at = lambda q: np.array([np.interp(q * total, lens, s[:, i]) for i in range(3)])
    f.limb([(*p[:2], z + r * .10, r * .55 * p[2]) for p in s[::4]], .002)
    for i in range(int(count * 1.7 * leaves)):
        t = (i + rng.uniform(.1, .9)) / (count * 1.7 * leaves)
        x, y, m = at(min(t, 1))
        x1, y1, _ = at(min(t + .02, 1))
        x0, y0, _ = at(max(t - .02, 0))
        way = math.degrees(math.atan2(y1 - y0, x1 - x0)) + (1 if i % 2 else -1) * rng.uniform(22, 78)
        leaf(f, (x, y), way, r * m * rng.uniform(1.15, 1.6), r * m * .50, z + r * .16, r * .34, rng.uniform(-.7, .7))
    kinds = [0, 2, 4, 1, 3, 2, 0, 4]
    for i in range(count):
        t = (i + .5) / count
        x, y, m = at(t)
        q = r * m * .60
        f_kind = kinds[(i + seed) % len(kinds)]
        side = (-1) ** i * r * m * .30
        fruit(f, rng, (x + side * rng.uniform(.4, 1), y + rng.uniform(-.2, .2) * r, z + r * .48 * m), q * rng.uniform(.85, 1.1), f_kind)
        fruit(f, rng, (x - side * 1.35, y + rng.uniform(-.4, .4) * r, z + r * .34 * m), q * .62, kinds[(i * 3 + seed + 1) % len(kinds)])


def ribbon(f, pts, w, k=.0010):
    """Fluttering band seen edge to face by turns."""
    s = smooth(pts, 7)
    f.limb([(*p[:3], w * (.55 + .45 * abs(math.cos(i * .55)))) for i, p in enumerate(s)], k, blade=((.25, .35, 1), .28))


def volute(f, c, r, turns, start, sense, thick, z, k=.0012, tail=()):
    """Scroll that winds into its eye. tail: (x, y) points that lead into it."""
    pts = [(x, y, z, thick) for x, y in tail]
    n = int(26 * turns)
    for i in range(n + 1):
        t = i / n
        a = start + sense * turns * math.tau * t
        q = r * (1 - t) ** .85 + thick * .6
        pts.append((c[0] + q * math.cos(a), c[1] + q * math.sin(a), z + thick * .5 * t, thick * (1 - .45 * t)))
    f.limb(pts, k)
    f.ball((c[0], c[1], z + thick * .7), (thick * 1.25, thick * 1.25, thick), k)


# --- Ornaments used many times -------------------------------------------------------

def fruit_drop(width, height, seed=3, triangles=5200, step=None):
    """Hanging festoon tied with a bow, for the panels of newels and posts. Top at y = 0."""
    w = width / 2
    f = Field((-w - .012, -height - .012, -.006), (w + .012, .014, width * .62), step or max(.0011, width / 95))
    for s in (-1, 1):                                    # bow
        f.limb(smooth([(0, -.012, .006, .003), (s * w * .45, .0, .010, .005), (s * w * .82, -.016, .007, .005), (s * w * .4, -.026, .008, .004), (0, -.016, .008, .003)], 5), .001, blade=((0, .3, 1), .45))
        f.limb(smooth([(0, -.016, .006, .003), (s * w * .5, -.045, .007, .0045), (s * w * .78, -.075, .005, .0035)], 5), .001, blade=((.3 * s, 0, 1), .4))
    f.ball((0, -.014, .009), (.007, .006, .006), .001)
    r = w * .62
    festoon(f, [(0, -.03, .55), (w * .12, -height * .22, .95), (-w * .10, -height * .45, 1.10), (w * .08, -height * .68, 1.0), (0, -height * .86, .72), (0, -height * .97, .34)], r, seed)
    return f.mesh("FruitDrop", triangles, 0)


def medallion(rx, ry, triangles=1500, seed=0):
    """Oval boss of swirling acanthus, as cast in bronze for the balustrades."""
    f = Field((-rx * 1.08, -ry * 1.08, -.006), (rx * 1.08, ry * 1.08, rx * .55), max(.0009, rx / 58))
    f.ball((0, 0, -.001), (rx * .97, ry * .97, rx * .16), .001)
    ring = [(rx * .95 * math.cos(a), ry * .95 * math.sin(a), rx * .06, rx * .075) for a in np.linspace(0, math.tau, 49)]
    f.limb(ring, .001)
    for i in range(10):
        a = math.tau * i / 10 + seed * .3
        pts = []
        for j in range(8):
            t = j / 7
            b, q = a + 1.35 * t, .24 + .60 * t
            pts.append((rx * q * math.cos(b), ry * q * math.sin(b), rx * (.20 + .15 * math.sin(math.pi * t)), rx * (.055 + .085 * math.sin(math.pi * (t * .8 + .12)))))
        f.limb(pts, .0010, blade=((0, 0, 1), .75))
        f.limb([(x, y, z + r * .75, r * .20) for x, y, z, r in pts[1:-1]], .0008, cut=True)
    f.ball((0, 0, rx * .22), (rx * .22, ry * .20, rx * .17), .001)
    for i in range(6):
        a = math.tau * i / 6
        f.ball((rx * .17 * math.cos(a), ry * .15 * math.sin(a), rx * .34), rx * .07, .0006)
    return f.mesh("Medallion", triangles, 0)


def swag(half, drop, triangles=5200):
    """Laurel festoons that hang from a bow over the centre medallion of a balustrade panel."""
    f = Field((-half - .02, -drop - .02, -.006), (half + .02, .03, .042), .0014)
    r = .0165
    path = smooth([(.010, -.004), (.040, -.020), (half * .56, -drop * .30), (half * .74, -drop * .62), (half * .98, -drop * .97)], 9)
    n = len(path) - 1
    for i, p in enumerate(path):
        t = i / n
        m = .62 + .55 * math.sin(math.pi * (t * .85 + .12))
        d = path[min(i + 1, n)] - path[max(i - 1, 0)]
        way = math.degrees(math.atan2(d[1], d[0]))
        for q in (-1, 0, 1):
            if (i + q) % 2:
                leaf(f, (p[0], p[1]), way + q * 40, r * 2.3 * m, r * .60 * m, .008 + (.006 if q == 0 else 0), .006, k=.0007)
        if i % 3 == 1:
            for q in (-1, 1):
                a = math.radians(way + 90 * q)
                f.ball((p[0] + r * .55 * m * math.cos(a), p[1] + r * .55 * m * math.sin(a), .017), r * .27 * m, .0006)
    for a0 in (12, -18, 40):                             # leafy bow
        leaf(f, (0, 0), a0, .062, .0115, .011, .010, .5)
    leaf(f, (0, -.004), -86, .045, .010, .013, .006)
    f.mirror()
    f.ball((0, -.004, .018), (.011, .009, .010), .001)
    return f.mesh("Swag", triangles, 0)


def small_rosette(r, triangles=170):
    f = Field((-r * 1.2, -r * 1.2, -.004), (r * 1.2, r * 1.2, r * .9), r / 16)
    rosette(f, (0, 0, 0), r, 5, .55)
    f.ball((0, 0, -.001), (r * .8, r * .8, r * .22), .001)
    return f.mesh("Rosette", triangles, 0)


def frieze(length, height, triangles=420):
    """One repeat of the running oak leaves under a handrail or along an entablature.
    Starts at x = 0 and is centred on y = 0."""
    f = Field((-.006, -height * .56, -.004), (length + .006, height * .56, height * .42), height / 34)
    n = max(2, round(length / (height * .95)))
    w = length / n
    for i in range(-1, n + 1):
        x = w * i
        for s in (-1, 1):
            leaf(f, (x, 0), 42 * s, w * .98, height * .145, height * .06, height * .16, -.75 * s, .0007)
        leaf(f, (x + w * .25, 0), 0, w * .78, height * .13, height * .13, height * .10, 0, .0007)
        for s in (-1, 1):
            f.ball((x + w * .16, s * height * .30, height * .10), height * .10, .0008)
    f.block((-.02, -1, -1), (.0, 1, 1), 0, True, 0)
    f.block((length, -1, -1), (length + .02, 1, 1), 0, True, 0)
    return f.mesh("Frieze", triangles, 0, 0)


def urn(triangles=7000):
    """Newel finial: a pine cone in a leafy vase with four scrolled handles, on a scrolled foot.
    About 0.37 m high, standing on y = 0."""
    f = Field((-.16, -.005, -.16), (.16, .385, .16), .0019)
    f.block((-.098, 0, -.098), (.098, .020, .098), .003, edge=.004)
    body = [(.030, .050), (.034, .085), (.030, .118), (.036, .138), (.062, .165), (.080, .205), (.086, .240), (.082, .262)]
    f.limb([(0, y, 0, r) for r, y in [(.040, .035), (.032, .075), (.030, .115)]], .01)
    for i in range(len(body) - 1):
        (r0, y0), (r1, y1) = body[i], body[i + 1]
        f.limb([(0, y0, 0, r0), (0, y1, 0, r1 * .98)], .006)
    f.block((-.2, .268, -.2), (.2, .30, .2), .003, True)
    ring = [(.080 * math.cos(a), .262, .080 * math.sin(a), .0085) for a in np.linspace(0, math.tau, 41)]
    f.limb(ring, .002)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        at = lambda r, y: (r * c, y, r * s)
        # Scrolled foot and leafy handle, one on each corner.
        f.limb([(*at(r, y), q) for r, y, q in smooth([(.034, .098, .010), (.060, .070, .013), (.088, .046, .012), (.112, .032, .010), (.118, .048, .009), (.104, .054, .007)], 5)], .003)
        f.limb([(*at(r, y), q) for r, y, q in smooth([(.080, .200, .009), (.112, .206, .010), (.132, .226, .012), (.138, .250, .012), (.122, .262, .010), (.112, .248, .007)], 5)], .003)
        acanthus(f, [at(.070, .152), at(.094, .192), at(.102, .236), at(.118, .262)], .040, 5, .0016, (c, .15, s))
        b = a + math.pi / 4
        c, s = math.cos(b), math.sin(b)
        acanthus(f, [at(.064, .150), at(.087, .195), at(.091, .245), at(.104, .272)], .044, 5, .0016, (c, .15, s))
        acanthus(f, [at(.036, .112), at(.052, .074), at(.078, .046), at(.100, .030)], .030, 4, .0016, (c, .6, s))
    for i in range(8):                                   # knop between foot and bowl
        a = math.tau * i / 8
        f.ball((.040 * math.cos(a), .128, .040 * math.sin(a)), (.012, .010, .012), .003)
    f.ball((0, .285, 0), (.070, .092, .070), .004)
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(74):                                  # scales of the cone
        y = 1 - (i + .5) / 74 * 1.12
        q = math.sqrt(max(1 - y * y, 0))
        a = i * golden
        f.ball((.068 * q * math.cos(a), .285 + .090 * y, .068 * q * math.sin(a)), (.0118, .0105, .0118), .0010)
    return f.mesh("Urn", triangles)


def capital(r, triangles=4600):
    """Composite capital for a round shaft of radius r: leaves below, four corner scrolls above.
    Stands on y = 0 and is about 2.6 r high."""
    h = r * 2.6
    f = Field((-r * 2, -.004, -r * 2), (r * 2, h + .004, r * 2), r / 46)
    f.limb([(0, r * .9 - r * .9, 0, r * .98), (0, h * .55, 0, r * 1.02), (0, h * .70, 0, r * 1.12)], .004)
    f.block((-r * 2, -r * 2, -r * 2), (r * 2, .001, r * 2), 0, True, 0)
    f.block((-r * 2, h * .80, -r * 2), (r * 2, h * 2, r * 2), 0, True, 0)
    f.limb([(r * 1.02 * math.cos(a), h * .05, r * 1.02 * math.sin(a), r * .09) for a in np.linspace(0, math.tau, 41)], .002)
    for i in range(8):
        a = math.tau * i / 8 + (math.pi / 8)
        c, s = math.cos(a), math.sin(a)
        tall = i % 2
        top = h * (.50 if tall else .42)
        at = lambda q, y: (q * c, y, q * s)
        acanthus(f, [at(r * 1.00, h * .08), at(r * 1.09, top * .62), at(r * 1.18, top * .96), at(r * 1.38, top)], r * .50, 5, .0022, (c, .1, s), .34)
    for i in range(28):                                  # egg band
        a = math.tau * i / 28
        f.ball((r * 1.13 * math.cos(a), h * .64, r * 1.13 * math.sin(a)), (r * .085, r * .12, r * .085), .001)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        tan = np.array([-s, 0, c])
        for q in (-1, 1):                                # a pair of scrolls meets at each corner
            pts = []
            for j in range(34):
                t = j / 33
                b = math.pi * .5 - t * math.tau * 1.5
                e = r * .30 * (1 - .80 * t)
                pts.append((*(np.array([c, 0, s]) * (r * 1.50 + e * math.cos(b)) + np.array([0, h * .70 + e * math.sin(b), 0]) + tan * q * r * (.13 - .02 * t)), r * .085 * (1 - .35 * t)))
            lead = [(*(np.array([math.cos(a + q * .62), 0, math.sin(a + q * .62)]) * r * 1.10 + np.array([0, h * .80, 0])), r * .08)]
            f.limb(lead + pts, .0014)
        f.ball((c * r * 1.50, h * .70, s * r * 1.50), (r * .13, r * .13, r * .13), .001)
    n = 1.30 * r
    f.block((-n, h * .86, -n), (n, h, n), .001, edge=.003)
    for i in range(4):                                   # hollow sides of the abacus, with a flower
        a = math.tau * i / 4
        c, s = math.cos(a), math.sin(a)
        f.ball((c * r * 2.62, h * .93, s * r * 2.62), (r * 1.42, r, r * 1.42), .001, cut=True)
        for j in range(5):
            b = math.tau * j / 5
            f.ball((c * r * 1.22 - s * r * .11 * math.cos(b), h * .90 + r * .11 * math.sin(b), s * r * 1.22 + c * r * .11 * math.cos(b)), r * .075, .001)
    return f.mesh("Capital", triangles)


def console(width, height, depth, triangles=2600):
    """Bracket with a scroll at each end and an acanthus leaf down its face, for the
    keystone and the gallery posts. Top at y = 0, back at z = 0."""
    w = width / 2
    f = Field((-w - .012, -height - .012, -.006), (w + .012, .012, depth * 1.35), max(.0012, width / 80))
    curve = smooth([(0, -height * .02, depth * .52), (0, -height * .20, depth * .95), (0, -height * .48, depth * .60), (0, -height * .78, depth * .30), (0, -height * .95, depth * .34)], 7)
    for x in np.linspace(-w * .84, w * .84, 5):          # reeded body
        f.limb([(x, p[1], max(p[2] * .5, .004), max(p[2] * .5, .006)) for p in curve], .003)
    for y, z, r in ((-height * .13, depth * .72, depth * .27), (-height * .90, depth * .28, depth * .17)):
        f.limb([(-w * .98, y, z, r), (w * .98, y, z, r)], .002)
        for s in (-1, 1):
            f.limb([(s * w, y + r * (1 - t) * .8 * math.sin(6 + t * 10), z + r * (1 - t) * .8 * math.cos(6 + t * 10), r * .13) for t in np.linspace(0, .9, 26)], .001, cut=True)
    for x in (-w * .55, w * .55):
        f.limb([(x, p[1], p[2] * 1.02 + .001, .0022) for p in curve[3:-3]], .002, cut=True)
    acanthus(f, [(0, -height * .22, depth * 1.0), (0, -height * .45, depth * .70), (0, -height * .68, depth * .42), (0, -height * .84, depth * .46)], width * .42, 6, .0014, (0, .35, 1), .5)
    return f.mesh("Console", triangles, 0)


# --- The clock panel, traced -----------------------------------------------------------

PX = 1.06 / 1793             # metres to a pixel of the crop, from the panel's 1.06 m height
PANEL = (.785, 1.06)


def R(x, y):
    """Pixel of the enlarged figure panel to metres: x from its centre, y from its bottom."""
    return (x - 726) * PX, (1845 - .0642 * (x - 722) - y) * PX


def honour_and_glory(triangles=52000):
    """Honour and Glory crowning Time, without the dial. Origin at the panel's bottom centre."""
    w, h = PANEL
    f = Field((-w / 2, 0, -.006), (w / 2, h, .092), .00155)
    f.block((-w, -.1, -.02), (w, h + .1, .003), 0, edge=0)

    def rod(pts, k=6, flat=None, cut=False, n=5):
        """(x px, y px, z mm, radius px) points through a smooth curve."""
        pts = [(*R(x, y), z / 1000, r * PX) for x, y, z, r in pts]
        f.limb(smooth(pts, n) if len(pts) > 2 else pts, k * PX, cut, ((0, 0, 1), flat) if flat else None)

    def lump(x, y, z, rx, ry, rz, k=20, turn=0, cut=False):
        f.ball((*R(x, y), z / 1000), (rx * PX, ry * PX, rz / 1000), k * PX, rotation(0, 0, turn), cut)

    def folds(lines, r=9, z=0, k=16):
        """Ridges of cloth with a groove along each side."""
        for line in lines:
            m = len(line) - 1
            ridge = [(x, y, d + z, r * (.55 + .6 * math.sin(math.pi * (i / m * .8 + .15)))) for i, (x, y, d) in enumerate(line)]
            rod(ridge, k)
            rod([(x + r * 1.5, y + r * .5, d + z + 5, r * .42) for x, y, d in line], 12, cut=True)

    def feathers(lead, rows, sweep, length, s):
        """Wing seen from the side: a rounded front edge and hanging feathers."""
        spine = smooth(lead, 8)
        for row in range(rows - 1, -1, -1):
            count = 11
            for i in range(count):
                t = i / (count - 1)
                x, y = spine[int(t * (len(spine) - 1))]
                a = math.radians(sweep[0] + (sweep[1] - sweep[0]) * t)
                ln = length * (.42 + .29 * row) * (.75 + .35 * t)
                z = 14 - row * 4
                rod([(x, y, z, 11), (x + s * math.cos(a) * ln * .5, y + math.sin(a) * ln * .5, z, 14), (x + s * math.cos(a) * ln, y + math.sin(a) * ln, z - 4, 7)], 2, .42, n=4)
        rod([(x, y, 14, 21 - 9 * i / len(spine)) for i, (x, y) in enumerate(spine)], 8, .8, n=2)

    # Wings and the long cloaks behind the figures.
    feathers([(205, 420), (178, 300), (140, 262), (105, 330), (92, 420)], 3, (62, 98), 330, 1)
    feathers([(1235, 250), (1262, 135), (1312, 118), (1352, 190), (1366, 300)], 3, (112, 84), 330, 1)
    for x0, x1, z in ((108, 128, 8), (122, 150, 11), (140, 176, 9)):
        rod([(x0, 560, z - 4, 4), (x0, 640, z, 12), (x0 + 6, 950, z, 15), (x1, 1300, z, 17), (x1 + 6, 1700, z, 14), (x1 + 4, 1850, z, 9)], 6, .7)
    for x0, x1, z in ((1352, 1376, 9), (1338, 1360, 12), (1322, 1335, 9)):
        rod([(x0, 590, z - 4, 4), (x0, 680, z, 12), (x0 + 4, 900, z, 14), (x1, 1250, z, 15), (x1 - 3, 1560, z, 12)], 6, .7)
    # Glory's cloak sweeps behind her to the ground.
    for i in range(6):
        t = i / 5
        rod([(985 + 42 * t, 700, 7 + 2 * (i % 2), 13), (965 + 62 * t, 1050, 9, 17), (985 + 78 * t, 1380, 10 + 3 * (i % 2), 18), (1070 + 80 * t, 1600, 12, 18),
             (1190 + 80 * t, 1700 - 10 * t, 13 + 3 * (i % 2), 15), (1330 + 50 * t, 1690 - 60 * t, 12, 9)], 6, .75)

    # Palm branch over the dial, and the ribbons that hang from the hands.
    rod([(690, 178, 13, 9), (560, 150, 12, 8), (400, 132, 10, 7), (215, 150, 7, 4)], 3)
    for i in range(19):
        t = i / 18
        x, y = 655 - 440 * t, 172 - 45 * math.sin(math.pi * t * .8)
        for s, ln in ((1, 118), (-1, 78)):
            q = ln * (1.05 - .55 * t)
            rod([(x, y, 11, 6), (x - q * .55, y + s * q * .40, 13, 9), (x - q * 1.02, y + s * q * .62, 7, 3)], 1.5, .55, n=4)
    for i, (x0, x1, y1) in enumerate(((668, 640, 500), (690, 702, 470), (712, 768, 462), (728, 838, 500), (742, 905, 560))):
        rod([(x0, 185, 13, 8), ((x0 * 2 + x1) / 3 + 5, 290, 9, 14), (x1 - 4, 400, 8, 17), (x1, y1, 8, 18)], 5, .55)

    # Case behind the dial, its scrolled shoulders and the pedestal of Time.
    cx, cy = 735, 720
    lump(cx, cy, 12, 262, 262, 34, 4)
    for s in (-1, 1):
        rod([(cx + s * 268 * math.cos(q), cy + 268 * math.sin(q), 22, 10 + 13 * math.sin(math.pi * t)) for t, q in ((t, .30 + .72 * t) for t in np.linspace(0, 1, 8))], 4)
        for j in range(3):
            lump(cx + s * 270 * math.cos(.42 + .22 * j), cy + 270 * math.sin(.42 + .22 * j), 36, 20, 20, 9, 3)
    def slab(half, y0, y1, z, edge=.0015, k=.001):
        u, v0, v1 = R(cx, 0)[0], R(cx, y0)[1], R(cx, y1)[1]
        f.block((u - half * PX, v0, 0), (u + half * PX, v1, z), k, edge=edge)

    slab(166, 1092, 992, .036, .004)
    for i in range(15):
        x = cx - 158 + 316 * i / 14
        rod([(x, 1000, 36, 13), (x, 1042, 41, 14), (x * .94 + cx * .06, 1088, 34, 9)], 2, n=4)
    slab(160, 1126, 1098, .043)
    slab(145, 1162, 1124, .036)
    for i in range(24):                                  # shaft tapers downwards
        y = 1160 + 520 * i / 23
        half = 120 - 34 * i / 23
        slab(half, y + 26, y - 4, .031 - .004 * i / 23, .0004, 0)
    for s in (-1, 1):
        rod([(cx + s * 86, 1200, 32, 5), (cx + s * 62, 1590, 29, 5)], 1.5)
        rod([(cx + s * 62, 1590, 29, 5), (cx + s * 40, 1640, 29, 5), (cx, 1655, 29, 5)], 1.5)
    slab(98, 1714, 1690, .032)
    slab(90, 1735, 1708, .028)
    slab(106, 1860, 1732, .034)
    # Its festoon.
    rng = np.random.default_rng(5)
    for s in (-1, 1):
        for i in range(9):
            t = i / 8
            lump(cx + s * (8 + 112 * t), 1205 + 150 * math.sin(math.pi * t * .62) + 7 * (-1) ** i, 36, 15 + 9 * t, 13 + 7 * t, 10, 2)
        lump(cx + s * 112, 1330, 38, 30, 28, 13, 3)
    for i in range(16):
        t = i / 15
        lump(cx + (-1) ** i * 15 * math.sin(math.pi * (t * .8 + .15)), 1205 + 220 * t, 36 + 3 * (i % 3), 19 * (.6 + .6 * math.sin(math.pi * (t * .8 + .15))), 18, 10, 2)
    # Laurel wreath against the foot.
    wx, wy = 945, 1665
    for i in range(26):
        a = math.tau * i / 26
        for q in (-1, 0, 1):
            x, y = wx + (116 + 9 * q) * math.cos(a), wy + (134 + 9 * q) * math.sin(a)
            b = a + math.pi / 2 - q * .62
            rod([(x, y, 20, 6), (x + 26 * math.cos(b), y + 26 * math.sin(b), 27 + 5 * (q == 0), 12), (x + 58 * math.cos(b), y + 58 * math.sin(b), 27, 2.5)], .8, .5, n=3)
    rod([(wx + 116 * math.cos(a), wy + 134 * math.sin(a), 15, 9) for a in np.linspace(0, math.tau, 25)], 3, n=2)

    # ---- Honour, on the left ----
    lump(345, 560, 20, 118, 135, 30, 30)                 # chest
    lump(330, 720, 18, 98, 120, 26, 40)
    lump(300, 930, 20, 150, 130, 34, 50)                 # hips
    rod([(250, 960, 22, 112), (245, 1250, 22, 100), (235, 1550, 18, 82), (250, 1800, 14, 70)], 40, .46)     # standing leg
    rod([(205, 930, 14, 70), (178, 1200, 14, 74), (182, 1500, 13, 70), (190, 1840, 11, 60)], 40, .55)
    rod([(330, 1000, 30, 80), (320, 1250, 30, 86), (300, 1500, 24, 80), (290, 1760, 17, 72)], 40, .50)
    rod([(395, 980, 24, 105), (500, 1130, 32, 96), (545, 1230, 38, 82)], 40, .55)                           # raised thigh
    rod([(545, 1230, 38, 78), (515, 1400, 32, 66), (470, 1560, 27, 50), (455, 1650, 25, 34)], 30, .60)
    lump(300, 590, 45, 50, 48, 14, 22)
    lump(420, 585, 45, 48, 46, 14, 22)
    rod([(335, 395, 26, 48), (335, 480, 24, 54)], 22)    # neck
    lump(335, 520, 24, 135, 50, 20, 40)
    # Far arm, reaching up to the palm.
    rod([(445, 520, 20, 40), (500, 400, 18, 33), (575, 345, 17, 28), (630, 325, 18, 22)], 12)
    lump(648, 320, 20, 26, 20, 11, 8)
    for i in range(4):
        rod([(652, 306 + i * 12, 24, 7), (676, 300 + i * 13, 24, 6), (682, 312 + i * 12, 20, 5)], 2, n=3)
    # Near arm, bent, with the stylus.
    rod([(215, 520, 34, 58), (238, 620, 42, 58), (310, 690, 50, 47)], 16)
    rod([(310, 690, 50, 42), (420, 660, 54, 38), (490, 595, 52, 29)], 10)
    lump(516, 565, 50, 27, 25, 13, 8)
    for i in range(4):
        rod([(520, 545 + i * 13, 58, 8), (546, 538 + i * 13, 56, 7), (548, 556 + i * 12, 48, 6)], 2, n=3)
    rod([(545, 610, 52, 7), (585, 420, 38, 8), (640, 240, 25, 8)], 2)
    lump(640, 246, 26, 12, 14, 8, 3)
    # Head, three-quarter face to the right.
    lump(322, 292, 30, 84, 92, 34, 6)
    lump(362, 318, 38, 60, 78, 26, 14)
    lump(386, 270, 44, 32, 34, 14, 18)                   # brow
    lump(392, 352, 44, 30, 46, 13, 24)                   # front of the face
    rod([(410, 290, 51, 6), (421, 316, 54, 7), (428, 336, 55, 9)], 9)                                       # nose
    lump(416, 341, 52, 13, 9, 7, 6)
    rod([(396, 370, 55, 5), (416, 368, 53, 5)], 4)
    rod([(398, 382, 54, 6), (414, 381, 52, 5)], 4)
    lump(396, 404, 45, 24, 20, 13, 18)                   # chin
    lump(352, 366, 46, 34, 36, 14, 24)                   # cheek
    lump(384, 304, 61, 19, 11, 6, 8, cut=True)
    lump(383, 305, 53, 12, 7, 5, 2)
    rod([(364, 293, 56, 4), (386, 286, 58, 4), (405, 291, 57, 3)], 6)
    rod([(396, 376, 61, 2.4), (416, 374, 58, 2.4)], 2, cut=True)
    for i in range(9):                                   # waved hair, drawn back to a knot
        t = i / 8
        rod([(402 - 26 * t, 238 + 14 * t - 30 * math.sin(math.pi * t), 50 + 8 * math.sin(math.pi * t), 9), (345 - 48 * t, 206 + 74 * t, 52 + 13 * math.sin(math.pi * t * .8 + .3), 13), (280 - 30 * t, 236 + 76 * t, 48 + 9 * math.sin(math.pi * t), 12), (228, 296 + 26 * t, 42, 9)], 3)
    lump(222, 322, 30, 44, 50, 22, 8)
    for i in range(4):
        rod([(192 + i * 14, 292, 44, 8), (200 + i * 15, 322, 52, 9), (208 + i * 12, 356, 42, 7)], 3)
    # Bodice and sleeve.
    folds([[(172, 560, 44), (205, 640, 52), (262, 720, 46)], [(190, 610, 44), (225, 690, 50), (282, 760, 40)], [(170, 660, 36), (205, 740, 42), (262, 790, 36)],
           [(268, 520, 46), (300, 640, 56), (330, 760, 44)], [(350, 520, 44), (352, 640, 50), (345, 770, 44)], [(430, 500, 40), (400, 640, 46), (375, 770, 42)],
           [(232, 488, 40), (250, 540, 52), (262, 620, 54)]], 9)
    # Girdle knotted at the hip.
    for i in range(4):
        rod([(152, 850 + i * 24, 34, 13), (250, 815 + i * 31, 50, 15), (350, 868 + i * 26, 56, 14), (412, 925 + i * 13, 54, 11)], 5)
    for i, (a, b) in enumerate(((0, 40), (60, 36), (120, 42), (190, 38), (250, 34), (310, 40))):
        c = math.radians(a)
        rod([(400, 940, 56, 12), (400 + b * math.cos(c), 940 + b * math.sin(c), 64, 13), (400 + b * 1.5 * math.cos(c + .7), 940 + b * 1.3 * math.sin(c + .7), 54, 8)], 4)
    # Skirt. Long folds down the standing leg, curved ones slung from the raised knee.
    folds([[(165, 940, 34), (150, 1200, 38), (158, 1500, 34), (170, 1810, 26)], [(205, 960, 44), (188, 1220, 50), (188, 1520, 44), (205, 1820, 32)],
           [(262, 990, 50), (230, 1230, 56), (222, 1500, 50), (236, 1790, 38)], [(322, 1010, 54), (285, 1220, 60), (262, 1470, 54), (270, 1740, 42)],
           [(362, 1020, 58), (340, 1200, 60), (322, 1420, 52), (320, 1640, 44)], [(384, 1010, 60), (386, 1250, 58), (380, 1500, 48), (372, 1690, 40)]], 13)
    folds([[(405, 1010, 62), (450, 1130, 68), (520, 1200, 68)], [(400, 1050, 60), (425, 1220, 68), (500, 1290, 66), (585, 1260, 54)],
           [(396, 1130, 58), (415, 1310, 62), (490, 1375, 60), (572, 1320, 50)], [(398, 1230, 54), (420, 1420, 56), (490, 1460, 52), (555, 1400, 46)],
           [(398, 1350, 50), (420, 1520, 50), (480, 1540, 46), (535, 1480, 42)], [(470, 990, 52), (540, 1070, 58), (592, 1160, 50)]], 12)
    for i in range(6):                                   # hem
        rod([(180 + i * 34, 1770, 28, 14), (172 + i * 37, 1825, 32, 18), (165 + i * 38, 1862, 26, 13)], 5)
    # Bare shin and foot on the globe.
    rod([(462, 1560, 36, 32), (452, 1650, 36, 25), (466, 1690, 36, 26), (520, 1702, 36, 21), (566, 1718, 33, 13)], 8)
    lump(484, 1800, 18, 104, 98, 46, 2)
    rod([(300, 1846, 20, 22), (350, 1852, 24, 18), (376, 1858, 22, 12)], 5)

    # ---- Glory, on the right ----
    lump(1170, 500, 20, 116, 125, 30, 30)
    lump(1150, 700, 18, 96, 130, 26, 40)
    lump(1170, 890, 20, 140, 135, 34, 50)
    rod([(1125, 900, 24, 112), (1085, 1120, 30, 104), (1120, 1330, 32, 92), (1240, 1540, 26, 74), (1330, 1680, 20, 52)], 40, .50)
    rod([(1240, 900, 20, 98), (1262, 1150, 22, 92), (1262, 1360, 22, 76), (1215, 1560, 18, 56), (1212, 1730, 17, 30)], 40, .50)
    rod([(1320, 860, 14, 62), (1330, 1100, 14, 60), (1318, 1380, 12, 52)], 40, .5)
    rod([(1190, 900, 26, 110), (1185, 1150, 28, 108), (1200, 1380, 26, 92), (1270, 1560, 22, 74)], 40, .45)
    rod([(1128, 310, 26, 46), (1140, 400, 24, 54)], 22)
    lump(1168, 430, 22, 124, 48, 20, 40)
    lump(1110, 520, 44, 46, 46, 14, 22)
    lump(1215, 520, 44, 46, 46, 14, 22)
    # Far arm, raised to the ribbon.
    rod([(1072, 440, 19, 40), (1010, 340, 17, 32), (930, 290, 16, 27), (850, 250, 17, 22), (790, 212, 18, 18)], 12)
    lump(770, 204, 20, 24, 17, 10, 8)
    for i in range(4):
        rod([(766, 192 + i * 9, 24, 6), (738, 184 + i * 11, 24, 6), (724, 190 + i * 11, 20, 4)], 2, n=3)
    # Near arm in a full sleeve, its hand on the case.
    rod([(1275, 470, 34, 60), (1300, 590, 42, 72), (1262, 672, 48, 58)], 18)
    rod([(1262, 660, 50, 46), (1160, 595, 55, 38), (1068, 545, 55, 29)], 10)
    lump(1034, 526, 54, 28, 23, 13, 8)
    for i in range(4):
        rod([(1026, 502 + i * 14, 60, 8), (994, 494 + i * 15, 58, 8), (976, 502 + i * 15, 50, 6)], 2, n=3)
    # Head in profile to the left.
    lump(1122, 205, 30, 84, 90, 34, 6)
    lump(1084, 230, 38, 58, 76, 26, 14)
    lump(1062, 182, 44, 30, 34, 14, 18)
    lump(1056, 264, 44, 30, 46, 13, 24)
    rod([(1038, 202, 50, 6), (1027, 228, 53, 7), (1020, 248, 54, 9)], 9)
    lump(1032, 253, 51, 13, 9, 7, 6)
    rod([(1052, 282, 54, 5), (1032, 280, 52, 5)], 4)
    rod([(1050, 294, 53, 6), (1034, 293, 51, 5)], 4)
    lump(1052, 316, 45, 24, 20, 13, 18)
    lump(1096, 278, 46, 34, 36, 14, 24)
    lump(1064, 216, 61, 19, 11, 6, 8, cut=True)
    lump(1065, 217, 53, 12, 7, 5, 2)
    rod([(1084, 205, 56, 4), (1062, 198, 58, 4), (1043, 203, 57, 3)], 6)
    rod([(1052, 288, 60, 2.4), (1032, 286, 57, 2.4)], 2, cut=True)
    for i in range(9):
        t = i / 8
        rod([(1044 + 26 * t, 150 + 16 * t - 26 * math.sin(math.pi * t), 50 + 8 * math.sin(math.pi * t), 9), (1100 + 48 * t, 119 + 74 * t, 52 + 13 * math.sin(math.pi * t * .8 + .3), 13), (1164 + 30 * t, 149 + 76 * t, 48 + 9 * math.sin(math.pi * t), 12), (1214, 208 + 26 * t, 42, 9)], 3)
    lump(1206, 232, 30, 40, 46, 22, 8)
    for i in range(4):
        rod([(1180 + i * 14, 204, 44, 8), (1186 + i * 15, 234, 52, 9), (1190 + i * 12, 264, 42, 7)], 3)
    # Bodice, with the overfold that hangs at the waist.
    folds([[(1070, 440, 42), (1100, 560, 54), (1080, 680, 42)], [(1130, 440, 42), (1150, 580, 54), (1120, 740, 44)], [(1190, 440, 42), (1185, 600, 52), (1140, 780, 46)],
           [(1245, 430, 42), (1210, 540, 54), (1200, 640, 56)], [(1310, 500, 50), (1322, 590, 54), (1290, 670, 52)], [(1270, 480, 54), (1278, 570, 62), (1262, 650, 58)],
           [(1236, 520, 56), (1246, 590, 62), (1236, 640, 58)]], 9)
    folds([[(1028, 640, 40), (1070, 760, 50), (1160, 740, 52), (1240, 690, 48)], [(1024, 700, 42), (1064, 820, 52), (1160, 790, 54), (1240, 730, 46)],
           [(1022, 770, 42), (1062, 872, 52), (1130, 860, 54), (1190, 800, 50)]], 11)
    for i in range(5):
        rod([(1080 + i * 14, 880, 50, 9), (1078 + i * 16, 930, 56, 12), (1086 + i * 12, 962, 48, 7)], 4)
    # Skirt, twisted by the crossed legs.
    folds([[(1035, 930, 40), (1010, 1130, 46), (1052, 1330, 50), (1165, 1530, 42)], [(1088, 960, 50), (1062, 1140, 58), (1098, 1320, 60), (1200, 1500, 48)],
           [(1145, 960, 54), (1128, 1140, 62), (1160, 1300, 60), (1252, 1470, 48)], [(1200, 900, 52), (1182, 1100, 58), (1200, 1260, 54)],
           [(1246, 860, 50), (1238, 1080, 54), (1236, 1300, 46)], [(1290, 850, 44), (1292, 1080, 46), (1288, 1320, 38)], [(1330, 860, 36), (1336, 1090, 36), (1322, 1350, 30)]], 13)
    folds([[(1085, 1400, 46), (1130, 1520, 48), (1230, 1610, 44), (1350, 1600, 32)], [(1075, 1440, 42), (1130, 1580, 44), (1235, 1660, 40), (1365, 1630, 28)],
           [(1180, 1400, 48), (1240, 1500, 48), (1340, 1530, 34)], [(1230, 1350, 46), (1290, 1430, 44), (1356, 1450, 30)]], 12)
    for x in (1222, 1330):                               # feet
        rod([(x + 6, 1670, 24, 26), (x + 4, 1735, 25, 24)], 10)
        rod([(x + 8, 1752, 25, 26), (x - 22, 1772, 25, 25), (x - 56, 1788, 21, 15)], 12, .8)
    return f.mesh("HonourAndGlory", triangles, .0)


# --- The surround of the panel ----------------------------------------------------------

def L(x, y):
    """Pixel of the enlarged arch to metres: x from the centre line, y above the arch's springing."""
    return (x - 868) / 1128 * .985, (1000 - .137 * (x - 868) - y) / 1128 * .985


def lunette(radius, triangles=15000):
    """Carving in the head of the arch: broken scroll pediment, shell, mask, festoons and ribbons.
    Traced on its right half, then mirrored. Origin at the middle of the springing line."""
    r = radius
    f = Field((-r, -.002, -.006), (r, r, .062), .00165)

    def at(x, y, z=.0):
        return (*L(x, y), z)

    # Scroll that rises from the outer rosette, sweeps in and curls beside the shell.
    line = [L(*p) for p in ((1330, 905), (1230, 905), (1150, 870), (1085, 780), (1030, 715), (960, 695), (898, 720), (868, 780), (880, 840), (935, 872), (990, 856))]
    s = smooth(line, 8)
    f.limb([(x, y, .010, .0245 - .010 * max(0, i / len(s) - .55)) for i, (x, y) in enumerate(s)], .002, blade=((0, 0, 1), .55))
    for q in (-1, 1):
        edge = []
        for i, p in enumerate(s):
            d = s[min(i + 1, len(s) - 1)] - s[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            w = (.0245 - .010 * max(0, i / len(s) - .55)) * .92
            edge.append((p[0] - d[1] * q * w, p[1] + d[0] * q * w, .021, .0038))
        f.limb(edge, .001)
    lens = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.array(s), axis=0), axis=1))]
    for q in np.arange(.018, lens[-1] * .70, .0205):     # flutes across the band
        i = int(np.searchsorted(lens, q))
        d = s[min(i + 1, len(s) - 1)] - s[i - 1]
        d /= np.linalg.norm(d)
        p = s[i]
        f.limb([(p[0] - d[1] * w, p[1] + d[0] * w, 0.0245, .0058) for w in (-.0125, .0125)], .001, cut=True)
    for (x, y), size in ((L(945, 790), .034), (L(1340, 852), .031)):
        f.limb([(x + size * math.cos(a), y + size * math.sin(a), .020, .0042) for a in np.linspace(0, math.tau, 33)], .001)
        f.ball((x, y, .008), (size, size, .012), .001)
        rosette(f, (x, y, .018), size * .78, 8, .30)
    # Festoon from the crown to the side, and a short drop at the springing.
    festoon(f, [(*L(975, 470), .55), (*L(1010, 575), .85), (*L(1120, 690), 1.15), (*L(1230, 755), 1.1), (*L(1350, 740), .8), (*L(1440, 690), .5)], .036, 4, z=.002)
    festoon(f, [(*L(1455, 745), .5), (*L(1440, 840), .95), (*L(1445, 905), .9)], .031, 7, z=.002)
    ribbon(f, [at(965, 440, .012), at(1040, 432, .018), at(1100, 480, .010), at(1165, 440, .018), at(1210, 475, .012), at(1160, 560, .016), at(1215, 560, .010), at(1290, 520, .008)], .0115)
    # Half of the bunch under the keystone, the shell, the mask and its leaves.
    rng = np.random.default_rng(9)
    for i in range(12):
        fruit(f, rng, (rng.uniform(0, .052), L(868, 520)[1] + rng.uniform(-.045, .035), .014), rng.uniform(.011, .017), [0, 2, 4][i % 3])
    sx, sy = 0, L(868, 748)[1]
    for i in range(6):
        a = math.radians(90 - 17 * i)
        f.limb([(sx + .012 * math.cos(a), sy + .012 * math.sin(a), .020, .004), (sx + .068 * math.cos(a), sy + .080 * math.sin(a), .032, .0098), (sx + .096 * math.cos(a), sy + .116 * math.sin(a), .018, .0098)], .0006)
    acanthus(f, [at(885, 905, .014), at(940, 935, .020), at(1000, 930, .022), at(1050, 880, .016), at(1010, 850, .010)], .036, 6)
    acanthus(f, [at(880, 960, .012), at(960, 985, .018), at(1050, 975, .016), at(1130, 960, .008)], .030, 5)
    f.mirror()
    my = L(868, 900)[1]
    f.ball((0, my, .020), (.032, .045, .026), .004)      # mask
    f.ball((0, my - .005, .045), (.0080, .015, .010), .004)
    for s_ in (-1, 1):
        f.ball((s_ * .0135, my + .008, .046), (.0085, .0052, .006), .002, cut=True)
        f.limb([(s_ * .004, my + .018, .046, .0035), (s_ * .022, my + .017, .040, .0035)], .003)
        f.limb([(s_ * .002, my - .026, .044, .0038), (s_ * .016, my - .032, .038, .0035), (s_ * .030, my - .026, .028, .002)], .002)
    acanthus(f, [(0, my - .036, .034), (0, my - .058, .030), (0, my - .084, .016)], .030, 4)
    # Keep to the arch.
    x = f.lo[0] + f.step * np.arange(f.n[0])
    y = f.lo[1] + f.step * np.arange(f.n[1])
    f.d = np.maximum(f.d, (np.hypot(x[:, None], y[None]) - r + .002)[..., None].astype(np.float32))
    return f.mesh("Lunette", triangles, 0)


def spandrel(width, height, radius, triangles=9000):
    """Scrolling foliage right of an arch. Origin at the arch's centre: covers x from 0 to
    width and y up to height, outside the radius."""
    f = Field((0, -.16, -.006), (width + .004, height + .004, .044), .0017)
    at = lambda x, y: L(x, y)
    fl = [(at(1640, 130), .050), (at(1520, 175), .036), (at(1330, 115), .030)]
    volute(f, at(1500, 150), .108, 1.35, math.radians(-70), 1, .0095, .010, tail=[at(1590, 420), at(1505, 300)])
    volute(f, at(1325, 125), .066, 1.3, math.radians(-120), 1, .0075, .009, tail=[at(1480, 265), at(1390, 200)])
    for p, size in fl:
        rosette(f, (*p, .008), size, 7, .42)
    for (x, y), way, ln in ((at(1240, 118), 176, .125), (at(1255, 105), 158, .085), (at(1250, 135), 196, .070), (at(1420, 60), 120, .07), (at(1560, 60), 60, .06), (at(1690, 250), 65, .07),
                            (at(1600, 300), 215, .075), (at(1450, 250), 240, .06), (at(1700, 330), 120, .06), (at(1410, 150), 200, .05), (at(1580, 260), 20, .06), (at(1380, 60), 35, .05)):
        acanthus(f, [(x + ln * t * math.cos(math.radians(way + 26 * t)), y + ln * t * math.sin(math.radians(way + 26 * t)), .006 + .014 * math.sin(math.pi * t)) for t in (0, .33, .66, 1)], ln * .42, 5)
    f.limb(smooth([(*at(1235, 125), .006, .010), (*at(1330, 178), .010, .008), (*at(1400, 205), .010, .008), (*at(1480, 280), .010, .009), (*at(1590, 430), .008, .010)], 5), .002)
    for cx, cy, q, n0, n1 in ((1500, 150, .108, -60, 250), (1325, 125, .066, -60, 190)):
        (x, y), step = at(cx, cy), 38 if q > .1 else 52
        for a in range(n0, n1, step):
            b = math.radians(a)
            way, ln = a + 62, q * .72
            acanthus(f, [(x + q * math.cos(b) + ln * t * math.cos(math.radians(way + 34 * t)), y + q * math.sin(b) + ln * t * math.sin(math.radians(way + 34 * t)), .006 + .013 * math.sin(math.pi * t)) for t in (0, .33, .66, 1)], ln * .44, 4)
    festoon(f, [(*at(1500, 235), .6), (*at(1580, 340), 1.05), (*at(1660, 440), 1.1), (*at(1700, 560), .8), (*at(1715, 690), .45)], .036, 6)
    x = f.lo[0] + f.step * np.arange(f.n[0])
    y = f.lo[1] + f.step * np.arange(f.n[1])
    f.d = np.maximum(f.d, (radius + .004 - np.hypot(x[:, None], y[None]))[..., None].astype(np.float32))
    f.d = np.maximum(f.d, np.maximum(x[:, None] - width, y[None] - height)[..., None].astype(np.float32))
    return f.mesh("Spandrel", triangles, 0)


def pier_capital(width, height, depth, triangles=3600):
    """Capital of the arch's piers: scrolls, a grotesque mask and leaves. Bottom at y = 0."""
    w = width / 2
    f = Field((-w - .040, -.002, -.006), (w + .040, height + .002, depth + .050), .0014)
    f.block((-w, 0, 0), (w, height * .86, depth), .001)
    f.block((-w - .024, height * .87, 0), (w + .024, height, depth + .026), .001)
    f.block((-w - .014, height * .80, 0), (w + .014, height * .88, depth + .016), .001)
    for s in (-1, 1):
        volute(f, (s * w * .88, height * .66), .030, 1.4, math.pi / 2, -s, .0072, depth + .004, tail=[(s * w * .1, height * .74)])
        acanthus(f, [(s * w * .22, height * .12, depth), (s * w * .58, height * .22, depth + .010), (s * w * .92, height * .40, depth + .014), (s * w * 1.05, height * .48, depth + .006)], .034, 5)
        acanthus(f, [(s * w * .15, height * .60, depth + .006), (s * w * .5, height * .54, depth + .012), (s * w * .9, height * .46, depth + .008)], .022, 4)
    y = height * .42
    f.ball((0, y, depth), (.026, .036, .024), .004)
    f.ball((0, y - .006, depth + .023), (.007, .011, .009), .004)
    for s in (-1, 1):
        f.ball((s * .0105, y + .006, depth + .024), (.0068, .0045, .005), .002, cut=True)
        f.limb([(s * .002, y + .013, depth + .025, .003), (s * .019, y + .018, depth + .018, .003)], .002)
        f.limb([(0, y - .020, depth + .022, .003), (s * .016, y - .017, depth + .017, .003)], .002)
    acanthus(f, [(0, y - .026, depth + .016), (0, y - .046, depth + .014), (0, y - .064, depth + .004)], .024, 4)
    rosette(f, (0, height * .84, depth + .012), .019, 6, .5)
    return f.mesh("PierCapital", triangles, 0)


def G(x, y):
    """Pixel of the enlarged griffin frieze to metres: x from the centre, y above its plinth."""
    return (x - 958) / 1692 * .985, (482 - .058 * (x - 958) - y) / 1692 * .985


def griffins(triangles=15000):
    """Two seated griffins, a scrolled shield and fruit, under the panel's sill.
    Traced on the right half, then mirrored. Origin at the middle of the plinth's top."""
    f = Field((-.545, -.004, -.006), (.545, .232, .072), .0016)

    def rod(pts, k=.004, flat=None, cut=False, n=5):
        pts = [(*G(x, y), z / 1000, r / 1000) for x, y, z, r in pts]
        f.limb(smooth(pts, n), k, cut, ((0, 0, 1), flat) if flat else None)

    def lump(x, y, z, rx, ry, rz, k=.008, turn=0, cut=False):
        f.ball((*G(x, y), z / 1000), (rx / 1000, ry / 1000, rz / 1000), k, rotation(0, 0, turn), cut)

    # Body, haunch, forelegs and neck.
    lump(1740, 300, 20, 36, 46, 24, .012, 20)
    lump(1690, 330, 18, 40, 38, 22, .014)
    lump(1660, 380, 22, 42, 36, 26, .008)
    rod([(1640, 395, 26, 24), (1700, 420, 30, 14), (1740, 428, 28, 10)], .006)
    rod([(1790, 290, 28, 21), (1788, 360, 30, 15), (1782, 410, 30, 12), (1812, 420, 32, 11)], .006)
    rod([(1770, 280, 16, 20), (1762, 360, 16, 14), (1758, 415, 16, 12)], .006)
    rod([(1785, 240, 24, 32), (1795, 170, 24, 25), (1800, 110, 25, 21)], .010)
    lump(1805, 82, 27, 24, 19, 17, .006)
    rod([(1822, 72, 30, 10), (1862, 72, 30, 8), (1872, 86, 28, 4)], .004)                 # beak
    lump(1822, 74, 45, 5, 4, 4, .001, cut=True)
    rod([(1790, 66, 26, 7), (1772, 42, 24, 3)], .003)                                      # ear
    rng = np.random.default_rng(2)
    for i in range(44):                                                                    # feathers on the breast
        t = rng.uniform(0, 1)
        x, y = 1800 - 20 * t + rng.uniform(-42, 42), 110 + 200 * t
        gx, gy = G(x, y)
        leaf(f, (gx, gy), -95 + rng.uniform(-20, 20), .020, .0062, .040 + .004 * math.cos((x - 1795) / 20), .004, k=.0006, rib=False)
    # Wing, raised behind.
    lead = smooth([(1720, 285), (1705, 190), (1690, 110), (1655, 62)], 8)
    for row, (count, ln, z) in enumerate(((12, 335, 13), (10, 215, 19), (8, 120, 25))):
        for i in range(count):
            t = i / (count - 1)
            x, y = lead[int(t * (len(lead) - 1))]
            a = math.radians(202 - 30 * t)
            q = ln * (.42 + .58 * t)
            rod([(x, y, z, 5), (x + q * .5 * math.cos(a), y - q * .5 * math.sin(a) * .9 - 14, z + 2, 13), (x + q * math.cos(a), y - q * math.sin(a) * .9, z - 2, 6)], .0008, .4, n=4)
    rod([(x, y, 26, 9) for x, y in lead[::4]], .004)
    # Tail, whipping up to a tuft.
    rod([(1610, 425, 14, 7), (1500, 432, 14, 7), (1455, 395, 14, 6.5), (1495, 340, 14, 6), (1560, 280, 14, 5.5), (1540, 232, 14, 5), (1500, 240, 14, 5)], .002)
    for w in (150, 175, 200, 225):
        leaf(f, G(1505, 245), w, .060, .009, .010, .008, .4, .001, False)
    # Fruit hung between tail and shield.
    festoon(f, [(*G(1230, 205), .5), (*G(1290, 300), 1.0), (*G(1370, 385), 1.15), (*G(1480, 420), .8), (*G(1570, 415), .5)], .036, 5)
    # Half the shield.
    edge = smooth([G(958, 118), G(1040, 122), G(1105, 118), G(1160, 160), G(1172, 260), G(1140, 370), G(1070, 440), G(958, 452)], 7)
    f.limb([(x, y, .012, .0215) for x, y in edge], .002, blade=((0, 0, 1), .8))
    for q in (-1, 1):
        rim = []
        for i, p in enumerate(edge):
            d = edge[min(i + 1, len(edge) - 1)] - edge[max(i - 1, 0)]
            d /= np.linalg.norm(d)
            rim.append((p[0] - d[1] * q * .020, p[1] + d[0] * q * .020, .024, .0036))
        f.limb(rim, .001)
    for i in range(8, len(edge) - 6, 3):
        d = edge[i + 1] - edge[i - 1]
        d /= np.linalg.norm(d)
        f.limb([(edge[i][0] - d[1] * w, edge[i][1] + d[0] * w, .032, .0036) for w in (-.012, .012)], .001, cut=True)
    volute(f, G(1058, 140), .027, 1.4, math.pi, -1, .0060, .026)
    volute(f, G(1035, 440), .021, 1.3, 0, -1, .0055, .024)
    lump(958, 290, 2, 118, 92, 13, .002)
    f.mirror()
    # Lion mask at its head.
    mx, my = 0, G(958, 218)[1]
    f.ball((0, my, .024), (.036, .033, .022), .006)
    f.ball((0, my - .010, .045), (.017, .012, .010), .005)
    f.ball((0, my - .002, .050), (.0075, .0055, .006), .003)
    for s in (-1, 1):
        f.ball((s * .015, my + .006, .046), (.0065, .0042, .006), .002, cut=True)
        f.limb([(s * .005, my + .013, .045, .0035), (s * .024, my + .015, .038, .0035)], .003)
        f.limb([(0, my - .020, .050, .0022), (s * .014, my - .022, .044, .0022)], .0015, cut=True)
        for a in (20, 60, 100, 140, -20, -60):
            b = math.radians(90 - s * a)
            leaf(f, (.026 * math.cos(b), my + .024 * math.sin(b)), math.degrees(b), .032, .009, .026, .008, .3 * s, .001, False)
    return f.mesh("Griffins", triangles, 0)


def low_festoon(half, triangles=9000):
    """Fruit slung across the plinth under the griffins. Origin at its highest points' level."""
    f = Field((-half - .03, -.125, -.006), (half + .03, .024, .056), .0016)
    festoon(f, [(-half, 0, .40), (-half * .7, -.038, .70), (-half * .35, -.066, 1.0), (0, -.076, 1.15), (half * .35, -.066, 1.0), (half * .7, -.038, .70), (half, 0, .40)], .042, 8)
    return f.mesh("LowFestoon", triangles, 0)


def eggs(length, height, triangles=300):
    """One repeat of egg and dart, from x = 0, centred on y = 0."""
    f = Field((-.004, -height * .56, -.004), (length + .004, height * .56, height * .62), height / 30)
    c = length / 2
    f.ball((c, height * .06, 0), (length * .27, height * .46, height * .44), .001)
    f.limb([(c + length * .38 * math.cos(a), height * .10 + height * .50 * math.sin(a), height * .10, height * .075) for a in np.linspace(math.pi * .92, math.pi * 2.08, 17)], .001)
    for x in (0, length):
        f.limb([(x, height * .5, height * .12, height * .06), (x, -height * .5, height * .08, height * .03)], .001)
    f.block((-1, -1, -1), (0, 1, 1), 0, True, 0)
    f.block((length, -1, -1), (length + 1, 1, 1), 0, True, 0)
    return f.mesh("Eggs", triangles, 0, 0)
