"""Build and light the forward first-class Grand Staircase, Boat Deck to A-Deck.

Local origin: ship (0, 14.89, -45.53), on the A-Deck floor. -Z is the bow.
Climbing from A-Deck leads forward to the clock landing, then two return
flights turn aft to the Boat Deck. The flight below repeats the pattern.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_grand_staircase.py [-- --quick]

Dimensions marked (est.) are not confirmed by a plan. See
docs/SHIP_GEOMETRY_REFERENCE.md.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
from cherub import sculpt
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish

BOAT = 2.88                 # Boat Deck above A-Deck
RISE = BOAT / 17            # 11 risers to the landing, 6 on each return
LAND = RISE * 11
RUN = .30
HALF_W, FWD, AFT_B, AFT_A = 5.35, -4.0, 3.95, 7.0
CEIL_A, CEIL_B = 2.58, 5.35
FLIGHT = 1.85               # half width of the central flight
RET0, RET1 = 1.95, 3.35     # return flights in X
TOP_Z, HEAD_Z, FOOT_Z = -2.5, -1.0, .5
WELL_Z = 1.6
DOME_A, DOME_B = 2.95, 3.35

OAK, WHITE, TILE, LINO = "Room_Oak", "Room_White", "Room_Tile", "Room_Lino"
D_OAK, D_WHITE, IRON, GILT = "RoomV_Oak", "RoomV_White", "RoomV_Iron", "RoomV_Gilt"
BRONZE, BRASS, VELVET, LEAF = "RoomV_Bronze", "RoomV_Brass", "RoomV_Velvet", "RoomV_Leaf"
DIAL, INK, STONE = "RoomV_Dial", "RoomV_Ink", "RoomV_Stone"
GLASS, BULB, PANE = "Dome_Glass", "Lamp_Crystal", "WindowGlass"

k = Kit()


def floor_texture():
    """Cream tiles with a dark border line and star medallions, one 2 m repeat."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n] / n * 4 % 1 - .5       # four 0.5 m tiles
    cell = (np.mgrid[0:n, 0:n] / n * 4).astype(int)
    rng = np.random.default_rng(4)
    noise = np.zeros((n, n))
    for f, w in ((4, .5), (9, .3), (23, .2)):
        ph = rng.random((6, 3)) * math.tau
        yy, xx = np.mgrid[0:n, 0:n] / n * math.tau
        for a, b, c in ph:
            noise += w * np.sin(f * round(math.cos(a) * 2) * xx + f * round(math.sin(a) * 2) * yy + b
                                + 1.7 * np.sin(xx * 3 + c) + 1.3 * np.sin(yy * 4 + b))
    noise /= 6
    base = np.stack([.80 + .03 * noise, .76 + .03 * noise, .665 + .035 * noise], -1)
    dark = np.array([.085, .083, .09])
    r = np.hypot(x, y)
    ang = np.arctan2(y, x)
    star = r < .155 / (np.abs(np.cos(((ang * 8 / math.tau) % 1 - .5) * math.pi)) * .55 + .62)
    star &= r > .035
    ring = (r > .262) & (r < .277)
    line = (np.maximum(abs(x), abs(y)) > .425) & (np.maximum(abs(x), abs(y)) < .443)
    corner = abs(x) + abs(y) > .93
    pattern = ((cell[0] + cell[1]) % 2 == 0)
    mark = (pattern & (star | ring)) | line | corner
    base[mark] = dark + .012 * noise[mark][:, None]
    joint = np.maximum(abs(x), abs(y)) > .4965
    base[joint] *= .72
    img = bpy.data.images.new("Floor", n, n, alpha=False)
    px = np.ones((n, n, 4), np.float32)
    px[..., :3] = base
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(ROOT, "textures", "staircase_floor.png")
    img.file_format = "PNG"
    img.save()


def bowl_light(x, y, z, r=.17):
    k.lathe(GILT, (x, y, z), [(r + .055, 0), (r + .06, -.018), (r + .035, -.03), (r + .03, -.05), (r, -.055), (r * .9, -.03)], 32)
    for i in range(16):
        a = i * math.tau / 16
        k.ball(GILT, (x + (r + .045) * math.cos(a), y - .028, z + (r + .045) * math.sin(a)), .012, 6)
    k.lathe(BULB, (x, y - .04, z), [(r * math.cos(t), -r * .62 * math.sin(t)) for t in [i * math.pi / 16 for i in range(8)]] + [(.02, -r * .62)],
            32, layer=k.plain)
    k.lathe(GILT, (x, y - .04 - r * .62, z), [(.022, .004), (.026, -.006), (.012, -.018), (.016, -.03), (.003, -.043)], 12)


# --- Floors, ceilings and slab edges ------------------------------------------------

def floors():
    square = dict(scale=(2, 2), grain=(0, 0, 1))
    down = V(0, -1, 0)

    def area(x0, x1, z0, z1, top, under):
        pts = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
        if top is not None:
            k.poly(TILE, [V(x, top, z) for x, z in pts], UP, **square)
        if under is not None:
            k.poly(WHITE, [V(x, under, z) for x, z in pts], down, **square)

    for s in (-1, 1):
        lo, hi = sorted((s * RET1, s * HALF_W))
        area(lo, hi, FWD, HEAD_Z, 0, None)
        area(lo, hi, FWD, HEAD_Z, BOAT, CEIL_A)
        lo, hi = sorted((s * RET0, s * HALF_W))
        area(lo, hi, HEAD_Z, WELL_Z, BOAT, CEIL_A)
    area(-HALF_W, HALF_W, HEAD_Z, AFT_A, 0, None)
    area(-HALF_W, HALF_W, WELL_Z, AFT_B, BOAT, None)
    area(-HALF_W, HALF_W, WELL_Z, AFT_A, None, CEIL_A)

    # Coffer beams under the Boat Deck.
    for x in (-3.55, 0, 3.55):
        for z0, z1 in ((WELL_Z + .16, AFT_A),):
            k.box(D_WHITE, (x, CEIL_A - .05, (z0 + z1) / 2), (.2, .1, z1 - z0), .02)
    for z in (3.42, 5.24):
        k.box(D_WHITE, (0, CEIL_A - .045, z), (2 * HALF_W, .09, .2), .02)
    for s in (-1, 1):
        for z in (-2.5, -.75, 1.0):
            k.box(D_WHITE, (s * 4.35, CEIL_A - .045, z), (2.0, .09, .18), .02)

    # Fascia round the well: oak board with a carved run and gilt beads.
    edges = [((-RET0, 0, HEAD_Z), (0, 0, 1), (1, 0, 0), WELL_Z - HEAD_Z), ((RET0, 0, HEAD_Z), (0, 0, 1), (-1, 0, 0), WELL_Z - HEAD_Z),
             ((-RET0, 0, WELL_Z), (1, 0, 0), (0, 0, -1), 2 * RET0),
             ((-RET1, 0, FWD), (0, 0, 1), (1, 0, 0), HEAD_Z - FWD), ((RET1, 0, FWD), (0, 0, 1), (-1, 0, 0), HEAD_Z - FWD)]
    for o, u, n, length in edges:
        for level in (0, -BOAT):
            if level and abs(o[0]) != RET1:
                continue
            f = Frame(V(o) + UP * level, u, n)
            k.rect(OAK, f, 0, length, CEIL_A - .04, BOAT, grain=u)
            k.run(D_OAK, f, 0, length, BOAT, [(0, 0), (0, .045), (.02, .055), (.04, .045), (.055, .02), (.07, 0)], up=False)
            k.run(D_OAK, f, 0, length, CEIL_A - .04, [(0, 0), (0, .03), (.03, .04), (.05, .02), (.06, 0)])
            for i in range(int(length / .11)):
                k.ball(GILT, f.at(.06 + i * .11, BOAT - .14, .004), .017, 6, (1, 1, 1))


# --- Stairs -------------------------------------------------------------------------

def tread(x0, x1, y, z_front, z_back, sign=1, outline=None):
    """Oak tread with a rounded nosing and a lino pad. sign: climb direction in -Z."""
    if outline is None:
        outline = [(x0, z_front), (x1, z_front), (x1, z_back), (x0, z_back)]
    k.poly(OAK, [V(x, y, z) for x, z in outline], UP, grain=(1, 0, 0))
    nose = [(0, -.034), (.016, -.034), (.027, -.026), (.031, -.015), (.027, -.004), (.016, .002), (0, .002)]
    k.sweep(D_OAK, [V(x0, y, z_front), V(x1, y, z_front)], [(-b, a * sign) for a, b in nose], (0, 0, 1), step=.5)
    k.poly(OAK, [V(x0, y - RISE, z_front), V(x1, y - RISE, z_front), V(x1, y, z_front), V(x0, y, z_front)],
           (0, 0, sign), grain=(1, 0, 0))


def flight(y0, flare):
    """Central flight climbing forward from (y0, FOOT_Z), and its two returns."""
    widths = [2.62, 2.34, 2.06] if flare else []
    for i in range(10):
        y, z = y0 + RISE * (i + 1), FOOT_Z - RUN * i
        w = widths[i] if i < len(widths) else FLIGHT
        if w > FLIGHT:
            r = w - FLIGHT
            arc = [(FLIGHT + r * math.sin(t), z - r * (1 - math.cos(t))) for t in [j * math.pi / 16 for j in range(9)]]
            back = min(z - RUN, z - r)
            out = [(-a, b) for a, b in reversed(arc)] + arc + [(w, back), (-w, back)]
            k.poly(OAK, [V(a, y, b) for a, b in out], UP, grain=(1, 0, 0))
            edge = [V(-w, y, back)] + [V(-a, y, b) for a, b in reversed(arc)] + [V(a, y, b) for a, b in arc] + [V(w, y, back)]
            nose = [(0, -.034), (.016, -.034), (.027, -.026), (.031, -.015), (.027, -.004), (.016, .002), (0, .002)]
            k.sweep(D_OAK, edge, nose, UP, step=.4)
            for a, b in zip(edge, edge[1:]):
                t = (b - a).normalized()
                k.poly(OAK, [a - UP * RISE, b - UP * RISE, b, a], t.cross(UP) * (1 if t.cross(UP).dot((a + b) / 2 - V(0, y, z - 1.2)) > 0 else -1),
                       grain=t)
        else:
            tread(-w, w, y, z, z - RUN)
        for s in (-1, 1):
            k.box("RoomV_Lino", (s * .98, y + .001, z - .155), (1.38, .006, .19), .002)
    land = y0 + LAND
    # Last riser and landing.
    f = Frame((-FLIGHT, land - RISE, TOP_Z), (1, 0, 0), (0, 0, 1))
    k.rect(OAK, f, 0, 2 * FLIGHT, 0, RISE, grain=(1, 0, 0))
    k.poly(OAK, [V(-RET1, land, FWD), V(RET1, land, FWD), V(RET1, land, TOP_Z), V(-RET1, land, TOP_Z)], UP, grain=(1, 0, 0))
    k.box("RoomV_Lino", (0, land + .001, -3.25), (5.9, .006, 1.05), .002)
    k.poly(WHITE, [V(-RET1, land - .2, FWD), V(RET1, land - .2, FWD), V(RET1, land - .2, TOP_Z), V(-RET1, land - .2, TOP_Z)], (0, -1, 0))
    k.sweep(D_OAK, [V(-FLIGHT, land, TOP_Z), V(FLIGHT, land, TOP_Z)],
            [(0, 0), (-.034, 0), (-.034, .016), (-.015, .031), (0, .016)], (0, 0, 1), step=.5)
    for s in (-1, 1):
        lo, hi = sorted((s * RET0, s * RET1))
        for i in range(6):
            y, z = land + RISE * (i + 1), TOP_Z + RUN * i
            if i < 5:
                tread(lo, hi, y, z, z + RUN, -1)
                k.box("RoomV_Lino", (s * 2.65, y + .001, z + .155), (1.1, .006, .19), .002)
            else:
                k.poly(OAK, [V(lo, y - RISE, z), V(hi, y - RISE, z), V(hi, y, z), V(lo, y, z)], (0, 0, -1), grain=(1, 0, 0))
        # Plaster soffit under the return.
        k.poly(WHITE, [V(lo, land - .2, TOP_Z), V(hi, land - .2, TOP_Z), V(hi, land + 6 * RISE - .3, HEAD_Z), V(lo, land + 6 * RISE - .3, HEAD_Z)],
               (0, -1, .5))
        # Close the side next to the central flight, from the soffit up to the string.
        k.poly(OAK, [V(s * RET0, land - .2, TOP_Z), V(s * RET0, land + 6 * RISE - .3, HEAD_Z), V(s * RET0, land + 6 * RISE + .06, HEAD_Z), V(s * RET0, land + .14, TOP_Z)],
               (-s, 0, 0), grain=(0, RISE, RUN))
        if y0 == 0:
            stair_side(s, land)
    # Plaster soffit under the central flight.
    k.poly(WHITE, [V(-FLIGHT, land - .2, TOP_Z), V(FLIGHT, land - .2, TOP_Z), V(FLIGHT, y0 - .1, FOOT_Z), V(-FLIGHT, y0 - .1, FOOT_Z)], (0, -1, -.5))


def stair_side(s, land):
    """Oak wall between the clock landing and the A-Deck passage, up to the gallery.
    The lower flight needs none, because it stands in a closed shaft."""
    x, low, high = s * RET1, land - .2, CEIL_A
    outline = [V(x, low, FWD), V(x, low, TOP_Z), V(x, high - .02, HEAD_Z), V(x, high, HEAD_Z), V(x, high, FWD)]
    for face in (s, -s):
        k.poly(OAK, outline, (face, 0, 0))
        # Two panels beside the landing and one that follows the flight.
        f = Frame((x, 0, FWD), (0, 0, 1), (face, 0, 0))
        v0 = low + .1 if face == s else land + .2
        for u in (.08, .78):
            k.panel(f, u, u + .62, v0, high - .1)
        rise = (high - low) / (HEAD_Z - TOP_Z)
        lift = .16 if face == s else .42
        z0, z1 = TOP_Z + .06, HEAD_Z - (lift + .16) / rise
        k.sweep(D_OAK, [V(x, low + (z0 - TOP_Z) * rise + lift, z0), V(x, high - .1, z1), V(x, high - .1, z0)], Kit.OVOLO, (face, 0, 0), True, step=.45)
    # Moulding along the lower edge, where the oak meets the plaster soffit.
    k.sweep(D_OAK, [V(x, low, FWD), V(x, low, TOP_Z), V(x, high, HEAD_Z)], [(-.03, -.022), (.03, -.022), (.03, .022), (-.03, .022)], (s, 0, 0), step=.4)


def spandrels(y0, bottom):
    """Panelled oak side walls between the central flight and the returns."""
    land = y0 + LAND
    slope = LAND / (FOOT_Z - TOP_Z + RUN * .0)
    for s in (-1, 1):
        for face, x in ((s, s * (FLIGHT + .10)), (-s, s * FLIGHT)):
            top = lambda z: y0 + (FOOT_Z - z) * slope + .19
            zs = [TOP_Z, HEAD_Z, -.5, 0, FOOT_Z] if face == s else [TOP_Z, FOOT_Z]
            for z0, z1 in zip(zs, zs[1:]):
                floor = lambda z: (bottom(z) if face == s else top(z) - .5)
                k.poly(OAK, [V(x, floor(z0), z0), V(x, floor(z1), z1), V(x, top(z1), z1), V(x, top(z0), z0)], (face, 0, 0))
        # Capping string that carries the balusters.
        a, b = V(s * (FLIGHT + .05), y0 + .19, FOOT_Z), V(s * (FLIGHT + .05), land + .19, TOP_Z)
        k.sweep(D_OAK, [a, b], [(-.03, -.085), (.02, -.085), (.035, -.06), (.035, .06), (.02, .085), (-.03, .085)], (1, 0, 0), step=.4)
        # Raised panels that follow the slope on the foyer side.
        x = s * (FLIGHT + .10)
        for z0, z1 in ((-.93, -.5), (-.44, -.02)):
            pts = [(z0, y0 + .2), (z1, y0 + .2), (z1, y0 + (FOOT_Z - z1) * slope + .02), (z0, y0 + (FOOT_Z - z0) * slope + .02)]
            if y0 == 0:
                k.sweep(D_OAK, [V(x, y, z) for z, y in pts], [(a, b * s * s) for a, b in Kit.OVOLO], (s, 0, 0), True)
        # Outer string of each return, against the gallery slab.
        a, b = V(s * RET0, land + .19, TOP_Z), V(s * RET0, land + 6 * RISE + .12, HEAD_Z)
        k.sweep(D_OAK, [a, b], [(-.12, -.05), (.03, -.05), (.03, .05), (-.12, .05)], (1, 0, 0), step=.4)


# --- Balustrades --------------------------------------------------------------------

HAND = [(.0, -.045), (.012, -.06), (.03, -.062), (.05, -.052), (.066, -.03), (.071, 0),
        (.066, .03), (.05, .052), (.03, .062), (.012, .06), (0, .045), (-.02, .03), (-.02, -.03)]
RAIL_H = .92


def spiral(cu, cv, r, turns, start, sense, taper=.16, n=26):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = start + sense * turns * math.tau * t
        q = r * (1 - (1 - taper) * t)
        pts.append((cu + q * math.cos(a), cv + q * math.sin(a)))
    return pts


def iron_panel(at, w, h, side):
    """Wrought scrolls round a gilt oval, with a swag. at(u, v) maps to the slope."""
    n = V(side)
    bar = [(-.0045, -.009), (.0045, -.009), (.0045, .009), (-.0045, .009)]
    thin = [(-.0035, -.007), (.0035, -.007), (.0035, .007), (-.0035, .007)]

    def run(pts, prof=thin, closed=False, mat=IRON):
        k.sweep(mat, [at(u, v) for u, v in pts], prof, n, closed)

    run([(0, .03), (w, .03)], bar)
    run([(0, h - .03), (w, h - .03)], bar)
    run([(0, h - .115), (w, h - .115)], bar)
    for u in (.022, w - .022):
        run([(u, .03), (u, h - .03)], bar)
    cu, cv = w / 2, h * .43
    oval = [(cu + .085 * math.cos(a), cv + .13 * math.sin(a)) for a in [i * math.tau / 24 for i in range(24)]]
    run(oval, bar, True)
    run([(cu + (u - cu) * .74, cv + (v - cv) * .8) for u, v in oval], thin, True, GILT)
    k.lathe(GILT, at(cu, cv) - n * .012, [(.05, 0), (.048, .006), (.03, .01), (.026, .016), (.008, .021), (.001, .024)], 14, n)
    k.lathe(GILT, at(cu, cv) + n * .012, [(.05, 0), (.048, .006), (.03, .01), (.026, .016), (.008, .021), (.001, .024)], 14, -n)
    gap = cu - .085 - .03
    for sx in (-1, 1):
        for sy in (-1, 1):
            r = min(gap * .33, .1)
            c = (cu + sx * (.095 + gap * .43), cv + sy * (h * .175))
            run(spiral(*c, r, 1.6, math.pi / 2 * (1 - sy) + (0 if sx > 0 else math.pi), sx * sy))
            c2 = (cu + sx * (w / 2 - .05 - r * .42), cv + sy * .035)
            run(spiral(*c2, r * .42, 1.2, -sy * math.pi / 2, sx * sy, n=16))
            run([(cu + sx * .085, cv + sy * .02), (cu + sx * (.095 + gap * .25), cv + sy * .055), (cu + sx * (w / 2 - .022), cv + sy * .012)])
            k.ball(GILT, at(*c), .013, 6)
    # Guilloche band below the handrail.
    count = max(3, round(w / .1))
    for i in range(count):
        u = .022 + (w - .044) * (i + .5) / count
        r = (w - .044) / count * .5
        run([(u + r * math.cos(a), h - .0725 + .036 * math.sin(a)) for a in [j * math.tau / 12 for j in range(12)]], thin, True)
    # Gilt laurel swag, fuller at the middle.
    for j in range(27):
        t = j / 13 - 1
        for f in (-1, 1):
            r = .009 + .009 * (1 - abs(t)) + .002 * (j % 2)
            k.ball(GILT, at(cu + t * w * .39 + .004 * f * (j % 3 - 1), h - .135 - .062 * math.cos(t * math.pi / 2)) + n * f * .009, r, 6, (1.25, 1, 1.25))


def balustrade(p0, p1, modules, side, post=True):
    """Handrail, carved oak posts and iron panels between two floor points."""
    p0, p1 = V(p0), V(p1)
    flat = (p1 - p0) * V(1, 0, 1)
    d = V((p1 - p0).x, 0, (p1 - p0).z)
    length = d.length
    at0 = lambda u, v: p0 + (p1 - p0) * (u / length) + UP * v
    h = RAIL_H - .03
    n = V(side).normalized()
    # HAND is (height, width). The sweep's first axis is t x n, so orient it upwards.
    t = (p1 - p0).normalized()
    sgn = 1 if t.cross(n).y > 0 else -1
    k.sweep(D_OAK, [at0(0, RAIL_H - .03), at0(length, RAIL_H - .03)], [(a * sgn, b) for a, b in HAND], n, step=.3)
    k.sweep(D_OAK, [at0(0, .0), at0(length, .0)], [(a * sgn, b) for a, b in [(0, -.05), (.035, -.05), (.045, -.03), (.045, .03), (.035, .05), (0, .05)]], n, step=.3)
    step = length / modules
    for i in range(modules):
        a = i * step + (.035 if i else 0)
        b = (i + 1) * step - (.035 if i < modules - 1 else 0)
        iron_panel(lambda u, v, a=a: at0(a + u, v), b - a, h, n)
        if i and post:
            c = at0(i * step, h / 2)
            k.box(D_OAK, c, (.07, h, .07), .008, step=.3)
            for f in (-1, 1):
                q = c + n * f * .036
                k.lathe(D_OAK, q + UP * .27, [(.026, 0), (.024, .008), (.01, .014), (.001, .017)], 12, n * f)
                for j in range(5):
                    k.ball(D_OAK, q + UP * (.19 - j * .075), .02 - j * .002, 6, (1, 1.5, 1))


def urn(p, s=1.0, mat=D_OAK):
    k.lathe(mat, p, [(r * s, h * s) for r, h in [(.07, 0), (.075, .015), (.04, .035), (.03, .06), (.05, .075), (.09, .11), (.105, .16),
                                                 (.1, .19), (.115, .2), (.115, .215), (.09, .22)]], 24)
    rng = k.rng
    for ring, (rad, h, count) in enumerate([(.075, .235, 9), (.05, .275, 7), (.022, .31, 4), (0, .335, 1)]):
        for i in range(count):
            a = i * math.tau / count + ring * .5
            r = (.03 + rng.random() * .008) * s
            k.ball(mat, V(p) + V(rad * math.cos(a), h, rad * math.sin(a)) * s, r, 8)


def newel(x, y, z, w=.19, h=1.12, finial=True):
    k.box(D_OAK, (x, y + h / 2, z), (w, h, w), .008, step=.3)
    k.box(D_OAK, (x, y + .07, z), (w + .05, .14, w + .05), .012)
    k.box(D_OAK, (x, y + h + .02, z), (w + .07, .04, w + .07), .014)
    k.box(D_OAK, (x, y + h - .02, z), (w + .035, .04, w + .035), .014)
    for n in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)):
        f = Frame(V(x, y, z) + V(n) * (w / 2), V(n).cross(UP), n)
        k.sweep(D_OAK, [f.at(u, v) for u, v in [(-w * .32, .2), (w * .32, .2), (w * .32, h - .12), (-w * .32, h - .12)]],
                [(a * .55, b * .5) for a, b in Kit.OVOLO], n, True, step=.4)
        for j in range(8):
            k.ball(D_OAK, f.at(0, h - .24 - j * .085, .002), .03 - .0022 * j, 7, (1 if n[2] else .5, 1.35, .5 if n[2] else 1))
    if finial:
        urn((x, y + h + .04, z), .8 if w < .25 else 1)


# --- Walls --------------------------------------------------------------------------

def pilaster(f, u, v0, v1, w=.22, d=.05):
    c = f.at(u, (v0 + v1) / 2, d / 2)
    size = V(0, v1 - v0, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * w + V(abs(f.n.x), 0, abs(f.n.z)) * d
    k.box(D_OAK, c, size, .006, step=.4)
    for i in range(3):
        q = f.at(u + (i - 1) * w * .24, 0, d)
        k.sweep(D_OAK, [q + UP * (v0 + .32), q + UP * (v1 - .32)],
                [(-w * .085, 0), (-w * .06, .008), (w * .06, .008), (w * .085, 0)], f.n, step=.4)
    for v, hh, e in ((v0 + .13, .26, .025), (v1 - .1, .05, .03), (v1 - .035, .07, .05)):
        k.box(D_OAK, f.at(u, v, (d + e) / 2), V(0, hh, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * (w + 2 * e) + V(abs(f.n.x), 0, abs(f.n.z)) * (d + e), .01)
    # Carved drop below the capital.
    for j in range(7):
        k.ball(D_OAK, f.at(u, v1 - .2 - j * .055, d + .004), .034 - .0032 * j, 7, tuple(.5 if abs(c) > .5 else 1.1 for c in f.n))


def carved_swag(f, u, v, w, d=.0, mat=D_OAK):
    """Overlapping leaves and fruit, thickest at the middle, tied at both ends."""
    for i in range(31):
        t = i / 15 - 1
        for side in (-1, 0, 1):
            r = (.013 + .015 * (1 - abs(t))) * (1.15 if side == 0 else .9)
            k.ball(mat, f.at(u + t * w / 2 + side * .006, v - (1 - t * t) * w * .22 + side * r * 1.1, d + (.014 if side == 0 else .004)), r, 7, (1.3, .9, 1))
    for s in (-1, 1):
        k.lathe(mat, f.at(u + s * w / 2, v, d), [(.034, 0), (.03, .012), (.015, .02), (.012, .028), (.001, .03)], 12, f.n)
        for j in range(6):
            k.ball(mat, f.at(u + s * w / 2 + .006 * (-1) ** j, v - .04 - j * .03, d + .006), .021 - .002 * j, 7)


def window(f, u, y0, y1, w):
    """Arched light in an oak wall, with leaded upper panes. Glass is clear."""
    h = w / 2
    spring = y1 - h
    outline = [(u - h, y0), (u + h, y0)] + [(u + h * math.cos(a), spring + h * math.sin(a)) for a in [i * math.pi / 20 for i in range(21)]]
    big = [(-.035, 0), (-.035, .05), (-.012, .06), (0, .045), (.03, .045), (.05, .03), (.062, 0)]
    k.sweep(D_OAK, [f.at(a, b) for a, b in outline], big, f.n, True)
    # Reveal through the wall.
    for i in range(len(outline)):
        a, b = outline[i], outline[(i + 1) % len(outline)]
        mid = V(f.at(u, (y0 + y1) / 2, -.075))
        q = [f.at(*a), f.at(*b), f.at(*b, -.15), f.at(*a, -.15)]
        nn = (q[1] - q[0]).cross(q[3] - q[0])
        k.poly(OAK, q, nn if nn.dot(mid - q[0]) > 0 else -nn, grain=f.n)
    k.poly(PANE, [f.at(a, b, -.11) for a, b in outline], f.n, layer=k.plain)
    bar = [(-.013, -.012), (.013, -.012), (.013, .012), (-.013, .012)]
    lead = [(-.004, -.005), (.004, -.005), (.004, .005), (-.004, .005)]
    k.sweep(D_OAK, [f.at(u, y0, -.1), f.at(u, spring, -.1)], bar, f.n, step=.4)
    k.sweep(D_OAK, [f.at(u - h, spring, -.1), f.at(u + h, spring, -.1)], bar, f.n)
    for r in (.35, .68):
        k.sweep(BRASS, [f.at(u + h * r * math.cos(a), spring + h * r * math.sin(a), -.1) for a in [i * math.pi / 16 for i in range(17)]], lead, f.n)
    for a in [i * math.pi / 6 for i in range(1, 6)]:
        k.sweep(BRASS, [f.at(u + h * .35 * math.cos(a), spring + h * .35 * math.sin(a), -.1), f.at(u + h * math.cos(a), spring + h * math.sin(a), -.1)], lead, f.n)
    k.box(D_OAK, f.at(u, y0 - .02, .05), V(.06, .05, .06) + V(abs(f.u.x), 0, abs(f.u.z)) * (w + .12) + V(abs(f.n.x), 0, abs(f.n.z)) * .09, .015)


def wall_with_windows(f, length, y0, y1, centres, sill, head, w, door=None):
    """Flat wall split round arched openings."""
    h = w / 2
    spring = head - h
    cuts, prev = [], 0
    for u in centres:
        cuts.append((prev, u - h))
        k.rect(OAK, f, u - h, u + h, y0, sill)
        arc = [(u + h * math.cos(a), spring + h * math.sin(a)) for a in [i * math.pi / 20 for i in range(21)]]
        for i in range(20):
            k.poly(OAK, [f.at(*arc[i]), f.at(*arc[i + 1]), f.at(arc[i + 1][0], y1), f.at(arc[i][0], y1)], f.n)
        prev = u + h
    cuts.append((prev, length))
    for a, b in cuts:
        k.rect(OAK, f, a, b, y0, y1)


def oak_door(f, u, y, w=1.9, h=2.12, leaves=2, sign=None):
    """Panelled door in its case. Glazed uppers are dark, because the rooms beyond are closed."""
    k.sweep(D_OAK, [f.at(u - w / 2, y), f.at(u - w / 2, y + h), f.at(u + w / 2, y + h), f.at(u + w / 2, y)],
            [(-.1, 0), (-.1, .06), (-.04, .075), (0, .04), (.02, .02), (.02, 0)] if f.u.cross(f.n).y < 0 else
            [(-.02, 0), (-.02, .02), (0, .04), (.04, .075), (.1, .06), (.1, 0)], f.n, step=.4)
    lw = w / leaves
    for i in range(leaves):
        a = u - w / 2 + i * lw
        k.rect(OAK, f, a + .003, a + lw - .003, y, y + h, .012)
        k.panel(f, a + .1, a + lw - .1, y + .14, y + .62, d=.012)
        k.panel(f, a + .1, a + lw - .1, y + .72, y + h - .13, d=.012, field=False)
        k.rect("Room_DarkGlass", f, a + .13, a + lw - .13, y + .75, y + h - .16, .014)
        for j in (1, 2):
            v = y + .72 + (h - .85) * j / 3
            k.sweep(D_OAK, [f.at(a + .12, v, .014), f.at(a + lw - .12, v, .014)], [(-.012, 0), (-.012, .014), (.012, .014), (.012, 0)], f.n)
        k.sweep(D_OAK, [f.at(a + lw / 2, y + .74, .014), f.at(a + lw / 2, y + h - .15, .014)], [(-.012, 0), (-.012, .014), (.012, .014), (.012, 0)], f.n)
        hx = a + (lw - .06 if i == 0 and leaves == 2 else .06)
        k.box(BRASS, f.at(hx, y + 1.02, .018), V(0, .26, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * .05 + V(abs(f.n.x), 0, abs(f.n.z)) * .01, .003)
        k.ball(BRASS, f.at(hx, y + 1.03, .055), .026, 12)


def dado(f, u0, u1, y, n, h=.86):
    """Low panels under a chair rail."""
    k.run(D_OAK, f, u0, u1, y, Kit.SKIRTING)
    k.run(D_OAK, f, u0, u1, y + h, [(0, 0), (0, .02), (.02, .04), (.035, .055), (.05, .055), (.06, .035), (.07, 0)])
    w = (u1 - u0) / n
    for i in range(n):
        k.panel(f, u0 + w * i + .07, u0 + w * (i + 1) - .07, y + .24, y + h - .07)


def boat_deck_walls():
    top = CEIL_B
    pitch = 1.55
    for s in (-1, 1):
        # u runs aft from the forward wall. Bays match the windows of the entrance house.
        f = Frame((s * HALF_W, 0, FWD), (0, 0, 1), (-s, 0, 0))
        length = AFT_B - FWD
        first = -3.55 - FWD
        door_u = -.45 - FWD
        bays = [first + pitch * i for i in range(5)]
        lights = [u for i, u in enumerate(bays) if not (s == 1 and i == 2)]
        wall_with_windows(f, length, BOAT, top, lights, 3.72, 4.98, .9)
        for u in lights:
            window(f, u, 3.72, 4.98, .9)
            k.panel(f, max(.04, u - .6), u + .6, BOAT + .24, 3.58)
        for u in [first + pitch * (i + .5) for i in range(5)]:
            pilaster(f, u, BOAT, top - .16)
        segs = [(0, length)] if s == -1 else [(0, door_u - .72), (door_u + .72, length)]
        for a, b in segs:
            k.run(D_OAK, f, a, b, BOAT, Kit.SKIRTING)
        k.run(D_OAK, f, 0, length, top, Kit.CORNICE, up=False)
        if s == 1:
            oak_door(f, door_u, BOAT, 1.04, 2.1, leaves=1)
            k.panel(f, door_u - .6, door_u + .6, BOAT + 2.33, top - .22, field=True)
            carved_swag(f, door_u, BOAT + 2.33 + .06, .7, .02)
    # Aft wall: closed doors to the lounge corridor (est.).
    f = Frame((HALF_W, 0, AFT_B), (-1, 0, 0), (0, 0, -1))
    k.rect(OAK, f, 0, 2 * HALF_W, BOAT, top)
    k.run(D_OAK, f, 0, 2 * HALF_W, top, Kit.CORNICE, up=False)
    oak_door(f, HALF_W, BOAT)
    for u0, u1, n in ((0, HALF_W - 1.2, 3), (HALF_W + 1.2, 2 * HALF_W, 3)):
        dado(f, u0, u1, BOAT, n)
        w = (u1 - u0) / n
        for i in range(n):
            k.panel(f, u0 + w * i + .12, u0 + w * (i + 1) - .12, BOAT + 1.02, top - .24, top=.32)
    for u in (HALF_W - 1.2, HALF_W + 1.2):
        pilaster(f, u, BOAT, top - .16)
    # Forward wall beside the clock landing.
    f = Frame((-HALF_W, 0, FWD), (1, 0, 0), (0, 0, 1))
    k.rect(OAK, f, 0, 2 * HALF_W, LAND, top)
    k.run(D_OAK, f, 0, 2 * HALF_W, top, Kit.CORNICE, up=False)
    for a in (0, HALF_W + RET1):
        dado(f, a, a + 2.0, BOAT, 2)
        for i in range(2):
            k.panel(f, a + i + .12, a + i + .88, BOAT + 1.02, top - .24, top=.3)
    for s in (-1, 1):
        u = HALF_W + s * 2.35
        lo, hi = sorted((HALF_W + s * 1.27, HALF_W + s * 3.3))
        dado(f, lo, hi, LAND, 2)
        for i in range(2):
            w = (hi - lo) / 2
            k.panel(f, lo + w * i + .1, lo + w * (i + 1) - .1, LAND + 1.02, top - .24, top=.34)


def clock():
    f = Frame((0, LAND, FWD), (1, 0, 0), (0, 0, 1))
    # Recessed arched field with a heavy frame and pilasters.
    k.slab(OAK, f.at(-1.25, 0, 0), f.at(1.25, 1.0, .12), "xXZ")
    k.run(D_OAK, Frame(f.at(0, 0, .12), f.u, f.n), -1.25, 1.25, 1.0, [(-.05, 0), (-.05, .03), (-.02, .05), (0, .07), (.03, .07), (.045, .04), (.045, -.1), (-.05, -.1)])
    k.run(D_OAK, Frame(f.at(0, 0, .12), f.u, f.n), -1.25, 1.25, 0, Kit.SKIRTING)
    g = Frame(f.at(0, 0, .12), f.u, f.n)
    k.panel(g, -1.12, -.42, .24, .88)
    k.panel(g, -.36, .36, .24, .88)
    k.panel(g, .42, 1.12, .24, .88)
    carved_swag(g, 0, .70, .5, .02)
    for s in (-1, 1):
        pilaster(f, s * 1.1, 1.05, 3.0, .26, .11)
    k.box(D_OAK, f.at(0, 3.06, .1), (2.55, .13, .2), .02)
    k.run(D_OAK, Frame(f.at(0, 0, .15), f.u, f.n), -1.3, 1.3, 3.12, [(0, 0), (0, .05), (.03, .09), (.06, .1), (.08, .1), (.08, -.1), (0, -.1)])
    for i in range(23):
        k.box(D_OAK, f.at(-1.21 + i * .11, 3.03, .205), (.055, .055, .03), .004)
    # Arched niche moulding.
    arch = [(-.82, 1.05), (.82, 1.05)] + [(.82 * math.cos(a), 2.14 + .74 * math.sin(a)) for a in [i * math.pi / 28 for i in range(29)]]
    k.sweep(D_OAK, [f.at(u, v, .0) for u, v in arch], [(-.05, 0), (-.05, .06), (-.02, .09), (.01, .07), (.03, .085), (.055, .05), (.07, 0)], f.n, True)
    for i in range(1, 64):
        a = i * math.pi / 64
        k.ball(D_OAK, f.at(.73 * math.cos(a), 2.14 + .65 * math.sin(a), .008), .021 if i % 2 else .015, 6)
    # Dial, bezel and case.
    cy = 1.93
    k.lathe(D_OAK, f.at(0, cy, .0), [(.31, 0), (.31, .08), (.285, .11), (.26, .12), (.25, .125), (.232, .122), (.232, .1)], 56, f.n)
    k.lathe(GILT, f.at(0, cy, .11), [(.255, 0), (.262, .012), (.25, .026), (.225, .024), (.215, .012), (.215, 0)], 56, f.n)
    k.lathe(DIAL, f.at(0, cy, .118), [(.222, 0), (.222, .003), (.001, .004)], 56, f.n)
    for i in range(60):
        a = i * math.tau / 60
        r0, w = (.178, .0032) if i % 5 else (.172, .006)
        d = V(math.sin(a), math.cos(a), 0)
        side = V(d.y, -d.x, 0)
        c = f.at(0, cy, .1235)
        q = [c + d * r0 - side * w / 2, c + d * r0 + side * w / 2, c + d * .186 + side * w / 2, c + d * .186 - side * w / 2]
        k._store(k.detail, INK, q, [(0, 1, 2, 3)], [[(0, 0)] * 4])
    for i, num in enumerate("XII I II III IIII V VI VII VIII IX X XI".split()):
        a = i * math.tau / 12
        k.letters(INK, num, f.at(.147 * math.sin(a), cy + .147 * math.cos(a), .1232), (math.cos(a), -math.sin(a), 0),
                  (math.sin(a), math.cos(a), 0), .042, .0006)
    carved_swag(f, 0, cy + .47, .62, .05)
    # Base for the group and laurel wreath round the case.
    k.box(D_OAK, f.at(0, 1.14, .12), (1.3, .1, .2), .02)
    k.box(D_OAK, f.at(0, 1.4, .08), (.34, .44, .14), .02)
    k.panel(Frame(f.at(0, 0, .15), f.u, f.n), -.12, .12, 1.24, 1.56, field=False)
    for i in range(72):
        a = i * math.tau / 72
        q = .335 + .017 * (i % 2)
        k.ball(D_OAK, f.at(q * math.cos(a), cy + q * math.sin(a), .03), .026, 7, (1, 1, .9))
    # Honour and Glory: robed winged figures turned to the dial, about 0.8 m high.
    for s in (-1, 1):
        body = [((0, .10, 0), (.13, .07, .10)), ((.0, .22, 0), (.115, .15, .09)), ((-.02, .36, .0), (.095, .13, .08)),
                ((-.03, .49, 0), (.072, .09, .06)), ((-.02, .58, .005), (.085, .07, .06)), ((-.02, .665, .01), (.03, .04, .03)),
                ((-.03, .735, .018), (.043, .055, .047)), ((-.0, .757, -.008), (.047, .038, .045)),
                ((-.09, .56, .035), (.075, .032, .032), (0, 0, 30)), ((-.17, .52, .045), (.06, .025, .025), (0, 0, -20)),
                ((.06, .54, .02), (.034, .07, .034), (0, 0, -25)), ((.075, .43, .03), (.027, .07, .027), (0, 0, 20)),
                ((.055, .20, .05), (.045, .16, .045), (0, 0, 8)), ((-.07, .18, .055), (.045, .15, .045), (0, 0, -10)),
                ((.12, .60, -.035), (.055, .15, .02), (0, 0, -28)), ((.17, .48, -.04), (.04, .15, .016), (0, 0, -14)),
                ((.12, .08, .0), (.07, .06, .07)), ((-.12, .07, .02), (.07, .05, .07))]
        m = Matrix.Translation(f.at(s * .5, 1.19, .115)) @ Matrix.Diagonal((s, 1, .85, 1))
        k.figure(D_OAK, body, m, .013)


def cherub(p):
    """Bronze putto lifting a flame torch, on the centre newel. See cherub.py."""
    k.lathe(BRONZE, p, [(.128, 0), (.134, .012), (.128, .026), (.112, .036), (.108, .058), (.122, .072), (.124, .084), (.112, .090)], 48)
    size = .74
    figure, torch = sculpt()
    m = Matrix.Translation(V(p) + UP * (.086 + .045 * size)) @ Matrix.Scale(size, 4)
    k.adopt(figure, BRONZE, m, soft=True)
    base = m @ torch @ V(0, .116, 0)
    flame = [(.020, 0), (.029, .016), (.041, .045), (.044, .072), (.036, .112), (.023, .152), (.011, .188), (.002, .218)]
    rings = []
    for r, h in flame:
        rings.append([base + V(r * (1 + .13 * math.sin(5 * a + h * 22)) * math.cos(a) + .009 * math.sin(h * 22),
                               h, r * (1 + .13 * math.sin(5 * a + h * 22)) * math.sin(a) + .005 * math.sin(h * 17)) for a in [i * math.tau / 40 for i in range(40)]])
    k._loft("Lamp_Flame", rings, True, False, k.plain)
    return base + UP * .1


def a_deck_walls():
    for s in (-1, 1):
        f = Frame((s * HALF_W, 0, FWD), (0, 0, 1), (-s, 0, 0))
        length = AFT_A - FWD
        k.rect(OAK, f, 0, length, 0, CEIL_A)
        k.run(D_OAK, f, 0, length, CEIL_A, Kit.CORNICE, up=False)
        door_u = 8.6
        n0, n1 = 7, 1
        for a, b, n in ((0, door_u - 1.2, n0), (door_u + 1.2, length, n1)):
            dado(f, a, b, 0, n)
            w = (b - a) / n
            for i in range(n):
                k.panel(f, a + w * i + .13, a + w * (i + 1) - .13, 1.02, CEIL_A - .22)
                if i:
                    pilaster(f, a + w * i, 0, CEIL_A - .14, .16, .04)
        oak_door(f, door_u, 0)
        for u in (door_u - 1.2, door_u + 1.2):
            pilaster(f, u, 0, CEIL_A - .14)
        # Forward ends of the side passages.
        g = Frame((s * HALF_W if s < 0 else RET1, 0, FWD), (1, 0, 0), (0, 0, 1))
        k.rect(OAK, g, 0, 2.0, 0, CEIL_A)
        k.run(D_OAK, g, 0, 2.0, CEIL_A, Kit.CORNICE, up=False)
        oak_door(g, 1.0, 0, 1.0, leaves=1)
    f = Frame((HALF_W, 0, AFT_A), (-1, 0, 0), (0, 0, -1))
    k.rect(OAK, f, 0, 2 * HALF_W, 0, CEIL_A)
    k.run(D_OAK, f, 0, 2 * HALF_W, CEIL_A, Kit.CORNICE, up=False)
    oak_door(f, HALF_W, 0, 2.0)
    for a in (0, HALF_W + 1.25):
        w = HALF_W - 1.25
        dado(f, a, a + w, 0, 4)
        for i in range(4):
            k.panel(f, a + w / 4 * i + .13, a + w / 4 * (i + 1) - .13, 1.02, CEIL_A - .22)
    for u in (HALF_W - 1.25, HALF_W + 1.25):
        pilaster(f, u, 0, CEIL_A - .14)
    # Shaft to B-Deck: plain oak, closed at the lower floor.
    f = Frame((-RET1, 0, FWD), (1, 0, 0), (0, 0, 1))
    k.rect(OAK, f, 0, 2 * RET1, -BOAT, LAND - .2)
    dado(f, 0, 2 * RET1, LAND - BOAT, 8)
    for i in range(8):
        w = 2 * RET1 / 8
        k.panel(f, w * i + .1, w * (i + 1) - .1, LAND - BOAT + 1.0, LAND - .32)
    for s in (-1, 1):
        f = Frame((s * RET1, 0, FWD), (0, 0, 1), (-s, 0, 0))
        k.rect(OAK, f, 0, HEAD_Z - FWD, -BOAT, CEIL_A - BOAT - .04)
        k.rect(OAK, Frame((s * RET0, 0, HEAD_Z), (1, 0, 0), (0, 0, -1)), min(0, s * 1.4), max(0, s * 1.4), -BOAT, -.3)
        k.rect(OAK, Frame((s * FLIGHT, 0, TOP_Z), (0, 0, 1), (-s, 0, 0)), 0, 3.6, -BOAT, -.1)
    k.poly(TILE, [V(-RET1, -BOAT, FWD), V(RET1, -BOAT, FWD), V(RET1, -BOAT, 1.1), V(-RET1, -BOAT, 1.1)], UP, scale=(2, 2), grain=(0, 0, 1))
    k.rect(OAK, Frame((-FLIGHT, 0, 1.1), (1, 0, 0), (0, 0, -1)), 0, 2 * FLIGHT, -BOAT, 0)


# --- Dome, columns, lamps and furniture ------------------------------------------------

def dome():
    n = 96
    angle = [i * math.tau / n for i in range(n)]
    ell = lambda a, r=1.0, y=CEIL_B: V(DOME_A * r * math.cos(a), y, DOME_B * r * math.sin(a))

    def edge(a):
        c, s = math.cos(a), math.sin(a)
        t = min(HALF_W / max(abs(c), 1e-6), (3.95 if s > 0 else 4.0) / max(abs(s), 1e-6))
        return V(c * t, CEIL_B, s * t)

    corners = [math.atan2(z, x) % math.tau for x in (-HALF_W, HALF_W) for z in (FWD, AFT_B)]
    marks = sorted(set(angle + corners))
    for i, a in enumerate(marks):
        b = marks[(i + 1) % len(marks)]
        k.poly(WHITE, [ell(a), ell(b), edge(b), edge(a)], (0, -1, 0), scale=(2, 2), grain=(0, 0, 1))
    drum = CEIL_B + .34
    for i, a in enumerate(angle):
        b = angle[(i + 1) % n]
        mid = ell((a + b) / 2 if b > a else a + math.pi / n)
        k.poly(WHITE, [ell(a), ell(b), ell(b, y=drum), ell(a, y=drum)], -V(mid.x, 0, mid.z))
    path = [ell(a) for a in angle]
    # The entablature: plaster mouldings, dentils and a gilt bead.
    k.sweep(D_WHITE, path, [(-.26, 0), (-.24, -.05), (-.2, -.075), (-.1, -.085), (-.04, -.065), (.0, -.05), (.02, -.02), (.02, .03), (0, .06), (-.26, .02)], UP, True)
    k.sweep(D_WHITE, [ell(a, y=drum - .02) for a in angle], [(.0, 0), (.05, -.03), (.12, -.045), (.14, -.02), (.14, .04), (0, .05)], UP, True)
    for i in range(120):
        a = i * math.tau / 120
        t = V(-DOME_A * math.sin(a), 0, DOME_B * math.cos(a)).normalized()
        q = ell(a, .985, CEIL_B + .2)
        k.box(D_WHITE, q, (.07, .075, .06), .006, Matrix((t, UP, t.cross(UP))).transposed())
        k.ball(GILT, ell(a, .985, CEIL_B + .115), .016, 6)
    # Glass vault, just under the exterior dome.
    rise = 1.62
    surf = lambda a, p, off=0: V((DOME_A - .1 + off) * math.cos(a) * math.cos(p), drum + (rise + off) * math.sin(p), (DOME_B - .1 + off) * math.sin(a) * math.cos(p))
    levels = [i * math.pi / 2 / 12 for i in range(12)] + [math.pi / 2 - .06]
    k._loft(GLASS, [[surf(a, p, .015) for a in angle[::2]] for p in levels], True, False, k.plain, caps=False)
    ribs = 16
    for i in range(ribs):
        a = i * math.tau / ribs
        k.tube(IRON, [surf(a, p) for p in levels], .026, 6)
        k.tube(GILT, [surf(a, p, -.03) for p in levels[:-1]], .009, 5)
        a0 = a + math.pi / ribs
        for lo, hi in ((.06, .36), (.42, .74), (.80, 1.06)):
            c, half = (lo + hi) / 2, (hi - lo) / 2
            wide = math.pi / ribs * .8
            k.tube(IRON, [surf(a0 + wide * math.cos(t) , c + half * .92 * math.sin(t)) for t in [j * math.tau / 28 for j in range(28)]], .01, 5, True)
            k.tube(IRON, [surf(a0 + wide * .55 * math.cos(t), c + half * .5 * math.sin(t)) for t in [j * math.tau / 20 for j in range(20)]], .007, 4, True)
            k.ball(GILT, surf(a0, c, -.01), .026, 8)
            for t in (0, 1, 2, 3):
                q = t * math.pi / 2
                k.tube(IRON, [surf(a0 + wide * .55 * math.cos(q), c + half * .5 * math.sin(q)), surf(a0 + wide * math.cos(q), c + half * .92 * math.sin(q))], .006, 4)
    for p, r in ((.03, .03), (.39, .02), (.77, .02), (1.09, .024)):
        k.tube(IRON, [surf(a, p) for a in angle[::2]], r, 6, True)
    crown = drum + rise
    # Crystal and gilt light at the crown.
    c = V(0, crown - .02, 0)
    k.lathe(GILT, c, [(.26, 0), (.28, -.03), (.2, -.07), (.09, -.1), (.045, -.16), (.03, -.3), (.05, -.33), (.02, -.36), (.018, -.62), (.06, -.66), (.02, -.7)], 32)
    k.lathe(GILT, c - UP * .74, [(.36, .05), (.385, .03), (.385, -.02), (.35, -.045), (.33, -.02), (.33, .04)], 48)
    k.lathe(BULB, c - UP * .75, [(.345 * math.cos(t), -.27 * math.sin(t)) for t in [i * math.pi / 18 for i in range(9)]] + [(.02, -.27)], 40, layer=k.plain)
    for i in range(24):
        a = i * math.tau / 24
        for j in range(5):
            q = c + V(math.cos(a) * (.36 - j * .066), -.71 + .055 * j, math.sin(a) * (.36 - j * .066))
            k.ball(BULB, q, .017, 6, (1, 1.4, 1), layer=k.plain)
        k.ball(BULB, c + V(math.cos(a) * .37, -.83, math.sin(a) * .37), .02, 6, (.8, 2.2, .8), layer=k.plain)
    k.lathe(GILT, c - UP * 1.02, [(.03, .01), (.035, -.01), (.014, -.03), (.022, -.05), (.003, -.075)], 14)
    return crown


def column(x, z, y0, y1, r=.135):
    h = y1 - y0
    # Set a hair off the floor and ceiling, or the touching edges bake black.
    k.box(D_OAK, (x, y0 + .064, z), (r * 2.9, .12, r * 2.9), .012)
    shaft = [(r * 1.4, .12), (r * 1.42, .15), (r * 1.32, .185), (r * 1.16, .2), (r * 1.2, .225), (r * 1.08, .25), (r, .28)]
    shaft += [(r * (1 - .13 * i / 8), .3 + (h - .62) * i / 8, 1) for i in range(9)]
    shaft += [(r * .87, h - .3), (r * .95, h - .285), (r * .9, h - .27), (r * 1.05, h - .22), (r * 1.2, h - .17), (r * 1.1, h - .12)]
    k.lathe(D_OAK, (x, y0, z), shaft, 48, flute=(24, .09))
    for sx in (-1, 1):
        for f in (-1, 1):
            pts = spiral(sx * r * 1.12, h - .175, .062, 1.7, math.pi / 2, sx, n=22)
            k.sweep(D_OAK, [V(x + u, y0 + v, z + f * r * .98) for u, v in pts], [(-.009, -.02), (.009, -.02), (.009, .022), (-.009, .022)], (0, 0, f))
        k.lathe(D_OAK, (x + sx * r * 1.12, y0 + h - .175, z - r * 1.0), [(.05, 0), (.036, r), (.05, r * 2)], 14, (0, 0, 1))
    k.box(D_OAK, (x, y0 + h - .039, z), (r * 2.9, .07, r * 2.9), .014)
    k.box(D_OAK, (x, y0 + h - .09, z), (r * 2.5, .05, r * 2.2), .012)


def settee(x, z, face):
    """Carved oak settee in green velvet. face is +1 or -1 along X."""
    f = lambda a, b, c: V(x + face * a, b, z + c)
    k.box(VELVET, f(.02, .40, 0), (.56, .13, 1.42), .045, step=.25)
    k.box(D_OAK, f(.02, .31, 0), (.6, .075, 1.5), .012)
    tilt = Matrix.Rotation(face * .16, 3, "Z")
    k.box(VELVET, f(-.27, .74, 0), (.09, .5, 1.36), .035, tilt, step=.25)
    k.sweep(D_OAK, [f(-.24, .44, -.74), f(-.33, .98, -.74), f(-.345, 1.05, -.45), f(-.35, 1.09, 0), f(-.345, 1.05, .45), f(-.33, .98, .74), f(-.24, .44, .74)],
            [(-.03, -.03), (.03, -.03), (.03, .03), (-.03, .03)], (face, .16, 0))
    for c in (-.72, .72):
        k.sweep(D_OAK, [f(-.27, .68, c), f(.0, .7, c), f(.24, .665, c), f(.29, .6, c), f(.27, .33, c)],
                [(-.022, -.028), (.022, -.028), (.022, .028), (-.022, .028)], (0, 0, 1))
        for a in (-.25, .27):
            k.lathe(D_OAK, f(a, 0, c), [(.018, 0), (.026, .02), (.018, .05), (.028, .2), (.034, .27), (.03, .29)], 12)


def palm(x, z):
    """Potted kentia on a turned stand."""
    k.lathe(D_OAK, (x, 0, z), [(.2, 0), (.2, .03), (.06, .07), (.05, .3), (.08, .36), (.05, .42), (.17, .5), (.18, .53), (.02, .53)], 24)
    k.lathe(STONE, (x, .53, z), [(.12, 0), (.15, .03), (.19, .2), (.215, .3), (.225, .33), (.2, .34), (.19, .3), (.02, .29)], 28)
    rng = k.rng
    for i in range(11):
        a, lean = i * 2.4 + rng.random() * .4, .25 + .55 * (i / 11) + rng.random() * .1
        d = V(math.cos(a), 0, math.sin(a))
        side = d.cross(UP)
        length = 1.15 - .2 * (i / 11)
        stem = []
        for j in range(13):
            t = j / 12
            stem.append(V(x, .8, z) + d * length * (lean * t + .35 * t * t) + UP * length * (t * (1.12 - lean * .4) - .62 * t * t * (lean + .35)))
        k.tube(LEAF, stem, [.008 - .005 * j / 12 for j in range(13)], 5)
        for j in range(4, 13):
            t = j / 12
            for s in (-1, 1):
                for h in (0, .5):
                    if j == 12 and h:
                        continue
                    base = stem[j].lerp(stem[min(12, j + 1)], h)
                    ln = .30 * math.sin(math.pi * min(1, (t - .2) * 1.05 + .12)) + .05
                    tip = base + (side * s + d * .55).normalized() * ln - UP * ln * .42
                    mid = base.lerp(tip, .45) + UP * ln * .12
                    w = V(d) * .016
                    k._store(k.detail, LEAF, [base, mid - w, tip, mid + w], [(0, 1, 2, 3)], [[(0, 0), (.3, .4), (0, 1), (.7, .4)]])


def rope():
    for s in (-1, 1):
        ends = [V(s * (RET0 + .16), 0, HEAD_Z + .16), V(s * (RET1 - .14), 0, HEAD_Z + .16)]
        for e in ends:
            k.lathe(BRASS, e, [(.13, 0), (.135, .012), (.1, .03), (.03, .045), (.018, .07), (.018, .86), (.03, .88), (.02, .9), (.034, .93), (.03, .96), (.004, .98)], 24)
        k.tube(VELVET, [ends[0].lerp(ends[1], t) + UP * (.86 - .2 * (1 - (2 * t - 1) ** 2)) for t in [i / 16 for i in range(17)]], .021, 10)


def shadow_shell():
    """Boxes outside the panelling. They stop the live sun entering through walls."""
    m = "Blocker"
    y0, y1 = BOAT - .3, CEIL_B + .2
    w, t = 1.55, .1
    for s in (-1, 1):
        x = s * (HALF_W + .22)
        k.box(m, (x, (y0 + 3.72) / 2, 0), (t, 3.72 - y0, 8.4), 0, layer=k.plain)
        k.box(m, (x, (4.98 + y1) / 2, 0), (t, y1 - 4.98, 8.4), 0, layer=k.plain)
        centres = [-3.55 + w * i for i in range(5) if not (s == 1 and i == 2)]
        prev = -4.2
        for c in centres:
            k.box(m, (x, 4.35, (prev + c - .45) / 2), (t, 1.3, c - .45 - prev), 0, layer=k.plain)
            prev = c + .45
        k.box(m, (x, 4.35, (prev + 4.2) / 2), (t, 1.3, 4.2 - prev), 0, layer=k.plain)
    k.box(m, (0, 4.25, FWD - .25), (11.4, 3.1, t), 0, layer=k.plain)
    k.box(m, (0, 4.25, AFT_B + .25), (11.4, 3.1, t), 0, layer=k.plain)
    k.box(m, (0, CEIL_B + 2.7, 0), (11.4, t, 8.6), 0, layer=k.plain)
    k.box(m, (0, CEIL_A + .15, 5.6), (11.4, t, 3.2), 0, layer=k.plain)
    for s in (-1, 1):
        k.box(m, (s * (HALF_W + .22), 1.2, 1.5), (t, 3, 11.4), 0, layer=k.plain)
        k.box(m, (s * 5.6, CEIL_B + 1.4, 0), (t, 2.7, 8.6), 0, layer=k.plain)
        k.box(m, (0, CEIL_B + 1.4, s * 4.25), (11.4, 2.7, t), 0, layer=k.plain)
    # Sunlit deck outside. It only bounces light in: the player sees the real
    # deck, from build_deck_view.py.
    for s in (-1, 1):
        k.box("Outer_Teak", (s * 9.95, BOAT - .1, 0), (8.4, .12, 60), 0, layer=k.bake_only)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    floor_texture()
    floors()
    flight(0, True)
    flight(-BOAT, False)
    ret = lambda z: -(6 * RISE) * (HEAD_Z - z) / (HEAD_Z - TOP_Z) - .1 if z < HEAD_Z else 0
    spandrels(0, ret)
    spandrels(-BOAT, lambda z: -BOAT)
    boat_deck_walls()
    a_deck_walls()
    clock()
    crown = dome()

    centre = FLIGHT + .05
    for s in (-1, 1):
        for level in (0, -BOAT):
            balustrade((s * centre, level + .22, FOOT_Z - .02), (s * centre, level + LAND + .22, TOP_Z + .1), 5, (s, 0, 0))
            balustrade((s * RET0, level + LAND + .22, TOP_Z + .1), (s * RET0, level + BOAT + .12, HEAD_Z - .1), 2, (s, 0, 0))
            newel(s * centre, level + LAND, TOP_Z, .19, 1.32)
        newel(s * (centre + .02), 0, FOOT_Z + .1, .23, 1.2)
        balustrade((s * (RET0 + .04), BOAT, HEAD_Z + .1), (s * (RET0 + .04), BOAT, WELL_Z - .05), 3, (s, 0, 0))
        newel(s * (RET0 + .04), BOAT, HEAD_Z, .19, 1.08)
        newel(s * (RET0 + .04), 0, HEAD_Z, .19, 1.08)
        for level in (0, BOAT):
            balustrade((s * (RET1 + .06), level, FWD + .05), (s * (RET1 + .06), level, HEAD_Z - .2), 4, (s, 0, 0))
        column(s * (RET1 + .12), HEAD_Z, BOAT, CEIL_B)
        column(s * (RET1 + .12), 2.55, BOAT, CEIL_B)
        column(s * (RET1 + .12), HEAD_Z, 0, CEIL_A)
        column(s * 2.15, WELL_Z + .12, 0, CEIL_A)
        column(s * 2.15, 5.24, 0, CEIL_A)
        newel(s * (RET0 + .04), BOAT, WELL_Z + .04, .19, 1.08)
    balustrade((-RET0 + .06, BOAT, WELL_Z + .04), (RET0 - .06, BOAT, WELL_Z + .04), 5, (0, 0, 1))
    # Middle rail of the central flight, from the cherub newel to the landing.
    balustrade((0, RISE + .03, FOOT_Z - .22), (0, LAND + .03, TOP_Z + .1), 4, (1, 0, 0))
    newel(0, LAND, TOP_Z, .17, 1.12)
    newel(0, 0, FOOT_Z + .02, .30, 1.16, False)
    flame = cherub((0, 1.2, FOOT_Z + .02))

    lamps = []
    for s in (-1, 1):
        for x, y, z in ((s * 4.35, CEIL_A, -3.2), (s * 4.35, CEIL_A, -1.6), (s * 4.35, CEIL_A, .15), (s * 4.45, CEIL_A, 2.5), (s * 1.75, CEIL_A, 2.5),
                        (s * 4.45, CEIL_A, 4.33), (s * 1.75, CEIL_A, 4.33), (s * 4.45, CEIL_A, 6.1), (s * 1.75, CEIL_A, 6.1),
                        (s * 4.6, CEIL_B, -3.1), (s * 4.7, CEIL_B, .3), (s * 4.6, CEIL_B, 3.1)):
            bowl_light(x, y, z)
            lamps.append(((x, y - .1, z), 95 if y < 3 else 80, .1))
        settee(s * 4.98, 2.35, -s)
        palm(s * 4.75, 6.45)
        palm(s * 4.85, .75)
        lamps.append(((s * 2.6, .7, -3.2), 45, .1))
    lamps.append(((0, crown - .8, 0), 420, .3))
    lamps.append((tuple(flame), 45, .05))
    # Lamps between the inner glass and the outer dome.
    rope()
    shadow_shell()

    reflect = {"Room_Oak": .30, "Room_White": .82, "Room_Tile": .62, "Room_Lino": .35, "Room_Iron": .08, "Room_Gilt": .5, "Room_Velvet": .08,
               "Room_Bronze": .15, "Room_Leaf": .15, "Blocker": .05, "Outer_Teak": .3, "Outer_White": .6, "Room_DarkGlass": .03}
    finish(k, "grand_staircase", {GLASS: 3.4, PANE: 3.0}, (lamps, {GLASS: .55}), reflect,
           scale=(.62, .62))


main()
