"""Lifeboats, emergency cutters, Engelhardt collapsibles, Welin davits and their falls.
Dimensions in metres.

Each model function returns one mesh, as in deck_machinery.py. Boats lie along Z with the bow at
-Z, and stand on the deck at the origin. A davit faces outboard (+X). align_exterior_model.py
places the boats, davits and falls. build_ship_detail.py places the covers and parts the rail
at DAVITS. assets/materials/cloth_wind.gdshader repeats BOATS and the shape in edge().

Evidence:
- The British inquiry's report, "Life-Saving Appliances"
  (titanicinquiry.org/BOTInq/BOTReport/botRepLSApp.php): 14 clinker boats of yellow pine with elm
  keels, oak stems and sternposts, copper nails and elm timbers about 9 in apart; lifelines round
  the gunwales; hinged wood chocks; covers; two cutters lashed outboard as emergency boats, with
  sails; four Engelhardt boats; elm blocks, treble for the lifeboats and double for the cutters;
  falls of Manila rope.
- "The Welin Quadrant Davit for Double-Banked Boats", Engineering, 1910
  (trmaarchive.com/db/db-01/db_06.html): a toothed quadrant rolls on a rack on the frame, round a
  block that a screw moves at a constant height; the fall leads over a sheave on the frame's
  inboard end; twin frames serve two boats; a crank handle.

Estimates: every size of a part, the number of strakes, the arm's section, the shape of the
frames, the lacing of the covers, the gripes and all the gear in the cutters. The boats keep the
lengths of the model replaced, which are shorter than the 30 ft and 25 ft 2 in of the report.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from deck_machinery import Machine
from deck_seats import curve, flat, oval, round_bar

TAU = math.tau
# Deck-edge stations (Z, half beam, height) sampled on the aligned deck plates.
DECK_EDGE = [(-76.5, 11.46, 18.46), (-71.65, 11.96, 18.31), (-65.67, 12.51, 18.14),
             (-59.7, 12.97, 18), (-53.72, 13.36, 17.88), (-47.74, 13.66, 17.79),
             (-41.77, 13.89, 17.73), (-35.79, 14.03, 17.69), (-30, 14.07, 17.68),
             (53, 14.07, 17.68), (65.8, 14.04, 17.75), (75.77, 13.86, 17.86)]
# From the centreline, and ship z, of each pair of standard boats, forward to aft.
BOATS = [(10.99, -62.03), (11.56, -53.53), (12.26, -45.03), (12.15, 33.47), (12.15, 41.97), (12.15, 50.47), (12.15, 58.97)]
FALL_Z = 3.95                       # From the middle of a boat to each of its davit arms
CUTTER, CUTTER_FALL_Z, CUTTER_Y = (13.40, -69.65), 2.80, .10       # Swung out; keel above the deck
COLLAPSIBLES = {"A": (3.60, -64.63), "B": (-3.60, -64.63), "C": (9.20, -68.90), "D": (-9.20, -68.90)}
ARM_Z = .30                         # From the middle of a twin frame to each arm
SINGLE, TWIN = .42, .55             # Half the length of a frame's bed
FRAME_IN = .50                      # From the deck's edge to the middle of a frame
PIVOT_Y, QUADRANT = .60, .45        # Height of the screw block; radius of the quadrant
HEAD = Vector((-1.50, 3.10, 0))     # The arm's head from the screw block, upright
# Standard boat: half length, half beam, height of the rabbet, depth, rise of the ends.
L, W, RABBET, DEPTH, RISE, STRAKES = 3.57, 1.27, .46, 1.14, .25, 11
HOOK_Z, HOOK_Y = 3.34, 2.17
GRIPE_Z, CHOCK_Z = 1.44, 1.80


def edge_x(z):
    zs, xs, _ = np.array(DECK_EDGE).T
    return float(np.interp(z, zs, xs))


def deck_y(z):
    zs, _, ys = np.array(DECK_EDGE).T
    return float(np.interp(z, zs, ys))


def slope(z, reach=3.0):
    return (deck_y(z + reach) - deck_y(z - reach)) / (2 * reach)


def frames():
    """(z, twin) of each davit frame on one side."""
    cx, cz = CUTTER
    out = [(cz - CUTTER_FALL_Z, False), (cz + CUTTER_FALL_Z, False)]
    for row in (BOATS[:3], BOATS[3:]):
        out.append((row[0][1] - FALL_Z, False))
        out += [((a[1] + b[1]) / 2, True) for a, b in zip(row, row[1:])]
        out.append((row[-1][1] + FALL_Z, False))
    return out


def davit_gaps():
    """Where the frames part the rail: (z0, z1), run together where two nearly touch."""
    out = []
    for z, twin in frames():
        half = TWIN if twin else SINGLE
        if out and z - half - out[-1][1] < .5:
            out[-1] = (out[-1][0], z + half)
        else:
            out.append((z - half, z + half))
    return out


def arms():
    """(z, frame's z, x that its head must reach, cutter?) of each arm on one side."""
    cx, cz = CUTTER
    out = [(cz - CUTTER_FALL_Z, cz - CUTTER_FALL_Z, cx, True), (cz + CUTTER_FALL_Z, cz + CUTTER_FALL_Z, cx, True)]
    for row in (BOATS[:3], BOATS[3:]):
        for x, z in row:
            for k in (-1, 1):
                at = z + k * FALL_Z
                frame = min((f for f, _ in frames()), key=lambda f: abs(f - at))
                out.append((at, frame, x, False))
    return out


def lean(reach):
    """The turn of an arm whose head is `reach` outboard of the middle of its frame. The quadrant
    rolls along the rack, so the screw block travels as far as its edge."""
    low, high = -.35, 1.25
    for _ in range(50):
        a = (low + high) / 2
        x = QUADRANT * a + HEAD.x * math.cos(a) + HEAD.y * math.sin(a)
        low, high = (a, high) if x < reach else (low, a)
    return a


def place_matrix(at, side=1, rise=0.0):
    """Blender's matrix for a model that stands at a place in ship axes and faces outboard."""
    turn = Matrix.Rotation(math.pi if side < 0 else 0, 4, "Z")
    return Matrix.Translation((at[0], -at[2], at[1])) @ Matrix.Rotation(-math.atan(rise), 4, "X") @ turn


def frame_matrix(side, z):
    y = max(deck_y(z), (deck_y(z - SINGLE) + deck_y(z + SINGLE)) / 2)
    return place_matrix((side * (edge_x(z) - FRAME_IN), y, z), side, slope(z, SINGLE))


def arm_matrix(side, z, frame_z, x):
    a = lean(x - edge_x(frame_z) + FRAME_IN)
    # A frame to port is turned about, so forward and aft change places in its own axes.
    return frame_matrix(side, frame_z) @ Matrix.Translation((QUADRANT * a, -side * (z - frame_z), PIVOT_Y)) @ Matrix.Rotation(a, 4, "Y")


def ship_point(matrix, p):
    q = matrix @ Vector((p[0], -p[2], p[1]))
    return Vector((q.x, q.z, -q.y))


def put(name, mesh, matrix):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world = matrix
    return obj


class Gear(Machine):
    def __init__(self, name):
        super().__init__(name)
        self.shade = {}

    def build(self):
        """Adds a colour to each corner where `shade` darkens the paint: soft shadow under a land."""
        mesh = super().build()
        if self.shade:
            layer = mesh.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
            values = [1.0] * 4 * len(mesh.vertices)
            for i, v in self.shade.items():
                values[4 * i:4 * i + 3] = [v, v, v]
            layer.data.foreach_set("color", values)
            mesh.color_attributes.active_color = layer
        return mesh

    def skin(self, rings, mats):
        """A closed tube through rings of equal length, one finish for each strip round it."""
        n, base = len(rings[0]), len(self.verts)
        self.verts += [(p.x, -p.z, p.y) for ring in rings for p in ring]
        for mat in mats:
            if mat not in self.mats:
                self.mats.append(mat)
        slots = [self.mats.index(m) for m in mats]
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                self.faces.append((base + k * n + i, base + k * n + j, base + (k + 1) * n + j, base + (k + 1) * n + i))
                self.uvs.append([(rings[a][b].z, i * .14 + (b != i) * .14) for a, b in ((k, i), (k, j), (k + 1, j), (k + 1, i))])
                self.slots.append(slots[i])
        for k in (0, len(rings) - 1):
            self.faces.append(tuple(base + k * n + i for i in range(n)))
            self.uvs.append([(p.x, p.y) for p in rings[k]])
            self.slots.append(slots[0])

    def rope(self, mat, points, r, n=6):
        ahead = Vector(points[-1]) - Vector(points[0])
        side = (0, 1, 0) if abs(ahead.normalized().y) < .8 else (1, 0, 0)
        self.sweep(mat, points, round_bar(r, n), side=side)

    def ring(self, mat, at, r, thick, u, v, n=14, sides=6):
        u, v = Vector(u).normalized(), Vector(v).normalized()
        self.sweep(mat, [Vector(at) + (u * math.cos(TAU * i / n) + v * math.sin(TAU * i / n)) * r for i in range(n)],
                   round_bar(thick, sides), side=u.cross(v), closed=True)

    def rod(self, mat, a, b, r, n=12, c=.003):
        a, b = Vector(a), Vector(b)
        h = (b - a).length
        self.lathe(mat, a, b - a, [(0, 0), (r - c, 0), (r, c), (r, h - c), (r - c, h), (0, h)], n)

    def prism_ring(self, mat, outer, inner, thick):
        """A flat piece between two lines, such as a toothed rim, cut into quads."""
        outer, inner = [Vector(p) for p in outer], [Vector(p) for p in inner][::-1]
        n = len(outer)
        pick = [inner[min(len(inner) - 1, round(i * (len(inner) - 1) / (n - 1)))] for i in range(n)]
        verts, faces = [], []
        for z in (-thick / 2, thick / 2):
            verts += [p + Vector((0, 0, z)) for p in outer] + [p + Vector((0, 0, z)) for p in pick]
        m2 = 2 * n
        for i in range(n - 1):
            a, b, c, d = i, i + 1, n + i + 1, n + i
            same = (pick[i] - pick[i + 1]).length < 1e-6
            for o in (0, m2):
                faces.append((a + o, b + o, d + o) if same else (a + o, b + o, c + o, d + o))
            faces.append((a, b, b + m2, a + m2))
            if not same:
                faces.append((d, c, c + m2, d + m2))
        for i in (0, n - 1):
            faces.append((i, n + i, n + i + m2, i + m2))
        self.add(mat, verts, faces, [[(verts[i].x, verts[i].y) for i in f] for f in faces])


class Hull:
    """The outside of a clinker boat, sharp at both ends. s runs from the bow (-1) to the stern (1),
    q from the keel (0) to the gunwale (1)."""
    POST = .034

    def __init__(self, length, width, rabbet, depth, rise, strakes):
        self.l, self.w, self.y, self.h, self.rise, self.n = length, width, rabbet, depth, rise, strakes

    def at(self, s, q, out=0.0):
        p = self._on(s, q)
        if out:
            a, b = self._on(s, max(q - .02, 0)), self._on(s, min(q + .02, 1))
            across = Vector((b.y - a.y, a.x - b.x, 0))
            p = p + (across.normalized() if across.length > 1e-6 else Vector((1, 0, 0))) * out
        return p

    def _on(self, s, q):
        a, t = q * math.pi / 2, min(abs(s), 1)
        k = .75 * t ** 3
        up = (1 - math.cos(a)) * (1 - k) + q ** 1.1 * k
        n, e = 1.9 + .8 * q, 1.05 - .35 * q
        x = self.POST + (self.w - self.POST) * math.sin(a) ** .9 * max(0, 1 - t ** n) ** e
        run = 1 - (.12 * (1 - up) ** 2 if s < 0 else .05 * (1 - up))
        return Vector((x, self.y + up * (self.h + self.rise * t ** 2.2), s * self.l * run))

    def edge(self, z):
        """Half the beam at the gunwale."""
        return self.POST + (self.w - self.POST) * max(0, 1 - min(abs(z) / self.l, 1) ** 2.7) ** .70

    def sheer(self, z):
        return self.y + self.h + self.rise * min(abs(z) / self.l, 1) ** 2.2

    def stations(self, count):
        """Closer together where the ends turn in."""
        return [math.copysign(1 - (1 - abs(t)) ** 1.7, t) for t in (2 * i / count - 1 for i in range(count + 1))]


STANDARD = Hull(L, W, RABBET, DEPTH, RISE, STRAKES)
SMALL = Hull(2.62, 1.0, .09, .84, .24, 9)       # A cutter, from the underside of its keel
mirror = lambda p, side: Vector((p.x * side, p.y, p.z))


def clinker(m, hull, white, wood, trim, steps, inside):
    """Overlapping strakes, keel, stem, sternpost, rubbing strake and capped gunwale."""
    lap, thick, rings = .17 / hull.n, .021, []
    # A strake's outline: the land, its lower edge, and below the next land, where its paint
    # lies in shadow. Shades follow the same order.
    under, shades = .24 / hull.n, [1]
    for k in range(hull.n):
        shades += ([.38] if k else []) + [.93, 1]
    shades.append(.55)
    for s in hull.stations(steps):
        t = thick * (1 - .72 * abs(s) ** 6)
        half = [hull.at(s, 0, .002)]
        for k in range(hull.n):
            q = max(k / hull.n - lap, 0)
            if k:
                half.append(hull.at(s, q, t * .17))
            half.append(hull.at(s, max(q, .004), t))
            top = (k + 1) / hull.n - (lap if k < hull.n - 1 else 0)
            f = (top - under - q) / (top - q)
            half.append(hull.at(s, top - under, t * (1 - .83 * f)))
        half.append(hull.at(s, 1, .003))
        ring = [mirror(p, -1) for p in reversed(half)] + half
        if inside:
            inner = [hull.at(s, i / 9, -.020) for i in range(9, -1, -1)]
            for p in inner:
                p.x = max(p.x, .004)
            ring += inner + [mirror(p, -1) for p in reversed(inner)]
        rings.append(ring)
    n = len(half) * 2
    base = len(m.verts)
    for k in range(len(rings)):
        for i, v in enumerate(shades[::-1] + shades):
            m.shade[base + k * len(rings[0]) + i] = v
    m.skin(rings, [white] * (n - 1) + [wood] * (len(rings[0]) - n + 1))
    # Copper nails along each land, one for each timber.
    count = int(hull.l * 1.86 / .229)
    for i in range(count + 1):
        s = -.93 + 1.86 * i / count
        for k in range(2, hull.n - 1):
            a = hull.at(s, k / hull.n - lap * .25, thick * .86)
            b = hull.at(s, k / hull.n - lap * .25, thick * .86 + .0045)
            out = (b - a).normalized()
            u = Vector((0, 0, 1))
            v = out.cross(u)
            for side in (-1, 1):
                ring = [mirror(a + (u * math.cos(TAU * j / 5) + v * math.sin(TAU * j / 5)) * .0085, side) for j in range(5)]
                m.add(white, ring + [mirror(b, side)], [(j, (j + 1) % 5, 5) for j in range(5)], [[(0, 0)] * 3] * 5)
    # Keel, stem and sternpost
    stem = [hull.at(-1, q / 8) + Vector((-Hull.POST, 0, 0)) for q in range(8, -1, -1)]
    line = [stem[0] + Vector((0, .035, -.022))] + [p + Vector((0, -.004 * i, -.022)) for i, p in enumerate(stem[1:-1])]
    line += [Vector((0, hull.y - .012, stem[-1].z + .05)), Vector((0, hull.y - .030, stem[-1].z + .22)), Vector((0, hull.y - .030, 0))]
    post = [hull.at(1, 0), hull.at(1, 1)]
    low, high = (Vector((0, p.y, p.z + .022)) for p in post)
    line += [Vector((0, hull.y - .030, low.z + .046))]
    m.sweep(trim, line, flat(.078, .100, .008), side=(1, 0, 0))
    m.bar(trim, low + Vector((0, .015, 0)), high + Vector((0, .035, 0)), .078, .092, (1, 0, 0), .008)
    for side in (-1, 1):
        cap = [mirror(hull.at(s, 1) + Vector((.004, .012, 0)), side) for s in hull.stations(steps) if abs(s) < .992]
        m.sweep(trim, cap, [(.040, -.012), (.040, .010), (.030, .019), (-.030, .019), (-.040, .010), (-.040, -.012), (-.030, -.021), (.030, -.021)], side=(1, 0, 0))
        band = [mirror(hull.at(s, RUB, .020), side) for s in hull.stations(steps)]
        m.sweep(trim, band, oval(.050, .032, .012), side=(0, 1, 0))
    # Rudder, hung on two pintles
    along = (high - low).normalized()
    out = lambda up, aft: low + along * up + Vector((0, 0, .052 + aft))
    tall = (high - low).length
    m.prism(wood, [out(.02, 0), out(.02, .225), out(.10, .27), out(tall * .42, .25), out(tall * .72, .135), out(tall * .86, .10), out(tall * .86, 0)], (.034, 0, 0))
    m.prism(trim, [out(tall * .74, -.004), out(tall * .74, .118), out(tall * .90, .098), out(tall * .90, -.004)], (.050, 0, 0))


RUB = .895                  # The rubbing strake, in Hull's q


def grab_lines(m, hull, rope, iron, loops, r=.0105):
    """A line round the boat, in even bights between staples under the rubbing strake."""
    top, drop = RUB - .045, .13
    places = [-.86 + 1.72 * i / loops for i in range(loops + 1)]
    for side in (-1, 1):
        line = []
        for i, s in enumerate(places):
            staple = [mirror(hull.at(s, top + d, o), side) for d, o in ((.022, .010), (.022, .036), (.012, .044), (-.004, .044), (-.014, .036), (-.014, .010))]
            m.sweep(iron, staple, round_bar(.0055, 5), side=(0, 0, 1), caps=False)
            if i:
                last = places[i - 1]
                line += [mirror(hull.at(last + (s - last) * t / 12, top - drop * 4 * (t / 12) * (1 - t / 12), .030), side) for t in range(12)]
        line.append(mirror(hull.at(places[-1], top, .030), side))
        m.sweep(rope, line, round_bar(r, 6), side=(0, 1, 0))


def lifting_hook(m, iron, z, low, high):
    m.rod(iron, (0, low, z), (0, high - .050, z), .017, 10)
    m.lathe(iron, (0, high - .085, z), (0, 1, 0), [(.017, 0), (.030, .004), (.030, .022), (.017, .030)], 10)
    m.ring(iron, (0, high, z), .047, .0125, (0, 1, 0), (0, 0, 1))


def chock(m, hull, wood, iron, z):
    """A cradle cut to the hull, on a bed. The outer halves are hinged to fall clear."""
    s = z / hull.l
    for side in (-1, 1):
        qs = (.05, .13, .21, .29, .37, .45, .53)
        top, low = [hull.at(s, q, .021) for q in qs], [hull.at(s, q, .125) for q in qs]
        flat_z = lambda p: Vector((side * p.x, p.y, z))
        m.prism(wood, [flat_z(p) for p in top + low[::-1]], (0, 0, .11))
        for x0, x1, q in ((.10, .10, 1), (.92, .80, 5), (.52, .70, 4)):       # A post, a prop and a brace under it
            m.bar(wood, (side * x0, .040, z), (side * x1, low[q].y + .02, z), .095, .085, (0, 0, 1), .004)
        for d in (-.065, .065):                 # Hinges, and the bolts that hold the bed down
            m.bar(iron, (side * .20, .048, z + d), (side * .42, .048, z + d), .034, .010, (0, 0, 1), 0)
            m.rod(iron, (side * .31, .056, z + d - .020), (side * .31, .056, z + d + .020), .016, 8, .002)
        m.dome(iron, (side * .985, .044, z), (0, 1, 0), .016, .012, 6)
    m.bar(wood, (-1.02, .024, z), (1.02, .024, z), .17, .040, (0, 0, 1), .004)


def lifeboat(white, trim, iron, rope):
    """A standard 30 ft boat. Its cover hides the inside, so it has a plain lid under it."""
    m = Gear("LifeboatStandard")
    clinker(m, STANDARD, white, trim, trim, 40, False)
    grab_lines(m, STANDARD, rope, iron, 10)
    straps(m, STANDARD, iron)
    for k in (-1, 1):
        chock(m, STANDARD, trim, iron, k * CHOCK_Z)
        lifting_hook(m, iron, k * HOOK_Z, 1.60, HOOK_Y)
    return m.build()


def straps(m, hull, iron):
    """Gudgeons and pintles of the rudder, and a band round the stem."""
    a, b = hull.at(1, 0), hull.at(1, 1)
    for t in (.16, .58):
        p = Vector((0, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t))
        for side in (-1, 1):
            m.bar(iron, p + Vector((side * .0425, 0, -.03)), p + Vector((side * .0425, 0, .072)), .036, .007, (0, 1, 0), 0)
            m.bar(iron, p + Vector((side * .0205, -.045, .090)), p + Vector((side * .0205, -.045, .235)), .032, .007, (0, 1, 0), 0)
        m.rod(iron, p + Vector((0, -.075, .073)), p + Vector((0, .040, .073)), .015, 10, .002)


# ---- The cover --------------------------------------------------------------------------------
LACE = .72                  # From one lashing to the next. They are at .36, 1.08, 1.80 and so on.


def cover_point(d, u, off=0.0):
    """d along the boat; u is -1 and 1 at the gunwales, 0 on the ridge and 2 at the hem."""
    a, z = abs(u), max(-L, min(L, d))
    ends = max(0, min(1, (abs(z) - 2.8) / .77))
    w = STANDARD.edge(z * (1 - .026 * ends)) + .067            # Fuller than the hull at the ends
    ripple = math.cos(TAU * (d + LACE / 2) / LACE)              # 1 at a lashing
    crown = (1 - min(a, 1) ** 1.4) * (.31 + .020 * ripple) * min(1, w / .78)
    y = STANDARD.sheer(z) + .048 + crown
    # Soft folds, which die out at the ridge and are drawn tight at the lashings.
    fold = a * (2 - a) * (.0045 * math.sin(23 * d + 4 * u) + .003 * math.cos(43 * d - 7 * u)) * (1 - .5 * ripple)
    x = min(a, 1) * w + off * min(a, 1) ** 3
    if a > 1:
        y -= .028 * min((a - 1) / .3, 1) + max(a - 1.3, 0) / .7 * (.118 + .022 * ripple)
        x += .004 + .55 * fold * (a - 1) + (.012 * (1 - ripple) * (a - 1))
    over = max(abs(d) - L, 0)                                   # Drawn down over the stem
    if over:
        t = min(over / .095, 1) ** 2
        y = y * (1 - t) + (STANDARD.sheer(z) + .050 - .11 * a) * t
        x = x * (1 - t) + .062 * min(a, 1) * t
        if abs(d) > 3.67:                                       # Sewn up in front of the post
            x = 0
    return Vector((math.copysign(x, u) if u else 0, y + fold + off * (1 - .6 * min(a, 1) ** 3), d))


def boat_cover(canvas, seam, iron):
    m = Gear("BoatGear_BoatCanvas")
    across = [-2, -1.65, -1.3, -1.12] + [i / 9 for i in range(-9, 10)] + [1.12, 1.3, 1.65, 2]
    stations = [-3.676, -3.662, -3.650, -3.632, -3.602] + [-L + 2 * L * i / 80 for i in range(81)] + [3.602, 3.632, 3.650, 3.662, 3.676]
    n = len(across)
    verts = [cover_point(d, u) for d in stations for u in across]
    faces = [(r * n + c, r * n + c + 1, (r + 1) * n + c + 1, (r + 1) * n + c) for r in range(len(stations) - 1) for c in range(n - 1)]
    m.add(canvas, verts, faces, [[(verts[i].x, verts[i].z) for i in f] for f in faces])
    strip = [(.011, 0), (0, .0045), (-.011, 0), (0, -.004)]
    for u in (-1.94, 0, 1.94):
        m.sweep(seam, [cover_point(d, u, .002) for d in stations[5:-5]], strip, side=(1, 0, 0) if u == 0 else (0, 1, 0))
    ties = [LACE * (i + .5) for i in range(-5, 5)]
    for d in ties:
        m.sweep(seam, [cover_point(d, u, .002) for u in across], strip, side=(0, 0, 1))
    # One line on each side, laced from eyelets in the hem to pins under the rubbing strake.
    for side in (-1, 1):
        lace = []
        for i, d in enumerate(ties):
            eye = cover_point(d, 1.80 * side, .006)
            m.ring(iron, eye, .013, .0045, (0, 1, 0), (0, 0, 1), 10, 4)
            lace.append(eye + Vector((side * .006, -.006, 0)))
            if i < len(ties) - 1:
                pin = STANDARD.at((d + LACE / 2) / L, RUB, .052)
                pin = mirror(Vector((pin.x, pin.y - .006, pin.z)), side)
                m.rod(iron, pin - Vector((side * .022, 0, 0)), pin + Vector((side * .010, 0, 0)), .007, 6, .001)
                lace.append(pin + Vector((side * .003, -.004, 0)))
        m.sweep(seam, lace, round_bar(.0065, 5), side=(1, 0, 0))
    # A collar where each lifting hook comes through
    for k in (-1, 1):
        top = cover_point(k * HOOK_Z, 0)
        m.lathe(seam, top - Vector((0, .012, 0)), (0, 1, 0), [(.062, 0), (.050, .014), (.030, .030), (.018, .044)], 12)
    # Two gripes: a webbing band over all, set up on the deck each side with a bottle screw.
    for k in (-1, 1):
        d = k * GRIPE_Z
        band = [cover_point(d, u, .011) for u in across]
        foot = band[-1].x - .10
        ends = [Vector((side * foot, .055, d)) for side in (-1, 1)]
        knees = [b.lerp(e, .03) for b, e in ((band[0], ends[0]), (band[-1], ends[1]))]
        low = [b.lerp(e, .72) for b, e in ((band[0], ends[0]), (band[-1], ends[1]))]
        m.sweep(seam, [low[0], knees[0]] + band + [knees[1], low[1]], flat(.066, .007, .002), side=(0, 0, 1))
        for side, a, b in ((-1, low[0], ends[0]), (1, low[1], ends[1])):
            way = (b - a).normalized()
            long = (b - a).length
            m.bar(iron, a - way * .03, a + way * .035, .082, .016, (0, 0, 1), .003)
            m.lathe(iron, a + way * .03, way, [(0, 0), (.010, 0), (.010, .05), (.021, .055), (.023, .10), (.023, long - .21), (.021, long - .16), (.010, long - .15), (.010, long - .055), (0, long - .055)], 10)
            m.ring(iron, b + Vector((0, -.004, 0)), .026, .007, (0, 1, 0), (0, 0, 1), 12, 5)
            m.lathe(iron, (b.x, 0, b.z), (0, 1, 0), [(.052, -.006), (.052, .006), (.046, .012), (.020, .014), (.012, .030), (0, .030)], 14)
    return m.build()


# ---- The emergency cutters ---------------------------------------------------------------------
THWARTS = (-1.42, -.50, .46, 1.36)
THWART_Y = .60              # Upper side of the thwarts, above the keel
OAR_R = .024
OARS = (.22, .32, .42)      # From the middle, on each side


def cutter(white, wood, trim, iron, rope, canvas, brass):
    """An emergency cutter, open, with her gear."""
    m = Gear("EmergencyCutter")
    hull = SMALL
    clinker(m, hull, white, wood, trim, 34, True)
    grab_lines(m, hull, rope, iron, 8, .010)
    straps(m, hull, iron)
    inner = lambda z, y: next(hull.at(z / hull.l, i / 60, -.022).x for i in range(61) if i == 60 or hull.at(z / hull.l, i / 60, -.022).y >= y)
    # Bent timbers, 9 inches apart
    count = 20
    for i in range(count + 1):
        s = -.86 + 1.72 * i / count
        half = [hull.at(s, q / 9, -.029) for q in range(1, 10)]
        half[-1].y -= .02
        m.sweep(wood, [mirror(p, -1) for p in reversed(half)] + half, [(.013, -.010), (.013, .010), (-.013, .010), (-.013, -.010)], side=(0, 0, 1), caps=False)
    # Bottom boards on bearers, thwarts with iron knees, side benches and stern sheets
    floor = hull.y + .115
    for i in range(-2, 3):
        reach = next(z for z in np.arange(1.75, 0, -.05) if min(inner(z, floor - .012), inner(-z, floor - .012)) > abs(i) * .125 + .062)
        m.bar(wood, (i * .125, floor, -reach), (i * .125, floor, reach), .112, .018, (1, 0, 0), .003)
    for z in (-1.2, 0, 1.2):
        x = min(.303, inner(z, floor - .040) - .010)
        m.bar(wood, (-x, floor - .024, z), (x, floor - .024, z), .06, .030, (0, 0, 1), 0)
    for z in THWARTS:
        x = inner(z, THWART_Y - .02) - .004
        m.bar(wood, (-x, THWART_Y - .016, z), (x, THWART_Y - .016, z), .200, .032, (0, 0, 1), .004)
        m.bar(wood, (0, floor, z), (0, THWART_Y - .03, z), .05, .05, (0, 0, 1), .004)
        for side in (-1, 1):
            for d in (-.07, .07):
                up = inner(z, THWART_Y + .15) - .012
                m.sweep(iron, [(side * (x - .17), THWART_Y + .004, z + d), (side * (x - .04), THWART_Y + .006, z + d), (side * (x - .012), THWART_Y + .035, z + d), (side * up, THWART_Y + .15, z + d)],
                        flat(.028, .009, .002), side=(0, 0, 1))
    for side in (-1, 1):
        for j in range(2):
            path = [Vector((side * (inner(z, THWART_Y - .08) - .062 - .112 * j), THWART_Y - .048, z)) for z in (-1.75, -1.4, -.95, -.5, 0, .5, .95, 1.4, 1.75)]
            m.sweep(wood, path, flat(.100, .024, .003), side=(1, 0, 0))
        m.sweep(trim, [mirror(hull.at(s, .90, -.034), side) for s in [-.88 + .11 * i for i in range(17)]], flat(.05, .024, .004), side=(0, 1, 0))
    for k, z in ((-1, -1.98), (1, 1.94), (1, 2.06)):
        x = inner(z, THWART_Y - .02) - .01
        m.bar(wood, (-x, THWART_Y - .016, z), (x, THWART_Y - .016, z), .112, .028, (0, 0, 1), .004)
    # Oars lie on the thwarts, blades alternately fore and aft
    for side in (-1, 1):
        for i, x in enumerate(OARS):
            k = 1 if (i + (side > 0)) % 2 else -1
            y = THWART_Y + OAR_R
            m.lathe(wood, (side * x, y, -k * 1.72), (0, 0, k), [(0, 0), (.015, .004), (.017, .09), (.021, .10), (OAR_R, .16)] + [(OAR_R, h) for h in sorted(1.72 + k * z for z in THWARTS) if h < 2.4] + [(OAR_R, 2.40), (.019, 2.70), (0, 2.74)], 12)
            blade = [(.017, .021), (.030, .015), (.055, .009), (.062, .007), (.060, .006), (.040, .005)]
            path = [(side * x, y, k * (.86 + d)) for d in (0, .10, .26, .45, .66, .74)]
            m.sweep(wood, path, lambda q, b=blade: [(b[q][0], 0), (b[q][0] * .5, b[q][1]), (-b[q][0] * .5, b[q][1]), (-b[q][0], 0), (-b[q][0] * .5, -b[q][1]), (b[q][0] * .5, -b[q][1])], side=(1, 0, 0))
        for z in (THWARTS[0], THWARTS[2]):       # Lashed down
            path = [(side * .180, THWART_Y - .02, z + .05), (side * .185, THWART_Y + .035, z + .05), (side * .22, THWART_Y + .056, z + .05), (side * .42, THWART_Y + .056, z + .05), (side * .455, THWART_Y + .035, z + .05), (side * .460, THWART_Y - .02, z + .05)]
            m.sweep(rope, path, round_bar(.007, 5), side=(0, 0, 1))
    # Mast with its sail rolled round the yard, along the middle
    y = THWART_Y + .036
    m.lathe(wood, (.060, y, 1.62), (0, 0, -1), [(0, 0), (.034, .002), (.036, .06), (.036, .26), (.036, 1.16), (.036, 2.12), (.030, 3.04), (.024, 3.30), (0, 3.32)], 14)
    roll = [Vector((-.055, THWART_Y + .056 + (.004 * math.sin(9 * z)), z)) for z in [-1.30 + .13 * i for i in range(21)]]
    size = lambda q: .020 + .036 * math.sin(math.pi * (q + .6) / 21.2) ** .35 - (.006 if q % 4 == 2 else 0)
    m.sweep(canvas, roll, lambda q: [(size(q) * (1 + .10 * math.cos(3 * a + q * .5)) * math.cos(a), size(q) * (1 + .10 * math.cos(3 * a + q * .5)) * math.sin(a)) for a in [TAU * j / 12 for j in range(12)]], side=(1, 0, 0))
    for q in (2, 6, 10, 14, 18):
        m.ring(rope, roll[q], size(q) + .004, .0055, (1, 0, 0), (0, 1, 0), 12, 4)
    # Water breaker on its chocks, forward, and a lantern aft
    at, low = Vector((0, floor + .165, -.96)), floor + .009
    staves = [(0, -.225), (.105, -.225), (.105, -.235), (.120, -.235), (.140, -.12), (.146, 0), (.140, .12), (.120, .235), (.105, .235), (.105, .225), (0, .225)]
    m.lathe(wood, at, (1, 0, 0), staves, 20)
    for d, r in ((-.20, .1275), (-.09, .1425), (.09, .1425), (.20, .1275)):
        m.lathe(iron, at + Vector((d - .014, 0, 0)), (1, 0, 0), [(r - .006, 0), (r + .003, 0), (r + .003, .028), (r - .006, .028)], 20)
    m.rod(wood, at + Vector((0, .14, 0)), at + Vector((0, .172, 0)), .022, 10)
    for d in (-.13, .13):
        m.prism(wood, [Vector((d, low, at.z - .14)), Vector((d, low, at.z + .14)), Vector((d, low + .07, at.z + .14)), Vector((d, low + .020, at.z + .06)), Vector((d, low + .020, at.z - .06)), Vector((d, low + .07, at.z - .14))], (.04, 0, 0))
    lantern = (0, THWART_Y - .002, 1.95)
    m.lathe(brass, lantern, (0, 1, 0), [(0, 0), (.066, 0), (.070, .006), (.070, .045), (.052, .055)], 16)
    m.lathe(white, lantern, (0, 1, 0), [(.048, .05), (.054, .09), (.054, .13), (.046, .165)], 16)
    m.lathe(brass, lantern, (0, 1, 0), [(.060, .160), (.062, .170), (.036, .205), (.036, .225), (.044, .228), (.040, .240), (0, .246)], 16)
    for a in range(4):
        c, s = math.cos(TAU * (a + .5) / 4), math.sin(TAU * (a + .5) / 4)
        m.bar(brass, (lantern[0] + .062 * c, lantern[1] + .04, lantern[2] + .062 * s), (lantern[0] + .062 * c, lantern[1] + .168, lantern[2] + .062 * s), .006, .006, c=0)
    m.ring(iron, (0, THWART_Y + .255, 1.95), .050, .0035, (1, 0, 0), (0, 1, 0), 14, 4)
    for k in (-1, 1):
        lifting_hook(m, iron, k * 2.30, hull.y + .02, CUTTER_HOOK)
    return m.build()


CUTTER_HOOK = 1.42          # Height of the eyes above the keel


# ---- The Engelhardt boats -----------------------------------------------------------------------
def collapsible(name, length, width, white, wood, trim, iron, rope, canvas, brass):
    """A shallow double-bottomed boat with its canvas sides folded down. It stands on two chocks."""
    m = Gear(name)
    half, w = length / 2, width / 2
    n = 72

    def rim(k, out=0.0, y=0.0):
        """The plan: full in the middle and pointed at both ends."""
        a = TAU * (k + .5) / n
        s = math.copysign(abs(math.sin(a)) ** .86, math.sin(a))
        t = abs(s)
        x = w * max(0, 1 - t ** 2.6) ** .74
        p = Vector((math.copysign(max(x, .02), math.cos(a)), 0, s * half))
        way = Vector((p.x / w ** 2, 0, p.z / half ** 2 * .55)).normalized()
        lift = .085 * t ** 3
        return p + way * out + Vector((0, y + lift, 0))
    # The buoyant bottom: rounded bilge, plank lines and a level deck.
    levels = [(-.46, .205), (-.30, .215), (-.18, .250), (-.095, .315), (-.086, .315), (-.045, .385), (-.036, .385), (-.012, .455), (-.004, .455), (0, .520)]
    rings = [[rim(k, o, y) for k in range(n)] for o, y in levels]
    # Offsets inwards must not cross at the pointed ends.
    for ring, (o, y) in zip(rings, levels):
        for k, p in enumerate(ring):
            q = rim(k)
            p.x = q.x * max(.12, 1 + o / w)
            p.z = q.z * (1 + o * .55 / half)
    m.shell(rings + [[Vector((p.x * .97, p.y + .006, p.z * .985)) for p in rings[-1]]], [white] * (len(rings) - 1) + [wood], [i / 10 for i in range(len(rings) + 1)])
    around = lambda out, y: [rim(k, out, y) for k in range(n)]
    m.sweep(trim, around(.012, .475), oval(.055, .036, .012), side=(0, 1, 0), closed=True)
    # Deck planks inside the folds
    for i in range(-4, 5):
        x = i * w * .17
        z = half * (1 - (abs(x) / w) ** 1.35) ** (1 / 2.6) - .42
        m.bar(wood, (x, .533, -z), (x, .533, z), w * .163, .020, (1, 0, 0), .003)
    # Canvas in three soft folds, and the wooden gunwale that lies on it
    def folds(k):
        a = .006 * math.sin(k * 1.7) + .005 * math.sin(k * .83 + 1)
        return [(.060 + a, .000), (.072 + a, .020), (.050 + a, .040), (.066 - a, .058), (.070 - a, .076), (.040, .096), (-.050, .098), (-.074 - a, .070), (-.058, .046), (-.078 + a, .024), (-.064, .000)]
    base = around(-.095, .522)
    rows = []
    for k in range(n):
        out = (rim(k, .1) - rim(k)).normalized()
        rows.append([base[k] + out * o + Vector((0, h, 0)) for o, h in folds(k)])
    c = len(rows[0])
    verts = [p for row in rows for p in row]
    faces = [(k * c + i, k * c + (i + 1) % c, ((k + 1) % n) * c + (i + 1) % c, ((k + 1) % n) * c + i) for k in range(n) for i in range(c)]
    m.add(canvas, verts, faces, [[(verts[i].x, verts[i].z) for i in f] for f in faces])
    m.sweep(trim, around(-.095, .640), [(.022, -.040), (.022, .040), (.014, .048), (-.014, .048), (-.022, .040), (-.022, -.040), (-.014, -.048), (.014, -.048)], side=(0, 1, 0), closed=True)
    for k in range(3, n, 6):                    # Bolts of the gunwale
        m.dome(brass, rim(k, -.095, .661), (0, 1, 0), .011, .007, 6)
    # Thwarts and the folding stays of the sides, stowed flat on the deck
    for i, z in enumerate((-.42, -.14, .14, .42)):
        x = w * .74
        m.bar(wood, (-x, .557, z * half), (x, .557, z * half), .19, .028, (0, 0, 1), .004)
        for side in (-1, 1):
            m.bar(iron, (side * x * .92, .575, z * half - .05), (side * x * .35, .575, z * half + .05), .030, .010, (0, 0, 1), .002)
    for side in (-1, 1):                        # Two oars and a steering sweep
        for j in range(2):
            x = side * w * (.22 + .13 * j)
            m.lathe(wood, (x, .571 + .023 + .012, -side * half * .62), (0, 0, side), [(0, 0), (.016, .003), (.022, .12), (.022, half * 1.0), (.016, half * 1.02), (.012, half * 1.24), (0, half * 1.245)], 8)
            m.bar(wood, (x, .606, side * half * .38), (x, .606, side * half * .62), .014, .11, (0, 1, 0), .003)
    # Chocks, and lashings to ring bolts
    for k in (-1, 1):
        z = k * half * .58
        reach = w * .62
        m.prism(trim, [Vector((-reach, .004, z)), Vector((reach, .004, z)), Vector((reach, .300, z)), Vector((reach * .80, .235, z)), Vector((-reach * .80, .235, z)), Vector((-reach, .300, z))], (0, 0, .13))
        z = k * half * .36
        edge = next(p for p in (rim(q, .035, 0) for q in range(n)) if p.x > 0 and abs(p.z - z) < half * .06)
        over = [Vector((edge.x - .05, .02, z)), Vector((edge.x + .012, .49, z)), Vector((edge.x - .02, .625, z)), Vector((edge.x - .085, .682, z)), Vector((edge.x - .20, .668, z)), Vector((w * .30, .655, z))]
        m.sweep(rope, [mirror(p, -1) for p in over] + over[::-1], round_bar(.012, 7), side=(0, 0, 1))
        for side in (-1, 1):
            m.ring(iron, (side * (edge.x - .05), .030, z), .028, .007, (0, 1, 0), (0, 0, 1), 12, 5)
            m.lathe(iron, (side * (edge.x - .05), 0, z), (0, 1, 0), [(.050, -.006), (.050, .005), (.044, .010), (0, .012)], 14)
    # Grab line outside
    line = []
    for k in range(n):
        line.append(rim(k, .038, .455 - .055 * abs(math.sin(math.pi * k / 6))))
    m.sweep(rope, line, round_bar(.009, 5), side=(0, 1, 0), closed=True)
    return m.build()


# ---- Davits ------------------------------------------------------------------------------------
TOOTH = TAU / 40            # Angle between the quadrant's teeth


def davit_arm(paint, iron):
    """The arm and its quadrant, upright, from the block that the screw moves."""
    m = Gear("DavitArm")
    line = curve([(0, -.06), (0, .55), (0, 1.25), (-.045, 1.82), (-.23, 2.40), (-.60, 2.83), (-1.05, 3.05), (HEAD.x + .02, HEAD.y)], [2, 3, 4, 4, 4, 4, 4])
    steps = len(line) - 1

    def built(i):
        """Two flanges and a web, riveted together, lighter towards the head."""
        t = i / steps
        w, d, f, b = .078 - .030 * t, .118 - .054 * t, .016, .011
        return [(w, d), (w, d - f), (b, d - f - .010), (b, -d + f + .010), (w, -d + f), (w, -d), (-w, -d), (-w, -d + f), (-b, -d + f + .010), (-b, d - f - .010), (-w, d - f), (-w, d)]
    m.sweep(paint, line, built, side=(0, 0, 1))
    for i in range(1, steps, 1):                # Rivets along both flanges, on both faces
        ahead = (line[i + 1] - line[i - 1]).normalized()
        across = Vector((ahead.y, -ahead.x, 0))
        t = i / steps
        for face in (-1, 1):
            for side in (-1, 1):
                m.dome(paint, line[i] + across * face * (.118 - .054 * t) + Vector((0, 0, side * (.050 - .018 * t))), across * face, .011, .007, 5)
    for t in (.30, .62, .86):                   # Stiffeners between the flanges
        i = round(t * steps)
        ahead = (line[i + 1] - line[i - 1]).normalized()
        k = i / steps
        m.bar(paint, line[i] - Vector((ahead.y, -ahead.x, 0)) * (.100 - .054 * k), line[i] + Vector((ahead.y, -ahead.x, 0)) * (.100 - .054 * k), .140 - .058 * k, .012, (0, 0, 1), 0)
    # The quadrant: a plate, a rim and cut teeth
    r, low, high = QUADRANT, -3, 9
    at = lambda q, a: Vector((q * math.sin(a), -q * math.cos(a), 0))
    fan = [Vector((-.10, .16, 0)), Vector((-.09, -.02, 0))] + [at(r - .07, a) for a in np.linspace(low * TOOTH, high * TOOTH, 13)] + [Vector((.09, .16, 0))]
    m.prism(paint, fan, (0, 0, .040))
    teeth = []
    for i in range(low, high):
        for q, a in ((r - .022, i + .08), (r + .018, i + .30), (r + .018, i + .70), (r - .022, i + .92)):
            teeth.append(at(q, a * TOOTH))
    m.prism_ring(iron, teeth, [at(r - .085, a) for a in np.linspace((high - .08) * TOOTH, (low + .08) * TOOTH, 14)], .100)
    # The screw block's trunnion, and the eye at the head
    m.rod(iron, (0, 0, -.172), (0, 0, .172), .052, 20, .004)
    m.rod(iron, HEAD + Vector((.012, 0, 0)), HEAD + Vector((-.028, 0, 0)), .060, 16, .006)
    return m.build()


def davit_frame(twin, paint, iron, rope):
    """The bed, cheeks, rack, screw and crank for one arm or two, with the falls' lead and coil."""
    m = Gear("DavitFrameTwin" if twin else "DavitFrameSingle")
    half = TWIN if twin else SINGLE
    m.bar(paint, (-.50, .0165, 0), (.465, .0165, 0), 2 * half, .035, (0, 0, 1), .004)
    cheeks = (-.52, 0, .52) if twin else (-.24, .24)
    for i in range(6):
        for side in (-1, 1):
            m.dome(paint, (-.46 + .176 * i, .033, side * (half - .025 if not twin else half - .008)), (0, 1, 0), .017, .013, 6)
    shape = [(-.495, .018), (.460, .018), (.460, .10), (.41, .30), (.33, .80), (.27, .86), (-.27, .86), (-.33, .80), (-.41, .30), (-.495, .10)]
    for z in cheeks:
        thick = .022
        m.prism(paint, [Vector((x, y, z)) for x, y in shape], (0, 0, thick))
        outer = (0,) if twin and z == 0 else (1 if z > 0 else -1,)
        # A flange round the cheek and an angle along its foot, both on the outer face
        for face in (outer if outer[0] else (-1, 1)):
            line = [Vector((x * .985, y * .99 + .002, z + face * (.011 + .014))) for x, y in shape[1:]] + [Vector((shape[0][0] * .985, .03, z + face * .025))]
            m.sweep(paint, line, flat(.030, .014, .002), side=(0, 0, 1))
            if not twin:
                for x in (-.30, 0, .30):
                    m.prism(paint, [Vector((x, .018, z + face * .010)), Vector((x, .018, z + face * .155)), Vector((x, .045, z + face * .155)), Vector((x, .42, z + face * .010))], (.014, 0, 0))
            for x, y in ((-.40, .16), (-.36, .40), (-.31, .66), (.40, .16), (.36, .40), (.31, .66)):
                m.dome(paint, (x, y, z + face * .011), (0, 0, face), .012, .008, 6)
    for z0, way in (((-ARM_Z, 1), (ARM_Z, -1)) if twin else ((0, 1),)):
        # The rack: teeth that the quadrant rolls on
        pitch, top = QUADRANT * TOOTH, PIVOT_Y - QUADRANT
        points = [Vector((-.30, .018, z0)), Vector((.51, .018, z0)), Vector((.51, top - .024, z0))]
        for i in range(6, -4, -1):
            points += [Vector(((i + d) * pitch, top + h, z0)) for d, h in ((.40, -.024), (.19, .017), (-.19, .017), (-.40, -.024))]
        points.append(Vector((-.30, top - .024, z0)))
        outline = points[3:-1][::-1]
        m.prism_ring(iron, outline, [Vector((p.x, .018, z0)) for p in points[3:-1]], .104)
        # Screw, its bearings on the cheek, and the crank inboard
        zs = z0 + way * .140
        wall = z0 + way * (.24 if not twin else .30) - way * .011
        m.lathe(iron, (-.56, PIVOT_Y, zs), (1, 0, 0), [(0, 0), (.020, 0), (.020, .13)] + [(r, .13 + .82 * i / 48) for i in range(1, 48) for r in ((.027,) if i % 2 else (.021,))] + [(.018, .95), (.018, 1.02), (0, 1.02)], 10)
        for x in (-.335, .335):
            y0 = PIVOT_Y
            m.lathe(paint, (x - .030, y0, zs), (1, 0, 0), [(.020, 0), (.044, 0), (.048, .004), (.048, .056), (.044, .060), (.020, .060)], 16)
            m.bar(paint, (x, y0, zs + way * .030), (x, y0, wall), .055, .070, (1, 0, 0), .003)
        turn = 1 if way > 0 else -1
        hub, end = Vector((-.545, PIVOT_Y, zs)), Vector((-.545, PIVOT_Y + turn * .215, zs - way * .05))
        m.rod(iron, hub - Vector((.030, 0, 0)), hub + Vector((.030, 0, 0)), .036, 14, .004)
        m.bar(iron, hub, end, .038, .018, (0, 0, 1), .004)
        m.lathe(iron, end + Vector((.012, 0, 0)), (-1, 0, 0), [(0, 0), (.017, 0), (.017, .030), (.013, .034), (.019, .070), (.020, .110), (.015, .150), (0, .154)], 12)
        # The hauling part: under a sheave at the inboard end, to a cleat, and the rest coiled down
        zr = z0 - way * .140
        near = z0 - way * (.24 if not twin else .22)
        lead = Vector((-.47, .20, zr))
        m.lathe(iron, lead - Vector((0, 0, .022)), (0, 0, 1), [(.012, 0), (.060, 0), (.062, .005), (.050, .016), (.050, .028), (.062, .039), (.060, .044), (.012, .044)], 18)
        m.rod(iron, (lead.x, lead.y, zr - .045), (lead.x, lead.y, zr + .045), .014, 10, .002)
        for d in (-.034, .034):
            m.prism(paint, [Vector((-.495, .018, zr + d)), Vector((-.41, .018, zr + d)), Vector((-.43, .235, zr + d)), Vector((-.51, .235, zr + d))], (0, 0, .012))
        cleat = Vector((-.66, .02, zr))
        coil = Vector((-.92, .014, zr))
        m.lathe(iron, (cleat.x, -.002, cleat.z), (0, 1, 0), [(.075, 0), (.075, .010), (.028, .018), (.022, .075), (.030, .095), (0, .100)], 14)
        m.sweep(iron, curve([(cleat.x, .108, cleat.z - .135), (cleat.x, .090, cleat.z - .06), (cleat.x, .088, cleat.z + .06), (cleat.x, .108, cleat.z + .135)], 3), lambda i: round_bar(.013 if 1 < i < 8 else .009, 8), side=(1, 0, 0))
        r = ROPE
        path = [Vector((-.523, .20, zr)), Vector((-.510, .160, zr)), Vector((-.485, .148, zr)), Vector((-.56, .118, zr + .01)), cleat + Vector((.035, .068, -.02)), cleat + Vector((0, .082, -.095)), cleat + Vector((-.040, .066, -.02))]
        path += [cleat + Vector((.030, .100, .055)), cleat + Vector((0, .084, .095)), cleat + Vector((-.036, .070, .04)), cleat + Vector((.028, .102, -.045)), cleat + Vector((0, .096, -.090)), cleat + Vector((-.045, .056, -.02)), coil + Vector((.225, .020, -.03)), coil + Vector((.205, 0, .010))]
        m.sweep(rope, curve(path, 3), round_bar(r, 6), side=(0, 1, 0))
        turns = 26
        spiral = [coil + Vector((q * math.cos(a), 0, q * math.sin(a))) for a, q in ((TAU * i / turns, .055 + 2 * r * .98 * i / turns) for i in range(6 * turns + 1))]
        m.sweep(rope, spiral, round_bar(r, 6), side=(0, 1, 0))
    return m.build()


ROPE = .0125                # Radius of the falls


def block(m, at, way, sheaves, wood, iron):
    """An elm block with iron straps. `way` points from it to the other block of the pair; its
    sheaves turn on a pin across the ship."""
    at, way, pin = Vector(at), Vector(way).normalized(), Vector((1, 0, 0))
    pin = (pin - way * pin.dot(way)).normalized()
    u = pin.cross(way)
    pitch, r = .040, .062
    wide = sheaves * pitch
    shape = [(.088 * math.copysign(abs(math.cos(a)) ** .85, math.cos(a)), .114 * math.sin(a)) for a in (TAU * (i + .5) / 20 for i in range(20))]
    for i in range(sheaves + 1):
        thick = .018 if i in (0, sheaves) else .009
        m.prism(wood, [at + pin * (i * pitch - wide / 2) + u * a + way * b for a, b in shape], pin * thick)
        if i < sheaves:
            m.lathe(iron, at + pin * ((i + .5) * pitch - wide / 2 - .011), pin, [(.010, 0), (r, 0), (r - .009, .007), (r - .009, .015), (r, .022), (.010, .022)], 14)
    for k in (-1, 1):
        m.bar(iron, at + pin * k * (wide / 2 + .012) + way * .070, at + pin * k * (wide / 2 + .012) - way * .125, .034, .007, u, 0)
    m.bar(iron, at - way * .125 - pin * (wide / 2 + .0155), at - way * .125 + pin * (wide / 2 + .0155), .034, .010, u, 0)
    m.rod(iron, at - pin * (wide / 2 + .024), at + pin * (wide / 2 + .024), .015, 8, .002)
    m.rod(iron, at - way * .120, at - way * .165, .017, 10, .002)
    return at - way * .185                      # Where its swivel eye is


def fall(m, head, eye, sheaves, lead, wood, iron, rope):
    """The tackle between an arm's head and a boat's lifting eye, and its hauling part. All in ship axes."""
    way = (eye - head).normalized()
    top, low = head + way * .235, eye - way * .215
    a = block(m, top, way, sheaves, wood, iron)
    b = block(m, low, -way, sheaves, wood, iron)
    pin = Vector((1, 0, 0))
    pin = (pin - way * pin.dot(way)).normalized()
    u = pin.cross(way)
    m.ring(iron, a - way * .012, .027, .009, u, way, 12, 5)
    m.ring(iron, b + way * .004, .027, .009, pin, way, 12, 5)
    for i in range(sheaves):
        x = pin * ((i + .5) * .040 - sheaves * .020)
        for k in (-1, 1):
            m.sweep(rope, [top + x + u * k * .062, low + x + u * k * .062], round_bar(ROPE, 6), side=pin, caps=False)
        for middle, end in ((top, -way), (low, way)):      # Round the sheaves
            m.sweep(rope, [middle + x + (u * math.cos(math.pi * j / 6) + end * math.sin(math.pi * j / 6)) * .062 for j in range(7)], round_bar(ROPE, 6), side=pin, caps=False)
    # Over the side of the last sheave and down to the lead sheave on the frame
    x = pin * ((sheaves - .5) * .040 - sheaves * .020)
    toward = (lead - top).normalized()
    m.rope(rope, [top + x - way * .062 + toward * .03, top + x + toward * .16 + Vector((0, .02, 0)), lead], ROPE)
    return top, low


def cutter_gripes(m, side, wood, canvas, rope, iron):
    """The griping spar across the two arms, its puddings, and the bands that hold the cutter to it."""
    cx, cz = CUTTER
    ends = []
    for z in (cz - CUTTER_FALL_Z, cz + CUTTER_FALL_Z):
        matrix = arm_matrix(side, z, z, cx)
        best = min((ship_point(matrix, (.118 + .052, y, 0)) for y in np.linspace(.1, 1.2, 111)), key=lambda p: abs(p.y - (deck_y(z) + SPAR_Y)))
        ends.append(best)
        m.ring(rope, best, .062, .012, (0, 1, 0), (1, 0, 0), 14, 5)
    a, b = ends
    way = (b - a).normalized()
    m.lathe(wood, a - way * .32, way, [(0, 0), (.034, .004), (.040, .03), (.050, 1.0), (.052, (b - a).length / 2 + .32), (.050, (b - a).length - .36), (.040, (b - a).length + .61), (.034, (b - a).length + .636), (0, (b - a).length + .64)], 18)
    keel = deck_y(cz) + CUTTER_Y
    for k in (-1, 1):
        z = cz + k * .95
        spot = a.lerp(b, (z - a.z) / (b.z - a.z))
        m.lathe(canvas, spot - way * .15, way, [(.050, 0), (.066, .02), (.074, .08), (.075, .15), (.074, .22), (.066, .28), (.050, .30)], 16)
        # Round the spar, over the inboard gunwale, across, and back under the hull
        s = k * .95 / SMALL.l
        rise = slope(cz) * k * .95
        outside = [SMALL.at(s, q, .030) for q in (1, .9, .75, .6, .45, .3, .15, .05)]
        under = [Vector((side * (cx + p.x), keel + p.y + rise, z)) for p in outside]
        under += [Vector((side * cx, keel - .012 + rise, z))] + [Vector((side * (cx - p.x), keel + p.y + rise, z)) for p in outside[:3:-1]]
        cap = [Vector((side * (cx + q * (outside[0].x + .016)), keel + SMALL.at(s, 1).y + .038 + rise, z)) for q in (-1, 1)]
        line = [spot + Vector((side * .02, .085, 0)), cap[0], cap[1]] + under + [spot + Vector((side * .03, -.085, 0))]
        m.sweep(rope, line, flat(.060, .007, .002), side=(0, 0, 1))
        m.ring(rope, spot, .081, .010, (0, 1, 0), (1, 0, 0), 14, 5)


SPAR_Y = .66                # Height of the griping spar above the deck


def falls(side, aft, wood, iron, rope, canvas):
    """All the tackle of one side's forward or after boats, as one mesh in ship axes."""
    m = Gear(f"BoatFalls_{'Port' if side < 0 else 'Stbd'}_{'Aft' if aft else 'Fwd'}")
    for z, frame_z, x, small in arms():
        if (z > 0) != aft:
            continue
        head = ship_point(arm_matrix(side, z, frame_z, x), HEAD + Vector((-.008, 0, 0)))
        middle = min([b[1] for b in BOATS] if not small else [CUTTER[1]], key=lambda q: abs(q - z))
        k = 1 if z > middle else -1
        eye = ship_point(boat_matrix(side, x, middle, small), (0, CUTTER_HOOK, k * 2.30) if small else (0, HOOK_Y, k * HOOK_Z))
        # The lead sheave on the frame, on the far side of the arm from the screw. See davit_frame().
        twin = abs(frame_z - z) > .01
        local = (z - frame_z) * side            # Along the frame, in its own axes
        way = 1 if not twin or local < 0 else -1
        lead = ship_point(frame_matrix(side, frame_z), (-.523, .20, local - way * .140))
        fall(m, head, eye, 2 if small else 3, lead, wood, iron, rope)
    if not aft:
        cutter_gripes(m, side, wood, canvas, rope, iron)
    return m.build()


def boat_matrix(side, x, z, small=False):
    """Boats keep the bow forward on both sides, and lie level with the deck's own rise."""
    return place_matrix((side * x, deck_y(z) + (CUTTER_Y if small else 0), z), 1, slope(z))
