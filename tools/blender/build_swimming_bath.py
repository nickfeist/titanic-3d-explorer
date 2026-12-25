"""Build and light the first-class swimming bath, F-Deck, starboard side.

Local origin: ship (9.8, 1.2, -46.75), on the floor of the walk round the bath. -Z is
the bow and +X the ship's side. The door is in the after wall, the dressing boxes stand
along the inner side and the sidelights are in the hull.

docs/SWIMMING_BATH.md gives the source of each part, and what is an estimate. In short:
Documented: 30 x 14 ft (The Shipbuilder, 1911). Photograph of the Titanic's bath by
  Francis Browne, looking forward, drained: dressing boxes with dark doors in white
  frames, white columns with black feet carrying a riveted girder, handrail with a teak
  top and two white rails, dark coping, painted wall over a ledge and white tiles, four
  dark lines along the bottom, depth gauge, sprinkler pipe, stair in the forward
  starboard corner, stiffened bulkhead, deep frames with curved knees, bare lamps.
Documented on the Olympic: the clock, the sign of the depth, lamp holders, plan of the
  boxes, showers and ash-ejector trunk.
Estimate: every size but the bath's, the heights, the number of sidelights, the colours.

  blender --background --factory-startup --python-exit-code 1 \\
      --python tools/blender/build_swimming_bath.py [-- --quick]
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish
from interior_parts import (BRASS, GLOBE, IRON, LINEN, PANE, PORCELAIN, REFLECT, beam, block, board, column, cushion, door,
                            floor, hand, pipe_run, port_blocker, port_hole, porthole, rivet, sheet, split_moving, valve)

NAME = "swimming_bath"
IN, HULL, FWD, AFT, CEIL = -4.04, 4.04, -7.25, 7.25, 2.55
BEAM = .22
BOX = -2.61                                     # fronts of the dressing boxes
# The bath: 14 x 30 ft inside its walls.
PX0, PX1, PZ0, PZ1 = -1.29, 2.98, -5.53, 3.614
KERB, KERB_H, WATER = .17, .11, -.69
DEEP_FWD, DEEP_AFT = -2.05, -2.32               # the bottom slopes down aft
LEDGE = -.60
STAIR_X, RISES, GOING = 2.18, 9, .25
RAIL_X0, RAIL_X1, RAIL_Z0, RAIL_Z1 = PX0 - .09, PX1 + .09, PZ0 - .09, PZ1 + .09
FRAMES = [FWD + .46 + .914 * i for i in range(16)]
PORTS = [(FWD + .917 + 1.828 * j, 1.60) for j in range(6)]
PORT_R = .15
BOX_Z1, BOXES, PITCH = 4.42, 13, .893
TRUNK_X, TRUNK_Z = 3.04, 4.62
COLUMNS = [-5.4, -2.7, 0.0, 2.7, 5.5]
LAMPS = [(x, FRAMES[i]) for i in (1, 4, 7, 10, 13) for x in (-1.98, .85)]

PAINT, D_PAINT = "Room_Enamel", "RoomV_Enamel"
TILE, BLUE = "Room_PoolTile", "Room_PoolBlue"
WOOD, MARBLE, INK = "RoomV_BathTeak", "RoomV_Marble", "RoomV_Ink"
COSTUME = "RoomV_CostumeBlue"

k = Kit(1912)

SIDE = Frame((HULL, 0, 0), (0, 0, 1), (-1, 0, 0))       # u is Z
FORE = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))         # u is X
BACK = Frame((0, 0, AFT), (-1, 0, 0), (0, 0, -1))       # u is -X
INNER = Frame((IN, 0, 0), (0, 0, -1), (1, 0, 0))        # u is -Z
FRONT = Frame((BOX, 0, 0), (0, 0, -1), (1, 0, 0))       # u is -Z
# Walls of the bath itself.
POOL_PORT = Frame((PX0, 0, 0), (0, 0, -1), (1, 0, 0))   # u is -Z
POOL_STBD = Frame((PX1, 0, 0), (0, 0, 1), (-1, 0, 0))   # u is Z
POOL_FWD = Frame((0, 0, PZ0), (1, 0, 0), (0, 0, 1))     # u is X
POOL_AFT = Frame((0, 0, PZ1), (-1, 0, 0), (0, 0, -1))   # u is -X


def bottom(z):
    return DEEP_FWD + (DEEP_AFT - DEEP_FWD) * (z - PZ0) / (PZ1 - PZ0)


# --- Shell ----------------------------------------------------------------------------

def shell():
    a, b, c, d = PX0 - KERB, PX1 + KERB, PZ0 - KERB, PZ1 + KERB
    for x0, x1, z0, z1 in ((IN, a, FWD, AFT), (a, b, FWD, c), (a, b, d, AFT), (b, HULL, FWD, AFT)):
        floor(k, "Room_BathFloor", [(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
    k.poly(PAINT, [V(x, CEIL, z) for x, z in ((IN, FWD), (HULL, FWD), (HULL, AFT), (IN, AFT))], -UP)
    k.rect(PAINT, INNER, -AFT, -FWD, 0, CEIL)
    k.rect(PAINT, FORE, IN, HULL, 0, CEIL)
    k.rect(PAINT, BACK, -TRUNK_X, -IN, 0, CEIL)
    sheet(k, PAINT, SIDE, FWD, TRUNK_Z, 0, CEIL, [port_hole(*p) for p in PORTS])
    for p in PORTS:
        porthole(k, SIDE, *p, PORT_R, .22, PAINT, PAINT, BRASS)
    # Casing of the ash-ejector trunk in the after starboard corner.
    k.rect(PAINT, Frame((TRUNK_X, 0, 0), (0, 0, 1), (-1, 0, 0)), TRUNK_Z, AFT, 0, CEIL)
    k.rect(PAINT, Frame((0, 0, TRUNK_Z), (-1, 0, 0), (0, 0, -1)), -HULL, -TRUNK_X, 0, CEIL)
    k.box(D_PAINT, (TRUNK_X + .012, CEIL / 2, TRUNK_Z + .012), (.05, CEIL - .01, .05), .012, step=.3)
    # Dark margin at the foot of the walls.
    for f, u0, u1 in ((FORE, IN, HULL), (BACK, -TRUNK_X, -1.0 + .48), (BACK, .42, -IN), (SIDE, FWD, TRUNK_Z)):
        k.run("RoomV_PoolBlue", f, u0, u1, .001, [(0, .0005), (0, .012), (.105, .012), (.115, .006), (.118, .0005)])


# --- The bath -------------------------------------------------------------------------

def bath():
    # Tiled below the ledge, painted steel above it.
    for f, u0, u1, z_at in ((POOL_PORT, -PZ1, -PZ0, lambda u: -u), (POOL_STBD, PZ0, PZ1, lambda u: u),
                            (POOL_FWD, PX0, PX1, lambda u: PZ0), (POOL_AFT, -PX1, -PX0, lambda u: PZ1)):
        k.rect(PAINT, f, u0, u1, LEDGE, KERB_H - .01)
        k.poly(TILE, [f.at(u0, bottom(z_at(u0))), f.at(u1, bottom(z_at(u1))), f.at(u1, LEDGE - .076), f.at(u0, LEDGE - .076)], f.n)
        k.rect(BLUE, f, u0, u1, LEDGE - .076, LEDGE)
        # Ledge: a dark-edged bar on which swimmers could stand or hold.
        k.sweep("RoomV_BathTeak", [f.at(u0, LEDGE, 0), f.at(u1, LEDGE, 0)], [(s * hand(f), q) for s, q in ((-.018, 0), (-.018, .042), (-.012, .050), (.012, .050), (.018, .042), (.018, 0))], f.n, step=.4)
    down = V(0, bottom(PZ1) - bottom(PZ0), PZ1 - PZ0).normalized()
    normal = down.cross(V(1, 0, 0)).normalized()
    slab = lambda mat, x0, x1, z0, z1, lift: k.poly(mat, [V(x, bottom(z) + lift, z) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))], normal, grain=(1, 0, 0))
    slab(TILE, PX0, PX1, PZ0, PZ1, 0)
    # Four dark lines along the bottom, clear of the stair.
    for i in range(4):
        x = PX0 + (PX1 - PX0) * (i + .5) / 4
        slab(BLUE, x - .076, x + .076, PZ0 + (2.30 if x > STAIR_X - .1 else .30), PZ1 - .30, .003)
    # Waste grating at the deep end.
    y, z = bottom(3.2), 3.2
    k.box(BRASS, (.0, y + .006, z), (.42, .012, .30), .003)
    for i in range(9):
        k.box(INK, (-.16 + .04 * i, y + .0125, z), (.016, .002, .24), .0005)
    # Kerb with a dark teak coping.
    a, b, c, d = PX0 - KERB, PX1 + KERB, PZ0 - KERB, PZ1 + KERB
    ring = [V(a, 0, c), V(b, 0, c), V(b, 0, d), V(a, 0, d)]
    k.sweep(D_PAINT, ring, [(s, q) for s, q in ((-.004, .0005), (-.004, KERB_H - .03), (.03, KERB_H - .03), (.03, .0005))], UP, True, .4)
    mid = [V(p.x + KERB / 2 * sx, 0, p.z + KERB / 2 * sz) for p, (sx, sz) in zip(ring, ((1, 1), (-1, 1), (-1, -1), (1, -1)))]
    w = KERB / 2 + .012
    k.sweep(WOOD, mid, [(-w, KERB_H - .034), (-w, KERB_H - .010), (-w + .010, KERB_H), (w - .010, KERB_H), (w, KERB_H - .010), (w, KERB_H - .034)], UP, True, .4)


def stair():
    """Marble steps down the forward starboard corner. The noses project at the open side."""
    rise = (KERB_H - bottom(PZ0 + GOING * (RISES - 1))) / RISES
    x0, x1 = STAIR_X, PX1
    side = Frame((x0, 0, 0), (0, 0, 1), (-1, 0, 0))
    for i in range(1, RISES):
        y, z0, z1 = KERB_H - rise * i, PZ0 + GOING * (i - 1), PZ0 + GOING * i
        k.poly(TILE, [side.at(z0, bottom(z0)), side.at(z1, bottom(z1)), side.at(z1, y - .035), side.at(z0, y - .035)], side.n, jitter=False)
        k.box(MARBLE, ((x0 + x1) / 2 - .02, y - .018, (z0 + z1) / 2 + .012), (x1 - x0 + .04, .036, GOING + .026), .008, step=.16)
        # Teak foothold let into the marble.
        k.box(WOOD, ((x0 + x1) / 2, y + .0015, z1 - .055), (x1 - x0 - .12, .005, .062), .002, step=.16)
        k.box(WOOD, ((x0 + x1) / 2, (y - .036 + max(y - rise, bottom(z1))) / 2, z1 - .008), (x1 - x0 - .004, y - .036 - max(y - rise, bottom(z1)), .016), .002, step=.16)
    # Handrail: a post on the first step, then brackets on the wall. No point of the rail lies
    # inside a knob, where it would bake black.
    def at(i):
        return V(x1 - .065, KERB_H + .76 - rise * i, PZ0 + GOING * i)
    k.tube(BRASS, [at(.5 + .355 * j) for j in range(21)], .017, 12)
    foot = KERB_H - rise
    k.tube(BRASS, [V(at(.5).x, foot + .004 + (at(.5).y - .022 - foot) * j / 5, at(.5).z) for j in range(6)], .014, 12)
    k.lathe(BRASS, V(at(.5).x, foot + .001, at(.5).z), [(.034, 0), (.034, .006), (.018, .012), (.0145, .030)], 16, UP)
    for i in (.5, 7.6):
        k.ball(BRASS, at(i), .025, 12)
    for i in (4.2, 5.9, 7.35):
        p = at(i)
        k.tube(BRASS, [p - V(0, .016, 0), V(p.x, p.y - .045, p.z), V(p.x + .02, p.y - .06, p.z), V(x1 - .004, p.y - .06, p.z)], .008, 8)


def gauge():
    """Upright scale in feet on the forward wall, as in the photograph."""
    x, low, high = .35, bottom(PZ0), LEDGE + .52
    block(k, "RoomV_Porcelain", POOL_FWD, (x - .085, x + .085), (low + .02, high), (.0005, .060), .004, .2)
    face = Frame(POOL_FWD.at(0, 0, .060), POOL_FWD.u, POOL_FWD.n)
    for q in range(1, 13):
        v = low + .1524 * q
        long = q % 2 == 0
        block(k, INK, face, (x - .080, x - (.020 if long else .050)), (v - .004, v + .004), (0, .0012), .0004)
        if long:
            k.letters(INK, str(q // 2), face.at(x + .025, v, .001), face.u, UP, .105, .0006)
    k.letters(INK, "Ft", face.at(x + .064, low + .3048 * 6 - .028, .001), face.u, UP, .045, .0006)


def sprinkler():
    """Perforated pipe under the forward coping, fed from valves in the port corner."""
    z, y = PZ0 + .055, .025
    k.tube(BRASS, [V(PX0 + .10, y, z), V(.6, y, z), V(STAIR_X - .10, y, z)], .021, 14)
    n = 40
    for i in range(n):
        x = PX0 + .18 + (STAIR_X - PX0 - .36) * i / (n - 1)
        k.ball(INK, V(x, y - .012, z + .0165), .0036, 6)
    for x in (PX0 + .35, .55, STAIR_X - .35):
        k.lathe(BRASS, (x, y, PZ0 + .002), [(.030, 0), (.030, .006), (.012, .010), (.012, .050)], 14, (0, 0, 1))
    # Salt water and fresh, down the bulkhead and under the walk.
    for i, x in enumerate((-1.95, -1.72)):
        z0 = FWD + .150
        pipe_run(k, [(x, CEIL - .002, z0), (x, .002, z0)], .030, PAINT, D_PAINT, flanges=(.62, 1.95), brackets=(.30, 1.75), hang=(0, 0, -.145), valves=((1.35, V(0, 0, 1)),))
        k.lathe(D_PAINT, (x, .001, z0), [(.062, 0), (.062, .008), (.036, .014)], 18)


def railing():
    """Teak handrail on white stanchions, with two rails below it."""
    y = KERB_H
    runs = [[(STAIR_X - .06, RAIL_Z0), (RAIL_X0, RAIL_Z0), (RAIL_X0, RAIL_Z1), (RAIL_X1, RAIL_Z1), (RAIL_X1, RAIL_Z0)]]
    for run in runs:
        pts = [V(x, 0, z) for x, z in run]
        k.sweep(WOOD, [p + UP * (y + .93) for p in pts], [(-.032, 0), (-.037, .010), (-.034, .026), (-.020, .036), (.020, .036), (.034, .026), (.037, .010), (.032, 0)], UP, step=.35)
        for h in (.33, .63):
            k.tube(D_PAINT, [q for a, b in zip(pts, pts[1:]) for q in [a.lerp(b, i / 12) + UP * (y + h) for i in range(12)]] + [pts[-1] + UP * (y + h)], .0135, 10)
        for a, b in zip(pts, pts[1:]):
            n = max(1, round((b - a).length / 1.30))
            for i in range(n + 1):
                p = a.lerp(b, i / n)
                if i == 0 and a is not pts[0]:
                    continue
                if abs(p.x - RAIL_X0) < .01 and any(abs(p.z - c) < .28 for c in COLUMNS):
                    continue
                k.lathe(D_PAINT, p + UP * y, [(.045, 0), (.045, .010), (.022, .018), (.0165, .05), (.0165, .31), (.026, .315), (.028, .33), (.026, .345), (.0165, .35), (.0165, .61), (.026, .615), (.028, .63), (.026, .645), (.0165, .65), (.0165, .90), (.026, .915), (.026, .932)], 14)
    # Chain across the head of the stair.
    a, b = V(STAIR_X - .06, y + .80, RAIL_Z0), V(RAIL_X1, y + .80, RAIL_Z0)
    n = 34
    at = lambda t: a.lerp(b, t) - UP * .13 * (1 - (2 * t - 1) ** 2)
    for i in range(n):
        p, q = at((i + .02) / n), at((i + .98) / n)
        t = (q - p).normalized()
        s = V(0, 0, 1) if i % 2 else UP
        s = (s - t * s.dot(t)).normalized()
        c, half = (p + q) / 2, (q - p).length / 2 + .003
        k.tube(BRASS, [c + t * half * math.cos(g) + s * .0085 * math.sin(g) for g in [j * math.tau / 10 for j in range(10)]], .0024, 5, True)


# --- Steelwork ------------------------------------------------------------------------

def steelwork():
    for z in FRAMES:
        beam(k, (IN + .002, CEIL, z), (HULL - .002, CEIL, z), BEAM, .13, PAINT, pitch=.42)
    # Girder along the columns.
    x, low = RAIL_X0, 2.14
    k.box(D_PAINT, (x, (CEIL + low) / 2, 0), (.014, CEIL - low - .004, AFT - FWD - .01), .002, step=.457)
    k.box(D_PAINT, (x, low + .008, 0), (.19, .016, AFT - FWD - .01), .004, step=.30)
    for s in (-1, 1):
        k.box(D_PAINT, (x + s * .035, low + .048, 0), (.058, .012, AFT - FWD - .02), .002, step=.457)
        n = 96
        for i in range(n):
            z = FWD + .08 + (AFT - FWD - .16) * i / (n - 1)
            rivet(k, D_PAINT, V(x + s * .066, low - .0005, z), -UP, .012)
            if i % 2 == 0:
                rivet(k, D_PAINT, V(x + s * .0075, low + .10, z), (s, 0, 0), .012)
    for z in COLUMNS:
        foot = KERB_H if PZ0 - KERB < z < PZ1 + KERB else 0
        h = low - foot
        k.lathe("RoomV_Iron", (x, foot + .001, z), [(.118, 0), (.118, .016), (.098, .026), (.092, .10), (.086, .115), (.080, .118)], 28)
        k.lathe(D_PAINT, (x, foot, z), [(.079, .115)] + [(.076, .12 + (h - .22) * i / 7) for i in range(8)] + [(.088, h - .085), (.090, h - .06), (.078, h - .05), (.110, h - .022), (.125, h - .016), (.125, h - .001)], 28)
    # Upright bars that stiffen the forward bulkhead.
    n = 10
    for i in range(n):
        x = IN + .38 + (HULL - IN - .76) * i / (n - 1)
        if x < BOX:
            continue
        k.sweep(D_PAINT, [FORE.at(x, .004), FORE.at(x, CEIL - .003)], [(-.006, .0005), (-.006, .092), (-.030, .098), (-.030, .108), (.006, .108), (.006, .012), (.068, .010), (.068, .0005)], FORE.n, step=.3)
        for j in range(19):
            for s in (-1, 1):
                u = x + s * .037 if s * hand(FORE) < 0 else x - .037
            rivet(k, D_PAINT, FORE.at(x - .037, .10 + 2.34 * j / 18, .009), FORE.n, .012)
            rivet(k, D_PAINT, FORE.at(x + .040, .10 + 2.34 * j / 18, .009), FORE.n, .012)
    # Hull frames with curved knees up to the beams.
    for z in FRAMES:
        if z > TRUNK_Z - .05:
            continue
        s = 1 if z < 0 else -1
        k.sweep(D_PAINT, [SIDE.at(z, .004), SIDE.at(z, 1.62)], [(-.006, .0005), (-.006, .140), (-.034, .146), (-.034, .158), (.006, .158), (.006, .013), (.074, .011), (.074, .0005)], SIDE.n, step=.27)
        g = Frame((HULL, 0, z), (-1, 0, 0), (0, 0, s))
        top, foot, reach = CEIL - BEAM + .004, 1.60, .80
        curve = [(.158 + (reach - .158) * (1 - math.cos(a)), foot + (top - foot) * math.sin(a)) for a in [i * math.pi / 2 / 12 for i in range(13)]]
        # Web of the knee, in strips from the curve to the corner, so that it carries light.
        corner, rings = (.016, top - .012), []
        for u, v in curve:
            line = [g.at(u + (corner[0] - u) * t, v + (corner[1] - v) * t, .006) for t in (0, .22, .45, .68, .90)]
            rings.append(line + [p - g.n * .012 for p in reversed(line)])
        k._loft(D_PAINT, rings, True, False)
        k.sweep(D_PAINT, [g.at(u, v) for u, v in curve], [(-.004, -.040), (.008, -.040), (.008, .040), (-.004, .040)], g.n)
        for j in range(12):
            rivet(k, D_PAINT, SIDE.at(z + .048, .09 + 2.38 * j / 11, .011), SIDE.n, .012)
        for j in range(6):
            a = (j + .7) * math.pi / 2 / 7
            u, v = .158 + (reach - .158) * (1 - math.cos(a)), foot + (top - foot) * math.sin(a)
            rivet(k, D_PAINT, g.at(u - .045, v + .055, .006), g.n, .0115)
    # Lapped strakes of plating.
    edges = [FWD + .02] + [z for z in FRAMES if z < TRUNK_Z - .05] + [TRUNK_Z - .02]
    for a, b in zip(edges, edges[1:]):
        block(k, D_PAINT, SIDE, (a + .080, b - .010), (.80, .89), (.0005, .009), .003, .3)
        for i in range(9):
            rivet(k, D_PAINT, SIDE.at(a + .10 + (b - a - .13) * i / 8, .845, .009), SIDE.n, .0105)


# --- Dressing boxes and showers -------------------------------------------------------

BOX_H = 2.08


def box_door(z, turn):
    """Panelled teak door hung on its forward post. turn: degrees that it stands open, inward."""
    w, h, y0 = PITCH - .115, 1.80, .145
    a = -math.radians(turn)
    n = V(math.cos(a), 0, -math.sin(a))
    u = UP.cross(n)
    f = Frame(V(BOX - .022, 0, z - w / 2) , -u, n)
    t = .036
    stile, rail = .085, .095
    for lo, hi in ((0, stile), (w - stile, w)):
        block(k, WOOD, f, (lo, hi), (y0, y0 + h), (-t, 0), .004, .4)
    bars = (0, .80, h - rail)
    for v in bars:
        block(k, WOOD, f, (stile - .001, w - stile + .001), (y0 + v, y0 + v + rail), (-t, 0), .004, .3)
    for lo, hi in ((bars[0] + rail, bars[1]), (bars[1] + rail, bars[2])):
        # The raised field nearly fills the opening: buried corners would bake black.
        block(k, WOOD, f, (stile - .004, w - stile + .004), (y0 + lo - .004, y0 + hi + .004), (-t + .014, -.014), .001, .3)
        block(k, WOOD, f, (stile + .009, w - stile - .009), (y0 + lo + .009, y0 + hi - .009), (-t + .004, -.004), .009, .15)
    x = w - .045
    block(k, BRASS, f, (x - .018, x + .018), (y0 + .80, y0 + .93), (0, .004), .001)
    k.lathe(BRASS, f.at(x, y0 + .885, .003), [(.012, 0), (.009, .008), (.009, .022), (.021, .032), (.022, .042), (.004, .050)], 16, n)
    k.lathe(BRASS, f.at(x, y0 + .885, -t), [(.012, 0), (.009, .008), (.009, .022), (.021, .032), (.022, .042), (.004, .050)], 16, -n)
    for v in (.16, h - .16):
        k.lathe(BRASS, f.at(-.004, y0 + v - .04, -.004), [(.008, 0), (.008, .08)], 10)


def hook(f, u, v):
    block(k, BRASS, f, (u - .010, u + .010), (v - .030, v + .030), (0, .005), .002, .1)
    k.tube(BRASS, [f.at(u, v + a, b) for a, b in ((.014, .004), (.008, .030), (.020, .052), (.046, .060))], .0048, 8)
    k.ball(BRASS, f.at(u, v + .048, .060), .0085, 8)


def costume(f, u, v):
    """Dark blue bathing costume hung by its shoulder."""
    rows = []
    for i, (drop, half, thick) in enumerate(((0, .030, .012), (.05, .085, .018), (.14, .125, .024), (.30, .118, .028), (.48, .135, .030), (.62, .145, .030), (.74, .148, .026))):
        wave = [.007 * math.sin(j * 1.7 + i * .5) for j in range(9)]
        front = [f.at(u - half + 2 * half * j / 8, v - drop, .036 + thick + wave[j]) for j in range(9)]
        rows.append(front + [p - f.n * thick for p in reversed(front)])
    k._loft(COSTUME, rows, True, False, soft=True)


def towel(f, u, v, long=.62, wide=.15):
    rows = []
    for i in range(9):
        t = i / 8
        half = .03 + (wide - .03) * t ** .5
        wave = [.013 * (.3 + t) * math.sin(j * 1.9 + u * 9) for j in range(9)]
        front = [f.at(u - half + 2 * half * j / 8, v - long * t, .046 + wave[j]) for j in range(9)]
        rows.append(front + [p - f.n * .009 for p in reversed(front)])
    k._loft(LINEN, rows, True, False, soft=True)


def dressing_boxes():
    open_at = {2: 86, 6: 68, 10: 88}
    for i in range(BOXES + 1):
        z = BOX_Z1 - PITCH * i
        # Post, then the partition behind it.
        k.box(D_PAINT, (BOX - .035, BOX_H / 2, z), (.075, BOX_H, .105), .008, step=.35)
        k.box(D_PAINT, ((IN + BOX - .07) / 2, .10 + (BOX_H - .10) / 2, z), (BOX - .07 - IN - .002, BOX_H - .10, .028), .003, step=.3)
    k.box(D_PAINT, (BOX - .035, BOX_H + .05, (BOX_Z1 + BOX_Z1 - PITCH * BOXES) / 2), (.095, .12, PITCH * BOXES + .11), .012, step=.35)
    for i in range(BOXES):
        z = BOX_Z1 - PITCH * (i + .5)
        box_door(z, open_at.get(i, 0))
        if i not in open_at:
            continue
        f = Frame((IN, 0, z), (0, 0, -1), (1, 0, 0))
        # Seat with a mat, hooks and a glass.
        block(k, WOOD, f, (-.42, .42), (.44, .47), (.005, .40), .006, .2)
        block(k, WOOD, f, (-.42, .42), (.36, .438), (.36, .385), .004, .2)
        block(k, WOOD, f, (-.42, .42), (1.56, 1.65), (.001, .020), .004, .2)
        g = Frame(f.at(0, 0, .020), f.u, f.n)
        for u in (-.28, -.05, .20):
            hook(g, u, 1.605)
        costume(g, -.05, 1.63) if i != 6 else None
        towel(g, .20, 1.63)
        cushion(k, LINEN, f, (-.30, .02), (.472, .535), (.08, .33), .2, .004, 8)
        k.box("RoomV_MirrorGlass", f.at(-.28, 1.33, .012), (.014, .28, .20), .002)
        k.sweep(WOOD, [f.at(-.28 + a, 1.33 + b, .004) for a, b in ((-.11, -.15), (.11, -.15), (.11, .15), (-.11, .15))], [(-.014, 0), (-.014, .022), (.014, .022), (.014, 0)], f.n, True)
        # Slatted mat.
        for j in range(8):
            k.box(WOOD, (IN + .52 + .085 * j, .022, z), (.055, .020, .62), .004, step=.3)
        for s in (-.22, .22):
            k.box(WOOD, (IN + .82, .007, z + s), (.68, .012, .04), .002, step=.3)


def showers():
    """Two arched recesses aft of the boxes, each with a tiled inside, a rose and two valves."""
    wide = .945
    for i in range(2):
        z1 = BOX_Z1 + .02 + wide * i
        z0 = z1 + wide
        mid = (z0 + z1) / 2
        half, spring = .345, 1.62
        f = FRONT
        u = -mid
        arch = [(u + half * math.cos(a), spring + half * .85 * math.sin(a)) for a in [j * math.pi / 16 for j in range(17)]]
        board(k, D_PAINT, f, [(u + half, .001), *arch, (u - half, .001), (u - wide / 2, .001), (u - wide / 2, BOX_H + .10), (u + wide / 2, BOX_H + .10), (u + wide / 2, .001)], -.07, 0)
        k.sweep(D_PAINT, [f.at(u + half, .002), *[f.at(*p) for p in arch], f.at(u - half, .002)], [(-.006, 0), (-.006, .016), (.022, .022), (.040, .012), (.040, 0)], f.n)
        # Tiled sides and back, up to the head of the partition.
        x0, x1 = IN + .02, BOX - .07
        for g, a, b in ((Frame((0, 0, z1 + .02), (-1, 0, 0), (0, 0, 1)), -x1, -x0), (Frame((0, 0, z0 - .02), (1, 0, 0), (0, 0, -1)), x0, x1),
                        (Frame((x0, 0, 0), (0, 0, -1), (1, 0, 0)), -z0 + .02, -z1 - .02)):
            k.rect(TILE, g, a, b, .001, 1.90, jitter=False)
            k.rect(BLUE, g, a, b, 1.90, 1.976, jitter=False)
            k.rect(PAINT, g, a, b, 1.976, BOX_H + .09)
        k.box(D_PAINT, ((x0 + x1) / 2, BOX_H + .095, z1 + .01), (x1 - x0, .02, .036), .003)
        k.box(D_PAINT, ((x0 + x1) / 2, BOX_H + .095, z0 - .01), (x1 - x0, .02, .036), .003)
        # Teak grating over the tray.
        for j in range(13):
            k.box(WOOD, (x0 + .08 + (x1 - x0 - .16) * j / 12, .045, mid), (.052, .024, wide - .12), .004, step=.3)
        for s in (-.28, .28):
            k.box(WOOD, ((x0 + x1) / 2, .018, mid + s), (x1 - x0 - .08, .030, .045), .004, step=.3)
        # Pipes: salt and fresh to one riser, and the rose.
        back = Frame((x0, 0, mid), (0, 0, -1), (1, 0, 0))
        for s in (-1, 1):
            k.tube(BRASS, [back.at(s * .13, .06, .045), back.at(s * .13, 1.02, .045), back.at(s * .13, 1.10, .045), back.at(s * .05, 1.16, .045), back.at(0, 1.16, .045)], .011, 12)
            valve(k, back.at(s * .13, .98, .045), back.n, .014, BRASS, BRASS)
        k.tube(BRASS, [back.at(0, 1.13, .045), back.at(0, 1.60, .045), back.at(0, 2.02, .045), back.at(0, 2.09, .075), back.at(0, 2.12, .16), back.at(0, 2.12, .40), back.at(0, 2.10, .46), back.at(0, 2.05, .48)], .012, 12)
        k.lathe(BRASS, back.at(0, 2.06, .48), [(.014, 0), (.020, .012), (.075, .045), (.105, .058), (.107, .066), (.100, .070), (.004, .072)], 30, -UP)
        for ring, many in ((.03, 6), (.06, 12), (.088, 18)):
            for j in range(many):
                a = j * math.tau / many
                k.ball(INK, back.at(ring * math.cos(a), 1.9885, .48 + ring * math.sin(a)), .0035, 5)
        for v in (.5, 1.5):
            k.lathe(BRASS, back.at(0, v if v > 1 else 1.40, .002), [(.024, 0), (.024, .005), (.008, .009), (.008, .036)], 12, back.n)
        # Linen curtain drawn to one side.
        rod = BOX - .12
        k.tube(BRASS, [V(rod, 1.94, z1 + .03), V(rod, 1.94, z0 - .03)], .009, 8)
        rows = []
        for j in range(8):
            v = 1.92 - 1.72 * j / 7
            front = [V(rod + .028 * math.sin(q * 1.9 + .15 * j), v, z0 - .05 - (.15 + .02 * j / 7) * q / 14) for q in range(15)]
            rows.append(front + [p - V(.006, 0, 0) for p in reversed(front)])
        k._loft(LINEN, rows, True, False, soft=True)
        for j in range(5):
            k.tube(BRASS, [V(rod + .015 * math.cos(a), 1.937 + .015 * math.sin(a), z0 - .06 - .035 * j) for a in [q * math.tau / 10 for q in range(10)]], .0022, 5, True)


def linen_shelves():
    """Shelves of towels and costumes in the after port corner."""
    z0, z1 = BOX_Z1 + .02 + .945 * 2, AFT
    x = BOX - .03
    for z in (z0 + .02, z1 - .025):
        k.box(D_PAINT, ((IN + x) / 2, BOX_H / 2 + .05, z), (x - IN, BOX_H + .10, .036), .004, step=.35)
    k.box(D_PAINT, (x - .02, BOX_H + .05, (z0 + z1) / 2), (.06, .12, z1 - z0), .008)
    back = IN + .80                                     # the shelves are shallow
    k.box(D_PAINT, (back, BOX_H / 2 + .05, (z0 + z1) / 2), (.02, BOX_H + .10, z1 - z0 - .06), .003, step=.3)
    f = Frame((back, 0, (z0 + z1) / 2), (0, 0, -1), (1, 0, 0))
    half = (z1 - z0) / 2 - .045
    deep = x - back - .02
    for n, v in enumerate((.12, .52, .92, 1.32, 1.72)):
        block(k, WOOD, f, (-half, half), (v, v + .026), (.012, deep), .005, .2)
        for s in range(3):
            c = -half + .14 + (2 * half - .28) * s / 2
            blue = (n + s) % 3 == 1 and n > 1
            many = (4, 5, 3, 4, 2)[(n * 2 + s) % 5]
            for j in range(many):
                y = v + .028 + .049 * j
                e = .004 * ((j * 7 + s * 3 + n) % 5 - 2)
                cushion(k, COSTUME if blue else LINEN, f, (c - .118 + e, c + .118 + e), (y, y + .052), (.07 + e, deep - .05 + e), .10, .003, 7)


# --- Fittings on the walls -----------------------------------------------------------

def bulkhead_board():
    """Clock and depth sign. The Olympic's stood on this bulkhead. The photograph of the
    Titanic shows a round fitting on a dark panel at its starboard end."""
    d = .110
    f = Frame(FORE.at(0, 0, d), FORE.u, FORE.n)
    x, y = 2.05, 1.72
    block(k, WOOD, f, (x - .27, x + .27), (y - .27, y + .27), (0, .024), .008, .2)
    g = f.at(x, y, .024)
    k.lathe(BRASS, g, [(.205, 0), (.208, .020), (.196, .040), (.180, .044), (.172, .036), (.170, .012)], 48, f.n)
    k.lathe("RoomV_Dial", g, [(.172, .001), (.172, .013), (.001, .0135)], 48, f.n)
    face = Frame(f.at(x, y, .0378), f.u, f.n)
    for i in range(60):
        a = i * math.tau / 60
        r0, r1, w = (.146, .160, .0030) if i % 5 == 0 else (.153, .160, .0012)
        p, q = face.at(r0 * math.sin(a), r0 * math.cos(a)), face.at(r1 * math.sin(a), r1 * math.cos(a))
        k.sweep(INK, [p, q], [(-w, 0), (-w, .0006), (w, .0006), (w, 0)], f.n)
    for i, text in enumerate(("XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI")):
        a = i * math.tau / 12
        up = face.u * math.sin(a) + UP * math.cos(a)
        k.letters(INK, text, face.at(.124 * math.sin(a), .124 * math.cos(a), .0004), up.cross(f.n), up, .036, .0004)
    # Sign.
    s = -.30
    block(k, WOOD, f, (s - .56, s + .56), (1.545, 1.845), (0, .020), .006, .2)
    block(k, "RoomV_Porcelain", f, (s - .535, s + .535), (1.570, 1.820), (.018, .026), .003, .2)
    k.letters(INK, "DEPTH OF WATER", f.at(s, 1.752, .0262), f.u, UP, .092, .0006)
    k.letters(INK, "AT THIS END  4'-5½\"", f.at(s, 1.634, .0262), f.u, UP, .092, .0006)


def after_wall():
    """Entrance door, a bench beside it and the hatch in the ejector trunk."""
    door(k, BACK, -.10, 0, .80, 1.98, "Room_BathTeak", "Room_Enamel", hinge=-1)
    f = BACK
    a, b = -2.72, -1.10
    for u in (a + .10, (a + b) / 2, b - .10):
        for d in (.05, .40):
            block(k, WOOD, f, (u - .024, u + .024), (.001, .42), (d - .022, d + .022), .004, .2)
        block(k, WOOD, f, (u - .020, u + .020), (.36, .425), (.05, .41), .004, .2)
    for i in range(6):
        d = .045 + .072 * i
        block(k, WOOD, f, (a, b), (.426, .450), (d - .030, d + .030), .005, .25)
    for i in range(5):
        cushion(k, LINEN, f, (a + .16, a + .50), (.452 + .050 * i, .504 + .050 * i), (.10, .37), .10, .003, 8)
    for i in range(3):
        cushion(k, COSTUME, f, (a + .62, a + .92), (.452 + .046 * i, .500 + .046 * i), (.11, .36), .10, .003, 8)
    block(k, WOOD, f, (a, b), (1.52, 1.61), (.001, .022), .005, .3)
    g = Frame(f.at(0, 0, .022), f.u, f.n)
    for i in range(6):
        hook(g, a + .14 + (b - a - .28) * i / 5, 1.565)
    towel(g, a + .14 + (b - a - .28) / 5, 1.59, .70, .17)
    towel(g, a + .14 + (b - a - .28) * 4 / 5, 1.59, .66, .16)
    # Bolted plate in the side of the trunk.
    t = Frame((TRUNK_X, 0, 0), (0, 0, 1), (-1, 0, 0))
    block(k, D_PAINT, t, (5.30, 6.10), (.35, 1.55), (.0005, .012), .004, .3)
    for i in range(7):
        for u in (5.34, 6.06):
            rivet(k, D_PAINT, t.at(u, .40 + 1.10 * i / 6, .012), t.n, .013)
    for i in range(1, 5):
        for v in (.40, 1.50):
            rivet(k, D_PAINT, t.at(5.34 + .72 * i / 5, v, .012), t.n, .013)
    for i in range(20):
        rivet(k, D_PAINT, t.at(4.72, .08 + 2.38 * i / 19, .0005), t.n, .012)
    # Riveted seams of the after bulkhead plating.
    for u in (.95, 2.35):
        block(k, D_PAINT, BACK, (u - .045, u + .045), (.12, CEIL - .01), (.0005, .009), .003, .3)
        for i in range(20):
            for s in (-.022, .022):
                rivet(k, D_PAINT, BACK.at(u + s, .18 + 2.28 * i / 19, .009), BACK.n, .0105)


def lamps():
    """Bare bulbs in porcelain holders under the beams, on a cased wire."""
    out = []
    for x, z in LAMPS:
        c = V(x, CEIL - BEAM - .001, z)
        k.lathe(PORCELAIN, c, [(.050, 0), (.052, .008), (.044, .018), (.028, .026), (.026, .056), (.022, .060)], 26, -UP)
        k.lathe(BRASS, c - UP * .056, [(.017, 0), (.017, .018), (.013, .020)], 20, -UP)
        r, b = .033, c - UP * .122
        glass = [(.012, .044), (.015, .037), (.023, .026)] + [(r * math.sin(t), r * math.cos(t)) for t in [.95 + (math.pi - .98) * i / 9 for i in range(10)]]
        k.lathe(GLOBE, b, glass, 22, layer=k.plain)
        out.append(b)
    return out


def blockers():
    m = "Blocker"
    k.box(m, (0, CEIL + .12, 0), (8.6, .08, 15.0), 0, layer=k.plain)
    for z in (FWD - .12, AFT + .12):
        k.box(m, (0, 1.1, z), (8.5, 2.7, .08), 0, layer=k.plain)
    k.box(m, (IN - .12, 1.1, 0), (.08, 2.7, 14.8), 0, layer=k.plain)
    port_blocker(k, SIDE, FWD - .15, AFT + .15, -.2, CEIL + .15, PORTS, PORT_R + .015)


def despeckle():
    """Take out single bright texels and vertices left by path noise, as in the cabin."""
    path = os.path.join(ROOT, "textures", NAME + "_light.png")
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    w, h = image.size
    px = np.empty(w * h * 4, np.float32)
    image.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    for _ in range(2):
        near = np.stack([np.roll(px[..., :3], (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1) if i or j])
        px[..., :3] = np.minimum(px[..., :3], np.sort(near, 0)[-3] * 1.04 + .004)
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
        values[:, :3] = np.minimum(values, top * 1.12 + .02)[:, :3]
    colour.foreach_set("color", values.ravel())


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for part in (shell, bath, stair, gauge, sprinkler, railing, steelwork, dressing_boxes, showers, linen_shelves, bulkhead_board, after_wall):
        part()
    bulbs = lamps()
    blockers()
    for group in (k.shell, k.detail, k.plain):
        print("[triangles]", {m: sum(len(f) - 2 for f in part[1]) for m, part in sorted(group.items())})
    print("[lamps]", [tuple(round(c, 3) for c in b) for b in bulbs])
    print("[ports]", [(HULL, v, round(u, 3)) for u, v in PORTS])
    cycles = bpy.context.scene.cycles
    cycles.sample_clamp_indirect = 1.0
    cycles.caustics_reflective = cycles.caustics_refractive = False
    reflect = {**REFLECT, "Room_PoolTile": .72, "Room_PoolBlue": .07, "Room_BathFloor": .55, "Room_Marble": .72, "Room_BathTeak": .10,
               "Room_CostumeBlue": .05, "Room_MirrorGlass": .45, "Room_Dial": .75}
    finish(k, NAME, {PANE: 150}, ([(b, 26, .02) for b in bulbs], {GLOBE: 0}), reflect, size=2048, samples=768, detail_samples=384)
    despeckle()
    split_moving(k, NAME)


main()
