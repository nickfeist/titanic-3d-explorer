"""Boiler Room 6 machinery: boiler mountings, steam lines, the watertight door,
signals, ladders, trunks, coal and tools. build_boiler_room.py makes the structure.

Frames are drawn as a visitor sees them: u to the right, v up, d out into the room.
The builder and this file share one Kit, `k`.

Documented  Two main steam lines with shut-off valves at bulkheads, one ash ejector to
            each large boiler room, fans for the stokeholds and a ladder out of every
            room; working pressure 215 lb. The watertight door: strongly ribbed cast
            iron, falling by gravity, held up by a clutch, with cataracts, a hand lever
            beside it, floats below the plates and a warning bell. Electric telegraphs
            and stoking indicators (British Inquiry report). In the stokehold, "like a
            clock", a red light for stop and a white light for full (Barrett, Q. 1860).
Uncertain   Blue for slow: Barrett only thought so. He names no instrument, and a modern
            study gives these lights to the telegraph. HALF is on the telegraph dial only.
Secondary   Ash ejector in the aft stokehold, thrown out through an inclined pipe; one
            stoking indicator to a stokehold (titanicology.com). The Shipbuilder says
            one to a boiler. It names a "double cylinder" door, hence two cataracts.
Estimate    Every size, shape and position here, the door's rack and shafts, all dial
            faces and lettering, pipe routes, trunks, platform, coal and tools.
"""
import math
import random

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from interior_kit import UP, Frame, Kit, V
from interior_parts import BRASS, IRON, block, board, pipe_run, spot, strip, valve

k = Kit()
D_PLATE, COAL, INK = "RoomV_BoilerPlate", "RoomV_Coal", "RoomV_Ink"
STEEL = "RoomV_WornSteel"          # handled ironwork, rubbed bright enough to see
WHITE, RED, LAG, ASH = "RoomV_Enamel", "RoomV_RedLead", "RoomV_SootyLagging", "RoomV_Ash"
GLASS, WOOD = "RoomV_GaugeGlass", "RoomV_ToolWood"
RED_GLASS, BLUE_GLASS = "RoomV_SignalRed", "RoomV_SignalBlue"
SIGNAL = "SignalWhite"              # the one signal that is lit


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


def lump(p, r, rng, mat=COAL, layer=None):
    """Broken piece of coal: a cube with its corners knocked about."""
    rot = Matrix.Rotation(rng.uniform(0, 6), 3, (rng.random() + .1, rng.random(), rng.random()))
    verts = [p + rot @ V(*(c * r * rng.uniform(.6, 1.1) for c in (x, y, z))) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    a, b, u, v = r * 2 / 2.3, r * 2 / 1.16, rng.random(), rng.random()
    k._solid(k.detail if layer is None else layer, mat, verts, faces, [[(u, v), (u + a, v), (u + a, v + b), (u, v + b)]] * 6)


def bar(mat, a, b, w, t, up=UP, step=.6):
    """Plain square-edged bar of 12 or so triangles, for gratings, ladders and rails."""
    a, b = V(a), V(b)
    run = (b - a).normalized()
    side = run.cross(up).normalized() * w / 2
    top = side.cross(run).normalized() * t / 2
    n = max(1, math.ceil((b - a).length / step))
    k._loft(mat, [[a.lerp(b, i / n) + side * s + top * q for s, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for i in range(n + 1)], True, False)


def patch(mat, f, pts, d):
    """Thin flat mark on a dial or plate: one polygon facing out."""
    verts = [f.at(u, v, d) for u, v in pts]
    turn = sum(((verts[i] - verts[0]).cross(verts[i + 1] - verts[0]) for i in range(1, len(verts) - 1)), Vector())
    order = tuple(range(len(verts)))
    k._store(k.detail, mat, verts, [order if turn.dot(f.n) > 0 else order[::-1]], [[(0, 0)] * len(verts)])


def skin(mat, f, u, v, d, n, m):
    """Grid laid over a flat face. Detail parts store light only at their vertices, so
    a broad face whose corners are buried under its neighbours would come out black."""
    verts = [f.at(u[0] + (u[1] - u[0]) * j / n, v[0] + (v[1] - v[0]) * i / m, d) for i in range(m + 1) for j in range(n + 1)]
    faces = [(i * (n + 1) + j, i * (n + 1) + j + 1, (i + 1) * (n + 1) + j + 1, (i + 1) * (n + 1) + j) for i in range(m) for j in range(n)]
    if (verts[1] - verts[0]).cross(verts[n + 1] - verts[0]).dot(f.n) < 0:
        faces = [q[::-1] for q in faces]
    k._store(k.detail, mat, verts, faces, [[(verts[i].y / 2.3, verts[i].dot(f.u) / 1.16) for i in q] for q in faces])


def lip(mat, f, loop, w, over, d):
    """Narrow border round an opening, w wide and reaching `over` into it. Along the bare edge of a light-mapped plate the
    engine can read past the plate's own light, which shows as a line of bright dots."""
    n = len(loop)
    turn = 1 if sum(loop[i - 1][0] * loop[i][1] - loop[i][0] * loop[i - 1][1] for i in range(n)) > 0 else -1

    def moved(i, by):
        a, b, c = (Vector((*loop[j % n], 0)) for j in (i - 1, i, i + 1))
        out = [Vector((e.y, -e.x, 0)) * turn for e in ((b - a).normalized(), (c - b).normalized())]
        m = (out[0] + out[1]).normalized()
        p = b + m * by / max(.5, m.dot(out[0]))
        return p.x, p.y
    for i in range(n):
        patch(mat, f, [moved(i, -over), moved(i + 1, -over), moved(i + 1, w), moved(i, w)], d)


def ray(u, v, a, r):
    """Point r from (u, v), a degrees clockwise from the top."""
    return u + r * math.sin(math.radians(a)), v + r * math.cos(math.radians(a))


def tick(mat, f, u, v, a, r0, r1, w, d):
    c, s = math.cos(math.radians(a)) * w / 2, math.sin(math.radians(a)) * w / 2
    (x0, y0), (x1, y1) = ray(u, v, a, r0), ray(u, v, a, r1)
    patch(mat, f, [(x0 - c, y0 + s), (x0 + c, y0 - s), (x1 + c, y1 - s), (x1 - c, y1 + s)], d)


def write(f, text, u, v, d, size, mat=INK):
    k.letters(mat, text, f.at(u, v, d), f.u, f.v, size, .0006)


def dial(f, u, v, r, d, rim=IRON, deep=.05):
    """Round instrument case with a white face. Returns the depth of the face."""
    k.lathe(rim, f.at(u, v, d), [(r * .8, 0), (r * 1.12, .002), (r * 1.12, deep), (r * 1.06, deep + .012), (r * .985, deep + .010), (r * .975, deep - .004)], 36, f.n)
    k.lathe(WHITE, f.at(u, v, d + deep - .012), [(r * .99, 0), (r * .99, .009), (r * .5, .0092), (r * .1, .0093)], 36, f.n)
    return d + deep - .002


def hand_to(f, u, v, a, r, d, mat=INK):
    """Tapered pointer on a boss."""
    side = [ray(u, v, a + t, q) for t, q in ((0, r), (90, r * .055), (180, r * .24), (-90, r * .055))]
    board(k, mat, f, side, d + .003, d + .006)
    k.lathe(BRASS, f.at(u, v, d), [(r * .10, 0), (r * .10, .008), (r * .05, .011)], 14, f.n)


# --- Boiler fronts --------------------------------------------------------------------

def door_iron(g, u, v, d, is_open):
    """Strap hinges and latch of a furnace door 0.60 x 0.42 m, centred on (u, v)."""
    out = d + .044
    skin(D_PLATE, g, (u - .225, u + .225), (v - .158, v + .105), out + .0006, 7, 5)
    for dv in (-.150, .112):
        strip(k, STEEL, g, [(u - .285, v + dv), (u + .10, v + dv)], .036, .009, out, step=.2)
        for x in (-.20, -.06, .06):
            stud(STEEL, g.at(u + x, v + dv, out + .009), g.n, .010)
        # Knuckle and pin on the hinge line, 0.30 m from the centre.
        k.lathe(STEEL, g.at(u - .306, v + dv - .030, d + .022), [(.019, 0), (.019, .060)], 10)
        k.lathe(STEEL, g.at(u - .306, v + dv - .040, d + .022), [(.010, 0), (.010, .080), (.014, .082), (.014, .090)], 8)
    # Latch bar across the free edge, with a turned-up handle.
    k.lathe(STEEL, g.at(u + .17, v + .02, out - .004), [(.026, 0), (.026, .014), (.012, .016), (.012, .026)], 10, g.n)
    block(k, STEEL, g, (u + .14, u + .345), (v + .006, v + .034), (out + .006, out + .018), .003, .3)
    k.tube(STEEL, [g.at(u + .25, v + .02, out + .014), g.at(u + .25, v + .025, out + .060), g.at(u + .252, v + .085, out + .072), g.at(u + .256, v + .135, out + .068)], [.011, .011, .012, .015], 8)


def furnace_iron(f, u, v, number):
    """Latch keeper, draught plate in the ash pit, and the furnace's number."""
    y = v + .23
    block(k, STEEL, f, (u + .322, u + .352), (y - .035, y + .065), (.020, .108), .004, .3)
    # Loose plate that stands in the ash pit to choke the draught.
    low = [(u + .40 * math.sin(math.radians(a)), v - .012 - .425 * math.cos(math.radians(a))) for a in range(-62, 63, 6)]
    board(k, D_PLATE, f, low, .028, .037)
    k.tube(STEEL, [f.at(u - .07, v - .29, .034), f.at(u - .06, v - .29, .075), f.at(u + .06, v - .29, .075), f.at(u + .07, v - .29, .034)], .009, 8)
    for s in (-1, 1):
        block(k, STEEL, f, (u + s * .27 - .014, u + s * .27 + .014), (v - .24, v - .155), (.018, .050), .003)
    k.lathe(BRASS, f.at(u, v + .675, .002), [(.056, 0), (.056, .006), (.051, .009)], 20, f.n)
    write(f, str(number), u, v + .675, .0115, .078)


def pressure_gauge(f, u, v, d=.10, r=.125):
    """Steam gauge to 300 lb. The hand stands just under the working pressure of 215."""
    face = dial(f, u, v, r, d, BRASS, .045)
    at = lambda lb: -135 + 270 * lb / 300
    for i in range(31):
        tick(INK, f, u, v, at(i * 10), r * (.78 if i % 5 else .68), r * .90, .0040 if i % 5 else .0065, face)
    for lb in range(0, 301, 50):
        write(f, str(lb), *ray(u, v, at(lb), r * .50), face, r * .20)
    tick(RED, f, u, v, at(215), r * .60, r * .94, .009, face + .0008)
    write(f, "LBS", u, v - r * .52, face, r * .17)
    hand_to(f, u, v, at(209), r * .80, face)
    # Bracket, cock and the siphon loop that keeps live steam out of the gauge.
    block(k, IRON, f, (u - .035, u + .035), (v - .06, v + .06), (-.002, d + .004), .005)
    k.tube(BRASS, [f.at(u, v - r * 1.05, d + .02), f.at(u, v - r * 1.05 - .05, d + .02)], .011, 8)
    k.tube(IRON, [f.at(u + .035 * math.sin(a), v - r * 1.05 - .085 + .035 * math.cos(a), d + .02 - .004 * a) for a in [i * math.tau / 12 for i in range(13)]], .008, 6)


def water_glass(f, u, v0, v1, d=.17):
    """Gauge glass between two cocks, with guard rods and a plate that shows the level."""
    for v, s in ((v0, 1), (v1, -1)):
        k.lathe(IRON, f.at(u, v, -.02), [(.052, 0), (.052, .034), (.024, .036), (.024, d + .02)], 14, f.n)
        k.lathe(BRASS, f.at(u, v - .035 * s, d), [(.024, 0), (.028, .012 * s), (.028, .060 * s), (.020, .064 * s), (.018, .088 * s)], 14)
        k.tube(BRASS, [f.at(u, v, d + .02), f.at(u, v, d + .062)], .011, 8)
        k.tube(IRON, [f.at(u - .062, v, d + .056), f.at(u + .062, v, d + .056)], .008, 6)
    block(k, LAG, f, (u - .034, u + .034), (v0 + .06, v1 - .06), (d - .040, d - .036), .001, .2)
    level = v0 + (v1 - v0) * .56
    k.tube(INK, [f.at(u, v0 + .04, d), f.at(u, level, d)], .0085, 8)
    k.tube(GLASS, [f.at(u, level + .001, d), f.at(u, v1 - .04, d)], .0085, 8)
    for q in (-.038, .038):
        k.tube(BRASS, [f.at(u + q, v0 + .012, d + .026), f.at(u + q, v1 - .012, d + .026)], .0055, 6)


def mountings(f):
    """What hangs on one boiler end besides its doors. u = 0 is the boiler's axis."""
    pressure_gauge(f, 1.62, 2.86)
    for u in (-2.12, 2.12):
        water_glass(f, u, 3.16, 3.74, .15)


# --- Steam ----------------------------------------------------------------------------

def flange_at(p, t, r, bolts=12):
    k.lathe(IRON, p - t * .035, [(r * 1.0, -.01), (r * 1.04, 0), (r * 1.34, .002), (r * 1.34, .032), (r * 1.31, .034), (r * 1.31, .036), (r * 1.34, .038), (r * 1.34, .068), (r * 1.04, .070), (r, .08)], 32, t)
    x = t.cross(UP if abs(t.y) < .9 else V(1, 0, 0)).normalized()
    y = t.cross(x)
    for i in range(bolts):
        a = (i + .5) * math.tau / bolts
        k.lathe(IRON, p - t * .062 + (x * math.cos(a) + y * math.sin(a)) * r * 1.19, [(.017, 0), (.017, .124)], 6, t)


def lagged(path, r, bands=.9):
    """Straight lagged pipe with iron bands."""
    a, b = V(path[0]), V(path[1])
    t, long = (b - a).normalized(), (b - a).length
    n = max(1, math.ceil(long / .45))
    k.tube(LAG, [a.lerp(b, i / n) for i in range(n + 1)], r, 24)
    for i in range(int(long / bands)):
        k.lathe(IRON, a + t * (bands * (i + .5)), [(r * .99, 0), (r + .007, .001), (r + .007, .038), (r * .99, .039)], 24, t)


MAIN_X, MAIN_Y, MAIN_R = .85, 5.10, .22
CROSS_Y = 5.62


def steam_lines(boilers, aft):
    """Two main lines, each gathering the two boilers of its side, with a valve at the
    bunker face before the line leaves for the bulkhead and Boiler Room 5."""
    for s in (-1, 1):
        x, end = s * MAIN_X, aft - .01
        at = V(x, MAIN_Y, 5.02)
        lagged(((x, MAIN_Y, -.35), (x, MAIN_Y, 4.66)), MAIN_R)
        lagged(((x, MAIN_Y, 5.38), (x, MAIN_Y, end)), MAIN_R)
        k.lathe(IRON, (x, MAIN_Y, -.35), [(MAIN_R * 1.3, .01), (MAIN_R * 1.3, -.05), (MAIN_R, -.10), (.08, -.15)], 28, (0, 0, 1))
        for z in (4.66, 5.38):
            flange_at(V(x, MAIN_Y, z), V(0, 0, 1), MAIN_R)
        k.lathe(D_PLATE, (x, MAIN_Y, end), [(.36, .008), (.36, -.018), (.24, -.022), (.24, -.05)], 32, (0, 0, 1))
        # Shut-off valve: body, bonnet, yoke and a wheel that is worked from the platform.
        k.ball(IRON, at, .33, 20, (.92, .95, 1.0))
        k.lathe(IRON, at - UP * .22, [(.20, 0), (.20, -.05), (.25, -.052), (.25, -.10), (.19, -.102), (.17, -.16), (.055, -.19), (.055, -.27)], 24)
        for i in range(8):
            a = i * math.tau / 8
            k.lathe(IRON, at + V(.225 * math.cos(a), -.335, .225 * math.sin(a)), [(.014, 0), (.014, .075)], 6)
        k.lathe(BRASS, at - UP * .85, [(.019, 0), (.019, .40)], 10)
        hub = at - UP * .72
        k.tube(RED, [hub + V(.19 * math.cos(a), 0, .19 * math.sin(a)) for a in [i * math.tau / 28 for i in range(28)]], .016, 8, True)
        k.lathe(RED, hub - UP * .025, [(.040, 0), (.040, .05)], 12)
        for i in range(5):
            a = i * math.tau / 5
            k.tube(RED, [hub + V(.03 * math.cos(a), 0, .03 * math.sin(a)), hub + V(.19 * math.cos(a), 0, .19 * math.sin(a))], .011, 6)
        for q in (-.12, .12):
            bar(IRON, at + V(q, -.36, 0), at + V(q * .5, -.60, 0), .03, .02, V(0, 0, 1))
        bar(IRON, at + V(-.08, -.60, 0), at + V(.08, -.60, 0), .05, .03)
        # Hangers.
        for z in (.75, 2.9, 4.35):
            k.lathe(IRON, (x, MAIN_Y, z), [(MAIN_R + .001, 0), (MAIN_R + .016, .001), (MAIN_R + .016, .059), (MAIN_R + .001, .06)], 24, (0, 0, 1))
            bar(IRON, (x, MAIN_Y + MAIN_R, z + .03), (x, 8.3, z + .03), .03, .02, V(0, 0, 1))
        # Branch from each boiler's own stop valve, over the boilers and down into the main.
        for i, cx in enumerate(sorted((b for b in boilers if b * s > 0), key=abs)):
            z = .35 - i * .65
            top = V(cx, 4.98, z)
            k.lathe(IRON, top, [(.24, 0), (.24, .035), (.15, .037), (.15, .12)], 24)
            valve(k, top + UP * .30, V(0, 0, 1), .115)
            pipe_run(k, [top + UP * .48, V(cx, CROSS_Y + .22 * i, z), V(x + s * .02, CROSS_Y + .22 * i, z), V(x, MAIN_Y + .1, z)], .095, LAG,
                     flanges=(.02, abs(cx - x) * .5))


def small_pipes(forward, aft):
    """Feed and auxiliary steam. All of it is above head height or inside a gap that
    nobody can enter."""
    y = 2.78
    f, a = forward + .17, aft - .17
    pipe_run(k, [(-10.3, 4.6, f), (-10.3, y, f), (10.3, y, f), (10.3, 4.6, f)], .055, LAG, flanges=(3.2, 8.0, 15.4, 20.0),
             brackets=(4.1, 6.6, 9.3, 15.0, 17.6, 21.0), hang=(0, 0, -.15), valves=((12.1 - 5.2, V(0, 0, 1)), (12.1 + 5.2, V(0, 0, 1))))
    pipe_run(k, [(-10.7, 4.6, a), (-10.7, y, a), (1.62, y, a), (1.62, 6.4, a)], .050, D_PLATE.replace("RoomV", "Room"), flanges=(3.4, 7.7, 11.0, 15.6),
             brackets=(2.6, 5.1, 8.7, 13.2), hang=(0, 0, .15), valves=((8.4, V(0, 0, -1)),))
    for x in (-5.55, 5.55):
        for z, out in ((-2.45, -1), (2.95, 1)):
            to = x + (1.1 if x < 0 else -1.1)
            pipe_run(k, [(x, .01, z), (x, 5.32, z), (to, 5.32, z)], .042, D_PLATE.replace("RoomV", "Room"), flanges=(.35, 4.3),
                     brackets=(), valves=((1.35, V(0, 0, out)),))


# --- Watertight door ------------------------------------------------------------------

LEAF_UP, LEAF_H = 2.06, 2.22        # height of the raised edge, and of the leaf
SHAFT_V, SHAFT_D = 2.20, .237


def gear(mat, f, u0, u1, v, d, r, teeth, tooth=.018):
    """Toothed wheel on a shaft that runs along u."""
    g = Frame(f.at(u0, v, d), f.n, f.u)
    out = []
    for i in range(teeth):
        a = i * math.tau / teeth
        for da, q in ((-.30, r - tooth), (-.14, r), (.14, r), (.30, r - tooth)):
            b = a + da * math.tau / teeth
            out.append((q * math.cos(b), q * math.sin(b)))
    board(k, mat, g, out, 0, u1 - u0)


def watertight_door(opening, passage, wall):
    """Door in the aft bulkhead. The leaf is left raised and falls 2.06 m to the plates."""
    f = spot((opening[0] + opening[1]) / 2, 0, wall, 0)
    half, side = (opening[1] - opening[0]) / 2, (passage[1] - passage[0]) / 2
    # Frame and guides. The leaf slides between the frame's face and the outer lips.
    for s in (-1, 1):
        span = lambda a, b: tuple(sorted((s * a, s * b)))
        block(k, D_PLATE, f, span(half, side - .037), (0, 4.36), (.0, .018), .003, .4)
        block(k, D_PLATE, f, span(side - .035, side - .001), (0, 4.36), (.0, .088), .004, .4)
        block(k, D_PLATE, f, span(half + .018, side - .001), (0, 4.36), (.062, .088), .004, .4)
        for i in range(17):
            stud(D_PLATE, f.at(s * (side - .040), .14 + .26 * i, .088), f.n, .012)
    block(k, D_PLATE, f, (-half, half), (opening[2], opening[2] + .055), (0, .018), .003, .3)
    with k.moving("WatertightDoorLeaf", f.at(0, LEAF_UP, .038)):
        g = Frame(f.at(0, LEAF_UP, 0), f.u, f.n)
        block(k, D_PLATE, g, (-.65, .65), (.0, LEAF_H), (.024, .052), .004, .3)
        skin(D_PLATE, g, (-.60, .60), (.01, LEAF_H - .01), .0525, 14, 24)
        for i in range(8):
            v = .035 + (LEAF_H - .07) * i / 7
            block(k, D_PLATE, g, (-.60, .60), (v - .020, v + .020), (.050, .112 if i % 7 else .104), .006, .3)
        for u in (-.58, -.42, 0, .42, .58):
            block(k, D_PLATE, g, (u - .018, u + .018), (.02, LEAF_H - .02), (.050, .108), .006, .3)
        n = 55
        for u in (-.42, .42):       # racks
            teeth = [(.106, .01)]
            for i in range(n):
                v = .01 + (LEAF_H - .02) * i / n
                teeth += [(.134, v + .004), (.150, v + .013), (.150, v + .024), (.134, v + .033)]
            teeth += [(.106, LEAF_H - .01)]
            board(k, STEEL, Frame(g.at(u - .028, 0, 0), g.n, g.u), teeth, 0, .056)
    # Cross shaft with a pinion on each rack.
    d, v = SHAFT_D, SHAFT_V
    with k.moving("WatertightDoorShaft", f.at(0, v, d)):
        k.tube(STEEL, [f.at(-.66, v, d), f.at(-.2, v, d), f.at(.2, v, d), f.at(.66, v, d)], .019, 16)
        for u in (-.42, .42):
            gear(STEEL, f, u - .032, u + .032, v, d, .083, 13)
            k.lathe(STEEL, f.at(u - .055, v, d), [(.036, 0), (.036, .11)], 18, f.u)
            for i in range(5):      # bolts on both faces, which show that it turns
                a = (i + .5) * math.tau / 5
                for s in (-1, 1):
                    stud(IRON, f.at(u + s * .032, v + .052 * math.cos(a), d + .052 * math.sin(a)), f.u * s, .009)
    block(k, D_PLATE, f, (.615, side - .001), (v - .075, v + .075), (.095, d + .055), .012)
    block(k, D_PLATE, f, (-side + .001, -.525), (v - .13, v + .13), (.118, .372), .016)     # gear case
    for dv in (-.09, .09):
        for dd in (.16, .33):
            stud(IRON, f.at(-.525, v + dv, dd), f.u, .014)
    # The works along the starboard wall: shaft, clutch, magnet and the two cataracts.
    w = Frame(f.at(-side, 0, 0), f.n, f.u)      # u is now the distance from the bulkhead, d from the wall
    c, along = .092, .640
    k.tube(IRON, [w.at(.36, v, c), w.at(.60, v, c), w.at(1.0, v, c)], .017, 12)
    with k.moving("WatertightDoorCoupling", w.at(.521, v, c)):      # the door's half of the clutch
        k.lathe(IRON, w.at(.490, v, c), [(.030, 0), (.062, .002), (.062, .040), (.050, .042), (.050, .062)], 28, w.u)
        for i in range(4):
            a = i * math.tau / 4
            k.box(IRON, w.at(.560, v + .042 * math.cos(a), c + .042 * math.sin(a)), (.022, .022, .022), .002)
    with k.moving("WatertightDoorClutch", w.at(along, v, c)):
        k.lathe(STEEL, w.at(.578, v, c), [(.022, 0), (.060, .001), (.060, .040), (.044, .042), (.044, .078), (.060, .080), (.060, .118), (.022, .120)], 24, w.u)
        for i in range(4):
            a = (i + .5) * math.tau / 4
            k.box(STEEL, w.at(.572, v + .042 * math.cos(a), c + .042 * math.sin(a)), (.016, .020, .020), .002)
    block(k, D_PLATE, w, (.94, .985), (v - .06, v + .06), (.001, c + .05), .008)
    # Electro-magnet over the clutch, with its plunger and fork.
    k.lathe(IRON, w.at(along, 2.44, c), [(.030, 0), (.066, .002), (.066, .018), (.056, .020), (.056, .190), (.066, .192), (.066, .210), (.020, .214)], 20)
    block(k, D_PLATE, w, (along - .05, along + .05), (2.47, 2.62), (.001, c - .04), .005)
    k.tube(BRASS, [w.at(along, 2.29, c), w.at(along, 2.45, c)], .009, 8)
    k.tube(IRON, [w.at(along, v + .075 * math.cos(a), c + .075 * math.sin(a)) for a in [math.radians(q) for q in range(-100, 101, 20)]], .009, 8)
    k.tube(IRON, [w.at(along, 2.65, c), w.at(along, 2.72, c * .5), w.at(along, 2.86, .012), w.at(along, 4.5, .012)], .009, 8)
    for z in (.80, .915):           # cataracts that slow the fall
        k.lathe(IRON, w.at(z, 1.06, .072), [(.030, -.03), (.058, -.028), (.058, 0), (.048, .002), (.048, .74), (.058, .742), (.058, .775), (.026, .778), (.026, .81)], 20)
        k.tube(IRON, [w.at(z, 1.85, .072), w.at(z, 2.14, .085)], .011, 8)
        k.box(IRON, w.at(z, v - .035, .088), (.05, .09, .05), .008)
        for y in (1.16, 1.70):
            block(k, D_PLATE, w, (z - .070, z + .070), (y - .022, y + .022), (.001, .066), .004)
    # Hand lever beside the door, linked to the fork by a rod.
    lv, lz = 1.32, .62
    block(k, D_PLATE, w, (lz - .07, lz + .07), (lv - .10, lv + .10), (.001, .022), .005)
    k.lathe(STEEL, w.at(lz, lv, .02), [(.026, 0), (.026, .030)], 12, w.n)
    with k.moving("WatertightDoorLever", w.at(lz, lv, .062)):
        k.lathe(STEEL, w.at(lz, lv, .050), [(.040, 0), (.040, .026), (.020, .028), (.020, .036)], 14, w.n)
        tip = w.at(lz + .035, lv + .55, .070)
        k.tube(STEEL, [w.at(lz, lv, .064), w.at(lz + .011, lv + .175, .064), w.at(lz + .022, lv + .350, .068)], [.017, .014, .012], 10)
        k.tube(BRASS, [w.at(lz + .022, lv + .350, .068), w.at(lz + .028, lv + .450, .070), tip], [.017, .019, .016], 10)
        k.ball(BRASS, tip, .021, 10)
        k.tube(STEEL, [w.at(lz, lv, .064), w.at(lz - .085, lv + .032, .064)], .013, 8)
    # The rod slides in a guide, and what is above the guide stays put.
    with k.moving("WatertightDoorLink", w.at(lz - .085, lv + .035, .040)):
        k.tube(STEEL, [w.at(lz - .085, lv + .035, .040), w.at(lz - .085, 1.66, .040), w.at(lz - .085, 1.97, .040)], .009, 12)
        k.lathe(STEEL, w.at(lz - .085, lv + .015, .040), [(.016, 0), (.016, .040), (.009, .046)], 14)
    k.lathe(IRON, w.at(lz - .085, 1.87, .040), [(.011, 0), (.019, .002), (.019, .018), (.015, .022), (.015, .128), (.019, .132), (.019, .148), (.011, .150)], 18)
    block(k, D_PLATE, w, (lz - .115, lz - .055), (1.925, 1.965), (.001, .030), .003)
    k.tube(STEEL, [w.at(lz - .085, 1.99, .040), w.at(lz - .085, 2.03, .040), w.at(along, 2.115, .080)], .009, 12)
    # Float below the plates: its guide pipe and rod.
    k.lathe(D_PLATE, w.at(.44, .0005, .10), [(.085, 0), (.085, .008), (.030, .009)], 20)
    k.tube(IRON, [w.at(.44, .005, .055), w.at(.44, 1.0, .055), w.at(.44, 2.09, .055)], .011, 8)
    for y in (.6, 1.5):
        block(k, D_PLATE, w, (.415, .465), (y - .018, y + .018), (.001, .070), .003)


def check_drop(steps=104):
    """The leaf must fall to the plates without touching anything that stays put."""
    pivot, spans = k.moving_parts["WatertightDoorLeaf"]
    leaf_verts, leaf_faces, still_verts, still_faces = [], [], [], []
    mine = {}
    for mat, a, b in spans:
        mine.setdefault(mat, set()).update(range(a, b))
    near = lambda p: abs(p.x - pivot.x) < .75 and p.y < 4.6 and pivot.z - .3 < p.z < pivot.z + .1
    for layer in (k.detail, k.shell, k.plain):
        for mat, (verts, faces, *_rest) in layer.items():
            own = mine.get(mat, ()) if layer is k.detail else ()
            for face in faces:
                pts = [verts[i] for i in face]
                if face[0] in own:
                    out = leaf_verts, leaf_faces
                elif any(near(p) for p in pts) or max(p.x for p in pts) - min(p.x for p in pts) > 1:
                    out = still_verts, still_faces
                else:
                    continue
                out[1].append(tuple(range(len(out[0]), len(out[0]) + len(pts))))
                out[0].extend(pts)
    still = BVHTree.FromPolygons(still_verts, still_faces)
    for i in range(steps + 1):
        drop = UP * ((LEAF_UP - .004) * i / steps)
        hit = still.overlap(BVHTree.FromPolygons([p - drop for p in leaf_verts], leaf_faces))
        assert not hit, f"The door leaf hits something {drop.y:.2f} m down, near {still_verts[still_faces[hit[0][0]][0]]}"
    print(f"[boiler_room] the leaf falls {LEAF_UP:.2f} m clear of {len(still_faces)} faces")


# --- Signals --------------------------------------------------------------------------

def backboard(f, u, v0, v1, w):
    board(k, IRON, f, [(u - w / 2, v0 + .03), (u - w / 2 + .03, v0), (u + w / 2 - .03, v0), (u + w / 2, v0 + .03),
                       (u + w / 2, v1 - .03), (u + w / 2 - .03, v1), (u - w / 2 + .03, v1), (u - w / 2, v1 - .03)], .082, .098)
    for x in (u - w / 2 + .05, u + w / 2 - .05):
        for v in (v0 + .05, v1 - .05):
            block(k, IRON, f, (x - .02, x + .02), (v - .02, v + .02), (.0, .084), .003)
            k.lathe(BRASS, f.at(x, v, .097), [(.013, 0), (.013, .005), (.006, .008)], 10, f.n)


def plate(f, text, u, v, w, h, size, d=.098):
    """White enamel name plate."""
    block(k, WHITE, f, (u - w / 2, u + w / 2), (v - h / 2, v + h / 2), (d, d + .005), .001, .1)
    write(f, text, u, v, d + .0062, size)


def gong(f, u, v, d, r):
    k.lathe(BRASS, f.at(u, v, d), [(r * .15, 0), (r * .15, .030), (r * .98, .031), (r, .036), (r * .96, .052), (r * .80, .070), (r * .5, .084), (r * .14, .090)], 28, f.n)
    k.lathe(IRON, f.at(u, v, d + .088), [(.012, 0), (.012, .010), (.005, .013)], 10, f.n)
    k.tube(IRON, [f.at(u, v - r * 1.5, d + .02), f.at(u, v - r * 1.12, d + .045)], .006, 6)
    k.ball(IRON, f.at(u, v - r * 1.10, d + .045), .014, 8)


def stoking_indicator(f, u, v, lights=True):
    """A clock-like dial that calls each furnace of a boiler end in turn. Below it are
    the lights Barrett described: red for stop, white for full, and blue for slow,
    of which they were not sure. Only white is lit, as before the collision."""
    r = .185
    low = v - (.61 if lights else .34)
    backboard(f, u, low, v + .32, .66)
    plate(f, "STOKING INDICATOR", u, v + .262, .50, .062, .046)
    face = dial(f, u, v, r, .097)
    for i in range(36):
        tick(INK, f, u, v, i * 10, r * (.87 if i % 3 else .82), r * .94, .003 if i % 3 else .006, face)
    for i in range(3):
        write(f, str(i + 1), *ray(u, v, -120 + 120 * i, r * .58), face, .098)
    hand_to(f, u, v, -60, r * .84, face)
    gong(f, u + .262, v - .16, .097, .045)
    if not lights:
        return
    for x, name, mat in ((-.21, "STOP", RED_GLASS), (0, "SLOW", BLUE_GLASS), (.21, "FULL", SIGNAL)):
        y = v - .335
        hoop(IRON, f, u + x, y, [(.082, .096), (.082, .128), (.070, .136), (.060, .130), (.060, .098)], 28)
        dome = [(.061 * math.cos(t), .100 + .034 * math.sin(t)) for t in [i * math.pi / 10 for i in range(5)]] + [(.002, .134)]
        rows = [[f.at(u + x + q * math.cos(a), y + q * math.sin(a), d) for a in [i * math.tau / 24 for i in range(24)]] for q, d in dome]
        k._loft(mat, rows, True, False, k.plain if mat == SIGNAL else None, soft=True)
        plate(f, name, u + x, v - .475, .165, .060, .050)


def telegraph(f, u, v):
    """Receiver of the electric boiler room telegraph, standing at FULL."""
    r = .235
    backboard(f, u, v - .40, v + .39, .66)
    plate(f, "TELEGRAPH", u, v + .328, .40, .066, .054)
    face = dial(f, u, v, r, .097, BRASS, .060)
    for a, name in ((-108, "STOP"), (-36, "SLOW"), (36, "HALF"), (108, "FULL")):
        write(f, name, *ray(u, v, a, r * .66), face, .058)
        for b in (a - 36, a + 36):
            tick(INK, f, u, v, b, r * .30, r * .94, .005, face)
    hand_to(f, u, v, 82, r * .90, face, RED)
    gong(f, u, v - .322, .097, .050)


def warning_bell(f, u, v):
    """Bell that rang before the bridge closed the doors."""
    backboard(f, u, v - .33, v + .21, .40)
    gong(f, u, v + .02, .097, .115)
    plate(f, "WATERTIGHT", u, v - .185, .32, .052, .043)
    plate(f, "DOOR", u, v - .238, .16, .050, .043)
    k.tube(IRON, [f.at(u, v + .19, .09), f.at(u, v + .32, .06), f.at(u, v + .9, .03)], .010, 8)


def signals(aft, forward):
    f = spot(0, 0, aft, 0)
    telegraph(f, -.42, 1.98)
    stoking_indicator(f, .42, 2.06)
    warning_bell(f, -1.55, 2.06)
    stoking_indicator(spot(0, 0, forward, 180), 1.60, 1.98, False)


# --- Overhead -------------------------------------------------------------------------

def trunk(x, z, y0, face):
    """Ventilation trunk from a stokehold fan, open at the foot towards the fires."""
    f = Frame((x, 0, z), (face, 0, 0), (0, 0, face))
    w, t, top = .32, .27, 8.49
    for u, n in ((-w, -1), (w, 1)):
        block(k, D_PLATE, f, (u - .003, u + .003), (y0, top), (-t, t), .001, .6)
    block(k, D_PLATE, f, (-w, w), (y0, top), (-t - .003, -t + .003), .001, .6)
    block(k, D_PLATE, f, (-w, w), (y0 + .52, top), (t - .003, t + .003), .001, .6)
    for y in (y0 + .50, y0 + 1.7, y0 + 2.9, y0 + 4.1):
        k.sweep(D_PLATE, [f.at(a, y, b) for a, b in ((-w, -t), (w, -t), (w, t), (-w, t))], [(-.004, -.022), (.034, -.022), (.034, .022), (-.004, .022)] if face < 0 else
                [(.004, -.022), (-.034, -.022), (-.034, .022), (.004, .022)], UP, True, .4)
    # Mouth: sloping foot, dark throat and a coarse guard.
    board(k, INK, f, [(-w, y0 + .005), (w, y0 + .005), (w, y0 + .012), (-w, y0 + .012)], -t, t)
    k.poly(INK, [f.at(-w, y0 + .02, -t + .01), f.at(w, y0 + .02, -t + .01), f.at(w, y0 + .52, t - .02), f.at(-w, y0 + .52, t - .02)], f.n - UP * .4, layer=k.detail)
    for u in (-w, w):
        block(k, D_PLATE, f, (u - .012, u + .012), (y0, y0 + .52), (t - .03, t + .012), .003)
    block(k, D_PLATE, f, (-w, w), (y0 - .004, y0 + .03), (t - .03, t + .012), .003)
    for i in range(1, 6):
        bar(IRON, f.at(-w + 2 * w * i / 6, y0 + .02, t), f.at(-w + 2 * w * i / 6, y0 + .50, t), .012, .012, f.n)


def ladder(f, u, v0, v1, d=.28, w=.40):
    for s in (-1, 1):
        bar(IRON, f.at(u + s * w / 2, v0, d), f.at(u + s * w / 2, v1, d), .014, .060, f.u)
    n = int((v1 - v0) / .29)
    for i in range(n):
        v = v0 + .22 + .29 * i
        k.tube(IRON, [f.at(u - w / 2, v, d), f.at(u + w / 2, v, d)], .0125, 6)
    for i in range(int((v1 - v0) / 2.1) + 1):
        for s in (-1, 1):
            bar(IRON, f.at(u + s * w / 2, v0 + .5 + i * 2.1, .0), f.at(u + s * w / 2, v0 + .5 + i * 2.1, d), .045, .012)


ESCAPE_X, PLATFORM_Y = -6.30, 3.98


def overhead(forward, aft, height):
    for x, z, y0, face in ((-4.1, forward + .44, 3.35, 1), (4.1, forward + .44, 3.35, 1), (-7.45, aft - .44, 3.35, -1), (1.62, aft - .44, 3.35, -1)):
        trunk(x, z, y0, face)
    # Escape ladder on the port side, up through the platform to its trunk in the deckhead.
    f = Frame((0, 0, aft), (1, 0, 0), (0, 0, -1))
    ladder(f, ESCAPE_X, .003, height - .02)
    for s in (-1, 1):
        a, b = sorted((ESCAPE_X + s * .30, ESCAPE_X + s * .33))
        block(k, D_PLATE, f, (a, b), (height - .55, height - .003), (.0, .72), .004, .4)
    block(k, D_PLATE, f, (ESCAPE_X - .33, ESCAPE_X + .33), (height - .55, height - .003), (.69, .72), .004, .4)
    block(k, INK, f, (ESCAPE_X - .30, ESCAPE_X + .30), (height - .012, height - .004), (.0, .69), .001, .4)
    # Grating platform from the ladder to the shut-off valves.
    x0, x1, y = -5.95, 1.18, PLATFORM_Y
    near, far = .06, .84
    for d in (near, (near + far) / 2, far):
        bar(D_PLATE, f.at(x0, y - .035, d), f.at(x1, y - .035, d), .012, .075)
    n = round((x1 - x0) / .075)
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        bar(D_PLATE, f.at(x, y, near), f.at(x, y, far), .016, .024, step=2)
    for x in [x0 + .02 + (x1 - x0 - .04) * i / 5 for i in range(6)]:
        bar(D_PLATE, f.at(x, y - .06, .0), f.at(x, y - .06, far), .05, .05)
        bar(D_PLATE, f.at(x, y - .62, .02), f.at(x, y - .07, far - .06), .035, .035, f.u)
        k.tube(IRON, [f.at(x, y, far), f.at(x, y + .5, far), f.at(x, y + 1.0, far)], .016, 8)
        k.ball(IRON, f.at(x, y + 1.0, far), .026, 8)
    for h in (.5, 1.0):
        k.tube(IRON, [f.at(x0 + (x1 - x0) * i / 12, y + h, far) for i in range(13)], .015, 8)


# --- Coal, ash and tools --------------------------------------------------------------

def heap(f, u, w, reach, h, rng, mat=COAL, lumps=150, big=.10, d0=0.0):
    """Loose slope that has run out from a wall or stands alone: a rough bed under a
    skin of broken lumps, so that no smooth outline shows."""
    lean = [rng.uniform(.75, 1.15) for _ in range(9)]

    def top(s, t):
        i = (s + 1) * 4
        a, b = lean[min(8, int(i))], lean[min(8, int(i) + 1)]
        r = min(1, math.hypot(max(0, abs(s) - .25) / .75, t * (a + (b - a) * (i % 1))))
        return h * (1 - r) ** .9
    n, m = 12, 8
    rows = [[f.at(u + w / 2 * (2 * j / n - 1), max(-.01, top(2 * j / n - 1, i / m) - .02 + rng.uniform(-.02, .02)), d0 + reach * i / m) for j in range(n + 1)] for i in range(m + 1)]
    verts, faces = [p for r in rows for p in r], []
    for i in range(m):
        for j in range(n):
            q = (i * (n + 1) + j, i * (n + 1) + j + 1, (i + 1) * (n + 1) + j + 1, (i + 1) * (n + 1) + j)
            faces.append(q if (verts[q[1]] - verts[q[0]]).cross(verts[q[3]] - verts[q[0]]).y > 0 else q[::-1])
    k._store(k.detail, mat, verts, faces, [[(verts[i].x, verts[i].z) for i in q] for q in faces])
    for _ in range(lumps):
        s, t = rng.uniform(-1, 1), rng.random()
        y = top(s, t)
        size = big * rng.uniform(.28, 1) ** 1.4
        if y <= 0:
            size *= .45
        lump(f.at(u + w / 2 * s, y + size * .25, d0 + reach * t), size, rng, mat)


def shovel(p, tip, face):
    """Firing shovel with a D handle, lying from its blade at p to the grip at tip."""
    p, tip = V(p), V(tip)
    t = (tip - p).normalized()
    side = t.cross(V(face)).normalized()
    n = side.cross(t)
    rows = []
    for along, w, dish in ((0, .115, .0), (.10, .145, .010), (.24, .140, .016), (.33, .095, .014), (.36, .03, .006)):
        rows.append([p + t * along + side * w * q - n * dish * (1 - q * q) + n * .028 * q * q for q in (-1, -.5, 0, .5, 1)]
                    + [p + t * along + side * w * q - n * (dish * (1 - q * q) + .005) + n * .028 * q * q for q in (1, .5, 0, -.5, -1)])
    k._loft(IRON, rows, True, False)
    k.tube(IRON, [p + t * .33, p + t * .52], .019, 8)
    end = tip - t * .11
    k.tube(WOOD, [p + t * .50, (p + t * .5).lerp(end, .5), end], .0165, 8)
    k.tube(WOOD, [end, end + t * .05 + side * .055, tip + side * .055], .011, 6)
    k.tube(WOOD, [end, end + t * .05 - side * .055, tip - side * .055], .011, 6)
    k.tube(WOOD, [tip - side * .068, tip + side * .068], .014, 8)


def long_tool(p, tip, kind):
    """Slice, rake or pricker: an iron bar the length of a furnace, with a ring handle."""
    p, tip = V(p), V(tip)
    t = (tip - p).normalized()
    side = t.cross(V(0, 0, 1)).normalized()
    k.tube(STEEL, [p.lerp(tip, i / 5) for i in range(6)], .0135, 8)
    k.tube(STEEL, [tip + t * .05 + (t * math.cos(a) + side * math.sin(a)) * .05 for a in [i * math.tau / 14 for i in range(14)]], .010, 6, True)
    if kind == "rake":
        bar(STEEL, p - side * .15, p + side * .15, .05, .016, t)
        for i in range(5):
            q = p + side * (-.13 + .065 * i)
            bar(STEEL, q, q - t.cross(side) * .09, .014, .014, t)
    elif kind == "slice":
        bar(STEEL, p + t * .01, p + t * .24, .075, .014, t.cross(side))


def barrow(pos, yaw, rng, load=COAL):
    """Trimmer's iron barrow, standing on its legs with a load."""
    with k.placed(pos, yaw):
        lo, hi = [(-.20, -.30), (.20, -.30), (.20, .22), (-.20, .22)], [(-.29, -.44), (.29, -.44), (.29, .34), (-.29, .34)]
        low, high = [V(x, .27, z) for x, z in lo], [V(x, .60, z) for x, z in hi]
        inner = [V(x * .94, .585, z * .94) for x, z in hi]
        bed = [V(x * .9, .30, z * .9) for x, z in lo]
        k._loft(D_PLATE, [low, high, [p + V(0, .004, 0) for p in inner], bed], True, False)
        for a, b in zip(high, high[1:] + high[:1]):
            k.tube(IRON, [a, b], .011, 6)
        for s in (-1, 1):
            k.tube(IRON, [V(s * .07, .20, -.66), V(s * .17, .245, -.28), V(s * .23, .27, .24), V(s * .28, .50, .74)], .016, 8)
            k.tube(WOOD, [V(s * .28, .50, .74), V(s * .285, .56, .87)], .020, 8)
            k.tube(IRON, [V(s * .22, .26, .18), V(s * .25, .012, .25), V(s * .20, .26, .02)], .013, 6)
        k.tube(IRON, [V(s * .08, .20, -.66) for s in (-1, 1)], .014, 8)
        wheel = lambda r: [V(0, .20 + r * math.cos(a), -.66 + r * math.sin(a)) for a in [i * math.tau / 24 for i in range(24)]]
        k.tube(IRON, wheel(.18), .019, 8, True)
        for i in range(6):
            a = i * math.tau / 6
            k.tube(IRON, [V(0, .20, -.66), V(0, .20 + .17 * math.cos(a), -.66 + .17 * math.sin(a))], .009, 6)
        for _ in range(95):
            x, z = rng.uniform(-1, 1), rng.uniform(-1, 1)
            lump(V(x * .225, .53 + .13 * (1 - x * x) * (1 - z * z) + rng.uniform(-.03, .02), -.05 + z * .32), rng.uniform(.035, .085), rng, load)


EJECTOR_X = 4.16


def ash_ejector(aft, hull):
    """Hopper on the plates, a water jet below it and a pipe that throws the ash up and
    out through the ship's side."""
    f = Frame((EJECTOR_X, 0, aft), (1, 0, 0), (0, 0, -1))
    w = .36
    foot, mouth = [(-.17, .16), (.17, .16), (.17, .42), (-.17, .42)], [(-w, .02), (w, .02), (w, .56), (-w, .56)]
    outer = [[f.at(u, .16, d) for u, d in foot], [f.at(u, .62, d) for u, d in mouth], [f.at(u, .70, d) for u, d in mouth]]
    inner = [[f.at(u * .94, y, .29 + (d - .29) * .94) for u, d in ring] for y, ring in ((.70, mouth), (.60, mouth), (.30, foot))]
    k._loft(D_PLATE, outer + inner, True, False)
    k.sweep(IRON, [f.at(u, .70, d) for u, d in mouth], [(-.028, -.012), (.028, -.012), (.028, .012), (-.028, .012)], UP, True, .3)
    for i in range(1, 7):
        x = -w + 2 * w * i / 7
        bar(IRON, f.at(x, .685, .03), f.at(x, .685, .55), .018, .026)
    for u in (-.24, .24):
        block(k, D_PLATE, f, (u - .012, u + .012), (.002, .46), (.10, .46), .003)
    # Bend, jet and valve.
    k.lathe(IRON, f.at(-.30, .13, .29), [(.055, 0), (.055, .10), (.11, .12), (.11, .42), (.13, .422), (.13, .46), (.105, .462), (.105, .52)], 20, f.u)
    k.lathe(IRON, f.at(-.36, .13, .29), [(.075, 0), (.075, .03), (.05, .032), (.05, .08)], 16, f.u)
    rng = random.Random(6)
    for _ in range(150):
        lump(f.at(rng.uniform(-.28, .28), rng.uniform(.50, .58), rng.uniform(.08, .50)), rng.uniform(.018, .040), rng, ASH)
    r, out = .098, hull(7.55)
    x = .47
    top = V(out - EJECTOR_X, 7.55, .30)
    line = [f.at(.20, .13, .29), f.at(x, .13, .29), f.at(x, 2.45, .29), f.at(top.x, top.y, .30)]
    pipe_run(k, line, r, D_PLATE.replace("RoomV", "Room"), flanges=(.9, 2.45, 5.6, 8.4), bend=2.0)
    for v in (1.30, 2.15):
        block(k, D_PLATE, f, (x - .13, x + .13), (v - .025, v + .025), (.0, .30), .005)
        k.lathe(IRON, f.at(x, v - .03, .29), [(r + .001, 0), (r + .016, .001), (r + .016, .059), (r + .001, .06)], 18)
    t = (line[3] - line[2]).normalized()
    k.lathe(IRON, line[3] - t * .12, [(r, 0), (r * 2.1, .002), (r * 2.1, .035), (r, .037)], 24, t)
    # Pressure water, from a cock beside the hopper.
    pipe_run(k, [f.at(-.35, .13, .29), f.at(-.46, .13, .29), f.at(-.46, 1.35, .10), f.at(-.46, 1.95, .10), f.at(-.46, 1.95, -.02)], .030, D_PLATE.replace("RoomV", "Room"), valves=((1.05, f.n),))
    plate(spot(EJECTOR_X - .02, 0, aft, 0), "ASH EJECTOR", 0, 1.40, .44, .070, .054, .080)


def loose_gear(forward, aft, coal_f, coal_a):
    rng = random.Random(1912)
    for z, face, openings in ((forward, 1, coal_f), (aft, -1, coal_a)):
        f = Frame((0, 0, z), (1, 0, 0), (0, 0, face))
        for i, u in enumerate(openings):
            heap(f, u, rng.uniform(1.10, 1.35), rng.uniform(.50, .62), rng.uniform(.50, .66), rng)
            for _ in range(16):     # strays on the plates
                size = rng.uniform(.010, .026)
                lump(f.at(u + rng.gauss(0, .55), size * .5, .45 + abs(rng.gauss(0, .22))), size, rng)
            # A shovel driven into the slope and leaning back on the bunker.
            s = 1 if i % 2 else -1
            shovel(f.at(u + s * .30, .12, .46), f.at(u + s * .62, 1.12, .105), f.n)
        # Ash raked out and wetted down, waiting for the barrow.
        for u in ((6.15, -6.0) if face > 0 else (-4.6,)):
            heap(f, u, .95, .46, .20, rng, ASH, 170, .030, .02)
    f, a = Frame((0, 0, forward), (1, 0, 0), (0, 0, 1)), Frame((0, 0, aft), (1, 0, 0), (0, 0, -1))
    for g, u in ((f, -4.75), (a, 7.02)):
        # Long irons in a rack.
        for v in (.62, 1.72):
            block(k, IRON, g, (u - .34, u + .34), (v - .02, v + .02), (.075, .100), .003)
            for i in range(4):
                x = u - .27 + .18 * i
                k.tube(IRON, [g.at(x - .05, v, .09), g.at(x - .05, v, .175), g.at(x - .05, v + .05, .185)], .008, 6)
        for i, kind in enumerate(("slice", "rake", "pricker", "slice")):
            x = u - .25 + .18 * i
            long_tool(g.at(x, .06 + .02 * i, .150), g.at(x + .02, 2.22 + .05 * (i % 2), .140), kind)
    barrow((4.75, 0, forward + .42), 90, rng)
    barrow((-10.05, 0, aft - .50), -90, rng, ASH)


def build(boilers, bunkers, height, hull, coal, opening, passage, wall):
    forward, aft = bunkers
    steam_lines(boilers, aft)
    small_pipes(forward, aft)
    watertight_door(opening, passage, wall)
    signals(aft, forward)
    overhead(forward, aft, height)
    ash_ejector(aft, hull)
    loose_gear(forward, aft, *coal)
