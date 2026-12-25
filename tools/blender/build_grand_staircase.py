"""Build and light the forward first-class Grand Staircase, Boat Deck to A-Deck.

Local origin: ship (0, 14.89, -45.53), on the A-Deck floor. -Z is the bow.
The main flight spreads at its foot and climbs forward to the clock landing. Two
side flights leave the landing outboard, along the clock's wall, and arrive at the
galleries of the Boat Deck. The deck below repeats the pattern.

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_grand_staircase.py [-- --quick]

The plan and the woodwork are read from photographs of Olympic, whose staircase was
the same design: William Rau, 1911, and one published in 1914. Dimensions marked
(est.) are not confirmed by a plan. See docs/SHIP_GEOMETRY_REFERENCE.md. carving.py
sculpts the ornament, cherub.py the bronze and stair_rails.py builds the balustrades.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
import carving
import cherub
from carving import sculpted, smooth
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish
from interior_parts import settee, wall_with_windows, window
from stair_rails import HAND, HANDRAIL, Rail, along, balustrade, drop, lay, leaf_run, leaves, on_wall, pier, shaft, stand

BOAT = 2.88                 # Boat Deck above A-Deck
RISE = BOAT / 17            # 11 risers to the landing, 6 on each side flight
LAND = RISE * 11
HALF_W, FWD, AFT_B, AFT_A = 5.35, -4.0, 3.95, 7.0
CEIL_A, CEIL_B = 2.58, 5.35
TOP_Z = -2.5                # aft edge of the landing, and the outer side of the side flights
SIDE_X, SIDE_RUN = 1.50, .29    # first riser of a side flight, and its going
WELL_X = 2.95               # edge of the gallery, where the side flights arrive
RAIL_X = 3.02               # centre line of the gallery's balustrade and columns
COLUMNS = (-2.5, -.35, 1.6)
WELL_Z = 1.6                # aft corners of the well. Between them the gallery bows aft
URN_X, BOW = 2.30, .56
FOOT_EDGE = -.05            # aft edge of the opening in A-Deck, under the foot of the stairs
DOME_A, DOME_B = 2.95, 3.35
BEAM = .30                  # depth of the oak beams under the ceiling
FASCIA = .46                # depth of the gallery's edge

# Risers of the main flight: where each front stands on the centre line, and how far its
# ends fall back (est.: scaled from the 1914 photograph).
FRONT = [.95, .42, .08, -.25, -.57, -.88, -1.19, -1.50, -1.81, -2.15, TOP_Z]
SAG = [.50, .34, .22, .14, .09, .05, .02, 0, 0, 0, 0]
NEWEL_Z = .10               # outer newels, on the first step
CHERUB_Z = .58

OAK, WHITE, TILE, LINO, BAND = "Room_Oak", "Room_White", "Room_Tile", "Room_StairLino", "Room_TileBand"
D_OAK, D_WHITE, IRON, GILT = "RoomV_Oak", "RoomV_White", "RoomV_Iron", "RoomV_Gilt"
BRONZE, BRASS, VELVET, LEAF = "RoomV_Bronze", "RoomV_Brass", "RoomV_Velvet", "RoomV_Leaf"
DIAL, INK, STONE = "RoomV_Dial", "RoomV_Ink", "RoomV_Stone"
GLASS, BULB, PANE = "Dome_Glass", "Lamp_Crystal", "WindowGlass"

k = Kit()
carved = {}


def sculpt_all():
    """Every carving, from build/carving where nothing changed."""
    for name, make, args in (
            ("oval", carving.medallion, (.058, .102, 900)), ("small_oval", carving.medallion, (.048, .086, 420, 1)),
            ("rosette", carving.small_rosette, (.020, 84)), ("swag", carving.swag, (.24, .36, 2200)),
                        ("drop", carving.fruit_drop, (.11, .62, 3, 1900)), ("fine_drop", carving.fruit_drop, (.11, .62, 3, 3000)),
            ("low_drop", carving.fruit_drop, (.11, .62, 3, 600)), ("low_urn", carving.urn, (1800,)), ("low_oval", carving.medallion, (.058, .102, 480)),
            ("side_drop", carving.fruit_drop, (.085, 1.38, 5, 6500)),
            ("urn", carving.urn, (4800,)), ("capital", carving.capital, (.1, 2600)), ("console", carving.console, (.20, .34, .16, 2200)),
            ("key", carving.console, (.15, .30, .11, 2600)), ("relief", carving.honour_and_glory, (46000,)),
            ("lunette", carving.lunette, (.552, 13000)), ("spandrel", carving.spandrel, (.86, .78, .735, 7000)),
            ("pier_capital", carving.pier_capital, (.17, .20, .05, 3000)), ("griffins", carving.griffins, (11000,)),
            ("festoon", carving.low_festoon, (.42, 7000)), ("eggs", carving.eggs, (.045, .038, 160))):
        carved[name] = sculpted(make, *args)
    carved["cherub"], carved["flame"], carved["torch"] = cherub.load()
    carved["frieze"], carved["beam"] = leaf_run(.30, .058, 6), leaf_run(.40, .118, 4)


# --- The plan -------------------------------------------------------------------------

def spread(z):
    """Half width of the main flight, to the middle of its balustrades."""
    t = min(max((z + 2.3) / 2.5, 0), 1)
    return 1.40 + 1.47 * (1 - math.sqrt(1 - t * t))


def front(i, n=14):
    """Front edge of step i (0 is the lowest) from port to starboard, as (x, z)."""
    if i == 0:                                           # sweeps round in front of the newels
        half = [(2.30 * j / n, .95 - .50 * (2.30 * j / n / 2.5) ** 2) for j in range(n + 1)]
        x0, z0 = half[-1]
        half += [(x0 + .44 * math.sin(a), z0 - .42 * (1 - math.cos(a))) for a in [math.radians(q) for q in range(12, 91, 13)]] + [(2.74, FOOT_EDGE)]
        return [(-x, z) for x, z in reversed(half[1:])] + half
    w = spread(FRONT[i] - SAG[i])
    if not SAG[i]:
        return [(-w, FRONT[i]), (w, FRONT[i])]
    return [(w * j / n, FRONT[i] - SAG[i] * (j / n) ** 2) for j in range(-n, n + 1)]


def side_line(y0, n=64):
    """The slope that a main balustrade follows: eased level at the foot, then up the nosings."""
    zs = [NEWEL_Z, -.02, -.20] + [FRONT[i] - SAG[i] for i in range(3, 11)]
    ys = [RISE * 2.30, RISE * 2.45, RISE * 3.10] + [RISE * (i + 1) for i in range(3, 11)]
    z = np.linspace(NEWEL_Z, TOP_Z, n)
    y = np.interp(-z, [-q for q in zs], ys)
    for _ in range(12):
        y[1:-1] = .25 * y[:-2] + .5 * y[1:-1] + .25 * y[2:]
    return [(spread(a), y0 + b, a) for a, b in zip(z, y)]


def bow(offset=0.0, n=20):
    """Aft edge of the well between the urn posts, starboard to port."""
    return [(URN_X * math.cos(math.pi * j / n) * 1.0, WELL_Z + .04 + offset + BOW * (1 - math.cos(math.pi * j / n) ** 2)) for j in range(n + 1)]


def climb(x):
    """Height of the woodwork's sloping lines beside the side flights, above A-Deck."""
    return float(np.interp(abs(x), [1.34, WELL_X], [LAND, BOAT]))


def ribbon(mat, a, b, n, scale=(2, 2), jitter=True):
    """One connected strip of shell between two lines of points."""
    pts = [V(p) for p in a] + [V(p) for p in b]
    m = len(a)
    faces, uvs = [], []
    run = [0.0]
    for i in range(1, m):
        run.append(run[-1] + (pts[i] - pts[i - 1]).length)
    wide = (pts[m] - pts[0]).length
    du, dv = (k.rng.random(), k.rng.random()) if jitter else (0, 0)
    for i in range(m - 1):
        q = (i, i + 1, m + i + 1, m + i)
        area = (pts[q[1]] - pts[q[0]]).cross(pts[q[2]] - pts[q[0]])
        nn = n((pts[q[0]] + pts[q[2]]) / 2) if callable(n) else V(n)
        uv = [(run[i] / scale[0] + du, dv), (run[i + 1] / scale[0] + du, dv), (run[i + 1] / scale[0] + du, wide / scale[1] + dv), (run[i] / scale[0] + du, wide / scale[1] + dv)]
        if area.dot(nn) < 0:
            q, uv = tuple(reversed(q)), list(reversed(uv))
        faces.append(q)
        uvs.append(uv)
    k._store(k.shell, mat, pts, faces, uvs)


# --- Floors, ceilings and the edges of the well -------------------------------------------

STAR = (2.075, 4.15)        # the floor's pattern repeats: along the ship, and across it


def floor_texture():
    """Cream tiles with one compass star in each repeat of 2.075 m by 4.15 m."""
    w, h = 1024, 2048
    y, x = np.mgrid[0:h, 0:w] / w
    rng = np.random.default_rng(4)
    noise = np.zeros((h, w))
    for f, weight in ((4, .5), (9, .3), (23, .2)):
        for a, b, c in rng.random((6, 3)) * math.tau:
            xx, yy = x * math.tau, y * math.pi
            noise += weight * np.sin(f * round(math.cos(a) * 2) * xx + 2 * f * round(math.sin(a) * 2) * yy + b
                                     + 1.7 * np.sin(xx * 3 + c) + 1.3 * np.sin(yy * 4 + b))
    noise /= 6
    base = np.stack([.80 + .03 * noise, .76 + .03 * noise, .665 + .035 * noise], -1)
    dark = np.array([.085, .083, .09])
    # The star sits on the corner of the repeat, so one falls on the centre line.
    dx, dy = ((x + .5) % 1 - .5) * STAR[0], ((y / 2 + .5) % 1 - .5) * STAR[1]
    r, ang = np.hypot(dx, dy), np.arctan2(dy, dx)
    fold = np.abs(((ang * 8 / math.tau) + .5) % 1 - .5) * math.tau / 8
    long = (np.round(ang * 8 / math.tau).astype(int) % 2) == 0
    R, q = np.where(long, .37, .27), .135                # points, and the valleys between them
    px, py = r * np.cos(fold), r * np.sin(fold)
    vx, vy = q * math.cos(math.pi / 8), q * math.sin(math.pi / 8)
    inside = (px - R) * vy - (vx - R) * py < 0
    half = (((ang * 8 / math.tau) + .5) % 1) > .5
    base[inside & half] = dark + .012 * noise[inside & half][:, None]
    edge = np.abs((px - R) * vy - (vx - R) * py) / np.hypot(vx - R, vy) < .004
    base[edge & (r < R + .01)] = dark
    joint = (np.minimum(x * 5 % 1, 1 - x * 5 % 1) < .006) | (np.minimum(y * 5 % 1, 1 - y * 5 % 1) < .006)
    base[joint & ~inside] *= .86
    img = bpy.data.images.new("Floor", w, h, alpha=False)
    px4 = np.ones((h, w, 4), np.float32)
    px4[..., :3] = base
    img.pixels.foreach_set(px4.ravel())
    img.filepath_raw = os.path.join(ROOT, "textures", "staircase_floor.png")
    img.file_format = "PNG"
    img.save()


def bowl_light(x, y, z, r=.17):
    """Bowl of cut-glass beads in a gilt crown."""
    k.lathe(GILT, (x, y, z), [(.075, 0), (.080, -.014), (.062, -.022), (.058, -.040), (r * .62, -.050), (r * .70, -.060), (r + .012, -.074), (r + .022, -.086), (r + .010, -.100), (r - .012, -.098)], 28)
    for i in range(10):
        a = i * math.tau / 10
        k.ball(GILT, (x + (r + .016) * math.cos(a), y - .070, z + (r + .016) * math.sin(a)), .014, 5, (1, 1.3, 1))
    rows, n, rings = 13, 30, []
    for j in range(rows):
        t = j / (rows - 1)
        q, h = r * math.cos(t * 1.50) ** .72, -.094 - r * 1.05 * math.sin(t * math.pi / 2)
        rings.append([V(x + q * m * math.cos(b), y + h, z + q * m * math.sin(b)) for i in range(n)
                      for b, m in [((i + .5 * (j % 2)) * math.tau / n, 1 + .035 * (i % 2))]])
    k._loft(BULB, rings, True, False, k.plain)
    k.lathe(GILT, (x, y - .094 - r * 1.05, z), [(.020, .006), (.024, -.004), (.010, -.014), (.017, -.026), (.012, -.040), (.002, -.046)], 10)


def edge_path():
    """The gallery's edge round the well, starboard forward to port forward."""
    turn = [(WELL_X, TOP_Z), (WELL_X, -.4), (WELL_X, WELL_Z)] + bow()
    return turn + [(-WELL_X, WELL_Z), (-WELL_X, -.4), (-WELL_X, TOP_Z)]


EDGE = [(-.27, -.012), (.055, -.012), (.082, -.020), (.088, -.040), (.070, -.056), (.050, -.062), (.050, -.100), (.076, -.120), (.094, -.150), (.092, -.185), (.070, -.212),
        (.046, -.222), (.046, -.345), (.068, -.355), (.072, -.375), (.050, -.392), (.030, -.398), (.030, -FASCIA), (-.27, -FASCIA)]


def floors():
    down = V(0, -1, 0)

    def area(pts, top=None, under=None):
        if top is not None:
            k.poly(TILE, [V(x, top, z) for x, z in pts], UP, grain=(0, 0, 1), scale=STAR, jitter=False)
        if under is not None:
            k.poly(WHITE, [V(x, under, z) for x, z in pts], down)

    box = lambda x0, x1, z0, z1: [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    aft = [(WELL_X, WELL_Z)] + bow() + [(-WELL_X, WELL_Z)]
    for s in (-1, 1):
        lo, hi = sorted((s * WELL_X, s * HALF_W))
        area(box(lo, hi, FWD, AFT_A), 0)
        area(box(lo, hi, FWD, AFT_B), BOAT)
        area(box(lo, hi, FWD, AFT_A), None, CEIL_A)
    area(box(-WELL_X, WELL_X, FOOT_EDGE, AFT_A), 0)
    area(aft + [(-WELL_X, AFT_B), (WELL_X, AFT_B)], BOAT)
    area(aft + [(-WELL_X, AFT_A), (WELL_X, AFT_A)], None, CEIL_A)

    # Dark bands let into the floors. They follow the stairs, the well and the walls.
    def band(path, y, w=.075, closed=False):
        k_pts = path + path[:1] if closed else path
        p = np.array(k_pts, float)
        t = np.gradient(p, axis=0)
        if closed:
            t[0] = t[-1] = p[1] - p[-2]
        t /= np.linalg.norm(t, axis=1)[:, None]
        m = np.stack([-t[:, 1], t[:, 0]], 1) * w / 2
        lift = y + .0025
        ribbon(BAND, [(a[0], lift, a[1]) for a in p + m], [(a[0], lift, a[1]) for a in p - m], UP)

    def frame(x0, x1, z0, z1, y):
        for a, b in (((x0, z0), (x1, z0)), ((x1, z0), (x1, z1)), ((x1, z1), (x0, z1)), ((x0, z1), (x0, z0))):
            d = V(b[0] - a[0], b[1] - a[1], 0).normalized() * .0375
            band([(a[0] - d.x, a[1] - d.y), (b[0] + d.x, b[1] + d.y)], y)

    for s in (-1, 1):
        band([(s * 3.42, FWD + .30), (s * 3.42, WELL_Z + .36)], BOAT)
        band([(s * 5.03, FWD + .30), (s * 5.03, AFT_B - .30)], BOAT)
        band([(s * 3.42, FWD + .34), (s * 5.03, FWD + .34)], BOAT)
        band([(s * 3.44, FWD + .30), (s * 3.44, .62)], 0)
        band([(s * 5.03, FWD + .30), (s * 5.03, AFT_A - .32)], 0)
        band([(s * 3.44, FWD + .34), (s * 5.03, FWD + .34)], 0)
    band([(3.42, WELL_Z + .36), (2.55, WELL_Z + .40)] + [(x, z + .42) for x, z in bow()[2:-2]] + [(-2.55, WELL_Z + .40), (-3.42, WELL_Z + .36)], BOAT)
    band([(5.03, AFT_B - .34), (-5.03, AFT_B - .34)], BOAT)
    step = [(x * 1.02, z + .38) for x, z in front(0) if abs(x) < 2.35]
    band([(-3.44, .62)] + [(-2.9, .66)] + step + [(2.9, .66)] + [(3.44, .62)], 0)
    band([(5.03, AFT_A - .36), (-5.03, AFT_A - .36)], 0)

    # Ceiling of A-Deck: white beams with a bead along each side.
    def beam(a, b, y, w=.20, h=.10):
        a, b = V(a[0], y, a[1]), V(b[0], y, b[1])
        k.sweep(D_WHITE, [a, b], [(-w / 2 - .028, 0), (-w / 2 - .020, -.022), (-w / 2, -.030), (-w / 2, -h + .012), (-w / 2 + .014, -h),
                                  (w / 2 - .014, -h), (w / 2, -h + .012), (w / 2, -.030), (w / 2 + .020, -.022), (w / 2 + .028, 0)], UP, step=.6)

    for x in (-RAIL_X, 0, RAIL_X):
        beam((x, WELL_Z + (.85 if x == 0 else .20)), (x, AFT_A), CEIL_A)
    for z in (3.42, 5.24):
        beam((-HALF_W, z), (HALF_W, z), CEIL_A)
    for s in (-1, 1):
        for z in (-2.42, -.72, .98):
            beam((s * 3.2, z), (s * HALF_W, z), CEIL_A)
        for z in (-2.68, -1.36, -.04, 1.28, 2.60):
            beam((s * 3.16, z), (s * HALF_W, z), CEIL_B, .20, .12)
        # Beaded lines on the Boat Deck ceiling between them.
        for z0, z1 in zip((FWD, -2.68, -1.36, -.04, 1.28, 2.60), (-2.68, -1.36, -.04, 1.28, 2.60, AFT_B)):
            loop = [(s * 3.42, z0 + .26), (s * 5.14, z0 + .26), (s * 5.14, z1 - .26), (s * 3.42, z1 - .26)]
            k.sweep(D_WHITE, [V(x, CEIL_B, z) for x, z in loop], [(-.014, 0), (-.012, -.010), (0, -.014), (.012, -.010), (.014, 0)], UP, True, step=.7)

    # The gallery's edge: moulded oak with a leaf frieze, and the same round A-Deck's opening.
    path = edge_path()
    fine = []
    for (x0, z0), (x1, z1) in zip(path, path[1:]):
        n = max(1, math.ceil(math.hypot(x1 - x0, z1 - z0) / .5))
        fine += [(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n) for i in range(n)]
    fine.append(path[-1])
    k.sweep(D_OAK, [V(x, BOAT, z) for x, z in fine], EDGE, UP)
    low = [(WELL_X, TOP_Z), (WELL_X, -1.3), (WELL_X, FOOT_EDGE), (0, FOOT_EDGE), (-WELL_X, FOOT_EDGE), (-WELL_X, -1.3), (-WELL_X, TOP_Z)]
    k.sweep(D_OAK, [V(x, 0, z) for x, z in low], EDGE, UP)
    for a, b in ((path[0], path[2]), (path[-3], path[-1])):
        line = Rail([(b[0], BOAT, b[1]), (a[0], BOAT, a[1])])
        leaves(k, line, carved["beam"], .40, .02, line.length - .02, -.283, .046, (-1,))
    curve = Rail([(x, BOAT, z) for x, z in reversed(bow(n=40))])
    leaves(k, curve, carved["beam"], .40, .03, curve.length - .03, -.283, .046, (-1,))
    # Behind the side flights the edge is a plain beam.
    for s in (-1, 1):
        for level in (0, BOAT):
            k.box(D_OAK, (s * (WELL_X + .135), level - FASCIA / 2 - .006, (FWD + TOP_Z) / 2), (.27, FASCIA - .012, TOP_Z - FWD), .006)


# --- Stairs -------------------------------------------------------------------------------

NOSE = [(-.012, -.040), (.012, -.040), (.024, -.030), (.028, -.016), (.025, -.004), (-.012, -.004)]
STRIP = [(-.044, -.005), (.020, -.005), (.027, -.002), (.021, .0035), (-.044, .0035)]


def step_front(path, y, low):
    """Riser, moulded nosing and brass strip along the front of a step. The step's front
    is on the right of the path."""
    k.sweep(D_OAK, [V(x, y, z) for x, z in path], NOSE, UP, step=.5)
    k.sweep(BRASS, [V(x, y, z) for x, z in path], STRIP, UP, step=.5)
    d = V(path[1][0] - path[0][0], 0, path[1][1] - path[0][1])
    side = d.cross(UP)
    mid = V(path[0][0], 0, path[0][1])
    flat = len(path) == 2
    ribbon(OAK, [(x, low, z) for x, z in path], [(x, y, z) for x, z in path], side if flat else (lambda p: V(p.x * .35, 0, 3.0)), (2.3, 1.16))


def main_flight(y0):
    for i in range(11):
        y, path = y0 + RISE * (i + 1), front(i)
        step_front(path, y, y - RISE)
        if i == 10:
            break
        back = front(i + 1)
        if i == 0:
            back = [(-back[-1][0], FOOT_EDGE)] + back + [(back[-1][0], FOOT_EDGE)]
        k.poly(LINO, [V(x, y, z - .02) for x, z in path] + [V(x, y, z) for x, z in reversed(back)], UP)
        if i == 0:                                       # the ends of the lowest step, behind the newels
            for s in (-1, 1):
                k.poly(OAK, [V(s * 2.74, y0, FOOT_EDGE), V(s * back[-1][0], y0, FOOT_EDGE), V(s * back[-1][0], y, FOOT_EDGE), V(s * 2.74, y, FOOT_EDGE)], (0, 0, -1))
    # Oak lining under the flight.
    zs = [-.05, -.35, -.65, -.95, -1.3, -1.7, -2.1, TOP_Z]
    y = lambda z: y0 + float(np.interp(-z, [-q for q in reversed(FRONT[::-1])], [RISE * (i + 1) for i in range(11)])) - .34
    for a, b in zip(zs, zs[1:]):
        k.poly(OAK, [V(-spread(a), y(a), a), V(spread(a), y(a), a), V(spread(b), y(b), b), V(-spread(b), y(b), b)], (0, -1, -.6), grain=(1, 0, 0))


def side_flights(y0):
    land = y0 + LAND
    k.poly(LINO, [V(-SIDE_X, land, FWD), V(SIDE_X, land, FWD), V(SIDE_X, land, TOP_Z - .02), V(-SIDE_X, land, TOP_Z - .02)], UP)
    k.poly(OAK, [V(-SIDE_X, land - .34, FWD), V(SIDE_X, land - .34, FWD), V(SIDE_X, land - .34, TOP_Z), V(-SIDE_X, land - .34, TOP_Z)], (0, -1, 0), grain=(1, 0, 0))
    under = Frame((0, land - .34, FWD), (1, 0, 0), (0, -1, 0), V(0, 0, 1))
    frame_panel(under, [(-1.3, .18), (1.3, .18), (1.3, 1.34), (-1.3, 1.34)])
    for s in (-1, 1):
        for i in range(6):
            x, y = s * (SIDE_X + SIDE_RUN * i), land + RISE * (i + 1)
            path = [(x, FWD), (x, TOP_Z)] if s > 0 else [(x, TOP_Z), (x, FWD)]
            k.sweep(D_OAK, [V(a, y, b) for a, b in path], NOSE, UP, step=.5)
            k.sweep(BRASS, [V(a, y, b) for a, b in path], STRIP, UP, step=.5)
            k.poly(OAK, [V(x, y - RISE, FWD), V(x, y - RISE, TOP_Z), V(x, y, TOP_Z), V(x, y, FWD)], (-s, 0, 0), grain=(0, 0, 1))
            if i < 5:
                k.poly(LINO, [V(x + s * .02, y, FWD), V(x + s * SIDE_RUN, y, FWD), V(x + s * SIDE_RUN, y, TOP_Z), V(x + s * .02, y, TOP_Z)], UP)
        lo, hi = land - .34, y0 + BOAT - FASCIA
        k.poly(OAK, [V(s * 1.40, lo, FWD), V(s * 1.40, lo, TOP_Z), V(s * WELL_X, hi, TOP_Z), V(s * WELL_X, hi, FWD)], (-s * .3, -1, 0), grain=(0, 0, 1))


def stairs(y0, fine):
    """One deck's flights. fine=False: the deck below, seen only from above."""
    carved = globals()["carved"]
    best = dict(carved, drop=carved["fine_drop"])
    if not fine:
        best = carved = dict(carved, drop=carved["low_drop"], urn=carved["low_urn"], oval=carved["low_oval"])
    main_flight(y0)
    side_flights(y0)
    for s in (-1, 1):
        line = Rail([(s * x, y, z) for x, y, z in side_line(y0)])
        end = line.length
        middle = end * .53
        balustrade(k, line, .10, end - .085, [middle], carved, -.40, swag=fine, fine=fine)
        # The side flight's balustrade, with a deep moulded string over the opening below.
        x0, x1 = 1.40, RAIL_X
        rise = RISE / SIDE_RUN
        slope = Rail([(s * x0, y0 + LAND + RISE - (SIDE_X - x0) * rise, TOP_Z), (s * x1, y0 + BOAT + (x1 - WELL_X) * rise, TOP_Z)])
        balustrade(k, slope, .085, slope.length - .13, [], carved, -.46, swag=fine, fine=fine)
        for v, d in ((-.16, .062), (-.30, .078), (-.43, .060)):
            for q in (-1, 1):
                along(k, D_OAK, slope, [(q * a, b) for a, b in [(.03, -.045), (d, -.040), (d + .030, -.018), (d + .036, .006), (d + .020, .030), (.03, .040)]], .085, slope.length - .13, v)
        pier(k, (s * 1.40, y0 + LAND - .30, TOP_Z), .185, 1.42, carved, (0, 90, 180, 270) if fine else (), urn=True)
        pier(k, (s * spread(NEWEL_Z), y0 + RISE, NEWEL_Z), .22, 1.215, best, (0, 90, 270) if fine else (0,), urn=True)
    # Middle balustrade, from the cherub's pedestal to the landing.
    zs, ys = [CHERUB_Z - .20] + FRONT[2:], [RISE * 2.05] + [RISE * (i + 1) for i in range(2, 11)]
    z = np.linspace(CHERUB_Z - .20, TOP_Z, 60)
    y = np.interp(-z, [-q for q in zs], ys)
    for _ in range(20):
        y[1:-1] = .25 * y[:-2] + .5 * y[1:-1] + .25 * y[2:]
    line = Rail([(0, y0 + b, a) for a, b in zip(z, y)])
    end = line.length
    cut = .17 if fine else .02
    balustrade(k, line, .005, end - .07, [end * .53], carved, -.10, swag=fine, fine=fine, hand=False)
    along(k, D_OAK, line, HANDRAIL, cut, end - .07, HAND, .12)
    if fine:                                             # the handrail turns down on to the pedestal
        p = line.at(cut, HAND)
        t = (p - line.at(cut + .05, HAND)).normalized()
        way, rings, turns = math.atan2(t.y, t.z), [], 12
        for j in range(turns + 2):
            q = min(j / turns, 1)
            tilt, ang = math.pi / 2 * q * q * (3 - 2 * q), way + (-math.pi / 2 - way) * q
            up = V(0, math.cos(tilt), math.sin(tilt))    # plumb where it meets the rail, level at the foot
            rings.append([p + V(a, 0, 0) + up * b for a, b in HANDRAIL])
            p = p + V(0, math.sin(ang), math.cos(ang)) * (.026 if j < turns else .16)
        k._loft(D_OAK, rings[::-1], True, False)
    pier(k, (0, y0 + LAND, TOP_Z), .165, .985, carved, (0, 90, 270) if fine else ())


# --- Walls --------------------------------------------------------------------------------

MOULD = [(-.046, 0), (-.046, .009), (-.036, .012), (-.031, .024), (-.014, .033), (.004, .030), (.014, .018), (.028, .015), (.036, .006), (.036, 0)]


def inset(pts, by):
    """Corners of a convex outline moved in by `by` from every side."""
    p, c, out = np.array(pts, float), np.mean(pts, axis=0), []
    for i in range(len(p)):
        lines = []
        for a, b in ((p[i - 1], p[i]), (p[i], p[(i + 1) % len(p)])):
            n = np.array([a[1] - b[1], b[0] - a[0]]) / np.linalg.norm(b - a)
            n *= 1 if n @ (c - a) > 0 else -1
            lines.append((n, n @ a + by))
        out.append(tuple(np.linalg.solve([lines[0][0], lines[1][0]], [lines[0][1], lines[1][1]])))
    return out


def frame_panel(f, pts, d=0.0):
    """Flat panel inside a bold moulding, for any straight-sided outline."""
    turn = 1 if f.u.cross(f.v).dot(f.n) > 0 else -1
    k.sweep(D_OAK, [f.at(u, v, d) for u, v in pts], [(a * turn, b) for a, b in MOULD], f.n, True, step=.45)
    inner = inset(pts, .085)                             # a thin bead inside it
    k.sweep(D_OAK, [f.at(u, v, d) for u, v in inner], [(-.008, 0), (-.006, .006), (0, .008), (.006, .006), (.008, 0)], f.n, True, step=.6)


def tall_panel(f, u0, u1, v0, v1, d=0.0):
    frame_panel(f, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], d)


def size_on(f, u, v, d):
    return V(0, v, 0) + V(abs(f.u.x), 0, abs(f.u.z)) * u + V(abs(f.n.x), 0, abs(f.n.z)) * d


def plain_pilaster(f, u, v0, v1, w=.20, d=.045, foot=True):
    """Flat pier with a moulded foot and cap."""
    k.box(D_OAK, f.at(u, (v0 + v1) / 2, d / 2), size_on(f, w, v1 - v0, d), .005, step=.45)
    parts = [(v1 - .135, v1 - .118, .010), (v1 - .070, v1 - .046, .016), (v1 - .046, v1, .034)]
    if foot:
        parts += [(v0, v0 + .15, .028), (v0 + .15, v0 + .172, .016)]
    for a, b, e in parts:
        k.box(D_OAK, f.at(u, (a + b) / 2, (d + e) / 2), size_on(f, w + 2 * e, b - a, d + e), .007)


def top_band(f, u0, u1, v):
    """Cornice under the ceiling, over a leaf frieze."""
    k.run(D_OAK, f, u0, u1, v, Kit.CORNICE, up=False)
    k.run(D_OAK, f, u0, u1, v - .262, [(0, 0), (0, .012), (.010, .022), (.024, .018), (.030, 0)])
    n = max(1, round((u1 - u0) / .40))
    size = (u1 - u0) / n / .40
    for i in range(n):
        on_wall(k, D_OAK, carved["beam"], f, u0 + (i + (0 if f.u.cross(f.v).dot(f.n) > 0 else 1)) * .40 * size, v - .185, .0, size, .92, 1, f.u.cross(f.v).dot(f.n) < 0)


def oak_door(f, u, y, w=1.9, h=2.12, leaves=2):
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
        k.box(BRASS, f.at(hx, y + 1.02, .018), size_on(f, .05, .26, .01), .003)
        k.ball(BRASS, f.at(hx, y + 1.03, .055), .026, 12)


def forward_wall():
    """The clock's wall. The panels beside it follow the slope of the side flights."""
    f = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))
    top = CEIL_B
    k.rect(OAK, f, -3.10, 3.10, -BOAT, top)
    for lo, hi in ((-HALF_W, -3.10), (3.10, HALF_W)):
        k.rect(OAK, f, lo, hi, 0, CEIL_A)
        k.rect(OAK, f, lo, hi, BOAT, top)
    for s in (-1, 1):
        g = Frame((0, 0, FWD), (s, 0, 0), (0, 0, 1))
        for level in (0, -BOAT):
            y = lambda x, lift=0.0: climb(x) + level + lift
            # Skirting and chair rail climb with the stairs, then run level along the gallery.
            ends = [(1.14, LAND + level), (1.34, LAND + level), (WELL_X, BOAT + level)] + ([(HALF_W, BOAT)] if level == 0 else [])
            turn = 1 if g.u.cross(g.n).y > 0 else -1
            k.sweep(D_OAK, [g.at(u, v) for u, v in ends], [(a * turn, b) for a, b in [(0, 0), (0, .034), (.135, .034), (.155, .026), (.170, .012), (.175, 0)]], g.n, step=.4)
            k.sweep(D_OAK, [g.at(u, v + .62 + (.12 if u > 2 else 0)) for u, v in ends], [(a * turn, b) for a, b in [(-.030, 0), (-.026, .018), (0, .030), (.012, .052), (.030, .056), (.040, .040), (.050, 0)]], g.n, step=.4)
            rail = lambda x: float(np.interp(x, [1.34, WELL_X], [LAND + .62, BOAT + .74])) + level
            frame_panel(g, [(1.38, y(1.38, .245)), (2.70, y(2.70, .245)), (2.70, rail(2.70) - .115), (1.38, rail(1.38) - .115)])
            under = lambda x: top - .33 if level == 0 else float(np.interp(x, [1.40, WELL_X], [LAND - .34, BOAT - FASCIA])) - .16
            frame_panel(g, [(1.25, LAND + level + .755), (1.34, LAND + level + .755), (2.70, rail(2.70) + .135), (2.70, under(2.70)), (1.40, under(1.40)), (1.25, under(1.25))]
                        if level else [(1.34, LAND + .755), (2.70, rail(2.70) + .135), (2.70, under(0)), (1.34, under(0))])
        plain_pilaster(g, 1.005, LAND + .67, top - .262, .20, .05)
        plain_pilaster(g, 1.005, LAND, LAND + .672, .20, .05)
        plain_pilaster(g, RAIL_X, BOAT, top - .262, .24, .05)
        tall_panel(g, 3.27, 5.17, BOAT + .24, BOAT + .635)
        tall_panel(g, 3.27, 5.17, BOAT + .875, top - .33)
        top_band(f if s > 0 else f, *((.92, HALF_W) if s > 0 else (-HALF_W, -.92)), top)
        # A-Deck: the forward ends of the side passages.
        plain_pilaster(g, RAIL_X, 0, BOAT - FASCIA, .24, .06)
        k.run(D_OAK, f, *((3.10, HALF_W) if s > 0 else (-HALF_W, -3.10)), CEIL_A, Kit.CORNICE, up=False)
        oak_door(f, s * 4.25, 0, 1.0, leaves=1)
        # The deck below has a plain panelled wall in place of the clock.
        g = Frame((0, 0, FWD), (s, 0, 0), (0, 0, 1))
        plain_pilaster(g, 1.005, LAND - BOAT, LAND - .36, .20, .05)
    tall_panel(f, -.80, .80, LAND - BOAT + .85, LAND - .50)
    tall_panel(f, -.80, .80, LAND - BOAT + .23, LAND - BOAT + .52)
    k.run(D_OAK, f, -.90, .90, LAND - BOAT, Kit.SKIRTING)
    k.run(D_OAK, f, -.90, .90, LAND - BOAT + .62, [(-.030, 0), (-.026, .018), (0, .030), (.012, .052), (.030, .056), (.040, .040), (.050, 0)])


def boat_deck_walls():
    top = CEIL_B
    pitch = 1.55
    for s in (-1, 1):
        # u runs aft from the forward wall. Bays match the windows of the entrance house.
        f = Frame((s * HALF_W, 0, FWD), (0, 0, 1), (-s, 0, 0))
        length = AFT_B - FWD
        first = -3.1 - FWD
        door_u = -FWD
        bays = [first + pitch * i for i in range(5)]
        lights = [u for i, u in enumerate(bays) if not (s == 1 and i == 2)]
        wall_with_windows(k, f, length, BOAT, top, lights, 3.72, 4.98, .9, mat=OAK)
        for u in lights:
            window(k, f, u, 3.72, 4.98, .9, mat=OAK)
            tall_panel(f, max(.09, u - .59), u + .59, BOAT + .24, 3.58)
        for u in [first + pitch * (i + .5) for i in range(4)]:
            plain_pilaster(f, u, BOAT, top - .13)
        segs = [(0, length)] if s == -1 else [(0, door_u - .72), (door_u + .72, length)]
        for a, b in segs:
            k.run(D_OAK, f, a, b, BOAT, Kit.SKIRTING)
        k.run(D_OAK, f, 0, length, top, Kit.CORNICE, up=False)
        if s == 1:
            oak_door(f, door_u, BOAT, 1.04, 2.1, leaves=1)
            tall_panel(f, door_u - .58, door_u + .58, BOAT + 2.25, top - .19)
    # Aft wall: closed doors to the lounge corridor (est.).
    f = Frame((HALF_W, 0, AFT_B), (-1, 0, 0), (0, 0, -1))
    k.rect(OAK, f, 0, 2 * HALF_W, BOAT, top)
    top_band(f, 0, 2 * HALF_W, top)
    oak_door(f, HALF_W, BOAT)
    for u0, u1 in ((0, HALF_W - 1.2), (HALF_W + 1.2, 2 * HALF_W)):
        k.run(D_OAK, f, u0, u1, BOAT, Kit.SKIRTING)
        w = (u1 - u0) / 3
        for i in range(3):
            tall_panel(f, u0 + w * i + .14, u0 + w * (i + 1) - .14, BOAT + .30, top - .33)
    for u in (HALF_W - 1.2, HALF_W + 1.2):
        plain_pilaster(f, u, BOAT, top - .262, .22)


def a_deck_walls():
    for s in (-1, 1):
        f = Frame((s * HALF_W, 0, FWD), (0, 0, 1), (-s, 0, 0))
        length = AFT_A - FWD
        k.rect(OAK, f, 0, length, 0, CEIL_A)
        k.run(D_OAK, f, 0, length, CEIL_A, Kit.CORNICE, up=False)
        door_u = 8.6
        for a, b, n in ((0, door_u - 1.2, 5), (door_u + 1.2, length, 1)):
            k.run(D_OAK, f, a, b, 0, Kit.SKIRTING)
            w = (b - a) / n
            for i in range(n):
                tall_panel(f, a + w * i + .19, a + w * (i + 1) - .19, .30, CEIL_A - .24)
                if i:
                    plain_pilaster(f, a + w * i, 0, CEIL_A - .13, .18)
        oak_door(f, door_u, 0)
        for u in (door_u - 1.2, door_u + 1.2):
            plain_pilaster(f, u, 0, CEIL_A - .13)
    f = Frame((HALF_W, 0, AFT_A), (-1, 0, 0), (0, 0, -1))
    k.rect(OAK, f, 0, 2 * HALF_W, 0, CEIL_A)
    k.run(D_OAK, f, 0, 2 * HALF_W, CEIL_A, Kit.CORNICE, up=False)
    oak_door(f, HALF_W, 0, 2.0)
    for a in (0, HALF_W + 1.25):
        w = (HALF_W - 1.25) / 3
        k.run(D_OAK, f, a, a + 3 * w, 0, Kit.SKIRTING)
        for i in range(3):
            tall_panel(f, a + w * i + .17, a + w * (i + 1) - .17, .30, CEIL_A - .24)
    for u in (HALF_W - 1.25, HALF_W + 1.25):
        plain_pilaster(f, u, 0, CEIL_A - .13)
    # The well down to B-Deck, closed at the lower floor.
    x, aft = WELL_X + .14, 1.30
    for s in (-1, 1):
        f = Frame((s * x, 0, FWD), (0, 0, 1), (-s, 0, 0))
        k.rect(OAK, f, 0, aft - FWD, -BOAT, -FASCIA + .02)
        for u0, u1 in ((1.62, 3.28), (3.48, 5.14)):
            tall_panel(f, u0, u1, -BOAT + .26, -FASCIA - .14)
        k.run(D_OAK, f, 0, aft - FWD, -BOAT, Kit.SKIRTING)
    k.poly(TILE, [V(-x, -BOAT, FWD), V(x, -BOAT, FWD), V(x, -BOAT, aft), V(-x, -BOAT, aft)], UP, grain=(0, 0, 1), scale=STAR, jitter=False)
    k.poly(WHITE, [V(-x, -.30, FOOT_EDGE + .2), V(x, -.30, FOOT_EDGE + .2), V(x, -.30, aft), V(-x, -.30, aft)], (0, -1, 0))
    k.rect(OAK, Frame((-x, 0, aft), (1, 0, 0), (0, 0, -1)), 0, 2 * x, -BOAT, -.2)


# --- The clock ------------------------------------------------------------------------------

def clock():
    """Honour and Glory Crowning Time, in its arched oak surround. Heights are above the landing."""
    f = Frame((0, LAND, FWD), (1, 0, 0), (0, 0, 1))
    run = lambda u0, u1, v, prof, d=0.0: k.run(D_OAK, f, u0, u1, v, prof, d)
    bar = lambda u, v0, v1, w, d, bevel=.006, d0=0.0: k.box(D_OAK, f.at(u, (v0 + v1) / 2, (d0 + d) / 2), (w, v1 - v0, d - d0), bevel, step=.4)
    # Panelled base under the chair rail.
    bar(0, 0, .60, 1.62, .075)
    g = Frame(f.at(0, 0, .075), f.u, f.n)
    k.run(D_OAK, g, -.81, .81, 0, Kit.SKIRTING)
    k.rect(OAK, g, -.80, .80, .10, .60, .001)            # takes the light, which the block's hidden corners cannot
    tall_panel(g, -.70, .70, .225, .525)
    bar(0, .595, .625, 1.70, .115, .010)
    bar(0, .625, .645, 1.66, .095, .006)
    # Plinth with its stepped shoulders and a festoon.
    bar(0, .645, .79, 1.02, .070)
    bar(0, .782, .800, .98, .082, .006)
    for s in (-1, 1):
        k.lathe(D_OAK, f.at(s * .52, .700, 0), [(.052, 0), (.052, .060), (.044, .068), (.001, .069)], 20, f.n)
        bar(s * .535, .645, .688, .10, .062)
    on_wall(k, D_OAK, carved["festoon"], f, 0, .772, .068, 1, .86, .75)
    # Griffins under the sill.
    on_wall(k, D_OAK, carved["griffins"], f, 0, .800, .004, .83, .86, 1)
    bar(0, .998, 1.026, .90, .105, .008)
    bar(0, 1.026, 1.090, .86, .085)
    bar(0, 1.090, 1.116, .90, .112, .009)
    bar(0, 1.116, 1.140, .93, .122, .009)
    for i in range(44):
        k.ball(D_OAK, f.at(-.43 + .86 * i / 43, 1.080, .086), .0075, 5)
    # Frame round the relief.
    w, lo, hi = .3925, 1.20, 2.26
    bar(0, 1.140, lo - .002, .89, .050)
    bar(0, hi + .002, 2.31, .89, .050)
    for s in (-1, 1):
        bar(s * (w + .0275), lo - .01, hi + .01, .053, .050)
    k.sweep(D_OAK, [f.at(-w, lo), f.at(w, lo), f.at(w, hi), f.at(-w, hi)], [(-.004, 0), (-.004, .058), (.004, .070), (.016, .072), (.024, .062), (.032, .050), (.032, 0)], f.n, True, step=.4)
    k.sweep(D_OAK, [f.at(-w - .05, lo - .055), f.at(w + .05, lo - .055), f.at(w + .05, hi + .045), f.at(-w - .05, hi + .045)],
            [(-.010, .048), (-.008, .060), (.002, .064), (.010, .056), (.012, 0), (-.010, 0)], f.n, True, step=.4)
    on_wall(k, D_OAK, carved["relief"], f, 0, lo, .004)
    k.lathe(D_OAK, f.at(.124, 1.315, .0072), [(.048, 0), (.046, .001), (.030, .0015), (.001, .0015)], 16, f.n)   # lit ground in the wreath
    # Dial, a gilt bezel and black hours. The hands are live: see ship_clock.gd.
    c = (.005, lo + .665)
    k.lathe(GILT, f.at(*c, .088), [(.146, -.02), (.148, .004), (.142, .012), (.136, .014), (.130, .012), (.127, .006), (.127, -.02)], 56, f.n)
    k.lathe(DIAL, f.at(*c, .0935), [(.1275, 0), (.1275, .002), (.001, .0025)], 56, f.n)
    k.lathe(GILT, f.at(*c, .0957), [(.044, 0), (.044, .0010), (.036, .0014), (.001, .0016)], 40, f.n)
    for i in range(60):
        a = i * math.tau / 60
        r0, wide = (.1170, .0015) if i % 5 else (.1145, .0030)
        d = V(math.sin(a), math.cos(a), 0)
        side = V(d.y, -d.x, 0)
        q0 = f.at(*c, .0966)
        q = [q0 + d * r0 - side * wide / 2, q0 + d * r0 + side * wide / 2, q0 + d * .1215 + side * wide / 2, q0 + d * .1215 - side * wide / 2]
        k._store(k.detail, INK, q, [(0, 1, 2, 3)], [[(0, 0)] * 4])
    for r in (.1140, .1222):
        k.tube(INK, [f.at(c[0] + r * math.cos(a), c[1] + r * math.sin(a), .0962) for a in [i * math.tau / 72 for i in range(72)]], .0006, 4, True)
    for i, num in enumerate("XII I II III IIII V VI VII VIII IX X XI".split()):
        a = i * math.tau / 12
        k.letters(INK, num, f.at(c[0] + .0900 * math.sin(a), c[1] + .0900 * math.cos(a), .0964), (math.cos(a), -math.sin(a), 0), (math.sin(a), math.cos(a), 0), .034, .0005)
    # Frieze and cornice over the relief.
    bar(0, 2.31, 2.465, .92, .062)
    run(-.46, .46, 2.315, [(0, 0), (0, .072), (.010, .078), (.018, .066), (.018, 0)])
    lay_run(carved["frieze"], .30, f, -.45, .45, 2.374, .061, 1.15)
    for i in range(31):
        bar(-.450 + .030 * i, 2.428, 2.452, .018, .092, .003)
    bar(0, 2.452, 2.468, .98, .098, .005)
    lay_run(carved["eggs"], .045, f, -.49, .49, 2.488, .092, 1.0)
    bar(0, 2.468, 2.508, .95, .092, .004)
    run(-.51, .51, 2.506, [(0, 0), (0, .108), (.012, .124), (.026, .130), (.040, .134), (.054, .134), (.054, 0)])
    # The arch, on piers.
    r0, r1, spring = .552, .735, 2.56
    arc = lambda r, d=0.0, n=44: [f.at(r * math.cos(a), spring + r * math.sin(a), d) for a in [i * math.pi / n for i in range(n + 1)]]
    prof = [(-.0915, 0), (-.0915, .050), (-.084, .062), (-.074, .062), (-.066, .050), (-.058, .046), (.026, .046), (.036, .056), (.050, .070), (.066, .076), (.080, .070), (.0915, .052), (.0915, 0)]
    mid = (r0 + r1) / 2
    k.sweep(D_OAK, arc(mid), [(-a, b) for a, b in prof] if V(-1, 0, 0).cross(f.n).y < 0 else prof, f.n)
    for i in range(1, 96):
        a = i * math.pi / 96
        k.ball(D_OAK, f.at((r1 - .034) * math.cos(a), spring + (r1 - .034) * math.sin(a), .072), .0085, 5)
    on_wall(k, D_OAK, carved["lunette"], f, 0, spring + .002, -.001)
    for s in (-1, 1):
        x = s * .650
        bar(x, .645, 2.362, .165, .066)
        for a, b, more, d in ((.645, .690, .050, .092), (.690, .712, .030, .082), (.712, .728, .014, .074), (2.340, 2.362, .022, .078)):
            bar(x, a, b, .165 + more, d)
        for q in (-1, 1):                                # sunk face
            k.sweep(D_OAK, [f.at(x + q * .058, .77, .066), f.at(x + q * .058, 2.30, .066)], [(-.006, 0), (-.004, .005), (.004, .005), (.006, 0)], f.n, step=.4)
        on_wall(k, D_OAK, carved["pier_capital"], f, x, 2.360, .004, 1, 1, 1.12)
        drop_x = s * .505
        on_wall(k, D_OAK, carved["side_drop"], f, drop_x, 2.430, -.002, 1.05, .995, 1)
        on_wall(k, D_OAK, carved["spandrel"], f, 0, spring, -.001, mirror=s < 0)
    # Keystone.
    on_wall(k, D_OAK, carved["key"], f, 0, 3.352, .040, 1, .92, .9)
    bar(0, 3.345, 3.372, .200, .150, .006)
    run(-.92, .92, CEIL_B - LAND, [(-a, b) for a, b in Kit.CORNICE])


def lay_run(shape, length, f, u0, u1, v, d, sv=1.0):
    n = max(1, round((u1 - u0) / length))
    size = (u1 - u0) / n / length
    for i in range(n):
        on_wall(k, D_OAK, shape, f, u0 + (u1 - u0) * i / n, v, d, size, sv)


# --- The cherub -------------------------------------------------------------------------------

def pedestal(p, h=1.0, w=.40):
    """Oak pedestal with canted corners and fruit on its faces."""
    x, y, z = p
    c = .085

    def ring(half, cut):
        e = half - cut
        return [(half, -e), (half, e), (e, half), (-e, half), (-half, e), (-half, -e), (-e, -half), (e, -half)]

    def block(v0, v1, half, cut, bevel=.008):
        rows = [(v0, half - bevel), (v0 + bevel, half), (v1 - bevel, half), (v1, half - bevel)]
        k._loft(D_OAK, [[V(x + a, y + v, z + b) for a, b in ring(q, cut)] for v, q in rows], True, False)

    a = w / 2
    block(0, .115, a + .050, c + .012)
    block(.115, .140, a + .034, c + .010)
    block(.140, .165, a + .016, c + .006)
    k._loft(D_OAK, [[V(x + q, y + v, z + b) for q, b in ring(a, c)] for v in (.16, .4, .65, h - .10)], True, False)
    block(h - .165, h - .145, a + .012, c + .004)
    block(h - .100, h - .075, a + .014, c + .005)
    block(h - .075, h - .045, a + .034, c + .010)
    block(h - .045, h, a + .056, c + .014)
    for q in range(4):
        m = Matrix.Rotation(q * math.pi / 2, 3, "Y")
        g = Frame(V(x, y, z) + m @ V(0, 0, a), m @ V(1, 0, 0), m @ V(0, 0, 1))
        drop(k, g, .170, .215, h - .195, {"drop": carved["fine_drop"]})
        m = Matrix.Rotation(q * math.pi / 2 + math.pi / 4, 3, "Y")
        g = Frame(V(x, y, z) + m @ V(0, 0, (2 * a - c) / math.sqrt(2)), m @ V(1, 0, 0), m @ V(0, 0, 1))
        k.sweep(D_OAK, [g.at(-.030, .215), g.at(.030, .215), g.at(.030, h - .195), g.at(-.030, h - .195)], [(-.006, 0), (-.005, .005), (.005, .005), (.006, 0)], g.n, True, step=.5)


CHERUB = 1.0                # metres from the soles to the crown (est.: scaled from the pedestal)


def bronze(p):
    """Bronze cherub that lifts a flame of pressed glass. See cherub.py."""
    base = V(p)
    stand(k, BRONZE, carved["cherub"], base, CHERUB)
    lay(k, "Lamp_Flame", carved["flame"], lambda q: np.array(p, float) + q * CHERUB, layer=k.plain)
    return base + V(*carved["torch"]) * CHERUB


# --- Dome, columns, lamps and furniture ------------------------------------------------------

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
    ring = angle + angle[:1]
    ribbon(WHITE, [ell(a) for a in ring], [ell(a, y=drum) for a in ring], lambda p: V(-p.x, 0, -p.z))
    path = [ell(a) for a in angle]
    # From below: a carved oak ring, then white mouldings, a band of leaves and dentils up to the glass.
    k.sweep(D_OAK, path, [(-.300, .01), (-.300, -.030), (-.285, -.050), (-.262, -.056), (-.250, -.100), (-.232, -.118), (-.070, -.118), (-.052, -.150), (-.026, -.160), (.000, -.150), (.012, -.120), (.012, .010)], UP, True)
    under = [V(DOME_A * math.cos(a) + .15 * math.cos(a), CEIL_B - .117, DOME_B * math.sin(a) + .15 * math.sin(a)) for a in angle]
    lens = np.r_[0, np.cumsum([(under[(i + 1) % n] - under[i]).length for i in range(n)])]
    loop = np.array([tuple(p) for p in under + under[:1]])
    count = round(lens[-1] / .40)
    for i in range(count):                               # leaves on the underside of the oak ring

        def bend(q, i=i):
            s = (lens[-1] * (i + q[:, 0] / .40) / count) % lens[-1]
            x, z = np.interp(s, lens, loop[:, 0]), np.interp(s, lens, loop[:, 2])
            a = np.arctan2(z / DOME_B, x / DOME_A)
            return np.stack([x + np.cos(a) * q[:, 1] * 1.15, loop[0, 1] - q[:, 2] * .8, z + np.sin(a) * q[:, 1] * 1.15], 1)

        lay(k, D_OAK, carved["beam"], bend, True)
    white = [(.0, .00), (.030, .010), (.040, .035), (.022, .050), (.022, .098), (.036, .104), (.040, .118), (.052, .124), (.052, .168), (.070, .176), (.070, .196), (.060, .200), (.060, .232),
             (.082, .238), (.100, .262), (.112, .285), (.112, .322), (.090, .345), (-.02, .345), (-.02, .0)]
    k.sweep(D_WHITE, path, white, UP, True)
    for i in range(150):
        a = i * math.tau / 150
        t = V(-DOME_A * math.sin(a), 0, DOME_B * math.cos(a)).normalized()
        turn = Matrix((t, UP, t.cross(UP))).transposed()
        k.box(D_WHITE, ell(a) + t.cross(UP) * -.070 * (1 if t.cross(UP).dot(ell(a, y=0)) > 0 else -1) + UP * .216, (.066, .034, .040), .004, turn)
        if i % 2 == 0:
            k.ball(D_WHITE, ell(a + .02) + t.cross(UP) * -.026 * (1 if t.cross(UP).dot(ell(a, y=0)) > 0 else -1) + UP * .074, .017, 5, (1.2, 1, 1.2))
    # Glass vault, just under the exterior dome.
    rise = 1.62
    surf = lambda a, p, off=0: V((DOME_A - .1 + off) * math.cos(a) * math.cos(p), drum + (rise + off) * math.sin(p), (DOME_B - .1 + off) * math.sin(a) * math.cos(p))
    levels = [i * math.pi / 2 / 12 for i in range(12)] + [math.pi / 2 - .06]
    k._loft(GLASS, [[surf(a, p, .015) for a in angle[::2]] for p in levels], True, False, k.plain, caps=False)
    dome_pattern(surf)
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


def dome_pattern(surf):
    """Leading of the dome: medallion bays and narrow garland bays by turns, over a stepped line."""
    bays = 24
    wide = math.tau / bays

    def lead(a0, pts, r=.0085, closed=False, sides=4):
        """pts: (across the bay from -1 to 1, height as an angle). r may be a list."""
        k.tube(IRON, [surf(a0 + wide / 2 * x, p) for x, p in pts], r, sides, closed)

    curve = lambda cx, cp, rx, rp, n: [(cx + rx * math.cos(t), cp + rp * math.sin(t)) for t in [i * math.tau / n for i in range(n)]]
    straight = lambda x0, p0, x1, p1, n=3: [(x0 + (x1 - x0) * i / n, p0 + (p1 - p0) * i / n) for i in range(n + 1)]
    top = 1.06
    for i in range(bays):
        rib = wide * i
        k.tube(IRON, [surf(rib, top * j / 9 + .012) for j in range(10)], .019, 5)
        a = rib + wide / 2
        # Stepped line along the foot, notched at the ribs.
        for s in (-1, 1):
            lead(a, [(s * .97, .075), (s * .72, .075), (s * .72, .112), (s * .54, .112)] + ([(s * .54, .135)] if i % 2 else []))
        if i % 2:                                        # garland bay: a ring, a stem and hanging husks
            lead(a, curve(0, .135, .30, .055, 16), .010, True)
            lead(a, [(s * x, .135) for s in (1,) for x in (.54, .30)])
            lead(a, [(-.54, .135), (-.30, .135)])
            lead(a, straight(0, .190, 0, .400))
            for j in range(9):
                p, q = .400 + .046 * j, .16 + .020 * j
                for s in (-1, 1):
                    lead(a, [(0, p), (s * q * .7, p + .012), (s * q, p + .036)], [.016, .013, .004])
            lead(a, straight(0, .400, 0, .86, 5), .007)
            for s in (-1, 1):
                lead(a, smooth([(0, .86), (s * .30, .885), (s * .62, .885), (s * .97, .92)], 4), .010)
        else:
            oval = i % 4 == 0
            lead(a, [(-.54, .112), (.54, .112)])
            lead(a, straight(0, .112, 0, .235))
            if oval:
                lead(a, curve(0, .46, .60, .215, 26), .010, True)
            else:                                        # cartouche with hollow corners
                x, p0, p1, cx, cp = .60, .255, .665, .15, .045
                lead(a, [(-x + cx, p0), (x - cx, p0), (x - cx, p0 + cp), (x, p0 + cp), (x, p1 - cp), (x - cx, p1 - cp), (x - cx, p1), (-x + cx, p1), (-x + cx, p1 - cp), (-x, p1 - cp), (-x, p0 + cp), (-x + cx, p0 + cp)], .010, True)
            for s in (-1, 1):                            # small rings tie it to the ribs
                lead(a, curve(s * .79, .46, .15, .028, 10), .008, True)
            for q, p in ((1, .170), (1, .690)):
                k.ball(GILT, surf(a, p, -.006), .020, 6)
            lead(a, straight(0, .675, 0, .86))
            for s in (-1, 1):
                lead(a, smooth([(0, .86), (s * .30, .835), (s * .66, .850), (s * .97, .92)], 4), .010)
        # Upper zone: a small oval in every second bay.
        if i % 2 == 0:
            lead(a, curve(0, .985, .62, .058, 16), .008, True)
            k.ball(GILT, surf(a, .985, -.006), .016, 6)
    rings = [i * math.tau / 96 for i in range(96)]
    for p, r in ((.020, .030), (.92, .014), (1.06, .024)):
        k.tube(IRON, [surf(a, p) for a in rings], r, 5, True)
    for i in range(12):
        k.tube(IRON, [surf(math.tau * i / 12, 1.06 + (math.pi / 2 - 1.12) * j / 5) for j in range(6)], .013, 5)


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
    """Closes the heads of the flights down to B-Deck."""
    for s in (-1, 1):
        ends = [V(s * (RAIL_X + .06), 0, FWD + .17), V(s * (RAIL_X + .06), 0, TOP_Z - .30)]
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
        centres = [-3.1 + w * i for i in range(5) if not (s == 1 and i == 2)]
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


def galleries():
    """Balustrades, pedestals and columns round the well, on both decks."""
    beam_low = CEIL_B - BEAM
    for s in (-1, 1):
        # Boat Deck. The line runs forward, as the rails of the stairs do.
        for a, b in zip(COLUMNS[::-1], COLUMNS[-2::-1]):
            line = Rail([(s * RAIL_X, BOAT, a), (s * RAIL_X, BOAT, b)])
            balustrade(k, line, .13, line.length - .13, [], carved)
        for z in COLUMNS:
            pier(k, (s * RAIL_X, BOAT, z), .27, .955, carved, (0, 90, 180, 270) if z != TOP_Z else (90, 270, 0))
            shaft(k, s * RAIL_X, z, BOAT + .953, beam_low + .004, carved)
        for z in COLUMNS[1:]:                            # brackets under the posts
            g = Frame((s * (WELL_X - .044), BOAT, z), (0, 0, s), (-s, 0, 0))
            on_wall(k, D_OAK, carved["console"], g, 0, -.020, 0, 1.05, 1.02, 1)
        urn_z = WELL_Z + .11
        line = Rail([(s * RAIL_X, BOAT, WELL_Z + .02), (s * (URN_X + .02), BOAT, urn_z)])
        balustrade(k, line, .13, line.length - .10, [], carved)
        pier(k, (s * (URN_X + .02), BOAT, urn_z), .20, 1.02, carved, urn=True)
        # Oak beam from the clock's wall to the aft wall, over the columns.
        beam = [(-.15, 0), (-.15, -.052), (-.128, -.070), (-.128, -.225), (-.146, -.240), (-.146, -BEAM), (.146, -BEAM), (.146, -.240), (.128, -.225), (.128, -.070), (.15, -.052), (.15, 0)]
        k.sweep(D_OAK, [V(s * RAIL_X, CEIL_B, FWD), V(s * RAIL_X, CEIL_B, AFT_B)], beam, UP, step=.5)
        line = Rail([(s * RAIL_X, CEIL_B, AFT_B - .02), (s * RAIL_X, CEIL_B, FWD + .02)])
        leaves(k, line, carved["beam"], .40, 0, line.length, -.148, .126)

        # A-Deck: a pair of columns beside the foot of the stairs, then a rail forward to the rope.
        low = CEIL_A - (FASCIA - (BOAT - CEIL_A))
        near, far = .10, -.35
        for z in (near, far, TOP_Z):
            pier(k, (s * RAIL_X, 0, z), .27, .955, carved, (0, 90, 270) if z != far else (90, 270))
            shaft(k, s * RAIL_X, z, .953, BOAT - FASCIA + .004, carved)
        line = Rail([(s * RAIL_X, 0, far), (s * RAIL_X, 0, TOP_Z)])
        balustrade(k, line, .13, line.length - .13, [], carved)
        line = Rail([(s * spread(NEWEL_Z), 0, NEWEL_Z), (s * RAIL_X, 0, NEWEL_Z)])
        balustrade(k, line, .10, line.length - .13, [], carved, swag=False)
        line = Rail([(s * RAIL_X, 0, near), (s * RAIL_X, 0, far)])
        balustrade(k, line, .13, line.length - .13, [], carved, swag=False)
        for z, y1 in ((WELL_Z, BOAT - FASCIA), (5.24, CEIL_A - .10)):
            pier(k, (s * RAIL_X, 0, z), .27, .955, carved)
            shaft(k, s * RAIL_X, z, .953, y1 + .004, carved)
    line = Rail([(x * (1 + .02 / URN_X), BOAT, z + .07) for x, z in bow(n=48)])
    balustrade(k, line, .10, line.length - .10, [], carved)


def build():
    """Everything but the light. Returns the lamps."""
    sculpt_all()
    floors()
    stairs(0, True)
    stairs(-BOAT, False)
    forward_wall()
    boat_deck_walls()
    a_deck_walls()
    clock()
    crown = dome()
    galleries()
    pedestal((0, RISE, CHERUB_Z))
    flame = bronze((0, RISE + 1.0, CHERUB_Z))

    lamps = []
    for s in (-1, 1):
        for x, y, z in ((s * 4.28, CEIL_A, -3.2), (s * 4.28, CEIL_A, -1.57), (s * 4.28, CEIL_A, .13), (s * 4.28, CEIL_A, 2.5), (s * 1.5, CEIL_A, 2.75),
                        (s * 4.28, CEIL_A, 4.33), (s * 1.5, CEIL_A, 4.33), (s * 4.28, CEIL_A, 6.1), (s * 1.5, CEIL_A, 6.1),
                        (s * 4.28, CEIL_B, -3.34), (s * 4.28, CEIL_B, -.70), (s * 4.28, CEIL_B, 1.94)):
            bowl_light(x, y, z)
            lamps.append(((x, y - .16, z), 50 if y < 3 else 44, .1))
        settee(k, s * 4.98, 2.35, -s)
        palm(s * 4.75, 6.45)
        palm(s * 4.85, .75)
    bowl_light(0, LAND - .34, -3.25)
    lamps.append(((0, LAND - .50, -3.25), 80, .1))
    lamps.append(((0, crown - .8, 0), 420, .3))
    lamps.append((tuple(flame), 45, .05))
    rope()
    shadow_shell()
    return lamps


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    floor_texture()
    lamps = build()
    reflect = {"Room_Oak": .30, "Room_White": .82, "Room_Tile": .62, "Room_TileBand": .10, "Room_StairLino": .45, "Room_Iron": .08, "Room_Gilt": .5, "Room_Velvet": .08,
               "Room_Bronze": .15, "Room_Leaf": .15, "Blocker": .05, "Outer_Teak": .3, "Outer_White": .6, "Room_DarkGlass": .03}
    finish(k, "grand_staircase", {GLASS: 3.4, PANE: 3.0}, (lamps, {GLASS: .55, BULB: 0, "Lamp_Flame": 0}), reflect,
           scale=(.62, .62))


if __name__ == "__main__":
    main()
