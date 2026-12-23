"""Build and light the second-class stateroom, E-Deck, starboard side.

Local origin: ship (10, 3.6, 75), on the floor. -Z is the bow and +X the ship's
side. The stairs' door is in the inner wall. A narrow alley leads outboard, along
the forward side, to the cabin's only porthole.

Documented on Olympic, cabin E89 (Bedford Lemere photograph, 1911; Royal Museums
  Greenwich G10779 and its catalogue text): inner cabin of a pair, with a narrow
  alley to its porthole; white panelling in tall narrow panels under a cornice; deck
  beams left bare, with rows of rivets; two-tier dark berth with ogee end boards,
  square and turned posts and ball finials; white counterpanes; floral curtains on
  rods hung from the ceiling, one at the berth and one at the settee; built-in
  settee with a high back in figured cloth under a dark capping; low white screen
  with a dark top at the settee's end; double brass hooks; washstand with drawers,
  a white basin that folds down on one side, a mirror and railed bottle racks; cup
  and saucer on its shelf; small diamond pattern on the floor.
Reconstruction: the plan. The photograph is matched as a mirror image, because the
  alley and door are on the forward side here. The door's place, how the basin
  folds, the towel and the switch plate.
Estimate: every dimension (cabin 2.6 x 3.0 x 2.3 m, alley 0.8 x 2.4 m, from the
  E-Deck plan), all colours, the cloth and carpet patterns, the lamp.
Titanic's own second-class cabins were not photographed. No cabin number is shown.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_second_class_stateroom.py [-- --quick]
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
from interior_parts import (BRASS, GLOBE, LINEN, PANE, PORCELAIN, REFLECT, _basin, berth, block, curtain, cushion, door,
                            floor, globe_lamp, hand, lit, port_blocker, port_hole, porthole, sheet, split_moving)

NAME = "second_class_stateroom"
IN, OUT, FWD, AFT, CEIL = -1.3, 1.3, -1.5, 1.5, 2.3     # the cabin
HULL, ALLEY = 3.7, -.7                                 # the alley runs from OUT to HULL, FWD to ALLEY
DOOR_Z, PORT, PORT_R = -1.0, (-1.1, 1.60), .15
BEAMS, BEAM = (-1.32, -.52, .28, 1.08), .155           # one deck beam every 0.8 m
SCREEN, SETTEE_X, ROD = -.44, -.72, 2.045
CORNICE = 1.985

PAINT, D_PAINT = "Room_Enamel", "RoomV_Enamel"
WOOD, D_WOOD = "Room_CabinMahogany", "RoomV_CabinMahogany"
CLOTH, INK = "RoomV_SetteeCloth", "RoomV_Ink"

k = Kit(1912)
# Panel moulding with a sloping outer edge. The kit's upright edge, seen almost
# end-on at a distance, draws thin white lines (found in F05).
k.OVOLO = [(-.018, 0), (-.018, .012), (-.011, .022), (0, .026), (.010, .022), (.013, .012), (.019, .006), (.029, 0)]

INNER = Frame((IN, 0, 0), (0, 0, -1), (1, 0, 0))        # u is -Z
FORE = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))         # u is X
BACK = Frame((0, 0, AFT), (-1, 0, 0), (0, 0, -1))       # u is -X
OUTER = Frame((OUT, 0, 0), (0, 0, 1), (-1, 0, 0))       # u is Z
PASSAGE = Frame((0, 0, ALLEY), (-1, 0, 0), (0, 0, -1))  # u is -X
SIDE = Frame((HULL, 0, 0), (0, 0, 1), (-1, 0, 0))       # u is Z


# --- Shell ----------------------------------------------------------------------------

def tall_panel(f, u0, u1, v0, v1, r=.055):
    """Narrow panel with rounded shoulders, as in E89. The bead drops inward.
    Its edges stand a hair off the wall, or they bake light and dark by turns."""
    arc = [i * math.pi / 10 for i in range(6)]
    path = [(u0, v0), (u1, v0)] + [(u1 - r + r * math.cos(a), v1 - r + r * math.sin(a)) for a in arc]
    path += [(u0 + r - r * math.sin(a), v1 - r + r * math.cos(a)) for a in arc]
    s = hand(f)
    k.sweep(D_PAINT, [f.at(*p) for p in path], [(a * s, b) for a, b in [(-.015, .0005), (-.011, .003), (-.003, .009), (.005, .0105), (.012, .007), (.019, .0005)]],
            f.n, True, .4)


def panels(f, u0, u1, n, v0=.19, v1=CORNICE - .075, edge=.03):
    """n tall panels between u0 and u1."""
    w = (u1 - u0 - 2 * edge) / n
    for i in range(n):
        tall_panel(f, u0 + edge + w * i + .042, u0 + edge + w * (i + 1) - .042, v0, v1)


SKIRT = [(0, 0), (0, .020), (.085, .020), (.100, .013), (.108, 0)]
CORN = [(0, 0), (0, .010), (.014, .014), (.022, .026), (.040, .030), (.052, .042), (.066, .042), (.072, .030), (.076, 0)]
COVE = [(0, 0), (0, .034), (.006, .034), (.014, .018), (.034, .006), (.034, 0)]


def trim(f, u0, u1, skirting=((None, None),), cornice=True):
    """Dark skirting, white cornice, and a cove over the joint with the ceiling."""
    for a, b in skirting:
        k.run(D_WOOD, f, u0 if a is None else a, u1 if b is None else b, .001, SKIRT)
    if cornice:
        k.run(D_PAINT, f, u0, u1, CORNICE, CORN)
    k.run(D_PAINT, f, u0, u1, CEIL - .001, COVE, up=False)


def corner(x, z, sx, sz):
    """Bead in an upright corner, so that no light shows at the joint."""
    k.lathe(D_PAINT, (x + sx * .004, .10, z + sz * .004), [(.013, 0)] + [(.013, (CEIL - .11) * i / 6) for i in range(1, 7)], 10)


def shell():
    cabin = [(IN, FWD), (OUT, FWD), (OUT, AFT), (IN, AFT)]
    alley = [(OUT, FWD), (HULL, FWD), (HULL, ALLEY), (OUT, ALLEY)]
    for outline in (cabin, alley):
        floor(k, "Room_CabinCarpet", outline)
        k.poly(PAINT, [V(x, CEIL, z) for x, z in outline], -UP)
    for f, u0, u1 in ((INNER, -AFT, -FWD), (FORE, IN, HULL), (BACK, -OUT, -IN), (OUTER, ALLEY, AFT), (PASSAGE, -HULL, -OUT)):
        k.rect(PAINT, f, u0, u1, 0, CEIL)
    sheet(k, PAINT, SIDE, FWD, ALLEY, 0, CEIL, [port_hole(*PORT)])
    porthole(k, SIDE, *PORT, PORT_R, .20, PAINT, PAINT, "RoomV_DullBrass")

    d0, d1 = -DOOR_Z - .475, -DOOR_Z + .475
    trim(INNER, -AFT, -FWD, ((None, -SCREEN - .02), (-SCREEN + .02, d0), (d1, None)), False)
    # The cornice stops at the door frame, which is a little higher.
    for a, b in ((-AFT, d0), (d1, -FWD)):
        k.run(D_PAINT, INNER, a, b, CORNICE, CORN)
    trim(FORE, IN, HULL)
    trim(BACK, -OUT, -IN)
    trim(OUTER, ALLEY - .02, AFT)
    trim(PASSAGE, -HULL, -OUT + .02)
    trim(SIDE, FWD, ALLEY, cornice=False)
    panels(INNER, -AFT, -SCREEN - .03, 5, 1.31)         # above the settee
    panels(FORE, IN, OUT, 7)
    panels(FORE, OUT, HULL, 6)
    panels(BACK, -OUT, -IN, 7)
    panels(OUTER, ALLEY + .02, AFT, 6)
    panels(PASSAGE, -HULL, -OUT - .02, 6)
    door(k, INNER, -DOOR_Z, 0, .76, 1.98, PAINT, rows=((.07, .42), (.50, .93)), hinge=-1)
    for x, z, sx, sz in ((IN, FWD, 1, 1), (IN, AFT, 1, -1), (OUT, AFT, -1, -1), (HULL, FWD, -1, 1), (HULL, ALLEY, -1, -1)):
        corner(x, z, sx, sz)
    # Rounded post on the corner that visitors pass on the way to the porthole.
    k.box(D_PAINT, (OUT, CEIL / 2, ALLEY), (.05, CEIL - .004, .05), .012, step=.3)
    # Switch and bell push by the door.
    block(k, BRASS, FORE, (-1.10, -1.02), (1.30, 1.42), (0, .006), .003)
    for v in (1.33, 1.39):
        k.lathe(BRASS, FORE.at(-1.06, v, .005), [(.014, 0), (.013, .006), (.006, .009), (.006, .018), (.001, .020)], 14, FORE.n)


def rivet(p, n, r=.0125):
    """Round head, set just proud. A buried rim bakes black and reads as a hole."""
    k.lathe(D_PAINT, V(p) + V(n) * .0015, [(r, 0), (r * .94, r * .32), (r * .70, r * .62), (r * .36, r * .78), (.0005, r * .82)], 10, n)


def deck_beam(a, b, depth=BEAM, width=.12, pitch=.105):
    """Rolled steel beam with a plain web and rows of rivets under its upper
    flanges, as in the photograph. a and b are on the ceiling."""
    a, b, down, w, web, fl = V(a), V(b), -UP, width / 2, .008, .012
    run = (b - a).normalized()
    side = run.cross(down).normalized()
    half = [(w, -.004), (w, fl), (web + .010, fl + .004), (web, fl + .016), (web, depth - fl - .016), (web + .008, depth - fl - .003), (w * .8, depth - fl), (w * .8, depth)]
    k.sweep(D_PAINT, [a, b], half + [(-x, y) for x, y in reversed(half)], down, step=.3)
    n = max(2, round((b - a).length / pitch))
    for i in range(n):
        p = a + (b - a) * ((i + .5) / n)
        for s in (-1, 1):
            rivet(p + side * s * w * .64 + down * (fl + .001), down)
    # Pairs in the web and lower flange where the lengths join.
    for t in (.31, .69):
        p = a.lerp(b, t)
        for s in (-1, 1):
            for y in (.055, .095):
                rivet(p + side * s * web + down * y, side * s, .010)
            for x in (-.03, .03):
                rivet(p + run * x + side * s * w * .42 + down * depth, down, .010)


def ceiling():
    for z in BEAMS:
        x1 = HULL if z < ALLEY else OUT
        deck_beam((IN + .036, CEIL, z), (x1 - .036, CEIL, z))
    # A short fore-and-aft member with riveted lugs, as at the top of the photograph.
    deck_beam((.72, CEIL, BEAMS[1] + .062), (.72, CEIL, BEAMS[2] - .062), .115, .10)
    for z, s in ((BEAMS[1], 1), (BEAMS[2], -1)):
        block(k, D_PAINT, Frame((.72, CEIL - .145, z + s * .010), (1, 0, 0), (0, 0, s)), (-.075, .075), (.02, .125), (0, .012), .003, .1)


# --- Fittings -------------------------------------------------------------------------

def hook(f, u, v):
    """Double brass coat hook on a shaped plate."""
    k.lathe(BRASS, f.at(u, v + .030, 0), [(.016, 0), (.016, .003), (.010, .006)], 14, f.n)
    k.lathe(BRASS, f.at(u, v - .030, 0), [(.016, 0), (.016, .003), (.010, .006)], 14, f.n)
    block(k, BRASS, f, (u - .010, u + .010), (v - .032, v + .032), (0, .006), .002, .1)
    for path in ([(.02, .004), (.015, .030), (.030, .052), (.058, .060)], [(-.012, .004), (-.034, .018), (-.040, .036), (-.022, .046)]):
        k.tube(BRASS, [f.at(u, v + a, b) for a, b in path], [.0055, .005, .0045, .004], 8)
        k.ball(BRASS, f.at(u, v + path[-1][0], path[-1][1]), .0085, 8)


def rod(a, b, hangers):
    """Curtain rod under the beams, with a hook to the ceiling at each point."""
    a, b = V(a), V(b)
    k.tube(BRASS, [a.lerp(b, i / 4) for i in range(5)], .010, 10)
    for p in (a, b):
        k.ball(BRASS, p, .017, 10)
    for t in hangers:
        p = a.lerp(b, t)
        k.tube(BRASS, [p, p + UP * .10, V(p.x, CEIL - .006, p.z)], .006, 8)
        k.ball(BRASS, p, .015, 8)
        k.lathe(BRASS, V(p.x, CEIL, p.z), [(.030, 0), (.028, .006), (.010, .012)], 14, -UP)


def drape(f, u0, u1, v0, d=0.0, folds=5, deep=.03):
    curtain(k, f, u0, u1, v0, ROD - .016, "Room_Floral", folds, d, deep, rod=None)
    for i in range(folds):
        u = u0 + (u1 - u0) * (i + .25) / folds
        k.tube(BRASS, [f.at(u, ROD - .004 + .017 * math.cos(a), d + .017 * math.sin(a)) for a in [q * math.tau / 12 for q in range(12)]], .0024, 5, True)


def smooth(pts, n=5):
    """Catmull-Rom curve through a few points."""
    pts = [pts[0], *pts, pts[-1]]
    out = []
    for a, b, c, d in zip(pts, pts[1:], pts[2:], pts[3:]):
        for i in range(n):
            t = i / n
            out.append(tuple(.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t * t + (3 * q - p - 3 * r + s) * t ** 3) for p, q, r, s in zip(a, b, c, d)))
    return out + [tuple(pts[-1])]


def leaf(e, low, curve, t=.012, m=6):
    """Upright board under a curve, with enough vertices inside to carry baked
    light. Its edges are all buried in rails, where vertices bake black."""
    lerp = lambda x: next(a[1] + (b[1] - a[1]) * (x - a[0]) / max(1e-6, b[0] - a[0]) for a, b in zip(curve, curve[1:]) if x <= b[0] + 1e-6)
    lo, hi = curve[0][0], curve[-1][0]
    xs = sorted({round(x, 5) for x, _ in curve if lo + .03 < x < hi - .03} | {lo, hi, round(lo + .028, 5), round(hi - .028, 5)})
    ts = [0, .10] + [.10 + .78 * i / (m - 3) for i in range(1, m - 2)] + [1]
    n = len(ts)
    pts = [(x, low + (lerp(x) - low) * v) for x in xs for v in ts]
    verts = [e.at(x, v, d) for d in (-t, t) for x, v in pts]
    at = lambda i, j, s: s * len(pts) + i * n + j
    faces = [q for i in range(len(xs) - 1) for j in range(n - 1)
             for q in ((at(i, j, 0), at(i, j + 1, 0), at(i + 1, j + 1, 0), at(i + 1, j, 0)), (at(i, j, 1), at(i + 1, j, 1), at(i + 1, j + 1, 1), at(i, j + 1, 1)))]
    faces += [q for i in range(len(xs) - 1) for q in ((at(i, 0, 0), at(i + 1, 0, 0), at(i + 1, 0, 1), at(i, 0, 1)), (at(i, n - 1, 0), at(i, n - 1, 1), at(i + 1, n - 1, 1), at(i + 1, n - 1, 0)))]
    faces += [q for j in range(n - 1) for q in ((at(0, j, 0), at(0, j, 1), at(0, j + 1, 1), at(0, j + 1, 0)), (at(len(xs) - 1, j, 0), at(len(xs) - 1, j + 1, 0), at(len(xs) - 1, j + 1, 1), at(len(xs) - 1, j, 1)))]
    # The grain runs across the berth.
    uv = [(x / 2.3 + low, v / 1.16) for x, v in pts] * 2
    k._solid(k.detail, D_WOOD, verts, faces, [[uv[i] for i in q] for q in faces])


def berth_end(k, e, w, h, mat):
    """End of the E89 berth: two ogee-topped boards between a wall post and a turned
    front post with a ball finial. e: u runs out from the wall, d away from the berth."""
    p = .034
    for low, high, dip in ((.17, .80, .60), (1.06, 1.60, 1.36)):
        x0, x1 = p, w - p
        ogee = smooth([(x0, high - .015), (x0 + (x1 - x0) * .22, high), (x0 + (x1 - x0) * .45, high - .035), (x0 + (x1 - x0) * .60, high - .13)], 6)
        ogee += smooth([(x0 + (x1 - x0) * .635, high - .145), (x0 + (x1 - x0) * .72, dip + .035), (x0 + (x1 - x0) * .86, dip + .002), (x1, dip)], 6)
        leaf(e, low, ogee)
        k.sweep(D_WOOD, [e.at(a, b) for a, b in ogee], [(-.010, -.019), (.004, -.022), (.013, -.014), (.016, 0), (.013, .014), (.004, .022), (-.010, .019)], e.n)
        # Beads across the boards on the outside.
        for v in (low + .035, low + (dip - low) * .55, dip - .055):
            block(k, D_WOOD, e, (x0 + .01, x1 - .01), (v - .008, v + .008), (.010, .020), .005, .2)
        block(k, D_WOOD, e, (x0, x1), (low - .02, low + .022), (-.018, .018), .005, .2)
    block(k, D_WOOD, e, (.002, .002 + 2 * p), (.002, 1.62), (-p, p), .006, .3)
    x = w - p
    for lo, hi in ((.20, .64), (1.04, 1.44)):
        block(k, D_WOOD, e, (x - p, x + p), (lo, hi), (-p, p), .007, .2)
    turn = lambda v, pts: k.lathe(D_WOOD, e.at(x, v, 0), pts, 20)
    turn(.001, [(.018, 0), (.027, .012), (.027, .040), (.017, .060), (.020, .095), (.030, .125), (.030, .145), (.020, .160), (.028, .185), (.028, .200)])
    turn(.64, [(.028, 0), (.020, .012), (.031, .030), (.031, .050), (.020, .068), (.027, .100), (.030, .150), (.026, .260), (.022, .330), (.031, .345), (.031, .365), (.020, .380), (.028, .400)])
    turn(1.44, [(.030, 0), (.021, .010), (.031, .026), (.028, .040), (.024, .080), (.019, .135), (.017, .165), (.026, .172), (.026, .180), (.014, .190),
                (.022, .200), (.031, .218), (.032, .236), (.026, .254), (.012, .264), (.001, .266)])


def berths():
    berth(k, BACK, -OUT + .01, 0, 1.90, .72, WOOD, berth_end, 1.70, (.34, 1.17), "Room_Counterpane", pillow_at=-1)
    # Drawn to the end by the washstand, and short enough to clear the lower bed.
    f = Frame((0, 0, .735), (1, 0, 0), (0, 0, -1))
    rod((-.60, ROD, .735), (OUT - .03, ROD, .735), (.12, .60, .97))
    drape(f, 1.03, 1.255, .52, folds=5)


def settee():
    """Built-in sofa along the inner wall, from the screen to the after wall."""
    a, b = -AFT + .004, -SCREEN - .022
    f, front = INNER, SETTEE_X - IN
    block(k, D_WOOD, f, (a, b), (.002, .285), (.02, front - .035), .008, .3)
    block(k, D_WOOD, f, (a, b), (.25, .315), (.02, front - .015), .010, .3)
    g = Frame(f.at(0, 0, front - .035), f.u, f.n)
    n = 4
    w = (b - a) / n
    for i in range(n):
        k.panel(g, a + w * i + .035, a + w * (i + 1) - .035, .05, .225, WOOD)
    block(k, "RoomV_CabinMahogany", f, (a, b), (.30, 1.225), (.004, .040), .004, .3)
    cushion(k, CLOTH, f, (a + .006, b - .006), (.300, .475), (.060, front + .006), .06, .004, 18)
    # The back leans slightly and has a separate roll along its top.
    lean = Frame(f.at(0, .445, .030), f.u, f.n + UP * .10, (UP - f.n * .10).normalized())
    cushion(k, CLOTH, lean, (a + .006, b - .006), (0, .57), (.010, .165), .05, .003, 18)
    cushion(k, CLOTH, f, (a + .006, b - .006), (.985, 1.225), (.030, .110), .05, .002, 18)
    k.run(D_WOOD, f, a, b, 1.215, [(0, 0), (0, .115), (.008, .128), (.022, .128), (.034, .112), (.040, .060), (.046, 0)])
    # Screen between the settee and the door.
    end = -SETTEE_X + .03
    toward = Frame((0, 0, SCREEN + .018), (1, 0, 0), (0, 0, 1))
    away = Frame((0, 0, SCREEN - .018), (-1, 0, 0), (0, 0, -1))
    edge = Frame((-end, 0, SCREEN), (0, 0, -1), (1, 0, 0))
    k.rect(PAINT, toward, IN, -end, 0, 1.44)
    k.rect(PAINT, away, end, -IN, 0, 1.44)
    block(k, D_PAINT, edge, (-.0185, .0185), (.002, 1.44), (-.010, .012), .006, .3)
    block(k, D_WOOD, edge, (-.030, .030), (1.438, 1.466), (-(-IN - end) + .002, .026), .008, .2)
    k.run(D_WOOD, away, end, -IN, .001, SKIRT)
    for q, u0, u1, lo in ((toward, IN + .02, -end - .02, .52), (away, end + .02, -IN - .02, .17)):
        m = (u0 + u1) / 2
        tall_panel(q, u0 + .02, m - .02, lo, 1.38)
        tall_panel(q, m + .02, u1 - .02, lo, 1.38)
    hook(toward, (IN - end) / 2, 1.05)
    hook(away, (end - IN) / 2, 1.20)
    for u in (-1.02, -.51, .0):
        hook(INNER, u, 1.70)
    # Its own curtain, drawn to the screen.
    f = Frame((SETTEE_X + .025, 0, 0), (0, 0, -1), (1, 0, 0))
    rod((f.o.x, ROD, SCREEN + .01), (f.o.x, ROD, AFT - .02), (.10, .55, .97))
    drape(f, .40, .10, .035, folds=5, deep=.034)


def gallery(f, u0, u1, v, d, h=.042, pitch=.026):
    """Small turned rail along the front of a rack."""
    k.tube(D_WOOD, [f.at(u0, v + h, d), f.at(u1, v + h, d)], .0045, 8)
    n = max(2, round((u1 - u0) / pitch))
    for i in range(n + 1):
        k.lathe(D_WOOD, f.at(u0 + (u1 - u0) * i / n, v, d), [(.0036, 0), (.0022, h * .2), (.0044, h * .5), (.0022, h * .8), (.0036, h)], 6)


def looking_glass(f, w, h):
    """Like interior_parts.mirror, with a duller silvering of the period."""
    k.sweep(D_WOOD, [f.at(a * w, b * h) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
            [(a * hand(f), b) for a, b in [(-.034, 0), (-.034, .010), (-.026, .016), (-.010, .024), (0, .016), (0, 0)]], f.n, True, .2)
    a, b, n = w - .0345, h - .0345, 6
    k._loft("RoomV_MirrorGlass", [[f.at(-a + 2 * a * i / n, -b + 2 * b * j / n, .007) for i in range(n + 1)] + [f.at(a, -b + 2 * b * j / n, .003), f.at(-a, -b + 2 * b * j / n, .003)]
                                  for j in range(n + 1)], True, False)


def washstand():
    """Mahogany washstand 1.0 m wide. The basin half is away from the berth."""
    f = Frame(OUTER.at(-.02, 0, .024), OUTER.u, OUTER.n)
    half, deep, back, low, shelf = .50, .40, .150, .655, .768
    hinge, top = .790, 1.150
    # Chest: carcass, one long drawer and two cupboard fronts.
    block(k, D_WOOD, f, (-half, half), (.06, low), (0, deep), .006, .25)
    block(k, D_WOOD, f, (-half - .012, half + .012), (.002, .075), (0, deep + .012), .008, .25)
    g = Frame(f.at(0, 0, deep), f.u, f.n)
    k.panel(g, -half + .03, half - .03, .095, .265, WOOD)
    for s in (-1, 1):
        a, b = sorted((s * .025, s * (half - .03)))
        k.panel(g, a, b, .305, low - .03, WOOD)
        k.lathe(BRASS, g.at(s * .25, .18, .015), [(.010, 0), (.007, .008), (.014, .018), (.013, .026), (.003, .030)], 14, g.n)
        k.lathe(BRASS, g.at(s * .055, .48, .015), [(.008, 0), (.006, .008), (.012, .016), (.011, .022), (.003, .026)], 14, g.n)
    # Shelf half, with a shallow drawer under it.
    block(k, D_WOOD, f, (.004, half), (low - .004, shelf - .018), (0, deep), .005, .25)
    block(k, D_WOOD, f, (-.004, half + .012), (shelf - .018, shelf), (0, deep + .014), .006, .2)
    block(k, D_WOOD, g, (.03, half - .025), (low + .012, shelf - .030), (0, .009), .004, .2)
    k.ball(BRASS, g.at(.255, .705, .016), .010, 10)
    # Upper part: cheeks, backs and top. The basin's recess is white inside.
    uc, a = -.247, .222
    for u in (-half, -.018, half - .018):
        block(k, D_WOOD, f, (u, u + .018), (low if u < .1 else shelf - .002, top), (0, back), .004, .2)
    block(k, D_PAINT, f, (-half + .016, -.016), (low, top - .002), (.004, .020), .002, .15)
    block(k, D_WOOD, f, (-.002, half - .016), (shelf - .002, top - .002), (.004, .024), .002, .2)
    k.panel(Frame(f.at(0, 0, .024), f.u, f.n), .03, half - .045, shelf + .03, top - .075, WOOD)
    block(k, D_WOOD, f, (-half - .010, half + .010), (top - .002, top + .016), (0, back + .016), .006, .2)
    block(k, D_WOOD, f, (0, half - .016), (top - .060, top - .046), (.020, back - .006), .003, .2)
    gallery(f, .012, half - .024, top - .046, back - .014, .044)
    # Tap over the open basin.
    k.lathe(BRASS, f.at(uc, hinge + .235, .020), [(.024, 0), (.024, .005), (.012, .010), (.012, .040)], 16, f.n)
    k.tube(BRASS, [f.at(uc, hinge + .235, .050), f.at(uc, hinge + .240, .105), f.at(uc, hinge + .220, .130), f.at(uc, hinge + .195, .134)], .008, 10)
    k.tube(BRASS, [f.at(uc - .026, hinge + .264, .042), f.at(uc + .026, hinge + .264, .042)], .005, 6)
    k.lathe(BRASS, f.at(uc, hinge + .238, .042), [(.006, 0), (.006, .024)], 8)
    with k.moving("WashbasinFold", f.at(uc, hinge, back)):
        # Hinged along the back edge. Turned up 90 degrees, its case closes the recess.
        reach, under = .350, hinge - .118
        for s in (-1, 1):
            block(k, D_PAINT, f, tuple(sorted((uc + s * a, uc + s * (a - .034)))), (hinge - .010, hinge), (back + .003, back + reach), .003, .15)
            block(k, D_WOOD, f, tuple(sorted((uc + s * a, uc + s * (a - .013)))), (under, hinge - .008), (back + .003, back + reach), .003, .15)
        for lo, hi in ((.003, .024), (reach - .026, reach)):
            block(k, D_PAINT, f, (uc - a + .030, uc + a - .030), (hinge - .010, hinge), (back + lo, back + hi), .003, .15)
        block(k, D_WOOD, f, (uc - a + .010, uc + a - .010), (under, hinge - .008), (back + reach - .014, back + reach + .001), .003, .15)
        block(k, D_WOOD, f, (uc - a + .010, uc + a - .010), (under + .001, under + .011), (back + .004, back + reach - .012), .002, .15)
        # Slab between the square case and the oval bowl.
        rim = []
        for i in range(40):
            c, q = math.cos(i * math.tau / 40), math.sin(i * math.tau / 40)
            m = max(abs(c), abs(q))
            oval = [math.copysign(abs(x) ** .72, x) * .90 for x in (c, q)]
            rim.append([f.at(uc + x * z, hinge + y, back + reach / 2 + w * v) for x, w, z, v, y in
                        ((c / m, q / m, a - .020, reach / 2 - .012, .0015), (*oval, a - .025, (reach - .034) / 2, .0015),
                         (*oval, a - .025, (reach - .034) / 2, -.006), (c / m, q / m, a - .020, reach / 2 - .012, -.006))])
        k._loft(PORCELAIN, rim, True, True)
        _basin(k, f, uc, hinge + .008, back + reach / 2, 2 * a - .050, reach - .034, .096)
        k.tube(BRASS, [f.at(uc - a, hinge, back), f.at(uc + a, hinge, back)], .005, 8)
        for s in (-1, 1):
            k.ball(BRASS, f.at(uc + s * (a - .008), hinge + .008, back + .215), .008, 8)
    # Stays. They belong to the cabinet, so Milestone 3 can hide them when it shuts.
    for s in (-1, 1):
        x = uc + s * (a - .008)
        k.tube(BRASS, [f.at(x, hinge + .20, back - .015), f.at(x, hinge + .010, back + .213)], .0032, 6)
    # Racks beside the mirror, each over a small drawer.
    base = top + .016
    for s in (-1, 1):
        a0, a1 = sorted((s * .235, s * .490))
        block(k, D_WOOD, f, (a0, a1), (base, base + .072), (.006, .130), .004, .15)
        block(k, D_WOOD, f, (a0 + .014, a1 - .014), (base + .012, base + .060), (.128, .137), .003, .15)
        k.ball(BRASS, f.at((a0 + a1) / 2, base + .036, .142), .007, 8)
        for v in (base + .072, base + .238):
            block(k, D_WOOD, f, (a0, a1), (v, v + .011), (.004, .138), .003, .15)
            gallery(f, a0 + .006, a1 - .006, v + .011, .131)
        for u in (a0 + .007, a1 - .007):
            block(k, D_WOOD, f, (u - .007, u + .007), (base + .070, base + .330), (.004, .020), .003, .15)
        for i, u in enumerate((a0 + .055, (a0 + a1) / 2, a1 - .055)):
            if (i, s) != (1, -1):
                k.lathe("RoomV_Tumbler", f.at(u, base + .083, .078), [(.024, 0), (.027, .004), (.030, .088), (.0275, .088), (.0245, .010), (.002, .008)], 18)
        k.lathe("RoomV_Tumbler", f.at((a0 + a1) / 2, base + .249, .074),
                [(.040, 0), (.047, .008), (.049, .050), (.042, .085), (.020, .115), (.016, .150), (.022, .168), (.018, .170), (.012, .150), (.002, .140)], 22)
    # Tilting mirror between two short posts.
    tilt = Frame(f.at(0, base + .310, .105), f.u, f.n - UP * .055, (UP + f.n * .055).normalized())
    looking_glass(tilt, .20, .265)
    block(k, D_WOOD, tilt, (-.225, .225), (-.290, .290), (-.016, .002), .004, .2)
    for s in (-1, 1):
        block(k, D_WOOD, f, (s * .222 - .008, s * .222 + .008), (base, base + .330), (.060, .092), .004, .15)
        k.ball(BRASS, f.at(s * .222, base + .312, .098), .012, 10)
    # Cup and saucer, and soap on the basin's edge of the shelf.
    c = f.at(.27, shelf + .001, .270)
    k.lathe(PORCELAIN, c, [(.030, 0), (.034, .003), (.066, .012), (.068, .014), (.034, .007), (.002, .005)], 28)
    k.lathe(PORCELAIN, c + UP * .007, [(.020, 0), (.024, .004), (.036, .026), (.041, .052), (.039, .052), (.033, .026), (.018, .008), (.001, .007)], 28)
    k.tube(PORCELAIN, [c + UP * h + f.u * r for r, h in ((.038, .048), (.058, .050), (.060, .034), (.036, .022))], .0035, 8)
    k.lathe(PORCELAIN, f.at(.085, shelf + .001, .300), [(.026, 0), (.036, .010), (.037, .014), (.026, .006), (.001, .005)], 24)
    cushion(k, LINEN, f, (.062, .108), (shelf + .008, shelf + .028), (.285, .315), .3, n=6)
    # Towel on a brass rail at the open end.
    e = Frame(f.at(-half, 0, 0), f.n, -f.u)
    k.tube(BRASS, [e.at(.055, .590, .004), e.at(.055, .590, .045), e.at(.200, .590, .050), e.at(.345, .590, .045), e.at(.345, .590, .004)], .006, 8)
    rows = []
    for u in [.085 + .23 * i / 10 for i in range(11)]:
        bend = .003 * math.sin(u * 60)
        line = [(.24, .040 + bend), (.40, .040 + bend), (.585, .041), (.598, .050), (.585, .059), (.40, .061 + bend), (.18, .062 + bend * 1.5)]
        rows.append([e.at(u, v, d) for v, d in line] + [e.at(u, v, d - s) for (v, d), s in zip(line[::-1], (.004, .004, .004, 0, -.004, -.004, -.004))])
    k._loft(LINEN, rows, True, False, soft=True)


def blockers():
    """Keep live sunlight to the porthole. port_blocker covers the ship's side."""
    m = "Blocker"
    k.box(m, (1.2, CEIL + .12, 0), (5.6, .08, 3.5), 0, layer=k.plain)
    k.box(m, (1.2, 1.2, FWD - .12), (5.4, 2.8, .08), 0, layer=k.plain)
    k.box(m, (0, 1.2, AFT + .12), (2.9, 2.8, .08), 0, layer=k.plain)
    k.box(m, (IN - .12, 1.2, 0), (.08, 2.8, 3.3), 0, layer=k.plain)
    k.box(m, (OUT + .12, 1.2, (ALLEY + AFT) / 2 + .10), (.08, 2.8, AFT - ALLEY), 0, layer=k.plain)
    k.box(m, ((OUT + HULL) / 2 + .1, 1.2, ALLEY + .12), (HULL - OUT, 2.8, .08), 0, layer=k.plain)
    port_blocker(k, SIDE, FWD - .15, ALLEY + .15, -.2, CEIL + .15, [PORT], PORT_R + .015)


def despeckle():
    """Take out single bright texels and vertices left by path noise (from F05). Runs
    before split_moving exports again."""
    path = os.path.join(ROOT, "textures", NAME + "_light.png")
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    w, h = image.size
    px = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    changed = 0
    for _ in range(2):
        near = np.stack([np.roll(px[..., :3], (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1) if i or j])
        limit = np.sort(near, 0)[-3] * 1.04 + .004
        changed += int((px[..., :3] > limit).any(2).sum())
        px[..., :3] = np.minimum(px[..., :3], limit)
    image.pixels.foreach_set(px.ravel())
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()

    mesh = bpy.data.objects["Detail"].data
    colour = mesh.color_attributes["Col"].data
    values, ends = np.empty(len(mesh.vertices) * 4, np.float32), np.empty(len(mesh.edges) * 2, np.int64)
    colour.foreach_get("color", values)
    mesh.edges.foreach_get("vertices", ends)
    values, (a, b) = values.reshape(-1, 4), ends.reshape(-1, 2).T
    for _ in range(2):
        top = np.zeros_like(values)
        np.maximum.at(top, a, values[b])
        np.maximum.at(top, b, values[a])
        limit = top * 1.12 + .02
        changed += int((values > limit)[:, :3].any(1).sum())
        values[:, :3] = np.minimum(values, limit)[:, :3]
    colour.foreach_set("color", values.ravel())
    print(f"[stateroom] despeckled {changed} texels and vertices")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    shell()
    ceiling()
    berths()
    settee()
    washstand()
    lamp = globe_lamp(k, (0, CEIL - .001, -.12), .075, .02)
    blockers()
    for group in (k.shell, k.detail, k.plain):
        print("[triangles]", {m: sum(len(f) - 2 for f in part[1]) for m, part in sorted(group.items())})
    print("[lamp]", tuple(round(c, 3) for c in lamp))
    cycles = bpy.context.scene.cycles
    cycles.sample_clamp_indirect = 1.0      # stops specks on dark wood (found in F07)
    cycles.caustics_reflective = cycles.caustics_refractive = False
    reflect = {**REFLECT, "Room_CabinMahogany": .06, "Room_SetteeCloth": .10, "Room_Counterpane": .62, "Room_CabinCarpet": .10, "Room_MirrorGlass": .45, "Room_Tumbler": .40}
    finish(k, NAME, {PANE: 90}, ([(lamp, 42, .03)], {GLOBE: 0}), reflect, size=1024, samples=768, detail_samples=384)
    despeckle()
    split_moving(k, NAME)


main()
