"""Boiler Room 6: hull, bunkers, four boilers, uptakes and firelight. F11 adds machinery.

Axes are the space's own, in Godot terms: metres, -Z bow, +X starboard, Y 0 on the
floor plates. Run with "-- --quick" for a noisy preview bake.

Documented  Four double-ended boilers abreast, 15 ft 9 in x 20 ft (4.8 x 6.1 m), with
            three furnaces at each end: 24 in all, 12 per stokehold. Transverse coal
            bunkers. Corrugated furnaces. The stoking indicators kept a boiler from
            having the same furnace open at both ends, and few doors open at once, so
            OPEN has at most one per end (The Shipbuilder 1911; British Inquiry).
Scaled      Room length, stokehold depths, the passages and the offset of the
            watertight door, from the 1911 tank-top plan.
Reconstruction  Boiler centres at X = +/-2.9 and +/-8.2: the plan gives about +/-2.65
            and +/-7.95. The opening and aisle are widened for visitors.
Estimate    Everything else: furnace size and height, plate seams, rivet pitch,
            smokeboxes, uptakes, saddles, frames, stiffeners, bunker doors, lamps.

The bake holds the furnaces in red, where other rooms hold daylight, and the
electric lamps in green. RoomLighting's fixed_blend and primary_color expect that.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon

sys.path.insert(0, os.path.dirname(__file__))
from interior_kit import UP, Frame, Kit, V  # noqa: E402
from interior_light import finish  # noqa: E402
from interior_parts import GLOBE, IRON, REFLECT, block, board, bulkhead_lamp, floor, globe_lamp, sheet, spot  # noqa: E402

k = Kit()
PLATE, D_PLATE, CHEQUER = "Room_BoilerPlate", "RoomV_BoilerPlate", "Room_ChequerPlate"
COAL, INK = "RoomV_Coal", "RoomV_Ink"
# Glowing: the bed of coals, the lit crown, and what shows through the grate.
FIRE, CROWN, GRATE = "Fire", "FireCrown", "FireGrate"

HEIGHT = 8.5
FWD, AFT = -8.25, 8.25              # bulkheads
BUNKER_F, BUNKER_A = -5.4, 5.85     # bunker faces on the stokeholds
FRONT_F, FRONT_A = -2.85, 3.25      # boiler fronts
BOILERS = (-8.2, -2.9, 2.9, 8.2)
CY, R = 2.6, 2.4                    # boiler axis height, and radius over the lap seams
ENTRY = (-.8, .8, 2.4)              # x0, x1, height
WT_PASSAGE = (2.0, 3.4, 4.6)        # tall enough for the raised door leaf
WT_DOOR = (2.1, 3.3, 2.0)
FURNACES = ((-1.38, 1.65), (0.0, 1.15), (1.38, 1.65))   # u, height of the axis
FR = .57                            # furnace front radius
# Open furnace doors: (boiler, end) -> furnace. Ends: 0 forward, 1 aft.
# Furnace i at one end is the same flue as 2 - i at the other, so a boiler never has both.
OPEN = {(0, 0): 1, (1, 0): 0, (3, 0): 0, (1, 1): 0, (2, 1): 0, (3, 1): 1}
COAL_F = (-8.2, -2.9, 2.9, 8.2)     # bunker openings
COAL_A = (-8.2, -2.9, 5.3, 8.6)
COAL_W, COAL_H = .90, 1.05


def side(z):
    """Inner face of the hull frames at floor level, on the half-breadth plan."""
    return 11.2 + (1.1 * z / 8.25 if z < 0 else .85 * z / 8.25)


def flare(y):
    """How much wider the plating is, y metres up."""
    return .25 + .70 * min(y / 2.4, 1) + .22 * max(0, min((y - 2.4) / 4, 1))


# --- Small parts ----------------------------------------------------------------------

def stud(mat, p, n, r=.020):
    """Rivet head in 16 triangles, for the thousands that a boiler room needs."""
    x = n.cross(UP if abs(n.y) < .9 else V(1, 0, 0)).normalized()
    y = n.cross(x)
    ring = [x * math.cos(i * math.tau / 6) + y * math.sin(i * math.tau / 6) for i in range(6)]
    verts = [p + q * r for q in ring] + [p + q * r * .66 + n * r * .52 for q in ring]
    faces = [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [tuple(range(6, 12))]
    k._store(k.detail, mat, verts, faces, [[(0, 0)] * len(f) for f in faces], True)


def studs(mat, a, b, n, pitch, r=.020, inset=.5):
    m = max(1, round((b - a).length / pitch))
    for i in range(m):
        stud(mat, a.lerp(b, (i + inset) / m), n, r)


def hoop(mat, f, u, v, profile, segs=36):
    """Turned ring that stays open in the middle, unlike a lathe. profile: (radius, d)."""
    rows = [[f.at(u + r * math.cos(a), v + r * math.sin(a), d) for a in [i * math.tau / segs for i in range(segs)]] for r, d in profile]
    k._loft(mat, rows, True, True)


def holed(mat, f, outer, holes, d=0.0):
    """Flat shell plate with holes of any shape, given as (u, v) loops."""
    loops = [[V(u, v, 0) for u, v in loop] for loop in (outer, *holes)]
    pts = [p for loop in loops for p in loop]
    faces, verts = [], [f.at(p.x, p.y, d) for p in pts]
    for t in tessellate_polygon(loops):
        a, b, c = (verts[i] for i in t)
        turn = (b - a).cross(c - a).dot(f.n)
        if abs(turn) > 1e-9:
            faces.append(tuple(t) if turn > 0 else tuple(reversed(t)))
    k._store(k.shell, mat, verts, faces, [[(pts[i].y / 2.3, pts[i].x / 1.16) for i in t] for t in faces])


def arc(u, v, r, a0, a1, n):
    return [(u + r * math.cos(a0 + (a1 - a0) * i / n), v + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def circle(u, v, r, n):
    return arc(u, v, r, 0, math.tau * (n - 1) / n, n - 1)


def tunnel(mat, f, rows, inward=True, layer=None):
    """Open surface through matching rows of points, facing inwards or outwards."""
    centre = sum((p for row in rows for p in row), Vector()) / sum(map(len, rows))
    m, verts = len(rows[0]), [p for row in rows for p in row]
    faces = []
    for i in range(len(rows) - 1):
        for j in range(m - 1):
            q = (i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j)
            n = (verts[q[1]] - verts[q[0]]).cross(verts[q[3]] - verts[q[0]])
            faces.append(q if (n.dot(centre - verts[q[0]]) > 0) == inward else q[::-1])
    k._store(k.detail if layer is None else layer, mat, verts, faces,
             [[(verts[i].dot(f.n) / 2.3, verts[i].dot(f.u) / 1.16) for i in q] for q in faces], True)


# --- Boilers --------------------------------------------------------------------------

def furnace(f, u, v, is_open):
    """One furnace mouth: ring, front casting, ash pit and either a shut or an open door."""
    r_in = FR - .05
    hoop(D_PLATE, f, u, v, [(FR + .035, -.01), (FR + .035, .035), (FR + .02, .05), (FR - .03, .05), (FR - .045, .03), (FR - .045, -.02)])
    for i in range(16):
        a = (i + .5) * math.tau / 16
        stud(D_PLATE, f.at(u + (FR - .004) * math.cos(a), v + (FR - .004) * math.sin(a), .048), f.n, .016)
    # Fire door above the bars, ash pit below them.
    dw, d0, d1, bars = .25, .05, .37, .0
    pit = [(u + x, v + y) for x, y in arc(0, 0, .46, math.pi + .26, math.tau - .26, 12)]
    mouth = [(u - dw, v + d0), (u + dw, v + d0), (u + dw, v + d1 - .06), (u + dw - .07, v + d1), (u - dw + .07, v + d1), (u - dw, v + d1 - .06)]
    holed(PLATE, f, circle(u, v, FR - .04, 36), [mouth, pit], .022)
    # Thickness round both openings.
    for loop in (mouth, pit):
        closed = loop + loop[:1]
        tunnel(D_PLATE, f, [[f.at(a, b, d) for a, b in closed] for d in (.022, -.05)])
    # Corrugated flue, a dim ash pit under the bars, and the glow through them.
    depth = 1.9
    rings = [(-.05 - depth * i / 14, r_in - (.022 if i % 2 else 0)) for i in range(15)]
    tunnel(D_PLATE, f, [[f.at(a, b, d) for a, b in arc(u, v, r, math.pi, math.tau, 16)] for d, r in rings])
    k.poly(PLATE, [f.at(u + a * r_in, v + b * r_in, -depth) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], f.n)
    grate = [[f.at(u + r_in * s, v + bars, d) for s in (-1, 1)] for d in (-.09, -depth)]
    k._store(k.plain, GRATE, grate[0] + grate[1], [(0, 1, 3, 2) if (grate[0][1] - grate[0][0]).cross(grate[1][0] - grate[0][0]).y < 0 else (0, 2, 3, 1)], [[(0, 0)] * 4])
    for i in range(13):
        x = u + (i - 6) * .078
        block(k, IRON, f, (x - .021, x + .021), (v + bars - .055, v + bars - .004), (-depth + .02, -.055), .004, 1)
    block(k, IRON, f, (u - .50, u + .50), (v + bars - .03, v + bars + .05), (-.13, -.045), .006)
    if is_open:
        crown = [[f.at(a, b, d) for a, b in arc(u, v, r, 0, math.pi, 18)] for d, r in rings]
        for i in range(len(crown) - 1):
            tunnel(CROWN, f, crown[i:i + 2], layer=k.plain)
        k.rect(GRATE, f, u - r_in, u + r_in, v, v + r_in, -depth + .01, layer=k.plain)
        # Bed of coals, heaped towards the back, with darker fresh coal on it.
        rng = random.Random(int(u * 100) + round(f.o.x * 10) + round(f.o.z * 7))
        n, m = 12, 9
        rows = []
        for i in range(n + 1):
            t = i / n
            w = r_in * .97
            rows.append([f.at(u + w * (2 * j / m - 1), v + .035 + (.05 + .13 * t) * (1 - (2 * j / m - 1) ** 2) + rng.uniform(0, .035), -.10 - (depth - .15) * t) for j in range(m + 1)])
        verts = [p for row in rows for p in row]
        faces = []
        for i in range(n):
            for j in range(m):
                q = (i * (m + 1) + j, i * (m + 1) + j + 1, (i + 1) * (m + 1) + j + 1, (i + 1) * (m + 1) + j)
                up = (verts[q[1]] - verts[q[0]]).cross(verts[q[3]] - verts[q[0]]).y > 0
                faces.append(q if up else q[::-1])
        k._store(k.plain, FIRE, verts, faces, [[(0, 0)] * 4] * len(faces))
        for _ in range(38):
            t, s = rng.random() ** .8, rng.uniform(-.85, .85)
            p = f.at(u + r_in * s, v + .04 + (.05 + .13 * t) * (1 - s * s) + .012, -.12 - (depth - .3) * t)
            lump(p, rng.uniform(.028, .062), rng, *((CROWN, k.plain) if rng.random() < .4 else (COAL, k.detail)))
    door(f, u, v + (d0 + d1) / 2, is_open)


def lump(p, r, rng, mat=COAL, layer=None):
    """Broken piece of coal: a cube with its corners knocked about."""
    rot = Matrix.Rotation(rng.uniform(0, 6), 3, (rng.random() + .1, rng.random(), rng.random()))
    verts = [p + rot @ V(*(c * r * rng.uniform(.6, 1.1) for c in (x, y, z))) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    k._solid(k.detail if layer is None else layer, mat, verts, faces, [[(verts[i].x * .8, verts[i].y * 1.6 + verts[i].z) for i in q] for q in faces])


def door(f, u, v, is_open):
    """Furnace door, hinged on its left. F11 adds hinges and a latch."""
    w, h = .60, .42
    g = f
    cu = u
    if is_open:
        # Swung back past square, clear of the mouth.
        a = math.radians(108)
        g = Frame(f.at(u - w / 2, 0, .075), f.u * math.cos(a) + f.n * math.sin(a), f.n * math.cos(a) - f.u * math.sin(a))
        cu = w / 2
    d = .0 if is_open else .052
    c = .07
    shape = lambda s: [(cu + x * s, v + y * s) for x, y in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2 - c), (w / 2 - c, h / 2), (-w / 2 + c, h / 2), (-w / 2, h / 2 - c))]
    board(k, D_PLATE, g, shape(1), d, d + .022)
    # Dished centre with a raised rim, and the air slots that show the fire.
    board(k, D_PLATE, g, shape(.80), d + .020, d + .044)
    if is_open:
        board(k, IRON, g, shape(.84), d - .045, d + .002)       # the baffle, once inside
    for i in (-1, 0, 1):
        x = cu + i * .10
        block(k, INK if is_open else IRON, g, (x - .034, x + .034), (v - .115, v - .062), (d + .042, d + .049), .003)
        if not is_open:
            y0 = v - .100
            k._store(k.plain, GRATE, [g.at(x + a, y0 + b, d + .0505) for a, b in ((-.026, 0), (.026, 0), (.026, .016), (-.026, .016))], [(0, 1, 2, 3)], [[(0, 0)] * 4])
    for sx in (-1, 1):
        for sy in (-1, 1):
            stud(D_PLATE, g.at(cu + sx * w * .44, v + sy * h * .36 - .01, d + .022), g.n, .013)


def boiler_front(f, opened):
    """End plate with its three furnaces, seams, stays and manholes. u = 0 is the axis."""
    lip = R - .10
    outline = circle(0, CY, lip, 68)
    man = [(-.98, .82), (.98, .82)]
    holed(PLATE, f, outline, [circle(u, v, FR, 36) for u, v in FURNACES])
    for i, (u, v) in enumerate(FURNACES):
        furnace(f, u, v, i == opened)
    # Rivets that join the flanged end to the shell.
    for ring, r in ((lip - .045, .020), (lip - .125, .020)):
        n = round(math.tau * ring / .135)
        for i in range(n):
            a = (i + (.5 if r != ring and ring < lip - .1 else 0)) * math.tau / n
            y = CY + ring * math.sin(a)
            if y < 3.05 and all(math.hypot(ring * math.cos(a) - u, y - v) > FR + .06 for u, v in FURNACES):
                stud(D_PLATE, f.at(ring * math.cos(a), y, 0), f.n, r)
    # Lap seam between the furnace plate and the tube plate.
    half = math.sqrt(lip ** 2 - (2.62 - CY) ** 2) - .03
    block(k, D_PLATE, f, (-half, half), (2.52, 2.72), (-.004, .016), .006, .35)
    for v in (2.575, 2.665):
        studs(D_PLATE, f.at(-half + .04, v, .016), f.at(half - .04, v, .016), f.n, .135)
    for i in range(-5, 6):          # stay nuts, just under the smokebox
        k.lathe(D_PLATE, f.at(i * .36, 2.90, 0), [(.052, 0), (.052, .010), (.036, .012), (.036, .045), (.018, .048), (.018, .060)], 6, f.n)
    for u, v in man:                # mudhole doors
        ring = lambda s, d: [f.at(u + .115 * s * math.cos(a), v + .155 * s * math.sin(a), d) for a in [i * math.tau / 24 for i in range(24)]]
        k._loft(D_PLATE, [ring(1.25, -.005), ring(1.25, .022), ring(1.0, .026), ring(.96, .012), ring(.3, .016)], True, False)
        block(k, IRON, f, (u - .15, u + .15), (v - .022, v + .022), (.02, .055), .008)
        k.lathe(IRON, f.at(u, v, .05), [(.032, 0), (.032, .03), (.016, .032), (.016, .05)], 6, f.n)
    smokebox(f)


def smokebox(f):
    """Smokebox over the tube ends, and the uptake that rises from it into the dark."""
    # (height, half width, depth): front outline from the bottom edge to the deckhead.
    steps = [(3.05, 1.95, .55), (4.45, 1.95, .58), (5.55, 1.20, .62), (6.90, .95, .80), (HEIGHT, .95, .95)]
    back = -.35
    for (y0, w0, d0), (y1, w1, d1) in zip(steps, steps[1:]):
        k.poly(PLATE, [f.at(-w0, y0, d0), f.at(w0, y0, d0), f.at(w1, y1, d1), f.at(-w1, y1, d1)], f.n)
        for s in (-1, 1):
            k.poly(PLATE, [f.at(s * w0, y0, d0), f.at(s * w0, y0, back), f.at(s * w1, y1, back), f.at(s * w1, y1, d1)], f.u * s)
            studs(D_PLATE, f.at(s * (w0 - .05), y0 + .07, d0 + .001), f.at(s * (w1 - .05), y1 - .05, d1 + .001), f.n, .17 if y0 < 5 else .3)
        if y0 > 5:
            k.poly(PLATE, [f.at(-w0, y0, back), f.at(w0, y0, back), f.at(w1, y1, back), f.at(-w1, y1, back)], -f.n)
    w, d = steps[0][1], steps[0][2]
    k.poly(PLATE, [f.at(-w, 3.05, 0), f.at(w, 3.05, 0), f.at(w, 3.05, d), f.at(-w, 3.05, d)], -UP)
    # Angle bars where the plates meet.
    for y, half, dd in ((3.09, 1.97, .553), (4.45, 1.97, .583), (5.55, 1.22, .623), (6.90, .97, .803)):
        block(k, D_PLATE, f, (-half, half), (y - .04, y + .04), (dd - .01, dd + .022), .006, .4)
        studs(D_PLATE, f.at(-half + .05, y, dd + .022), f.at(half - .05, y, dd + .022), f.n, .15 if y < 5 else .28)
        for s in (-1, 1):
            a, b = sorted((s * (half - .01), s * (half + .014)))
            block(k, D_PLATE, f, (a, b), (y - .04, y + .04), (back, dd + .02), .005, .4)
    # Three hinged tube doors.
    for i in (-1, 0, 1):
        u = i * 1.27
        block(k, D_PLATE, f, (u - .56, u + .56), (3.24, 4.30), (.555, .592), .010, .35)
        block(k, D_PLATE, f, (u - .46, u + .46), (3.34, 4.20), (.590, .606), .012, .35)
        for y in (3.45, 4.09):
            block(k, IRON, f, (u - .60, u + .30), (y - .030, y + .030), (.604, .620), .005, .4)
            k.lathe(IRON, f.at(u - .60, y - .06, .605), [(.022, 0), (.022, .12)], 8)
        for y in (3.36, 3.77, 4.18):
            k.lathe(IRON, f.at(u + .52, y, .59), [(.030, 0), (.030, .022), (.014, .024), (.014, .05)], 6, f.n)


def boiler(b, cx):
    """Shell plating, saddles and both ends. Everything stays inside the 4.8 m circle."""
    z0, z1 = FRONT_F, FRONT_A
    length, low, high = z1 - z0, R - .034, R - .018
    seams = (z0 + length * .345, z0 + length * .655)
    # Radius along the length: flanged ends, and a middle strake lapped over the others.
    path = [(z0, R - .10), (z0 + .015, R - .062), (z0 + .05, R - .041), (z0 + .10, low)]
    inner = lambda a, c, r: [(a + (c - a) * i / 6, r) for i in range(1, 6)]
    path += inner(z0 + .10, seams[0] - .1, low) + [(seams[0] - .10, low), (seams[0] - .098, high)]
    path += inner(seams[0] - .098, seams[1] + .098, high) + [(seams[1] + .098, high), (seams[1] + .10, low)]
    path += inner(seams[1] + .1, z1 - .10, low) + [(z1 - .10, low), (z1 - .05, R - .041), (z1 - .015, R - .062), (z1, R - .10)]
    segs = 68
    rings = [[V(cx + r * math.sin(a), CY - r * math.cos(a), z) for a in [i * math.tau / segs for i in range(segs)]] for z, r in path]
    k._loft(D_PLATE, rings, True, False, caps=False)

    def around(z, r, pitch, size=.020, phase=0.0):
        n = round(math.tau * r / pitch)
        for i in range(n):
            a = (i + phase) * math.tau / n
            if math.cos(a) > .93 or math.cos(a) < -.985 or (abs(cx) > 5 and math.sin(a) * cx > 0 and math.sin(a) ** 2 > .75):
                continue            # Never seen: under the boiler, on its crown, and outboard.
            q = V(math.sin(a), -math.cos(a), 0)
            stud(D_PLATE, V(cx, CY, z) + q * r, q, size)

    for z in (z0 + .16, z0 + .25, z1 - .16, z1 - .25):
        around(z, low - .002, .135, .019, .5 if z in (z0 + .25, z1 - .25) else 0)
    for s in seams:
        for i, dz in enumerate((-.055, .055)):
            around(s + dz + (.0 if s == seams[1] else 0), high - .003, .135, .019, i * .5)
    # Butt straps along the length, staggered from strake to strake.
    bounds = ((z0 + .30, seams[0] - .13), (seams[0] + .13, seams[1] - .13), (seams[1] + .13, z1 - .30))
    for i, (a0, a1) in enumerate(bounds):
        r = high if i == 1 else low
        for turn in ((118, -118), (100, -100), (118, -118))[i]:
            a = math.radians(turn)
            q, t = V(math.sin(a), -math.cos(a), 0), V(math.cos(a), math.sin(a), 0)
            g = Frame(V(cx, CY, 0) + q * (r - .012), (0, 0, 1), q, t)
            block(k, D_PLATE, g, (a0, a1), (-.17, .17), (-.02, .020), .006, .35)
            for v in (-.125, -.045, .045, .125):
                studs(D_PLATE, g.at(a0 + .03, v, .018), g.at(a1 - .03, v, .018), q, .15, .018)
    # Saddles on the tank top.
    under = lambda x: CY - math.sqrt((R - .02) ** 2 - x * x)
    for z in (-1.75, .2, 2.15):
        f = Frame((cx, 0, z), (1, 0, 0), (0, 0, 1))
        curve = [(x, under(x)) for x in [1.15 - 2.3 * i / 14 for i in range(15)]]
        board(k, D_PLATE, f, [(-1.15, 0), (1.15, 0)] + curve, -.012, .012)
        block(k, D_PLATE, f, (-1.19, 1.19), (0, .024), (-.13, .13), .005, .4)
        for u in (-1.12, -.56, .56, 1.12):
            block(k, D_PLATE, f, (u - .012, u + .012), (.02, under(u) - .005), (-.12, .12), .004)
    boiler_front(spot(cx, 0, z0, 0), OPEN.get((b, 0)))
    # The aft end is seen from the other side, so its u axis runs the other way.
    boiler_front(spot(cx, 0, z1, 180), OPEN.get((b, 1)))


# --- Hull and bunkers -----------------------------------------------------------------

def hull():
    cuts = [FWD, 0, AFT]
    levels = [0, 2.4, 6.4, HEIGHT]
    for s in (-1, 1):
        for z0, z1 in zip(cuts, cuts[1:]):
            for y0, y1 in zip(levels, levels[1:]):
                k.poly(PLATE, [V(s * (side(z) + flare(y)), y, z) for z, y in ((z0, y0), (z1, y0), (z1, y1), (z0, y1))], (-s, 0, 0), jitter=False)
        # Only the length between the bunkers shows. Frames 36 in apart, with a deep web frame every third.
        n = 0
        z = BUNKER_F + .35
        while z < BUNKER_A - .1:
            web = n % 3 == 1
            deep, flange = (.24, .16) if web else (.15, .085)
            ys = [0, .5, 1, 1.5, 2, 2.4, 3, 3.6, 4.4, 5.4, 6.4, 7.4, HEIGHT]
            path = [V(s * (side(z) + flare(y) + .005), y, z) for y in ys]
            k.sweep(D_PLATE, path, [(-.006, 0), (-.006, deep - .012), (-flange, deep - .012), (-flange, deep), (.006, deep), (.006, 0)], (-s, 0, 0))
            for a, b in zip(path, path[1:]):
                if a.y < 4.4:
                    n_in = V(-s, 0, 0)
                    studs(D_PLATE, a + n_in * .004 + V(0, 0, .055), b + n_in * .004 + V(0, 0, .055), n_in, .19, .017)
            # Bracket that ties the frame to the tank top.
            f = Frame((s * (side(z) + .28), 0, z), (-s, 0, 0), (0, 0, 1))
            board(k, D_PLATE, f, [(0, 0), (.30, 0), (.27, .10), (.06, .75), (-.22, .75)], -.007, .007)
            z += .9144
            n += 1
        # Plate laps and two side stringers.
        for y in (1.15, 2.4, 4.0, 5.6):
            for z0, z1 in ((BUNKER_F, 0), (0, BUNKER_A)):
                a, b = V(s * (side(z0) + flare(y)), y, z0), V(s * (side(z1) + flare(y)), y, z1)
                k.sweep(D_PLATE, [a, b], [(-.07, 0), (-.07, .014), (.07, .014), (.07, 0)], (-s, 0, 0), step=.45)
        for y in (3.3, 5.0):
            for z0, z1 in ((BUNKER_F, 0), (0, BUNKER_A)):
                a, b = V(s * (side(z0) + flare(y)), y, z0), V(s * (side(z1) + flare(y)), y, z1)
                k.sweep(D_PLATE, [a, b], [(-.006, 0), (-.006, .235), (-.07, .235), (-.07, .247), (.006, .247), (.006, 0)], (-s, 0, 0), step=.45)


def deckhead():
    pts = [V(s * (side(z) + flare(HEIGHT)), HEIGHT, z) for s, z in ((-1, FWD), (-1, 0), (-1, AFT), (1, AFT), (1, 0), (1, FWD))]
    k.poly(PLATE, pts, -UP, jitter=False)
    z = BUNKER_F + .35
    while z < BUNKER_A:
        w = side(z) + flare(HEIGHT)
        k.box(D_PLATE, (0, HEIGHT - .11, z), (2 * w, .22, .012), 0, step=1.2)
        k.box(D_PLATE, (0, HEIGHT - .225, z + .045), (2 * w, .012, .10), 0, step=1.2)
        z += .9144
    for x in (-5.55, 0, 5.55):
        k.box(D_PLATE, (x, HEIGHT - .24, .2), (.016, .48, BUNKER_A - BUNKER_F), 0, step=.8)
        k.box(D_PLATE, (x, HEIGHT - .485, .2), (.22, .016, BUNKER_A - BUNKER_F), 0, step=.8)


def bunker(z, face, gap, openings):
    """Riveted bunker front across a stokehold, with coal openings and one passage."""
    f = Frame((0, 0, z), (1, 0, 0), (0, 0, face))
    wide = side(z) + flare(HEIGHT)
    holes = [(gap[0], gap[1], 0, gap[2])] + [(u - COAL_W / 2, u + COAL_W / 2, 0, COAL_H) for u in openings]
    sheet(k, PLATE, f, -wide, wide, 0, HEIGHT, holes)
    clear = lambda u, v, m=.06: all(not (a - m < u < b + m and v < h + m) for a, b, _, h in holes)

    def row(a, b, pitch, across):
        n = max(1, round(math.dist(a, b) / pitch))
        for i in range(n):
            u, v = (a[j] + (b[j] - a[j]) * (i + .5) / n for j in (0, 1))
            if clear(u, v) and abs(u) < side(z) + flare(v):
                stud(D_PLATE, f.at(u, v, across), f.n, .017)

    def upright(u, v0, d=.075, w=.075):
        prof = [(-.006, 0), (-.006, d - .010), (-w, d - .010), (-w, d), (.006, d), (.006, 0)]
        k.sweep(D_PLATE, [f.at(u, v0, 0), f.at(u, HEIGHT, 0)], prof, f.n, step=.5)
        row((u + .045, v0), (u + .045, 4.6), .18, .0)

    for v in (1.55, 3.1, 4.65, 6.2):    # lap seams
        spans = [(-wide, wide)] if v > gap[2] else [(-wide, gap[0] - .02), (gap[1] + .02, wide)]
        for a, b in spans:
            block(k, D_PLATE, f, (a, b), (v - .065, v + .065), (-.004, .012), .004, .45)
            if v < 5:
                row((a, v - .032), (b, v - .032), .135, .012)
                row((a, v + .032), (b, v + .032), .135, .012)
    u = -10.35
    while u < 10.6:
        low = max([h + .10 for a, b, _, h in holes if a - .13 < u < b + .13] + [0])
        upright(u, low)
        u += .90
    # Frame, coaming and raised slide of each coal opening.
    for a, b, _, h in holes[1:]:
        c = (a + b) / 2
        k.sweep(D_PLATE, [f.at(a, 0, 0), f.at(a, h, 0), f.at(b, h, 0), f.at(b, 0, 0)],
                [(-.0 - .010, 0), (-.010, .045), (.0, .045), (.0, .014), (.085, .014), (.085, 0)] if face > 0 else
                [(.010, 0), (.010, .045), (0, .045), (0, .014), (-.085, .014), (-.085, 0)], f.n, step=.35)
        for v in [.1 + .13 * i for i in range(8)]:
            for q in (a - .048, b + .048):
                stud(D_PLATE, f.at(q, v, .014), f.n, .015)
        for q in (a - .055, b + .055):
            block(k, IRON, f, (q - .028, q + .028), (h - .02, h * 2 + .12), (.012, .062), .005, .4)
        block(k, D_PLATE, f, (a - .03, b + .03), (h + .06, h * 2 + .04), (.022, .040), .004, .3)
        for v in (h + .16, h * 2 - .06):
            block(k, D_PLATE, f, (a + .0, b - .0), (v - .035, v + .035), (.036, .056), .004, .3)
        k.tube(IRON, [f.at(c - .12, h + .33, .04), f.at(c - .10, h + .33, .085), f.at(c + .10, h + .33, .085), f.at(c + .12, h + .33, .04)], .012, 8)
        pocket(f, a, b, h)
    a, b, _, h = holes[0]
    k.sweep(D_PLATE, [f.at(a, 0, 0), f.at(a, h, 0), f.at(b, h, 0), f.at(b, 0, 0)],
            [(s * (1 if face > 0 else -1), t) for s, t in ((0, 0), (0, .016), (.10, .016), (.10, 0))], f.n, step=.35)
    for i in range(int(h / .14)):
        for q in (a - .05, b + .05):
            stud(D_PLATE, f.at(q, .08 + i * .14, .016), f.n, .015)


def pocket(f, a, b, h):
    """Dark recess behind a bunker opening, with coal that has run down to the sill."""
    deep = 1.15
    for q, n in ((a, f.u), (b, -f.u)):
        k.poly(PLATE, [f.at(q, 0, 0), f.at(q, 0, -deep), f.at(q, h, -deep), f.at(q, h, 0)], n)
    k.poly(PLATE, [f.at(a, h, 0), f.at(b, h, 0), f.at(b, h, -deep), f.at(a, h, -deep)], -UP)
    k.poly(PLATE, [f.at(a, 0, -deep), f.at(b, 0, -deep), f.at(b, h, -deep), f.at(a, h, -deep)], f.n)
    rng = random.Random(round(a * 100) + round(f.o.z * 10))
    slope = lambda t: .04 + .98 * h * min(1, t * 1.05) ** .85
    n, m = 9, 7
    rows = [[f.at(a + (b - a) * j / m, slope(i / n) + rng.uniform(-.03, .03), -.05 - (deep - .06) * i / n) for j in range(m + 1)] for i in range(n + 1)]
    verts, faces = [p for r in rows for p in r], []
    for i in range(n):
        for j in range(m):
            q = (i * (m + 1) + j, i * (m + 1) + j + 1, (i + 1) * (m + 1) + j + 1, (i + 1) * (m + 1) + j)
            up = (verts[q[1]] - verts[q[0]]).cross(verts[q[3]] - verts[q[0]]).y > 0
            faces.append(q if up else q[::-1])
    k._store(k.detail, COAL, verts, faces, [[(verts[i].y, verts[i].x) for i in q] for q in faces])
    for _ in range(34):
        t = rng.random()
        lump(f.at(rng.uniform(a + .06, b - .06), slope(t) + rng.uniform(.0, .03), -.09 - (deep - .2) * t), rng.uniform(.035, .095), rng)


def passages():
    """The entry passage forward, and the way aft to the watertight door."""
    x0, x1, h = ENTRY
    for x, n in ((x0, 1), (x1, -1)):
        f = Frame((x, 0, 0), (0, 0, 1), (n, 0, 0))
        k.rect(PLATE, f, FWD, BUNKER_F, 0, h)
        for z in (-7.75, -6.8, -5.85):
            k.sweep(D_PLATE, [f.at(z, 0), f.at(z, h)], [(-.035, 0), (-.035, .010), (.035, .010), (.035, 0)], f.n, step=.4)
            for q in (-.02, .02):
                studs(D_PLATE, f.at(z + q, 0, .010), f.at(z + q, h, .010), f.n, .16, .012)
    k.poly(PLATE, [V(x0, h, FWD), V(x1, h, FWD), V(x1, h, BUNKER_F), V(x0, h, BUNKER_F)], -UP)
    f = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))
    k.rect(PLATE, f, x0, x1, 0, h)
    # Plain steel door to the firemen's passage: the way out, so it has the plaque.
    k.sweep(D_PLATE, [f.at(-.46, 0), f.at(-.46, 2.05), f.at(.46, 2.05), f.at(.46, 0)], [(-.01, 0), (-.01, .05), (.07, .05), (.07, 0)], f.n, step=.35)
    k.rect(PLATE, f, -.45, .45, .0, 2.04, .030)
    for v in (.35, 1.02, 1.62):
        block(k, D_PLATE, f, (-.42, .42), (v - .035, v + .035), (.028, .046), .005, .3)
        block(k, IRON, f, (-.50, -.30), (v + .045, v + .085), (.03, .062), .006)
    for v in (.55, 1.40):
        k.lathe(IRON, f.at(.36, v, .03), [(.028, 0), (.028, .02), (.014, .022), (.014, .045)], 12, f.n)
        k.tube(IRON, [f.at(.36, v, .068), f.at(.50, v + .03, .068)], .013, 8)

    x0, x1, h = WT_PASSAGE
    for x, n in ((x0, 1), (x1, -1)):
        f = Frame((x, 0, 0), (0, 0, 1), (n, 0, 0))
        k.rect(PLATE, f, BUNKER_A, AFT, 0, h)
        for z in (6.35, 7.25):      # stops short of the bulkhead, where F11's door guides go
            k.sweep(D_PLATE, [f.at(z, 0), f.at(z, h)], [(-.035, 0), (-.035, .010), (.035, .010), (.035, 0)], f.n, step=.4)
            for q in (-.02, .02):
                studs(D_PLATE, f.at(z + q, 0, .010), f.at(z + q, h, .010), f.n, .16, .012)
    k.poly(PLATE, [V(x0, h, BUNKER_A), V(x1, h, BUNKER_A), V(x1, h, AFT), V(x0, h, AFT)], -UP)
    f = Frame((0, 0, AFT), (1, 0, 0), (0, 0, -1))
    a, b, top = WT_DOOR
    sheet(k, PLATE, f, x0, x1, 0, h, [(a, b, 0, top)])
    # Beyond the opening: a short stub of Boiler Room 5's passage, shut off by plating.
    end = 9.45
    for x, n in ((a, 1), (b, -1)):
        k.poly(PLATE, [V(x, 0, AFT), V(x, 0, end), V(x, top, end), V(x, top, AFT)], (n, 0, 0))
    k.poly(PLATE, [V(a, top, AFT), V(b, top, AFT), V(b, top, end), V(a, top, end)], -UP)
    g = Frame((0, 0, end), (1, 0, 0), (0, 0, -1))
    k.rect(PLATE, g, a, b, 0, top)
    for v in (.45, 1.0, 1.55):
        block(k, D_PLATE, g, (a, b), (v - .05, v + .05), (0, .014), .004, .3)
        for q in (-.025, .025):
            studs(D_PLATE, g.at(a + .03, v + q, .014), g.at(b - .03, v + q, .014), g.n, .10, .012)


def floors():
    edge = lambda z: side(z) + .27
    zs = [FWD, 0, AFT]
    floor(k, CHEQUER, [(-edge(z), z) for z in zs] + [(edge(z), z) for z in reversed(zs)])
    floor(k, CHEQUER, [(WT_DOOR[0], AFT), (WT_DOOR[1], AFT), (WT_DOOR[1], 9.45), (WT_DOOR[0], 9.45)])

    def joint(x0, z0, x1, z1):
        a, b, w = V(x0, .0015, z0), V(x1, .0015, z1), .005
        n = max(1, round((b - a).length / .8))
        s = (b - a).normalized().cross(UP) * w
        verts = [a.lerp(b, i / n) + s * e for i in range(n + 1) for e in (-1, 1)]
        faces = [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2) for i in range(n)]
        if (verts[1] - verts[0]).cross(verts[2] - verts[0]).y < 0:
            faces = [q[::-1] for q in faces]
        k._store(k.detail, INK, verts, faces, [[(0, 0)] * 4] * n)

    # Loose plates: joints only where they can be seen.
    for z0, z1 in ((BUNKER_F, FRONT_F), (FRONT_A, BUNKER_A)):
        for i in range(1, 3):
            z = z0 + (z1 - z0) * i / 3
            joint(-side(z), z, side(z), z)
        for i in range(-8, 9):
            joint(i * 1.25 + .625, z0, i * 1.25 + .625, z1)
            for z in (z0 + .08, z0 + (z1 - z0) / 3 - .08, z0 + (z1 - z0) * 2 / 3 + .08):
                for e in (-.08, .08):
                    k.lathe(INK, (i * 1.25 + .625 + e, .0008, z), [(.012, 0), (.012, .0010)], 8)
    for z in [FRONT_F + 1.22 * i for i in range(6)]:
        joint(-1.6, z, 1.6, z)
    for x in (-.8, .8):
        joint(x, FRONT_F, x, FRONT_A)
    for z in (-7.3, -6.35):
        joint(-.8, z, .8, z)
    for z in (6.65, 7.45, AFT):
        joint(2.0, z, 3.4, z)


# --- Light ----------------------------------------------------------------------------

def lamps():
    out = []
    # Hung clear of the walls. Close against them, every stiffener throws a long black shadow.
    for x, y, z, watts in [(x, 3.0, z, 85) for z in (-4.35, 4.80) for x in (-5.6, 0, 5.6)] + \
            [(0, 3.2, -1.3, 38), (0, 3.2, 1.7, 38), (-5.55, 3.5, .2, 38), (5.55, 3.5, .2, 38)]:
        top = V(x, HEIGHT - .02, z)
        out.append((globe_lamp(k, top, .085, HEIGHT - y - .12, IRON), watts, .03))
        k.tube(IRON, [top - UP * .03, V(x, y + .13, z)], .013, 8)
        k.lathe(D_PLATE, (x, y + .055, z), [(.030, .05), (.050, .045), (.165, -.010), (.170, -.018), (.160, -.014), (.045, .038)], 24)
    for f, u in ((Frame((ENTRY[0], 0, 0), (0, 0, 1), (1, 0, 0)), -7.25), (Frame((WT_PASSAGE[0], 0, 0), (0, 0, 1), (1, 0, 0)), 6.80)):
        out.append((bulkhead_lamp(k, f, u, 2.02 if u < 0 else 2.5, IRON), 16 if u < 0 else 40, .04))
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    floors()
    hull()
    deckhead()
    bunker(BUNKER_F, 1, ENTRY, COAL_F)
    bunker(BUNKER_A, -1, WT_PASSAGE, COAL_A)
    passages()
    for b, cx in enumerate(BOILERS):
        assert OPEN.get((b, 0), -1) + OPEN.get((b, 1), -9) != 2, "Both ends of one flue are open"
        boiler(b, cx)
    k.box("Blocker", (0, 4.25, .6), (30, 9.6, 21), 0, layer=k.bake_only)   # keeps the bake's sun out
    points = lamps()
    print("[boiler_room] lamps", [tuple(round(c, 2) for c in p) for p, *_ in points])
    # One stray bounce off a lamp shows as a bright speck on black steel. At 1.0 a quick
    # bake still has faint ones. The furnaces are direct light, which this does not dim.
    bpy.context.scene.cycles.sample_clamp_indirect = .5
    reflect = {**REFLECT, "Room_BoilerPlate": .12, "Room_ChequerPlate": .14}
    finish(k, "boiler_room", {FIRE: 60, CROWN: 22, GRATE: 9}, (points, {GLOBE: 0}), reflect, scale=(1.2, 1.5))


main()
