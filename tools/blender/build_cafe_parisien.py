"""Build and light the Cafe Parisien, B-Deck starboard, aft.

Local origin: ship (11.55, 12.10, 36.07), on the B-Deck floor. +X is the sea
side and -Z the bow. The visitor enters at the forward end. Layout follows
Robert Welch's March 1912 photograph. The 4.7 x 24.8 m size is an estimate.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_cafe_parisien.py [-- --quick]
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish

HX, HZ = 2.35, 12.4
CEIL, LOW, SPLIT = 2.52, 2.30, -.95      # main ceiling, inner bay, dividing beam in X
BAYS, PITCH = 16, 1.55
SILL, HEAD, HALF = .72, 2.12, .60
bay_z = lambda i: -HZ + PITCH * (i + .5)

WHITE, PLANK, BASE = "Room_White", "Room_Plank", "Room_Ink"
D_WHITE, WICKER, CANE, IVY, STEM = "RoomV_White", "RoomV_Wicker", "RoomV_Cane", "RoomV_Ivy", "RoomV_Stem"
BRASS, SILVER, CHINA, LINEN, TOP, FRUIT = "RoomV_Brass", "RoomV_Silver", "RoomV_China", "RoomV_Linen", "RoomV_TableTop", "RoomV_Fruit"
BULB, PANE, INNER = "Lamp_Globe", "WindowGlass", "Restaurant_Glass"

k = Kit(1912)
rng = k.rng


def wicker_texture():
    """Over-and-under rattan weave with matching relief, one 60 mm repeat."""
    n, cells = 512, 8
    y, x = np.mgrid[0:n, 0:n] / n * cells
    cx, cy = np.floor(x), np.floor(y)
    fx, fy = x - cx - .5, y - cy - .5
    over = (cx + cy) % 2 == 0
    strand = lambda along, across: np.sqrt(np.clip(1 - (across / .47) ** 2, 0, 1)) * (.62 + .38 * np.cos(along * math.pi))
    height = np.where(over, strand(fx, fy), strand(fy, fx))
    under = np.where(over, strand(fy, fx), strand(fx, fy)) * .35
    height = np.maximum(height, under)
    fibre = np.where(over, np.sin(fy * 60) * .5, np.sin(fx * 60) * .5) * .03
    tone = (.32 + .68 * height ** .7 + fibre)[..., None] * np.array([.86, .70, .47])
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 5
    normal = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    normal = normal / np.linalg.norm(normal, axis=2, keepdims=True) * .5 + .5
    for name, data, space in (("wicker_albedo", tone, "sRGB"), ("wicker_normal", normal, "Non-Color")):
        img = bpy.data.images.new(name, n, n, alpha=False)
        img.colorspace_settings.name = space
        px = np.ones((n, n, 4), np.float32)
        px[..., :3] = np.clip(data, 0, 1)
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw = os.path.join(ROOT, "textures", name + ".png")
        img.file_format = "PNG"
        img.save()


# --- Trellis and joinery ------------------------------------------------------------

def clip(p, d, poly):
    """Part of the line p + t d inside a convex polygon."""
    lo, hi = -1e9, 1e9
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        nx, ny = -(b[1] - a[1]), b[0] - a[0]
        dist, rate = (p[0] - a[0]) * nx + (p[1] - a[1]) * ny, d[0] * nx + d[1] * ny
        if abs(rate) < 1e-9:
            if dist < 0:
                return None
        elif rate > 0:
            lo = max(lo, -dist / rate)
        else:
            hi = min(hi, -dist / rate)
    return (lo, hi) if hi - lo > .03 else None


def lath(f, a, b, d, w=.011, t=.007, mat=D_WHITE):
    k.sweep(mat, [f.at(*a, d), f.at(*b, d)], [(-w, 0), (-w, t), (w, t), (w, 0)], f.n, step=.2)


def trellis(f, poly, pitch=.17, d=0.0, angles=(45, 135), w=.011):
    """Two crossed layers of flat laths inside a convex outline (anticlockwise)."""
    cu, cv = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
    reach = max(math.hypot(p[0] - cu, p[1] - cv) for p in poly)
    for layer, ang in enumerate(angles):
        dx, dy = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        count = int(reach / pitch) + 1
        for i in range(-count, count + 1):
            p = (cu - dy * i * pitch, cv + dx * i * pitch)
            span = clip(p, (dx, dy), poly)
            if span:
                lath(f, (p[0] + dx * span[0], p[1] + dy * span[0]), (p[0] + dx * span[1], p[1] + dy * span[1]), d + layer * .007, w)


def rounded(u0, u1, v0, v1, r, n=7):
    """Rectangle with rounded upper corners, anticlockwise from lower left."""
    pts = [(u0, v0), (u1, v0)]
    pts += [(u1 - r + r * math.cos(a), v1 - r + r * math.sin(a)) for a in [i * math.pi / 2 / n for i in range(n + 1)]]
    pts += [(u0 + r + r * math.cos(a), v1 - r + r * math.sin(a)) for a in [math.pi / 2 + i * math.pi / 2 / n for i in range(n + 1)]]
    return pts


BAND = [(-.03, 0), (-.03, .022), (-.012, .034), (.012, .034), (.028, .018), (.028, 0)]


def rings(f, u0, u1, v, r=.072):
    """Interlaced-ring frieze between two fillets."""
    n = max(2, round((u1 - u0 - 2 * r) / (r * 1.32)))
    for i in range(n + 1):
        c = u0 + r + (u1 - u0 - 2 * r) * i / n
        k.sweep(D_WHITE, [f.at(c + r * math.cos(a), v + r * math.sin(a), .002 + .005 * (i % 2)) for a in [j * math.tau / 20 for j in range(20)]],
                [(-.008, 0), (-.008, .008), (.008, .008), (.008, 0)], f.n, True)
    for s in (-1, 1):
        k.sweep(D_WHITE, [f.at(u0, v + s * (r + .018)), f.at(u1, v + s * (r + .018))], [(-.014, 0), (-.014, .02), (.014, .02), (.014, 0)], f.n, step=.5)


def ivy(f, path, spread=.16, density=70, d=.03):
    """A climbing stem with overlapping five-lobed leaves on real trellis."""
    pts = [f.at(u, v, d) for u, v in path]
    k.tube(STEM, pts, [.007 - .004 * i / len(pts) for i in range(len(pts))], 5)
    total = sum((b - a).length for a, b in zip(pts, pts[1:]))
    lobes = [(0, .02), (.30, -.10), (.52, .16), (.30, .30), (.40, .62), (.14, .56), (0, 1.0), (-.14, .56), (-.40, .62), (-.30, .30), (-.52, .16), (-.30, -.10)]
    for _ in range(int(total * density)):
        i = rng.randrange(len(pts) - 1)
        q = pts[i].lerp(pts[i + 1], rng.random())
        off = abs(rng.gauss(0, 1)) * spread * .5
        ang = rng.random() * math.tau
        q = q + (f.u * math.cos(ang) + f.v * math.sin(ang)) * off + f.n * (rng.random() * .05)
        size = .045 + rng.random() * .05
        tip = (f.v * -(.5 + rng.random()) + f.u * rng.uniform(-.9, .9) + f.n * rng.uniform(.0, .5)).normalized()
        n = (f.n + f.v * rng.uniform(-.1, .5) + f.u * rng.uniform(-.4, .4)).normalized()
        side = tip.cross(n).normalized()
        n = side.cross(tip)
        verts = [q + side * a * size + tip * b * size + n * (-.16 * a * a - .08 * b * b) * size * 2 for a, b in lobes]
        verts.append(q + tip * size * .32 + n * .05 * size)
        shade = rng.random()
        k._store(k.detail, IVY, verts, [(12, j, (j + 1) % 12) for j in range(12)], [[(shade, 0)] * 3] * 12)


# --- Room shell ---------------------------------------------------------------------

def shell():
    # Boards run the length of the room over a dark bed that shows at the seams.
    k.poly(BASE, [V(-HX, -.004, -HZ), V(HX, -.004, -HZ), V(HX, -.004, HZ), V(-HX, -.004, HZ)], UP)
    n = 34
    w = 2 * HX / n
    for i in range(n):
        x = -HX + w * i
        cut = -HZ - rng.random() * 5
        while cut < HZ:
            a, b = max(cut, -HZ), min(cut + 5.2, HZ)
            if b - a > .05:
                k.poly(PLANK, [V(x + .002, 0, a), V(x + w - .002, 0, a), V(x + w - .002, 0, b - .003), V(x + .002, 0, b - .003)], UP, grain=(0, 0, 1))
            cut += 5.2
    down = V(0, -1, 0)
    k.poly(WHITE, [V(SPLIT, CEIL, -HZ), V(HX, CEIL, -HZ), V(HX, CEIL, HZ), V(SPLIT, CEIL, HZ)], down)
    k.poly(WHITE, [V(-HX, LOW, -HZ), V(SPLIT, LOW, -HZ), V(SPLIT, LOW, HZ), V(-HX, LOW, HZ)], down)
    k.poly(WHITE, [V(SPLIT, LOW, -HZ), V(SPLIT, LOW, HZ), V(SPLIT, CEIL, HZ), V(SPLIT, CEIL, -HZ)], (1, 0, 0))
    # The dividing beam and the deep cross beams of the photograph.
    k.box(D_WHITE, (SPLIT, LOW + .01, 0), (.17, .19, 2 * HZ), .02, step=.4)
    k.box(D_WHITE, (SPLIT, LOW - .095, 0), (.11, .03, 2 * HZ), .01, step=.4)
    over = Frame((0, CEIL, 0), (1, 0, 0), (0, -1, 0), V(0, 0, 1))
    under = Frame((0, LOW, 0), (1, 0, 0), (0, -1, 0), V(0, 0, 1))
    for i in range(BAYS + 1):
        z = -HZ + PITCH * i
        z = min(max(z, -HZ + .04), HZ - .04)
        k.box(D_WHITE, ((SPLIT + HX) / 2, CEIL - .07, z), (HX - SPLIT, .14, .09), .014, step=.4)
        k.box(D_WHITE, ((SPLIT + HX) / 2, CEIL - .145, z), (HX - SPLIT, .02, .12), .008, step=.4)
        k.box(D_WHITE, ((-HX + SPLIT) / 2, LOW - .04, z), (SPLIT + HX, .08, .08), .014, step=.4)
    for i in range(BAYS):
        z0, z1 = -HZ + PITCH * i + .06, -HZ + PITCH * (i + 1) - .06
        trellis(over, [(SPLIT + .1, z0), (HX - .02, z0), (HX - .02, z1), (SPLIT + .1, z1)], .19, .012)
        trellis(under, [(-HX + .02, z0), (SPLIT - .1, z0), (SPLIT - .1, z1), (-HX + .02, z1)], .17, .012)
        wheel(.72, bay_z(i))

    # Sea side. u runs forward so that the frame is right-handed looking at the wall.
    f = Frame((HX, 0, 0), (0, 0, 1), (-1, 0, 0))
    k.rect(WHITE, f, -HZ, HZ, 0, SILL)
    k.rect(WHITE, f, -HZ, HZ, HEAD, CEIL)
    k.run(D_WHITE, f, -HZ, HZ, 0, Kit.SKIRTING)
    k.run(D_WHITE, f, -HZ, HZ, SILL - .03, [(0, 0), (0, .06), (.02, .1), (.045, .1), (.05, .05), (.05, 0)])
    edge = -HZ
    for i in range(BAYS):
        c = bay_z(i)
        k.rect(WHITE, f, edge, c - HALF, SILL, HEAD)
        edge = c + HALF
        sea_window(f, c)
        for s, u in ((-1, c - PITCH / 2), (1, c + PITCH / 2)):
            if s == 1 and i < BAYS - 1:
                continue
            u = min(max(u, -HZ + .1), HZ - .1)
            trellis(f, [(u - .1, SILL + .04), (u + .1, SILL + .04), (u + .1, HEAD - .02), (u - .1, HEAD - .02)], .1, .004, w=.008)
            for e in (-.115, .115):
                k.sweep(D_WHITE, [f.at(u + e, SILL + .02), f.at(u + e, HEAD)], [(-.013, 0), (-.013, .024), (.013, .024), (.013, 0)], f.n, step=.4)
        k.panel(f, c - .62, c + .62, .24, SILL - .1, "Room_White")
    k.rect(WHITE, f, edge, HZ, SILL, HEAD)
    rings(f, -HZ + .02, HZ - .02, HEAD + .15)

    inner_wall()
    end_walls()


def sea_window(f, c):
    out = rounded(c - HALF, c + HALF, SILL, HEAD, .16)
    # Fill the wall outside the rounded corners.
    for s in (-1, 1):
        corner = (c + s * HALF, HEAD)
        arc = [p for p in out[2:] if (p[0] - c) * s > HALF - .1601]
        for a, b in zip(arc, arc[1:]):
            k.poly(WHITE, [f.at(*corner), f.at(*a), f.at(*b)], f.n)
    k.sweep(D_WHITE, [f.at(*p) for p in out], [(-a, b) for a, b in reversed(BAND)], f.n, True)
    mid = f.at(c, (SILL + HEAD) / 2, -.06)
    for a, b in zip(out, out[1:] + out[:1]):
        q = [f.at(*a), f.at(*b), f.at(*b, -.13), f.at(*a, -.13)]
        n = (q[1] - q[0]).cross(q[3] - q[0])
        k.poly(WHITE, q, n if n.dot(mid - q[0]) > 0 else -n)
    k.poly(PANE, [f.at(*p, -.1) for p in out], f.n, layer=k.plain)
    bar = [(-.02, -.015), (.02, -.015), (.02, .015), (-.02, .015)]
    k.sweep(D_WHITE, [f.at(c - HALF, 1.72, -.09), f.at(c + HALF, 1.72, -.09)], bar, f.n, step=.4)
    k.sweep(D_WHITE, [f.at(c, SILL, -.09), f.at(c, HEAD, -.09)], bar, f.n, step=.4)
    for h in (-.3, .3):
        k.sweep(D_WHITE, [f.at(c + h, 1.72, -.09), f.at(c + h, HEAD - .002, -.09)], [(a * .5, b * .7) for a, b in bar], f.n)
    for s in (-1, 1):
        k.box(BRASS, f.at(c + s * .1, SILL + .06, -.066), (.02, .02, .09), .004)


def inner_wall():
    f = Frame((-HX, 0, 0), (0, 0, -1), (1, 0, 0))
    k.rect(WHITE, f, -HZ, HZ, 0, LOW)
    k.run(D_WHITE, f, -HZ, HZ, 0, Kit.SKIRTING)
    k.run(D_WHITE, f, -HZ, HZ, .66, [(0, 0), (0, .02), (.02, .045), (.04, .045), (.05, .02), (.05, 0)])
    rings(f, -HZ + .02, HZ - .02, 2.1, .064)
    for i in range(BAYS):
        c = -bay_z(i)
        k.panel(f, c - .62, c + .62, .24, .60, "Room_White")
        if i % 4 in (1, 2):
            # Grouped small-paned lights into the restaurant. The glass is obscured.
            out = rounded(c - .66, c + .66, .86, 1.94, .15)
            k.sweep(D_WHITE, [f.at(*p) for p in out], [(-a, b) for a, b in reversed(BAND)], f.n, True)
            k.poly(INNER, [f.at(*p, .006) for p in out], f.n, layer=k.plain)
            thin = [(-.009, 0), (-.009, .018), (.009, .018), (.009, 0)]
            for j in range(1, 6):
                u = c - .66 + 1.32 * j / 6
                k.sweep(D_WHITE, [f.at(u, .86, .006), f.at(u, 1.94, .006)], thin if j != 3 else [(a * 2.4, b * 1.5) for a, b in thin], f.n, step=.4)
            for j in range(1, 5):
                v = .86 + 1.08 * j / 5
                k.sweep(D_WHITE, [f.at(c - .66, v, .006), f.at(c + .66, v, .006)], thin, f.n, step=.4)
        else:
            # Arched trellis panel.
            arch = [(c - .56, .80), (c + .56, .80)] + [(c + .56 * math.cos(a), 1.46 + .50 * math.sin(a)) for a in [j * math.pi / 18 for j in range(19)]]
            k.sweep(D_WHITE, [f.at(*p) for p in arch], [(-a, b) for a, b in reversed(BAND)], f.n, True)
            trellis(f, arch, .125, .004)
            k.lathe(D_WHITE, f.at(c, 1.42, .015), [(.12, 0), (.12, .012), (.1, .018), (.1, .008), (.04, .008), (.035, .02), (.001, .025)], 28, f.n)
        u = c + PITCH / 2
        if i:
            k.box(D_WHITE, f.at(u, LOW / 2 + .35, .02), (.04, LOW - .72, .15), .008, step=.35)
            trellis(Frame(f.at(0, 0, .04), f.u, f.n), [(u - .06, .76), (u + .06, .76), (u + .06, 1.98), (u - .06, 1.98)], .085, 0, w=.006)
    # Ivy on alternate piers, spreading along the frieze.
    for i in (2, 5, 8, 11, 14):
        u = -bay_z(i) + PITCH / 2
        wave = lambda t: .05 * math.sin(t * 9 + i)
        ivy(f, [(u + wave(t), .7 + 1.45 * t) for t in [j / 14 for j in range(15)]], .19, 135, .06)
        for s in (-1, 1):
            ivy(f, [(u + s * .75 * t, 2.12 - .07 * math.sin(t * 6)) for t in [j / 8 for j in range(9)]], .11, 90, .05)
    g = Frame((HX, 0, 0), (0, 0, 1), (-1, 0, 0))
    for i in (1, 4, 7, 10, 13):
        u = bay_z(i) + PITCH / 2
        ivy(g, [(u + .04 * math.sin(t * 8 + i), .75 + 1.4 * t) for t in [j / 14 for j in range(15)]], .12, 110, .04)
        for s in (-1, 1):
            ivy(g, [(u + s * .8 * t, 2.24 - .06 * math.sin(t * 5)) for t in [j / 8 for j in range(9)]], .1, 80, .04)


def door(f, u):
    """White joiner's door with a round light."""
    w, h = .92, 2.05
    k.sweep(D_WHITE, [f.at(u - w / 2, 0), f.at(u - w / 2, h), f.at(u + w / 2, h), f.at(u + w / 2, 0)],
            [(-.09, 0), (-.09, .05), (-.03, .06), (0, .03), (.0, 0)] if f.u.cross(f.n).y < 0 else [(0, 0), (0, .03), (.03, .06), (.09, .05), (.09, 0)], f.n, step=.4)
    k.rect(WHITE, f, u - w / 2, u + w / 2, 0, h, .014)
    k.panel(f, u - .36, u - .03, .16, 1.0, "Room_White", .014)
    k.panel(f, u + .03, u + .36, .16, 1.0, "Room_White", .014)
    k.lathe(BRASS, f.at(u, 1.45, .012), [(.235, 0), (.235, .02), (.215, .03), (.195, .022), (.195, .004)], 48, f.n)
    k.lathe("RoomV_DarkGlass", f.at(u, 1.45, .012), [(.196, 0), (.196, .006), (.001, .007)], 48, f.n)
    k.box(BRASS, f.at(u - .4, 1.04, .02), (.05, .22, .012), .003)
    k.sweep(BRASS, [f.at(u - .4, 1.06, .03), f.at(u - .4, 1.06, .07), f.at(u - .29, 1.06, .07)], [(-.009, -.009), (.009, -.009), (.009, .009), (-.009, .009)], f.v)
    k.box(BRASS, f.at(u, .09, .018), (.8, .12, .006), .002)


def end_walls():
    for z, n in ((-HZ, 1), (HZ, -1)):
        f = Frame((0, 0, z), (n, 0, 0), (0, 0, n))
        k.rect(WHITE, f, -HX, HX, 0, CEIL)
        door_u = 0 if n == 1 else None
        spans = [(-HX + .05, -.62), (.62, HX - .05)] if n == 1 else [(-HX + .05, -.8), (-.72, .72), (.8, HX - .05)]
        for a, b in spans:
            c, half = (a + b) / 2, (b - a) / 2 - .06
            k.panel(f, a + .06, b - .06, .24, .60, "Room_White")
            arch = [(c - half, .80), (c + half, .80)] + [(c + half * math.cos(t), 1.45 + .55 * math.sin(t)) for t in [j * math.pi / 18 for j in range(19)]]
            k.sweep(D_WHITE, [f.at(*p) for p in arch], [(-x, y) for x, y in reversed(BAND)], f.n, True)
            trellis(f, arch, .125, .004)
            ivy(f, [(c - half * .9 + .03 * math.sin(t * 9), .8 + 1.2 * t) for t in [j / 12 for j in range(13)]], .13, 120, .04)
            k.run(D_WHITE, f, a, b, 0, Kit.SKIRTING)
        if n == 1:
            door(f, 0)
    # Sideboard under the aft trellis.
    z = HZ - .3
    k.box(D_WHITE, (0, .45, z), (1.9, .86, .48), .015)
    k.box(TOP, (0, .895, z), (2.0, .035, .56), .01)
    g = Frame((0, 0, z - .24), (-1, 0, 0), (0, 0, -1))
    for i in range(3):
        k.panel(g, -.9 + .6 * i + .05, -.9 + .6 * i + .55, .12, .8, "Room_White")
        k.ball(BRASS, g.at(-.9 + .6 * i + .5, .5, .03), .016, 10)
    for x in (-.65, .65):
        k.lathe(SILVER, (x, .912, z), [(.08, 0), (.085, .01), (.03, .03), (.025, .06), (.09, .11), (.11, .17), (.1, .22), (.06, .25), (.05, .29), (.02, .32), (.015, .34), (.001, .35)], 28)
    for i in range(6):
        k.lathe(CHINA, (-.2 + .0 * i, .912 + .008 * i, z), [(.06, 0), (.11, .006), (.122, .012), (.118, .014), (.05, .008), (.001, .008)], 28)


def wheel(x, z):
    """Spoked ceiling rosette with a bare globe, one to a bay."""
    c = V(x, CEIL - .035, z)
    circle = lambda r, y=0: [c + V(r * math.cos(a), y, r * math.sin(a)) for a in [i * math.tau / 32 for i in range(32)]]
    for r, t in ((.30, .016), (.2, .008), (.075, .011)):
        k.sweep(D_WHITE, circle(r), [(-t, -.01), (t, -.01), (t, .012), (-t, .012)], UP, True)
    for i in range(12):
        a = i * math.tau / 12
        d = V(math.cos(a), 0, math.sin(a))
        k.sweep(D_WHITE, [c + d * .07, c + d * .29], [(-.007, -.006), (.007, -.006), (.007, .006), (-.007, .006)], UP, step=.06)
    k.lathe(BRASS, c + UP * .02, [(.045, 0), (.045, -.03), (.03, -.05), (.026, -.075), (.02, -.075)], 20)
    k.lathe(BULB, c - UP * .115, [(.012, .062), (.028, .052), (.05, .025), (.058, 0), (.05, -.029), (.029, -.05), (.004, -.058)], 24, layer=k.plain)


# --- Furniture ----------------------------------------------------------------------

def sheet(mat, grid, thick, soft=True):
    """Thin curved panel from a grid of points, closed at its edges."""
    rows, cols = len(grid), len(grid[0])
    normals = [[(grid[min(i + 1, rows - 1)][j] - grid[max(i - 1, 0)][j]).cross(grid[i][min(j + 1, cols - 1)] - grid[i][max(j - 1, 0)]).normalized()
                for j in range(cols)] for i in range(rows)]
    loops = []
    for i in range(rows):
        loops.append([grid[i][j] + normals[i][j] * thick for j in range(cols)] + [grid[i][j] - normals[i][j] * thick for j in reversed(range(cols))])
    k._loft(mat, loops, True, False)


def chair(x, z, yaw, arms):
    """High-backed rattan chair, seat 0.44 m, facing local -Z before the turn."""
    turn = Matrix.Rotation(yaw, 3, "Y")
    at = lambda a, b, c: V(x, 0, z) + turn @ V(a, b, c)
    top = 1.04 if not arms else .98
    wide = .225
    # Curved woven back, wrapping forward at its edges.
    back = []
    for i in range(9):
        t = i / 8
        row = []
        for j in range(9):
            s = j / 4 - 1
            limit = 1 - .45 * max(0, (t - .72) / .28) ** 2
            wrap = .075 * s * s * (1.25 if arms else 1)
            row.append(at(s * wide * limit * (1 + .1 * t), .47 + (top - .47) * t - .035 * s * s * t, .205 + .085 * t - wrap))
        back.append(row)
    sheet(WICKER, back, .006)
    rim = [back[i][0] for i in range(9)] + back[8][1:8] + [back[i][8] for i in range(8, -1, -1)]
    k.tube(CANE, rim, .015, 7)
    k.tube(CANE, [p for p in back[3]], .009, 5)
    # Woven seat with a rolled edge.
    outline = [(-.225, .2), (-.24, -.05), (-.23, -.2), (-.16, -.235), (0, -.24), (.16, -.235), (.23, -.2), (.24, -.05), (.225, .2)]
    seat = []
    for r in (0.02, .4, .75, 1.0):
        seat.append([at(a * r, .447 - .012 * (1 - r * r), c * r) for a, c in outline + [(.1, .215), (-.1, .215)]])
    ring = seat[-1]
    k._loft(WICKER, [[p - UP * .02 for p in ring]] + seat[::-1], True, False)
    k.tube(CANE, ring, .015, 7, True)
    apron = [[p - UP * h for p in ring + ring[:1]] for h in (.005, .075)]
    sheet(WICKER, apron, .003)
    # Splayed legs and the curved stretchers of the photograph.
    feet = {}
    for sx in (-1, 1):
        for sz, zz in ((-1, -.19), (1, .2)):
            a, b = at(sx * .205, .445, zz), at(sx * .235, 0, zz + .03 * sz)
            feet[sx, sz] = (a, b)
            k.tube(CANE, [a, a.lerp(b, .5), b], [.0165, .0155, .0135], 7)
            k.tube(CANE, [a.lerp(b, h) for h in (.06, .12)], .0195, 7)
        hoop = [feet[sx, -1][0].lerp(feet[sx, -1][1], .75), None, feet[sx, 1][0].lerp(feet[sx, 1][1], .75)]
        hoop[1] = (hoop[0] + hoop[2]) / 2 + UP * .2
        k.tube(CANE, [(hoop[0] * (1 - t) + hoop[1] * t) * (1 - t) + (hoop[1] * (1 - t) + hoop[2] * t) * t for t in [i / 8 for i in range(9)]], .0085, 6)
    a, b = [feet[s, -1][0].lerp(feet[s, -1][1], .72) for s in (-1, 1)]
    m = (a + b) / 2 + UP * .2
    k.tube(CANE, [(a * (1 - t) + m * t) * (1 - t) + (m * (1 - t) + b * t) * t for t in [i / 10 for i in range(11)]], .0085, 6)
    if arms:
        for s in (-1, 1):
            j = 0 if s < 0 else 8
            path = [back[3][j], at(s * .27, .70, .08), at(s * .285, .69, -.08), at(s * .27, .665, -.19), at(s * .235, .58, -.21), at(s * .21, .45, -.2)]
            fine = []
            for p, q in zip(path, path[1:]):
                fine += [p.lerp(q, t / 3) for t in range(3)]
            k.tube(CANE, fine + [path[-1]], .015, 7)
            grid = [[p.lerp(at(s * .235, .45, .16 - .35 * i / 5), t / 3) for t in range(4)] for i, p in enumerate([path[0], path[0].lerp(path[1], .6), path[1], path[1].lerp(path[2], .5), path[2], path[3]])]
            sheet(WICKER, grid, .004)


def cup(p, yaw=0.0):
    k.lathe(CHINA, p, [(.03, 0), (.06, .004), (.076, .011), (.073, .013), (.03, .007), (.02, .008), (.03, .012), (.041, .035), (.044, .058), (.041, .058), (.037, .035), (.02, .016), (.001, .015)], 24)
    d = V(math.cos(yaw), 0, math.sin(yaw))
    k.tube(CHINA, [V(p) + d * (.042 + .02 * math.sin(t)) + UP * (.035 + .017 * math.cos(t)) for t in [i * math.pi / 8 for i in range(9)]], .003, 5)
    side = V(-d.z, 0, d.x)
    k.sweep(SILVER, [V(p) + side * .055 - d * .045 + UP * .016, V(p) + side * .055 + d * .035 + UP * .014], [(-.003, 0), (-.003, .0015), (.003, .0015), (.003, 0)], UP)


def table(x, z, round_top, setting):
    h = .74
    if round_top:
        k.lathe(D_WHITE, (x, h - .035, z), [(.37, 0), (.385, .008), (.39, .02), (.385, .033), (.35, .035), (.35, .031), (.01, .031)], 48)
        k.lathe(TOP, (x, h - .005, z), [(.35, 0), (.348, .003), (.01, .003)], 48)
        k.lathe(D_WHITE, (x, h - .1, z), [(.31, 0), (.315, .06)], 40)
        legs, inset = [(math.cos(a) * .27, math.sin(a) * .27) for a in [math.pi / 4 + i * math.pi / 2 for i in range(4)]], .2
    else:
        s, r = .39, .09
        out = [(sx * (s - r) + r * math.cos(a), sy * (s - r) + r * math.sin(a)) for q, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1)))
               for a in [q * math.pi / 2 + i * math.pi / 10 for i in range(6)]]
        ringed = lambda scale, y: [V(x + a * scale, y, z + b * scale) for a, b in out]
        k._loft(D_WHITE, [ringed(.96, h - .035), ringed(1, h - .026), ringed(1, h - .01), ringed(.98, h), ringed(.9, h), ringed(.9, h - .004)], True, False)
        k._loft(TOP, [ringed(.9, h - .006), ringed(.895, h - .002)], True, False)
        k._loft(D_WHITE, [ringed(.84, h - .11), ringed(.85, h - .03)], True, False)
        legs, inset = [(a * .29, b * .29) for a in (-1, 1) for b in (-1, 1)], .24
    for a, b in legs:
        k.lathe(D_WHITE, (x + a, 0, z + b), [(.014, 0), (.022, .02), (.016, .045), (.017, .06, 1), (.027, h - .22, 1), (.027, h - .2), (.033, h - .185), (.027, h - .17), (.032, h - .15), (.032, h - .06)], 16, flute=(8, .16))
    k.lathe(D_WHITE, (x, .2, z), [(inset, 0), (inset + .008, .008), (inset, .016)], 32)
    y = h + .001
    if setting % 3 != 2:
        for s in (-1, 1):
            cup((x + .05 * s, y, z + .2 * s), .6 + s)
        k.lathe(SILVER, (x + .13, y, z - .02), [(.03, 0), (.034, .004), (.026, .012), (.045, .04), (.05, .07), (.036, .105), (.022, .12), (.024, .128), (.008, .138), (.006, .15), (.001, .152)], 24)
        k.tube(SILVER, [V(x + .175, y + .05, z - .02), V(x + .215, y + .07, z - .02), V(x + .228, y + .115, z - .02)], [.011, .008, .006], 8)
        k.tube(SILVER, [V(x + .085 - .035 * math.sin(t), y + .06 + .035 * math.cos(t), z - .02) for t in [i * math.pi / 8 for i in range(9)]], .005, 6)
    # Bud vase, folded napkin and menu card.
    k.lathe(CHINA, (x - .12, y, z + .03), [(.024, 0), (.03, .01), (.032, .035), (.014, .075), (.013, .1), (.02, .115), (.016, .115), (.01, .1), (.001, .08)], 18)
    for i in range(3):
        a = i * 2.1 + setting
        p = V(x - .12 + .035 * math.cos(a), y + .19 + .015 * i, z + .03 + .035 * math.sin(a))
        k.tube(STEM, [V(x - .12, y + .09, z + .03), p], .0022, 4)
        k.ball("RoomV_Rose", p, .017, 8, (1, .85, 1))
    for s in (-1, 1):
        k.box(LINEN, (x - .19, y + .006, z + .19 * s), (.1, .012, .17), .004)
    tilt = Matrix.Rotation(-.35, 3, "Z")
    k.box(CHINA, V(x - .02, y + .062, z - .11), (.003, .125, .085), 0, tilt)


def buffet(x, z):
    """Tiered round stand in the middle of the room."""
    k.lathe(D_WHITE, (x, 0, z), [(.44, 0), (.44, .05), (.36, .08), (.36, .62), (.42, .66), (.52, .69), (.53, .73), (.51, .75), (.02, .75)], 56, flute=None)
    k.lathe(TOP, (x, .749, z), [(.5, 0), (.5, .004), (.01, .004)], 56)
    for i in range(24):
        a = i * math.tau / 24
        k.box(D_WHITE, (x + .362 * math.cos(a), .35, z + .362 * math.sin(a)), (.02, .5, .02), .004)
    for r, y in ((.33, 1.02), (.21, 1.27)):
        k.lathe(D_WHITE, (x, y, z), [(.03, -.02), (r - .02, -.008), (r, 0), (r, .014), (r - .01, .014), (r - .015, .004), (.02, .004)], 48)
    k.lathe(D_WHITE, (x, .75, z), [(.05, 0), (.03, .03), (.025, .2), (.04, .25), (.025, .29), (.022, .46), (.035, .5), (.02, .56), (.04, .64), (.03, .7), (.001, .74)], 24)
    for r, y, n in ((.41, .753, 13), (.25, 1.026, 10), (.14, 1.276, 6)):
        for i in range(n):
            a = i * math.tau / n + r * 7
            p = V(x + r * math.cos(a), y, z + r * math.sin(a))
            if i % 3 == 0:
                k.lathe(CHINA, p, [(.03, 0), (.055, .006), (.062, .012), (.058, .013), (.03, .007), (.001, .007)], 20)
                for j in range(4):
                    k.ball("RoomV_Pastry", p + V(.024 * math.cos(j * 1.57), .02, .024 * math.sin(j * 1.57)), .02, 7, (1, .65, 1))
            elif i % 3 == 1:
                for j in range(4):
                    off = V(.03 * math.cos(j * 2.09), 0, .03 * math.sin(j * 2.09)) if j < 3 else V(0, .042, 0)
                    k.ball(FRUIT, p + off + UP * .031, .032, 10)
            else:
                k.lathe(SILVER, p, [(.035, 0), (.036, .004), (.008, .012), (.007, .05), (.03, .07), (.045, .09), (.042, .09), (.026, .072), (.001, .068)], 20)


def blockers():
    """Keep live sunlight to the window openings."""
    m, x = "Blocker", HX + .2
    k.box(m, (x, (SILL - .2) / 2, 0), (.08, SILL + .2, 2 * HZ + .6), 0, layer=k.plain)
    k.box(m, (x, (HEAD + 2.9) / 2, 0), (.08, 2.9 - HEAD, 2 * HZ + .6), 0, layer=k.plain)
    edge = -HZ - .3
    for i in range(BAYS + 1):
        to = bay_z(i) - HALF if i < BAYS else HZ + .3
        k.box(m, (x, 1.42, (edge + to) / 2), (.08, 1.6, to - edge), 0, layer=k.plain)
        edge = to + 2 * HALF
    k.box(m, (0, 2.8, 0), (5.4, .08, 2 * HZ + .6), 0, layer=k.plain)
    for s in (-1, 1):
        k.box(m, (0, 1.3, s * (HZ + .2)), (5.4, 3.2, .08), 0, layer=k.plain)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wicker_texture()
    shell()
    buffet(-.62, bay_z(8))  # Midway between the aisle chairs, to keep the way past clear.
    for n, i in enumerate(range(1, BAYS, 2)):
        z = bay_z(i)
        table(1.62, z, False, n)
        chair(1.62, z - .64, math.pi, False)
        chair(1.62, z + .64, 0, False)
        chair(.93, z + .02, -math.pi / 2, True)
    for n, i in enumerate((2, 4, 6, 10, 12, 14)):
        z = bay_z(i)
        table(-1.72, z, True, n + 1)
        chair(-1.72, z - .66, math.pi, n % 2 == 0)
        chair(-1.72, z + .66, 0, n % 2 == 0)
    blockers()
    lamps = [((.72, CEIL - .24, bay_z(i)), 13, .06) for i in range(BAYS)]
    reflect = {"Room_White": .78, "Room_Plank": .12, "Room_Ink": .03, "Room_Wicker": .42, "Room_Cane": .4, "Room_Ivy": .14, "Room_Stem": .15,
               "Room_TableTop": .06, "Blocker": .05, "Room_China": .8, "Room_Linen": .8}
    finish(k, "cafe_parisien", {PANE: 4.6, INNER: .25}, (lamps, {INNER: .45}), reflect, size=2048, scale=(.55, .8))


main()
