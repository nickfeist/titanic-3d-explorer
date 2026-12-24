"""Cargo cranes, capstans, cargo winches, hatches and anchor cables for the open decks.
Dimensions in metres.

Each function returns one mesh, as in deck_fittings.py: +X is the way it faces, +Y is up, and the
origin is on the deck. Builders place copies with deck_seats.place().

Evidence, from The Shipbuilder's Olympic and Titanic number of 1911, as reproduced on GG Archives
(ggarchives.com/OceanTravel/Titanic/25-ImageLibrary/TheShipbuilder-07-ElectricalEquipment.html):
- Fig. 129, a 2 1/2-ton Stothert & Pitt crane on the ship: a straight riveted jib with latticed
  sides, a narrow column that carries the stays, a drum base with an iron door, one fall with a
  ball weight above its hook.
- Fig. 130, a 3-ton cargo winch by the Sunderland Forge: a round closed gear case with a flared,
  four-spoked warping end, a brake, a motor and a control box on one bed.
- TheShipbuilder-08-WorkingArrangements.html: side anchor cables 3 3/8 inches in diameter.

Estimates: the crane's windowed cab is kept from the model replaced and does not show in Fig. 129,
where the pedestal is also wider. So are the open drum and motor behind the cab, every rivet and
bolt, the capstans, the cable stoppers and all sizes that the sources do not give.
"""
import math

from mathutils import Vector

from deck_fittings import Part
from deck_seats import curve, flat, round_bar

TAU = math.tau
# What the solids in deck_collider_builder.gd and tests/m3/m4_machinery.gd repeat.
PEDESTAL_R, PEDESTAL_TOP = .66, 3.20
HEAD, SHEAVE_R = Vector((7.0, 6.38, 0)), .25
CABLE_D = .0857             # 3 3/8 inches


class Machine(Part):
    def bar(self, mat, a, b, w, t, side=(0, 0, 1), c=.004):
        """A straight bar or a box: w across, towards `side`, and t thick."""
        section = flat(w, t, c) if c else [(w / 2, -t / 2), (w / 2, t / 2), (-w / 2, t / 2), (-w / 2, -t / 2)]
        self.sweep(mat, [a, b], section, side=side)

    def prism(self, mat, points, thick):
        """A flat plate cut to a shape."""
        k, thick = len(points), Vector(thick)
        verts = [Vector(p) + thick * d for d in (-.5, .5) for p in points]
        faces = [tuple(range(k)), tuple(range(k, 2 * k))] + [(i, (i + 1) % k, (i + 1) % k + k, i + k) for i in range(k)]
        self.add(mat, verts, faces, [[(verts[i].x + verts[i].z, verts[i].y) for i in f] for f in faces])

    def rivets(self, mat, a, b, axis, step, r=.011, n=5):
        a, b = Vector(a), Vector(b)
        count = max(1, round((b - a).length / step))
        for i in range(count + 1):
            self.dome(mat, a.lerp(b, i / count), axis, r, r * .6, n)

    def ring_of_rivets(self, mat, r, y, count, size=.012):
        """Rivets round an upright drum."""
        for i in range(count):
            a = TAU * (i + .5) / count
            out = Vector((math.cos(a), 0, math.sin(a)))
            self.dome(mat, out * r + Vector((0, y, 0)), out, size, size * .6, 5)

    def bent(self, mat, r, thick, a0, a1, y0, y1, steps=8):
        """A plate bent round an upright drum. Angles in degrees."""
        verts = []
        for k in range(steps + 1):
            a = math.radians(a0 + (a1 - a0) * k / steps)
            verts += [Vector((q * math.cos(a), y, q * math.sin(a))) for q, y in ((r - .01, y0), (r + thick, y0), (r + thick, y1), (r - .01, y1))]
        faces = [(4 * k + i, 4 * k + (i + 1) % 4, 4 * k + 4 + (i + 1) % 4, 4 * k + 4 + i) for k in range(steps) for i in range(4)]
        faces += [(0, 1, 2, 3), tuple(4 * steps + i for i in range(4))]
        self.add(mat, verts, faces, [[(k * .1, verts[k].y) for k in f] for f in faces])

    def window(self, frame, glass, middle, u, w, h, out):
        """A framed pane. u is the level way across it and `out` the way it faces."""
        middle, u, out, up = Vector(middle), Vector(u), Vector(out), Vector((0, 1, 0))
        for s in (-1, 1):
            self.bar(frame, middle + u * s * (w / 2 + .015) - up * (h / 2 + .035), middle + u * s * (w / 2 + .015) + up * (h / 2 + .035), .05, .062, u)
            self.bar(frame, middle + up * s * (h / 2 + .015) - u * (w / 2 - .01), middle + up * s * (h / 2 + .015) + u * (w / 2 - .01), .05, .062, up)
        self.bar(glass, middle - up * (h / 2 - .004), middle + up * (h / 2 - .004), w - .012, .006, u, 0)


def pedestal(m, buff, iron):
    r = PEDESTAL_R
    m.lathe(buff, (0, 0, 0), (0, 1, 0), [(.80, -.07), (.80, .040), (.792, .048), (r + .035, .050), (r + .010, .075), (r, .11), (r, 1.60), (r + .008, 1.60), (r + .008, 1.72), (r, 1.72),
                                       (r, 2.98), (r + .03, 3.01), (.78, 3.02), (.785, 3.028), (.785, 3.075), (.775, 3.085), (.5, 3.085)], 48)
    m.bolts(iron, .752, .048, 24, .020)
    for i in range(12):                 # Knees between the bolts
        a = TAU * i / 12
        out, across = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        m.prism(buff, [out * q + Vector((0, y, 0)) for q, y in ((r - .01, .045), (.785, .045), (.785, .07), (r + .02, .34), (r - .01, .34))], across * .016)
    for y in (.20, 1.66, 2.90):
        m.ring_of_rivets(buff, r + (.008 if y == 1.66 else 0), y, 24, .014)
    # A lapped seam down one side, and an iron door as in Fig. 129
    m.bent(buff, r, .008, 196, 208, .115, 1.59, 2)
    m.bent(buff, r, .008, 16, 28, 1.73, 2.965, 2)
    for deg, low, high in ((198, .30, 1.55), (206, .30, 1.55), (18, 1.80, 2.85), (26, 1.80, 2.85)):
        a = math.radians(deg)
        out = Vector((math.cos(a), 0, math.sin(a)))
        m.rivets(buff, out * (r + .008) + Vector((0, low, 0)), out * (r + .008) + Vector((0, high, 0)), out, .09)
    m.bent(iron, r, .014, 122, 178, .24, 1.56, 12)
    m.bent(iron, r + .012, .014, 126, 174, .29, 1.51, 12)
    for y in (.50, 1.30):
        m.bent(iron, r + .024, .012, 118, 150, y - .028, y + .028, 7)
        a = math.radians(119)
        m.lathe(iron, (.705 * math.cos(a), y, .705 * math.sin(a)), (0, 1, 0), [(0, -.05), (.018, -.05), (.018, .05), (0, .05)], 10)
    a = math.radians(169)
    knob = Vector((math.cos(a), 0, math.sin(a)))
    m.lathe(iron, knob * (r + .024) + Vector((0, .90, 0)), knob, [(.034, 0), (.034, .01), (.012, .014), (.012, .045), (0, .045)], 12)
    m.bar(iron, knob * (r + .075) + Vector((0, .905, 0)), knob * (r + .075) + Vector((0, .77, 0)), .024, .014, knob.cross(Vector((0, 1, 0))))
    # Rungs up to the cab's door
    for k in range(9):
        y = .42 + .32 * k
        path = [(-.17, y, r - .03), (-.17, y, r + .105), (-.155, y, r + .12), (.155, y, r + .12), (.17, y, r + .105), (.17, y, r - .03)]
        m.sweep(iron, path, round_bar(.0115, 6), side=(0, 1, 0), caps=False)


def slewing_gear(m, buff, iron):
    """The toothed ring and the roller path under the turning platform."""
    teeth, rings = 48, []
    for y in (3.080, 3.150):
        rings.append([Vector((q * math.cos(a), y, q * math.sin(a))) for i in range(teeth)
                      for q, a in ((.735, TAU * i / teeth), (.735, TAU * (i + .40) / teeth), (.775, TAU * (i + .52) / teeth), (.775, TAU * (i + .88) / teeth))])
    m.shell(rings, [iron], [0, .1])
    m.lathe(iron, (0, 0, 0), (0, 1, 0), [(.69, 3.14), (.69, 3.19), (.66, 3.20), (.4, 3.20)], 48)
    # The platform, 2.05 m long
    outline = []
    for cx, cz, start in ((.85, .62, 0), (-.72, .62, 90), (-.72, -.62, 180), (.85, -.62, 270)):
        outline += [(cx + .23 * math.cos(math.radians(start + 15 * k)), cz + .23 * math.sin(math.radians(start + 15 * k))) for k in range(7)]
    m.prism(buff, [(x, 3.235, z) for x, z in outline], (0, .07, 0))
    for i, (x, z) in enumerate(outline):
        if i % 2 == 0:
            m.dome(buff, (x * .965, 3.270, z * .95), (0, 1, 0), .013, .009, 6)


def cab(m, buff, iron, glass):
    """The driver's cab: x -.05 to .85, z +-.80, and 5.0 up to its eaves."""
    x0, x1, wide, low, top, t = -.05, .85, .80, 3.27, 5.0, .03
    sill, head = 4.17, 4.79
    up = Vector((0, 1, 0))

    def wall(a, b, out, panes):
        """A wall from a to b on the ground, with panes given as (from, to) along it."""
        a, b, out = Vector(a), Vector(b), Vector(out)
        u = (b - a).normalized()
        long = (b - a).length
        edges = [0.0] + [q for p in panes for q in p] + [long]
        slab = lambda s0, s1, y0, y1: m.bar(buff, a + u * (s0 + s1) / 2 + up * y0, a + u * (s0 + s1) / 2 + up * y1, s1 - s0, t, u, 0)
        slab(0, long, low, sill if panes else top)
        if panes:
            slab(0, long, head, top)
            for s0, s1 in zip(edges[::2], edges[1::2]):
                slab(s0, s1, sill, head)
        for s0, s1 in panes:
            m.window(buff, glass, a + u * (s0 + s1) / 2 + up * (sill + head) / 2, u, s1 - s0, head - sill, out)
        # A framed panel below the sill, and rivets along the foot and the eaves
        face = a + out * (t / 2 + .006)
        for s0, s1 in ([(.07, long / 2 - .02), (long / 2 + .02, long - .07)] if long > 1.2 else [(.07, long - .07)]):
            for y in (low + .13, sill - .09):
                m.bar(buff, face + u * s0 + up * y, face + u * s1 + up * y, .035, .014, up)
            for s in (s0 + .0175, s1 - .0175):
                m.bar(buff, face + u * s + up * (low + .147), face + u * s + up * (sill - .107), .035, .014, u)
        for y in (low + .055, top - .045):
            m.rivets(buff, a + out * t / 2 + u * .07 + up * y, a + out * t / 2 + u * (long - .07) + up * y, out, .15, .010)

    wall((x1, 0, -wide), (x1, 0, wide), (1, 0, 0), [(.08, .76), (.84, 1.52)])
    wall((x0, 0, -wide), (x0, 0, wide), (-1, 0, 0), [])
    wall((x0, 0, -wide), (x1, 0, -wide), (0, 0, -1), [(.15, .75)])
    wall((x0, 0, wide), (x1, 0, wide), (0, 0, 1), [(.24, .66)])
    for x, sx in ((x0, -1), (x1, 1)):           # Corner angles
        for sz in (-1, 1):
            m.bar(buff, (x, low, sz * wide), (x, top, sz * wide), .06, .06, (1, 0, 0), .012)
    # The door is hung over the wall that holds its window.
    face = wide + t / 2 + .012
    for x in (.115, .785):
        m.bar(buff, (x, low + .03, face), (x, 4.90, face), .05, .026, (1, 0, 0))
    for y in (low + .055, 4.875):
        m.bar(buff, (.14, y, face), (.76, y, face), .05, .026, (0, 1, 0))
    for y in (3.62, 4.60):
        m.bar(iron, (.10, y, face + .017), (.24, y, face + .017), .035, .012, (0, 1, 0))
        m.lathe(iron, (.092, y, face + .018), (0, 1, 0), [(0, -.045), (.013, -.045), (.013, .045), (0, .045)], 10)
    m.lathe(iron, (.755, 4.05, face), (0, 0, 1), [(.026, .01), (.026, .022), (.011, .025), (.011, .055), (0, .055)], 12)
    m.bar(iron, (.765, 4.05, face + .052), (.64, 4.05, face + .052), .020, .012, (0, 1, 0))
    m.sweep(iron, [(.03, 3.55, wide), (.03, 3.55, wide + .075), (.03, 3.57, wide + .09), (.03, 4.53, wide + .09), (.03, 4.55, wide + .075), (.03, 4.55, wide)], round_bar(.012, 8), side=(1, 0, 0), caps=False)
    # The step below the door, on two brackets
    m.bar(buff, (.10, 3.275, wide + .16), (.72, 3.275, wide + .16), .24, .022, (0, 0, 1))
    for x in (.16, .66):
        m.prism(buff, [(x, 3.262, wide + .02), (x, 3.262, wide + .26), (x, 3.21, wide + .04)], (.014, 0, 0))
    # A barrel roof with a drip edge
    arc = [(-.90 + 1.80 * k / 16, 5.005 + .215 * (1 - (2 * k / 16 - 1) ** 2)) for k in range(17)]
    m.cloth(buff, [[(x, y + .03, z) for z, y in arc] for x in (-.12, .37, .96)], .034, 1)
    for x in (x0, x1):
        inner = [(x, min(y, 5.005 + .215 * (1 - (z / .9) ** 2)) - .002, z) for z, y in arc if abs(z) < wide]
        m.prism(buff, [(x, top - .01, -wide), *inner, (x, top - .01, wide)], (.03, 0, 0))
    m.lathe(buff, (.45, 0, 0), (0, 1, 0), [(.05, 5.23), (.05, 5.31), (.11, 5.305), (.115, 5.315), (.08, 5.36), (0, 5.38)], 20)
    # Inside: a floor, a seat and two controllers
    m.bar(iron, (.02, 3.285, 0), (.80, 3.285, 0), 1.5, .012, (0, 0, 1), 0)
    m.lathe(iron, (.22, 0, 0), (0, 1, 0), [(.12, 3.29), (.10, 3.31), (.025, 3.33), (.025, 3.70), (.17, 3.72), (.17, 3.76), (0, 3.77)], 18)
    for z in (-.36, .36):
        m.lathe(iron, (.60, 0, z), (0, 1, 0), [(.14, 3.29), (.13, 3.32), (.12, 4.02), (.14, 4.03), (.14, 4.06), (0, 4.08)], 20)
        m.bar(iron, (.60, 4.095, z), (.42, 4.095, z), .022, .016)
        m.lathe(iron, (.43, 4.095, z), (0, 1, 0), [(.014, 0), (.018, .05), (.02, .09), (0, .105)], 8)


def hoist(m, buff, iron):
    """The column that carries the stays, and the winch and motor behind the cab."""
    for s in (-1, 1):
        z = s * .26
        m.prism(buff, [(-.41, 3.27, z), (-.12, 3.27, z), (-.15, 6.42, z), (-.18, 6.51, z), (-.25, 6.55, z), (-.32, 6.51, z), (-.35, 6.42, z)], (0, 0, .018))
        for x0, x1 in ((-.40, -.34), (-.13, -.16)):         # Its edges are stiffened with angles.
            m.bar(buff, (x0, 3.27, z + s * .024), (x1, 6.40, z + s * .024), .035, .045, (1, 0, 0))
        m.rivets(buff, (-.375, 3.45, z + s * .009), (-.318, 6.3, z + s * .009), (0, 0, s), .19, .010)
        m.bar(buff, (-.265, 3.285, z + s * .05), (-.265, 3.285, z - s * .05), .36, .03, (1, 0, 0))
    for y in (3.9, 4.5, 5.35, 5.95):
        m.bar(buff, (-.265, y, -.255), (-.265, y, .255), .14, .014, (1, 0, 0))
    pin = Vector((-.25, 6.38, 0))
    m.lathe(iron, pin, (0, 0, 1), [(0, -.40), (.045, -.40), (.045, -.385), (.030, -.385), (.030, .385), (.045, .385), (.045, .40), (0, .40)], 16)
    sheave(m, iron, pin, .17)
    # Drum: flanged ends, wire wound on, on two bearings
    d = Vector((-.655, 3.74, 0))
    r, half, wire = .19, .36, .022
    m.lathe(iron, d, (0, 0, 1), [(0, -half - .02), (.265, -half - .02), (.265, -half + .005), (r - .01, -half + .005), (r - .01, half - .005), (.265, half - .005), (.265, half + .02), (0, half + .02)], 32)
    turns = 15                              # Of wire, each a ridge
    pitch = 2 * (half - .02) / turns
    ridges = [(r + h, -half + .02 + pitch * (k + q)) for k in range(turns) for q, h in ((0, 0), (.5, wire))]
    m.lathe(iron, d, (0, 0, 1), ridges + [(r, half - .02)], 24)
    m.lathe(iron, d, (0, 0, 1), [(0, -.52), (.032, -.52), (.032, .52), (0, .52)], 14)
    for s in (-1, 1):
        z = s * .45
        m.prism(buff, [(d.x + x, y, z) for x, y in ((-.22, 3.27), (.22, 3.27), (.22, 3.31), (.085, 3.76), (.05, 3.82), (-.05, 3.82), (-.085, 3.76), (-.22, 3.31))], (0, 0, .055))
        m.lathe(iron, d + Vector((0, 0, z)), (0, 0, s), [(.055, .02), (.055, .055), (.045, .062), (0, .064)], 16)
        for x in (-.17, .17):
            m.dome(iron, (d.x + x, 3.31 - .003, z + s * .001), (0, 1, 0), .014, .012, 6)
    # Gear case on one side, motor on the other
    m.lathe(buff, d + Vector((0, 0, .53)), (0, 0, 1), [(0, 0), (.285, 0), (.30, .012), (.30, .035), (.315, .038), (.315, .066), (.30, .069), (.30, .10), (.285, .115), (.10, .12), (.09, .135), (0, .135)], 32)
    for i in range(12):
        a = TAU * i / 12
        m.dome(buff, d + Vector((.268 * math.cos(a), .268 * math.sin(a), .645)), (0, 0, 1), .012, .009, 6)
    e = Vector((-.655, 3.58, -.50))
    m.lathe(iron, e, (0, 0, -1), [(0, 0), (.15, 0), (.195, .02), (.20, .03), (.20, .27), (.195, .28), (.15, .31), (.06, .315), (.055, .33), (0, .33)], 28)
    for k in (.06, .24):
        m.lathe(iron, e, (0, 0, -1), [(.198, k - .012), (.208, k - .010), (.208, k + .010), (.198, k + .012)], 28)
    m.bar(buff, (-.655, 3.33, -.53), (-.655, 3.33, -.77), .34, .12, (1, 0, 0))


def sheave(m, iron, at, r):
    """A grooved wheel. A wire in its groove runs r from the middle."""
    rim = [(r + .030, -.036), (r + .030, -.028), (r - .010, -.010), (r - .010, .010), (r + .030, .028), (r + .030, .036)]
    m.lathe(iron, at, (0, 0, 1), [(.05, -.045), *[(r - .035, -.036), *rim, (r - .035, .036)], (.05, .045)], 32)


def jib(m, buff, iron):
    """Two latticed girders, deepest in the middle, that draw together towards the head."""
    heel = Vector((1.0, 3.50, 0))
    run = HEAD - heel
    long, ahead = run.length, run.normalized()
    up = Vector((-ahead.y, ahead.x, 0))
    deep = lambda t: .22 + .24 * math.sin(math.pi * min(max(t, 0), 1)) ** .85
    half = lambda t: .32 - .18 * t
    spot = lambda t, s, e: heel + ahead * long * t + up * (e * deep(t) / 2) + Vector((0, 0, s * half(t)))
    bays = 15
    steps = [k / 12 for k in range(13)]
    for s in (-1, 1):
        out = Vector((0, 0, s))
        for e in (-1, 1):
            leg, thick = .075, .011
            angle = [(0, 0), (0, -e * leg), (-thick, -e * leg), (-thick, -e * thick), (-leg, -e * thick), (-leg, 0)]
            # sweep() measures "up" as ahead x side, so a girder on the other side is turned over.
            m.sweep(buff, [spot(t, s, e) for t in steps], [(a, -s * b) for a, b in angle], side=out)
            for a, b in zip(steps, steps[1:]):
                for k in range(2):
                    t = a + (b - a) * (k + .5) / 2
                    m.dome(buff, spot(t, s, e) - up * e * .036, out, .013, .008, 5)
        for k in range(bays):
            t0, t1, e = .03 + .92 * k / bays, .03 + .92 * (k + 1) / bays, 1 if k % 2 else -1
            for f in (1, -1):               # Crossed, one bar inside the other
                m.bar(buff, spot(t0, s, e * f) - up * e * f * .04 - out * (.017 + .005 * f), spot(t1, s, -e * f) + up * e * f * .04 - out * (.017 + .005 * f), .045, .009, up, 0)
        # Plates at the heel and the head, with the bosses for the pins
        for t0, t1 in ((-.012, .085), (.925, .995)):
            m.prism(buff, [spot(t0, s, 1) - out * .017, spot(t1, s, 1) - out * .017, spot(t1, s, -1) - out * .017, spot(t0, s, -1) - out * .017], out * .012)
        m.lathe(buff, heel + out * .32, out, [(.13, -.03), (.13, .012), (.12, .020), (.05, .022)], 24)
        m.lathe(buff, HEAD + out * .14, out, [(.17, -.022), (.17, .008), (.16, .016), (.06, .018), (.06, .04), (0, .042)], 32)
    for e in (-1, 1):                       # Lacing across the top and the bottom
        for k in range(bays):
            t0, t1, s = .05 + .86 * k / bays, .05 + .86 * (k + 1) / bays, 1 if k % 2 else -1
            m.bar(buff, spot(t0, s, e) - up * e * .017 - Vector((0, 0, s * .04)), spot(t1, -s, e) - up * e * .017 + Vector((0, 0, s * .04)), .045, .010, Vector((0, 0, 1)), 0)
    m.lathe(iron, heel, (0, 0, 1), [(0, -.40), (.036, -.40), (.036, .40), (0, .40)], 16)
    for s in (-1, 1):                       # Lugs on the platform hold the heel pin.
        m.prism(buff, [(1.0 + x, y, s * .37) for x, y in ((-.12, 3.265), (.07, 3.265), (.07, 3.50), (.045, 3.555), (0, 3.575), (-.045, 3.555), (-.07, 3.50))], (0, 0, .03))
    m.lathe(iron, HEAD, (0, 0, 1), [(0, -.185), (.030, -.185), (.030, .185), (0, .185)], 16)
    sheave(m, iron, HEAD, SHEAVE_R)
    # Topping stays, two each side, from the column to an eye bar on the head
    for s in (-1, 1):
        for y, t in ((.026, .955), (-.026, .82)):
            a, b = Vector((-.25, 6.38 + y, s * .345)), spot(t, s, 1) + up * .055 + Vector((0, 0, s * .012))
            m.sweep(iron, [a, b], round_bar(.011, 7), side=(0, 0, 1))
            way = (b - a).normalized()
            for q, w in ((a, way), (b, -way)):
                m.lathe(iron, q + w * .06, w, [(.012, 0), (.020, .01), (.020, .16), (.012, .20)], 10)
            m.lathe(iron, b, (0, 0, 1), [(0, -.032), (.020, -.032), (.020, .032), (0, .032)], 10)
            m.bar(buff, b - up * .075, b + up * .028, .07, .012, ahead)


def fall(m, iron):
    """The wire from the drum, over both sheaves, and what hangs plumb on the end of it."""
    r = .011
    column = Vector((-.25, 6.38, 0))
    over = lambda c, q, a0, a1, n: [c + Vector((q * math.cos(math.radians(a0 + (a1 - a0) * k / n)), q * math.sin(math.radians(a0 + (a1 - a0) * k / n)), 0)) for k in range(n + 1)]
    tilt = -math.degrees(math.asin((SHEAVE_R - .17) / 7.25))
    path = [Vector((-.655 + .20, 3.80, 0))] + over(column, .17, 180, 90 - tilt * -1, 8) + over(HEAD, SHEAVE_R, 90 - tilt * -1, 0, 8)
    plumb = HEAD.x + SHEAVE_R
    m.sweep(iron, path + [Vector((plumb, 3.24, 0))], round_bar(r, 8), side=(0, 0, 1))
    at = (plumb, 0, 0)
    # Socket, ball weight, swivel and hook
    ball = [(.15 * math.sin(math.radians(a)), 3.03 + .15 * math.cos(math.radians(a))) for a in range(160, 10, -20)]
    m.lathe(iron, at, (0, 1, 0), [(0, 2.80), (.030, 2.80), (.036, 2.812), (.036, 2.855), (.026, 2.865), (.026, 2.885), *ball, (.034, 3.185), (.030, 3.26), (.020, 3.32), (0, 3.325)], 24)
    low = Vector((plumb, 2.617, 0))
    line = curve([low + Vector(p) for p in ((0, .21, 0), (0, .135, 0), (.058, .078, 0), (.086, 0, 0), (.060, -.062, 0), (0, -.086, 0), (-.060, -.062, 0), (-.087, 0, 0), (-.100, .055, 0))], 3)
    size = lambda i: .018 + .013 * math.sin(math.pi * min(1, i / (len(line) - 1) * 1.05)) - (.010 * max(0, i / (len(line) - 1) - .8) / .2)
    m.sweep(iron, line, lambda i: round_bar(size(i), 8), side=(0, 0, 1))


def cargo_crane(buff, iron, glass):
    m = Machine("CargoCrane")
    pedestal(m, buff, iron)
    slewing_gear(m, buff, iron)
    cab(m, buff, iron, glass)
    hoist(m, buff, iron)
    jib(m, buff, iron)
    fall(m, iron)
    return m.build()


# ---- Capstan ---------------------------------------------------------------------------------
def capstan(iron, brass):
    """1.10 m high on a bed 1.48 m across, with eight whelps and eight bar sockets."""
    m = Machine("Capstan")
    m.lathe(iron, (0, 0, 0), (0, 1, 0), [(.74, -.05), (.74, .032), (.732, .042), (.655, .046), (.640, .070), (.600, .088), (.585, .125), (.40, .13)], 64)
    m.bolts(iron, .695, .043, 16, .021)
    for i in range(4):                      # Pawls on the foot of the barrel
        a = TAU * (i + .5) / 4
        out, across = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        m.bar(iron, out * .555 - across * .11 + Vector((0, .148, 0)), out * .535 + across * .10 + Vector((0, .148, 0)), .055, .04, out, .008)
        m.dome(iron, out * .555 - across * .08 + Vector((0, .168, 0)), (0, 1, 0), .022, .014, 8)

    def ring(y, offsets, radius):
        return [Vector((radius(d) * math.cos(math.radians(45 * k + d)), y, radius(d) * math.sin(math.radians(45 * k + d)))) for k in range(8) for d in offsets]
    waist = [(.128, .520), (.175, .515), (.22, .455), (.30, .385), (.42, .340), (.54, .335), (.65, .365), (.73, .415), (.775, .430)]
    whelp = lambda y: .050 if .2 < y < .74 else .012
    rings = [ring(y, (-9.6, -8.2, -4, 0, 4, 8.2, 9.6, 16, 22.5, 29), lambda d, r=r, y=y: r + (whelp(y) if abs(d) < 9 else 0)) for y, r in waist]
    m.shell(rings, [iron] * (len(rings) - 1), [y for y, _ in waist])
    # The drumhead, with a real hole for each bar
    hole = lambda r: lambda d: .33 if abs(d) < 5 else r
    offsets = (-5.05, -4.95, 4.95, 5.05, 14, 22.5, 31)
    solid = lambda r: lambda d: r
    head = [(.770, solid(.430)), (.785, solid(.468)), (.800, solid(.476)), (.838, solid(.476)), (.839, hole(.476)), (.921, hole(.476)), (.922, solid(.476)),
            (.955, solid(.476)), (.972, solid(.466)), (.990, solid(.430)), (1.020, solid(.320)), (1.040, solid(.180))]
    rings = [ring(y, offsets, r) for y, r in head]
    m.shell(rings, [iron] * (len(rings) - 1), [y for y, _ in head])
    m.bolts(iron, .375, 1.004, 8, .018, turn=0)
    m.lathe(brass, (0, 0, 0), (0, 1, 0), [(.150, 1.03), (.150, 1.050), (.142, 1.060), (.115, 1.064), (.108, 1.072), (.07, 1.086), (0, 1.092)], 32)
    return m.build()


# ---- Cargo winch and hatch -------------------------------------------------------------------
WINCH = (.75, 1.70, .43)        # Width, length, and how far the bed reaches past the gear case


def cargo_winch(paint, iron):
    """Fig. 130, made 1.7 m long to stand beside a hatch. The warping end faces +X."""
    m = Machine("CargoWinch")
    x, before, after = .335, -WINCH[2], WINCH[1] - WINCH[2]
    m.bar(paint, (x, .095, before), (x, .095, after), .56, .27, (1, 0, 0), .014)
    m.bar(paint, (x, .235, before - .01), (x, .235, after + .01), .585, .03, (1, 0, 0), .008)
    face = x + .28
    for z0, z1 in ((before + .06, .30), (.42, after - .07)):
        m.bar(paint, (face + .003, .11, z0), (face + .003, .11, z1), .16, .012, (0, 1, 0))
        for y in (.055, .165):
            m.rivets(iron, (face + .009, y, z0 + .04), (face + .009, y, z1 - .04), (1, 0, 0), .19, .012, 6)
    c = Vector((0, .62, 0))
    # The gear case, split across the middle and bolted up
    m.lathe(paint, c, (1, 0, 0), [(0, .075), (.36, .075), (.42, .085), (.440, .11), (.440, .185), (.462, .19), (.462, .245), (.440, .25), (.440, .325), (.42, .35), (.36, .36), (.215, .365), (.205, .38), (0, .38)], 44)
    for i in range(16):
        a = TAU * (i + .5) / 16
        m.dome(iron, c + Vector((.360, .39 * math.cos(a), .39 * math.sin(a))), (1, 0, 0), .013, .010, 6)
    for s in (-1, 1):
        for y in (-.024, .024):
            m.bar(paint, c + Vector((.10, y, s * .475)), c + Vector((.335, y, s * .475)), .10, .034, (0, 0, 1), .008)
        for q in (.14, .295):
            m.lathe(iron, c + Vector((q, 0, s * .490)), (0, 1, 0), [(0, -.065), (.016, -.065), (.016, .065), (0, .065)], 6)
    m.prism(paint, [(.215, .24, -.36), (.215, .24, .36), (.215, .30, .355), (.215, .46, .25), (.215, .46, -.25), (.215, .30, -.355)], (.25, 0, 0))
    # The flared warping end, hollow with four spokes
    m.lathe(iron, c, (1, 0, 0), [(.150, .37), (.152, .40), (.165, .45), (.200, .54), (.262, .64), (.288, .675), (.298, .695), (.296, .712), (.282, .718), (.262, .705), (.225, .640), (.165, .55), (.150, .52), (0, .52)], 48)
    m.lathe(iron, c, (1, 0, 0), [(.058, .51), (.058, .690), (.048, .700), (.030, .700), (.030, .725), (0, .728)], 20)
    for i in range(4):
        a = TAU * (i + .5) / 4
        out = Vector((0, math.cos(a), math.sin(a)))
        m.bar(iron, c + out * .045 + Vector((.655, 0, 0)), c + out * .252 + Vector((.655, 0, 0)), .042, .030, out.cross(Vector((1, 0, 0))), .008)
    # Worm shaft, brake with its springs, and the coupling to the motor
    w = Vector((.27, .425, 0))
    m.lathe(paint, w, (0, 0, 1), [(0, -.47), (.055, -.47), (.062, -.46), (.062, -.40), (.085, -.39), (.085, .40), (.075, .42), (0, .42)], 24)
    m.lathe(iron, w, (0, 0, 1), [(0, .40), (.034, .40), (.034, .45), (.150, .455), (.158, .465), (.158, .535), (.150, .545), (.05, .55), (.05, .62), (0, .62)], 32)
    for s in (-1, 1):
        q = w + Vector((s * .172, 0, .50))
        m.sweep(iron, [q + Vector((-s * .02, -.16, 0)), q + Vector((0, -.08, 0)), q + Vector((s * .008, 0, 0)), q + Vector((0, .09, 0)), q + Vector((-s * .02, .20, 0))], flat(.07, .024), side=(0, 0, 1))
    m.lathe(iron, w + Vector((-.17, .185, .50)), (1, 0, 0), [(0, 0), (.012, 0), (.012, .34), (0, .34)], 10)
    coil = [w + Vector((-.10 + .20 * k / 48, .185 + .030 * math.cos(TAU * k / 7), .50 + .030 * math.sin(TAU * k / 7))) for k in range(49)]
    m.sweep(iron, coil, round_bar(.007, 4), side=(1, 0, 0))
    # Motor and control box
    e = Vector((.32, .47, .62))
    m.lathe(paint, e, (0, 0, 1), [(0, 0), (.12, 0), (.205, .025), (.225, .035), (.225, .055), (.212, .06), (.212, .30), (.225, .305), (.225, .33), (.20, .345), (.10, .36), (0, .36)], 40)
    for i in range(8):
        a = TAU * (i + .5) / 8
        m.dome(iron, e + Vector((.185 * math.cos(a), .185 * math.sin(a), .020)), (0, 0, -1), .012, .010, 6)
    m.bar(paint, (.32, .62, 1.0), (.32, .62, 1.235), .44, .74, (1, 0, 0), .012)
    m.bar(paint, (.32, .80, .80), (.32, .80, 1.01), .40, .34, (1, 0, 0), .012)
    m.bar(paint, (.32, .985, .785), (.32, .985, 1.25), .47, .030, (1, 0, 0), .010)
    m.lathe(iron, (.32, 1.0, 1.10), (0, 1, 0), [(.035, 0), (.035, .012), (.014, .016), (.014, .05), (0, .05)], 12)
    m.bar(iron, (.32, 1.045, 1.10), (.46, 1.045, 1.10), .024, .016)
    m.lathe(iron, (.45, 1.045, 1.10), (0, 1, 0), [(.013, 0), (.018, .04), (.018, .075), (0, .09)], 8)
    # The brake pedal's long lever, outboard
    m.sweep(iron, curve([(.65, .17, .36), (.65, .21, .50), (.65, .24, .75), (.65, .27, 1.05), (.65, .29, 1.22)], 3), flat(.045, .016), side=(0, 1, 0))
    m.bar(iron, (.66, .300, 1.13), (.66, .300, 1.25), .10, .012, (1, 0, 0))
    m.lathe(iron, (face, .17, .37), (1, 0, 0), [(.035, 0), (.035, .02), (.02, .022), (.02, .055), (0, .055)], 12)
    return m.build()


def cargo_hatch(name, paint, canvas, wood, iron, w, l, winches=0.0):
    """A steel coaming under a tarpaulin, battened and wedged. Its top is 0.80 m above the deck.
    winches is how far each side of the middle a winch hides the long sides' brackets."""
    m = Machine(name)
    m.plate(paint, w, l, .14, [(0, -.06), (0, .020), (0, .600), (-.050, .604), (-.055, .612), (-.055, .626), (-.050, .634), (.010, .636)], 6)
    m.plate(canvas, w, l, .14, [(-.004, .46), (-.006, .50), (-.007, .636), (.004, .700), (.022, .735), (.060, .752), (.42, .790), (.80, .800)], 6)
    edges = [((s * w / 2, 0), (0, 1), (s, 0), l) for s in (-1, 1)] + [((0, s * l / 2), (1, 0), (0, s), w) for s in (-1, 1)]
    for (mx, mz), (ux, uz), (ox, oz), long in edges:
        at = lambda s, y, o: Vector((mx + ux * s + ox * o, y, mz + uz * s + oz * o))
        u, out = Vector((ux, 0, uz)), Vector((ox, 0, oz))
        m.bar(paint, at(-long / 2 + .15, .575, .016), at(long / 2 - .15, .575, .016), .060, .012, (0, 1, 0))
        count = max(2, round((long - .4) / .52))
        for k in range(count + 1):
            s = -long / 2 + .2 + (long - .4) * k / count
            for d in (-.045, .045):         # A cleat, and the wedge driven behind it
                m.bar(paint, at(s + d, .528, .034), at(s + d, .592, .034), .012, .068, u, .002)
            m.bar(paint, at(s - .05, .560, .064), at(s + .05, .560, .064), .058, .010, (0, 1, 0), .002)
            m.prism(wood, [at(s - .10, .55, .024), at(s + .11, .55, .024), at(s + .11, .55, .058), at(s - .10, .55, .034)], (0, .045, 0))
        count = max(2, round((long - .5) / .75))
        for k in range(count + 1):
            s = -long / 2 + .25 + (long - .5) * k / count
            if ox and abs(s) < winches:
                continue
            m.prism(paint, [at(s, -.03, -.004), at(s, -.03, .13), at(s, .03, .13), at(s, .49, .022), at(s, .49, -.004)], u * .014)
        for y in (.055, .43):
            clear = winches if ox else 0
            for a, b in ([(-long / 2 + .18, -clear), (clear, long / 2 - .18)] if clear and long / 2 - .18 > clear else [(-long / 2 + .18, long / 2 - .18)] if not clear else []):
                m.rivets(paint, at(a, y, 0), at(b, y, 0), out, .12)
    return m.build()


# ---- Anchor cable ----------------------------------------------------------------------------
def link(m, iron, a, b, roll):
    """One studded link whose ends bear on the places a and b."""
    d = CABLE_D
    middle, ahead = (a + b) / 2, (b - a).normalized()
    side = ahead.cross(Vector((0, 1, 0))).normalized()
    up = side.cross(ahead)
    across = side * math.cos(roll) + up * math.sin(roll)
    r = 1.3 * d                             # The bends; the link is 3.6 d wide and 6 d long.
    straight = (b - a).length / 2 + d / 2 - r
    path = [middle + ahead * (e * straight + r * math.cos(t)) + across * r * math.sin(t)
            for e, start in ((1, -90), (-1, 90)) for t in (math.radians(start + 22.5 * k) for k in range(9))]
    m.sweep(iron, path, round_bar(d / 2, 8), side=across.cross(ahead), closed=True)
    m.lathe(iron, middle, across, [(.040, -r + d * .42), (.026, -r + d * .75), (.022, 0), (.026, r - d * .75), (.040, r - d * .42)], 8)


def deck_pipe(m, iron, at, tilt=(0, 1, 0)):
    """An open bell mouth that leads a cable through the deck."""
    m.lathe(iron, at, tilt, [(.31, -.10), (.31, .018), (.300, .028), (.245, .034), (.225, .055), (.215, .10), (.218, .135), (.232, .160), (.240, .185), (.232, .208), (.212, .218),
                             (.190, .210), (.176, .185), (.170, .10), (.170, -.06), (0, -.06)], 32)
    axis = Vector(tilt).normalized()
    u = Vector((1, 0, 0))
    v = axis.cross(u).normalized()
    u = v.cross(axis)
    for i in range(8):
        a = TAU * (i + .5) / 8
        m.dome(iron, Vector(at) + axis * .030 + (u * math.cos(a) + v * math.sin(a)) * .273, axis, .019, .014, 6)


def anchor_cables(iron, deck_at, cables):
    """The cables that lie on the forecastle, from one deck pipe to the next, in ship coordinates.
    Each is (x, z) of its forward and its aft pipe, and the z of its stopper."""
    m = Machine("AnchorCables")
    lie = CABLE_D / 2 + 1.3 * CABLE_D * math.sin(math.radians(45)) + .003
    pitch = 4 * CABLE_D
    for forward, aft, stopper_z in cables:
        s = -1 if forward[0] < 0 else 1
        ends = [Vector((x, 0, z)) for x, z in (forward, aft)]
        run = ends[1] - ends[0]
        long, way = run.length, run.normalized()
        ground = lambda q: deck_at((ends[0] + way * q).x, (ends[0] + way * q).z)
        for q in (0, long):
            p = ends[0] + way * q
            slope = (deck_at(p.x, p.z + .3) - deck_at(p.x, p.z - .3)) / .6
            deck_pipe(m, iron, (p.x, ground(q), p.z), (0, 1, -slope))
        # Up out of one pipe, over its lip, along the planks, and down the other
        lip = .218 + CABLE_D * .5 + .085
        shape = [(.0, -.05), (.045, .16), (.17, lip), (.36, .25), (.58, lie)]
        line = [(q, h) for q, h in shape] + [(.58 + (long - 1.16) * k / 12, lie) for k in range(1, 12)] + [(long - q, h) for q, h in reversed(shape)]
        path = curve([ends[0] + way * q + Vector((0, ground(q) + h, 0)) for q, h in line], 8)
        joints, here = [path[0]], path[0]
        for a, b in zip(path, path[1:]):
            while (b - here).length >= pitch:
                # The place on this stretch that is one pitch from the last joint
                lo, hi = 0.0, 1.0
                for _ in range(24):
                    mid = (lo + hi) / 2
                    lo, hi = (mid, hi) if (a.lerp(b, mid) - here).length < pitch else (lo, mid)
                here = a.lerp(b, hi)
                joints.append(here)
        for i, (a, b) in enumerate(zip(joints, joints[1:])):
            link(m, iron, a, b, math.radians(45 if i % 2 else -45))
        # A bar stopper: two cheeks on a bed, and a hinged bar across the cable
        q = (stopper_z - ends[0].z) / way.z
        base = ends[0] + way * q
        slope = (deck_at(base.x, base.z + .3) - deck_at(base.x, base.z - .3)) / .6
        ahead = Vector((way.x, slope, way.z)).normalized()
        side = ahead.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(ahead)
        at = lambda along, high, out: base + Vector((0, ground(q), 0)) + ahead * along + up * high + side * out
        for e in (-1, 1):
            m.bar(iron, at(-.30, .008, e * .215), at(.30, .008, e * .215), .12, .045, side, .008)
            m.prism(iron, [at(x, y, e * .200) for x, y in ((-.24, .02), (.24, .02), (.20, .08), (.09, .30), (.05, .335), (-.05, .335), (-.09, .30), (-.20, .08))], side * .032)
            m.lathe(iron, at(0, .295, e * .200), side * e, [(.05, -.026), (.05, .030), (.04, .036), (0, .037)], 16)
            for x in (-.25, .25):
                m.dome(iron, at(x, .030, e * .247), up, .019, .014, 6)
        m.bar(iron, at(0, .295, -.21), at(0, .295, .21), .075, .055, ahead, .010)
        m.sweep(iron, curve([at(0, .295, s * .23), at(.02, .31, s * .245), at(.16, .345, s * .25), at(.34, .33, s * .25)], 3), round_bar(.014, 8), side=side)
    return m.build()
