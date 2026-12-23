"""Build and light the second-class library, C-Deck aft, and the promenade round it.

Local origin: ship (0, 9.5, 75), floor level at the centre of the room. -Z is
the bow and +X is starboard. The visitor enters by the forward door at X = 5.5.

Documented for Titanic (The Shipbuilder, 1911): 40 x 58 ft, carved sycamore
  panelling over a mahogany dado, side windows in pairs, large bookcase at the
  forward end, Wilton carpet. Its Fig. 116 shows one pair of windows: the slim
  column between the lights, two-by-three panes, the eared egg-and-dart frame,
  the carved spray above and the two raised mahogany panels below.
Documented on Olympic (Bedford Lemere G10777 and the colour print of the room):
  coffered white ceiling with close cross-beams over deep lengthwise girders,
  fluted columns on panelled mahogany pedestals, small globes on white roses,
  quartered veneers between the windows, glazed doors, a bookcase with cupboards
  below and a scrolled pediment, and a russet carpet of small scrolling leaves.
Scaled: window and dado heights, from Fig. 116; the step in the side walls, from
  the 1911 plan.
Reconstruction: number and spacing of windows, columns, beams and lamps.
Estimate: ceiling height (2.75 m), all colours, the promenade's fittings and
  screen, the sizes of the bookcase and what lies behind the doors.

  lockf -k /tmp/titanic-m2c.lock blender --background --factory-startup \
      --python-exit-code 1 --python tools/blender/build_second_class_library.py [-- --quick]

structure() builds the room. furniture() places the pieces in parts_library.py,
which labels its own evidence. Add -- --colliders to list the furniture's
collider boxes for the scene without baking.
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import parts_library
from interior_kit import UP, Frame, Kit, V
from interior_light import ROOT, finish
from interior_parts import BRASS, GLOBE, PANE, REFLECT, beam, block, column, floor, globe_lamp, pilaster, sheet, spiral

HX, HX_AFT = 8.85, 7.25                 # half widths, forward and aft of the step
FWD, STEP, AFT = -6.1, 2.6, 6.1
CEIL, BEAM_LOW, GIRDER_LOW = 2.75, 2.60, 2.50
DADO, CORNICE = .92, 2.46
SILL, HEAD, HALF = 1.08, 2.10, .79      # one opening holds a pair of lights
WALL = .24
SCREEN, DECKHEAD = 13.7, 2.65           # promenade: inner face of the ship's side
PORTS = [-5.1 + 1.7 * i for i in range(7)]
GIRDERS, COLUMNS_Z = (-3.6, 3.6), (-3.2, 0, 3.2)
BEAMS = [FWD + .87 * i for i in range(1, 11)] + [STEP + .875 * i for i in range(1, 4)]
CELLS_FWD = [0, 1.8, 3.6, 5.35, 7.1, HX]
CELLS_AFT = [0, 1.8, 3.6, 5.42, HX_AFT]
# Globes sit in the middle of a coffer, staggered from row to row so that none stays dark.
LAMPS = [(s * x, z) for z, pair in ((-4.795, (2.7, 6.225)), (-3.055, (.9, 4.475)), (-1.315, (2.7, 6.225)), (.425, (.9, 4.475)),
                                    (2.165, (2.7, 6.225)), (3.9125, (.9, 4.51)), (5.6625, (2.7, 6.335))) for x in pair for s in (-1, 1)]
DECK_LAMPS = [(s * 11.3, z) for s in (-1, 1) for z in (-3.925, -.445, 3.9)]

SYC, MAH, WHITE, TEAK, CARPET = "Room_Sycamore", "Room_Mahogany", "Room_White", "Room_Teak", "Room_Wilton"
D_SYC, D_MAH, D_WHITE, D_TEAK = "RoomV_Sycamore", "RoomV_Mahogany", "RoomV_White", "RoomV_Teak"
CEILING, D_CEILING = "Room_CeilingWhite", "RoomV_CeilingWhite"
STAIR = "Stair_Glass"
# Light sources for the bake only. Real glass is clear in every pass.
SOFT, SKY = "DaySoft", "DaySky"

# Room outline, walked so that u runs along each wall and n faces the room.
CORNERS = [(-HX, FWD), (HX, FWD), (HX, STEP), (HX_AFT, STEP), (HX_AFT, AFT), (-HX_AFT, AFT), (-HX_AFT, STEP), (-HX, STEP)]
NAMES = ["fwd", "stbd", "stbd_step", "stbd_aft", "aft", "port_aft", "port_step", "port"]
WALLS, START, _s = {}, {}, 0.0
for _i, _name in enumerate(NAMES):
    _a, _b = V(CORNERS[_i][0], 0, CORNERS[_i][1]), V(CORNERS[(_i + 1) % 8][0], 0, CORNERS[(_i + 1) % 8][1])
    _t = (_b - _a).normalized()
    WALLS[_name] = (Frame(_a, _t, _t.cross(UP)), (_b - _a).length)
    START[_name], _s = _s, _s + (_b - _a).length
AROUND = _s
WINDOWS = {"stbd": (1.5, 4.35, 7.2), "stbd_aft": (1.75,), "port_aft": (1.75,), "port": (1.5, 4.35, 7.2)}
DOORS = {"fwd": 5.5 + HX, "aft": HX_AFT}
CASE_HALF = 2.60                        # half the bookcase's width
DOOR_HALF = .575                        # to the outside of the casing


# --- Texture ---------------------------------------------------------------------------

def carpet_texture(n=2048, metres=4.0, seed=1911):
    """Close scrolling leaves in browns, after the Olympic photographs. No two scrolls
    match within one repeat, so none can be picked out across the empty floor."""
    rng = np.random.default_rng(seed)
    hexed = lambda c: np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    px = np.ones((n, n, 3)) * hexed("4e2e20")
    ppm = n / metres

    def stamp(x, y, angle, length, wide, colour, rib):
        half = int(length * ppm) + 3
        ix, iy = int(round(x * ppm)), int(round(y * ppm))
        gx, gy = np.meshgrid(np.arange(-half, half + 1), np.arange(-half, half + 1))
        dx, dy = (gx + ix) / ppm - x, (gy + iy) / ppm - y
        c, s = math.cos(angle), math.sin(angle)
        u, v = dx * c + dy * s, dy * c - dx * s
        t = np.clip(u / length, 0, 1)
        v = v - .16 * length * t * t                          # curled tip
        edge = wide * np.sin(np.pi * t ** .75) - np.abs(v)
        mask = np.clip(np.where((u > 0) & (u < length), edge, -1) * ppm + .5, 0, 1)[..., None]
        vein = (np.clip((.0011 - np.abs(v)) * ppm + .5, 0, 1) * (t > .08) * (t < .85))[..., None]
        rows, cols = (gy + iy) % n, (gx + ix) % n
        px[rows, cols] = (px[rows, cols] * (1 - mask) + colour * mask) * (1 - vein * mask) + rib * vein * mask

    tan, brown, rust, green = hexed("6a4b36"), hexed("5e3f2e"), hexed("653c2c"), hexed("534533")
    cells = 23
    for tier in range(2):                                     # quiet undergrowth, then the scrolls
        for i in range(cells):
            for j in range(cells):
                x = (i + .5 * (j % 2) + rng.uniform(-.24, .24) + .5 * tier) * metres / cells
                y = (j + rng.uniform(-.24, .24) + .5 * tier) * metres / cells
                a, turn = rng.uniform(0, math.tau), rng.choice((-1, 1)) * rng.uniform(13, 21)
                length = .165 if tier else .135
                steps = 11 if tier else 7
                for q in range(steps):
                    ds = length * 1.7 / steps
                    a += turn * ds * (.45 + 1.1 * q / steps)
                    x, y = x + math.cos(a) * ds, y + math.sin(a) * ds
                    size = (.066 if tier else .052) * (1 - .45 * q / steps)
                    tone = (brown if rng.random() < .75 else green) if not tier else (tan if rng.random() < .72 else rust)
                    shade = tone * rng.uniform(.88, 1.10)
                    for side in (-1, 1):
                        stamp(x, y, a + side * .60, size, size * .22, shade, shade * .68)
                if tier:
                    for q in range(5):
                        stamp(x, y, a + q * math.tau / 5, .024, .0075, rust * 1.08, tan)
    y, x = np.mgrid[0:n, 0:n] / n * (metres / .0125) * math.tau
    grain = np.random.default_rng(seed + 1).normal(0, 1, (n, n))
    px *= (1 + .05 * np.sin(x) * np.sin(y) + .035 * grain)[..., None]
    img = bpy.data.images.new("library_wilton", n, n, alpha=False)
    out = np.ones((n, n, 4), np.float32)
    out[..., :3] = np.clip(px, 0, 1)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(ROOT, "textures", "library_wilton.png")
    img.file_format = "PNG"
    img.save()
    linear = np.where(px < .04, px / 12.92, ((np.clip(px, 0, 1) + .055) / 1.055) ** 2.4)
    print(f"[second_class_library] carpet reflectance {linear.mean():.3f}")


# --- Small carving ---------------------------------------------------------------------

def leaf(k, mat, f, u, v, d, angle, length, wide, rise=.012):
    """Low carved leaf lying on a wall, 10 triangles."""
    t = f.u * math.cos(angle) + f.v * math.sin(angle)
    s, p = f.n.cross(t), f.at(u, v, d)
    at = lambda a, b, c: p + t * a * length + s * b * wide + f.n * c
    pts = [at(0, 0, .003), at(.32, -.9, .003), at(.70, -.62, .003), at(1, 0, .004), at(.70, .62, .003), at(.32, .9, .003),
           at(.32, 0, rise), at(.70, 0, rise * .8)]
    faces = [(0, 1, 6), (0, 6, 5), (1, 2, 7, 6), (5, 6, 7, 4), (2, 3, 7), (4, 7, 3)]
    k._store(k.detail, mat, pts, faces, [[(0, 0)] * len(q) for q in faces], True)


def spray(k, mat, f, u, v, reach, height=.045, d=0.0, n=9):
    """Two carved branches springing from a rosette, as over the windows in Fig. 116."""
    for s in (-1, 1):
        curve = [(u + s * reach * t, v + height * math.sin(t * math.pi * 1.35) * (1 - .25 * t)) for t in [i / 10 for i in range(11)]]
        k.tube(mat, [f.at(a, b, d + .005) for a, b in curve], [.0055 - .0003 * i for i in range(11)], 5)
        for i in range(n):
            q = .10 + .86 * i / (n - 1)
            a, b = u + s * reach * q, v + height * math.sin(q * math.pi * 1.35) * (1 - .25 * q)
            slope = height * math.cos(q * math.pi * 1.35) * math.pi * 1.35 / reach
            for side in (-1, 1):
                ang = math.atan(slope) + side * .62
                leaf(k, mat, f, a, b, d, ang if s > 0 else math.pi - ang, .068 * (1 - .40 * q), .013)
            if i % 3 == 1:
                k.ball(mat, f.at(a, b + .020, d + .007), .008, 6)
        leaf(k, mat, f, *curve[-1], d, .1 if s > 0 else math.pi - .1, .045, .010)
    for i in range(8):
        leaf(k, mat, f, u, v, d + .003, i * math.tau / 8, .038, .012, .014)
    k.ball(mat, f.at(u, v, d + .012), .012, 8)


def eggs(k, mat, f, path, d, pitch=.050, r=.0125):
    """Egg-and-dart enrichment along a closed ring of (u, v) points."""
    for i, a in enumerate(path):
        b = path[(i + 1) % len(path)]
        n = max(1, round(math.dist(a, b) / pitch))
        for j in range(n):
            t = (j + .5) / n
            k.ball(mat, f.at(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, d), r, 6)


def dentil(k, mat, f, u, v, w, h, d0, d1):
    """Open-backed block, 10 triangles."""
    p = [f.at(a, b, c) for c in (d0, d1) for a, b in ((u - w / 2, v), (u + w / 2, v), (u + w / 2, v + h), (u - w / 2, v + h))]
    faces = [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    k._store(k.detail, mat, p, faces, [[(0, 0)] * 4] * 5)


def reveal(k, mat, f, a, b, lo, hi, d0, d1):
    """The four sides of a rectangular opening, facing its middle."""
    ring = [(a, lo), (b, lo), (b, hi), (a, hi)]
    mid = f.at((a + b) / 2, (lo + hi) / 2, (d0 + d1) / 2)
    for i in range(4):
        p, q = ring[i], ring[(i + 1) % 4]
        quad = [f.at(*p, d0), f.at(*q, d0), f.at(*q, d1), f.at(*p, d1)]
        n = (quad[1] - quad[0]).cross(quad[3] - quad[0])
        k.poly(mat, quad, n if n.dot(mid - quad[0]) > 0 else -n)


# --- Mouldings round the whole room ----------------------------------------------------

def along(s, y):
    """Point at distance s round the walls."""
    s %= AROUND
    name = [n for n in NAMES if START[n] <= s + 1e-9][-1]
    return WALLS[name][0].at(s - START[name], y)


def around(k, mat, y, profile, gaps=()):
    """Run a moulding along every wall with mitred corners. The profile is (out from
    the wall, up). gaps are (wall, u0, u1), where doors or the bookcase stand."""
    corner = [(START[n], V(CORNERS[i][0], y, CORNERS[i][1])) for i, n in enumerate(NAMES)]
    if not gaps:
        k.sweep(mat, [p for _, p in corner], profile, UP, True, .45)
        return
    cuts = sorted((START[w] + a, START[w] + b) for w, a, b in gaps)
    for i, (_, begin) in enumerate(cuts):
        end = cuts[(i + 1) % len(cuts)][0] + (AROUND if i == len(cuts) - 1 else 0)
        turns = [p for lap in (0, AROUND) for s, p in corner if begin + 1e-6 < s + lap < end - 1e-6]
        k.sweep(mat, [along(begin, y)] + turns + [along(end, y)], profile, UP, False, .45)


def wall_shells(k):
    """Flat wall surfaces: mahogany below, sycamore above, white over the cornice."""
    for name, (f, length) in WALLS.items():
        holes = [(u - HALF, u + HALF, SILL, HEAD) for u in WINDOWS.get(name, ())]
        # Pieces lap past each other in the corners and under the mouldings. Edges that
        # only touch leave hairline gaps, which sparkle with the sky behind them.
        a = 0 if name in ("stbd_aft", "port_step") else -.02
        b = length + (0 if name in ("stbd_step", "port_aft") else .02)
        k.rect(MAH, f, a, b, -.02, DADO + .015)
        sheet(k, SYC, f, a, b, DADO, CORNICE + .05, holes)
        k.rect(WHITE, f, a, b, CORNICE + .03, CEIL + .02)
    gaps = [(w, u - DOOR_HALF, u + DOOR_HALF) for w, u in DOORS.items()] + [("fwd", HX - CASE_HALF, HX + CASE_HALF)]
    around(k, D_MAH, 0, [(0, .001), (.034, .001), (.034, .115), (.026, .135), (.010, .150), (0, .155)], gaps)
    around(k, D_MAH, DADO - .035, [(0, 0), (.016, .002), (.026, .014), (.048, .022), (.054, .032), (.050, .046), (.030, .056), (.012, .060), (0, .062)], gaps)
    around(k, D_SYC, CORNICE, [(0, 0), (.012, 0), (.018, .016), (.030, .024), (.030, .058), (.052, .066), (.078, .092), (.086, .108), (.102, .112), (.102, .1395), (0, .1395)])
    for f, length in WALLS.values():
        n = round(length / .072)
        for i in range(n):
            dentil(k, D_SYC, f, length * (i + .5) / n, CORNICE + .030, .036, .026, .028, .046)


# --- Wall bays --------------------------------------------------------------------------

def dado_panel(k, f, u0, u1):
    k.panel(f, u0 + .055, u1 - .055, .215, DADO - .085, MAH)


def bay(k, f, u0, u1, quartered=False):
    """One sycamore panel over one dado panel. quartered sets the veneer in four mirrored leaves."""
    dado_panel(k, f, u0, u1)
    a, b, lo, hi = u0 + .07, u1 - .07, DADO + .10, CORNICE - .09
    k.panel(f, a, b, lo, hi, SYC, field=not quartered)
    if quartered:
        mu, mv = (a + b) / 2, (lo + hi) / 2
        for p, q, su in ((a + .036, mu, 1), (mu, b - .036, -1)):
            for r, t, sv in ((lo + .036, mv, 1), (mv, hi - .036, -1)):
                k.rect(SYC, f, p, q, r, t, .003, grain=f.u * su * sv + UP * 1.5)


def window_pair(k, f, u):
    """Two lights in one carved frame, over two raised mahogany panels."""
    lo, hi = SILL, HEAD
    h = hi - lo
    reveal(k, SYC, f, u - HALF, u + HALF, lo, hi, 0, -.10)
    reveal(k, WHITE, f, u - HALF, u + HALF, lo, hi, -.10, -WALL)
    ring = [(u - HALF, lo), (u + HALF, lo), (u + HALF, hi), (u - HALF, hi)]
    k.sweep(D_SYC, [f.at(a, b) for a, b in ring], [(-.004, -.012), (-.004, .012), (.006, .022), (.020, .022), (.028, .012), (.050, .010), (.050, .0)], f.n, True, .4)
    # Outer moulding with eared upper corners.
    e, w = .93, 1.00
    outer = [(u - e, 1.005), (u + e, 1.005), (u + e, 1.99), (u + w, 1.99), (u + w, 2.255), (u + .74, 2.255), (u + .74, 2.205),
             (u - .74, 2.205), (u - .74, 2.255), (u - w, 2.255), (u - w, 1.99), (u - e, 1.99)]
    k.sweep(D_SYC, [f.at(a, b) for a, b in outer],
            [(-.026, 0), (-.026, .010), (-.018, .018), (.004, .018), (.012, .034), (.026, .042), (.034, .036), (.036, 0)], f.n, True, .45)
    eggs(k, D_SYC, f, [(a - math.copysign(.007, a - u), b + (.007 if b < 1.5 else -.007)) for a, b in outer], .018)
    block(k, D_SYC, f, (u - HALF - .05, u + HALF + .05), (lo - .030, lo + .004), (.002, .052), .008)
    # Frieze: carved spray between two scrolled consoles.
    spray(k, D_SYC, f, u, 2.335, .30)
    for s in (-1, 1):
        c = u + s * .46
        k.sweep(D_SYC, [f.at(a, b) for a, b in spiral(c, 2.400, .034, 1.4, math.pi / 2, s, n=18)], [(-.007, 0), (-.007, .026), (.007, .026), (.007, 0)], f.n)
        k.sweep(D_SYC, [f.at(a, b) for a, b in spiral(c + s * .085, 2.350, .022, 1.3, -math.pi / 2, s, n=16)], [(-.005, 0), (-.005, .018), (.005, .018), (.005, 0)], f.n)
        k.tube(D_SYC, [f.at(c, 2.435, .008), f.at(c + s * .045, 2.405, .010), f.at(c + s * .075, 2.33, .008)], [.007, .008, .005], 6)
        for i in range(4):
            leaf(k, D_SYC, f, c + s * (.10 + .055 * i), 2.335 - .008 * i, 0, 0 if s > 0 else math.pi, .058, .013)
    # Slim column between the lights, on a post that fills the wall's depth.
    block(k, D_SYC, f, (u - .052, u + .052), (lo + .001, hi - .001), (-.15, -.062), .005, .3)
    c = f.at(u, lo, -.012)
    k.box(D_SYC, c + UP * .020, (.096, .036, .096), .005)
    k.lathe(D_SYC, c, [(.044, .038), (.046, .048), (.038, .058), (.041, .066), (.033, .074)] + [(.033 - .0045 * i / 5, .08 + (h - .18) * i / 5, 1) for i in range(6)]
            + [(.0285, h - .094), (.035, h - .086), (.030, h - .078), (.040, h - .052), (.044, h - .044)], 20, flute=(10, .10))
    k.box(D_SYC, c + UP * (h - .022), (.100, .040, .100), .006)
    # Sashes of two by three panes.
    for s in (-1, 1):
        a, b = sorted((u + s * .052, u + s * HALF))
        for q in ((a - .008, a + .042), (b - .042, b + .008)):
            block(k, D_SYC, f, q, (lo - .008, hi + .008), (-.140, -.098), .005, .35)
        for q in ((lo - .008, lo + .052), (hi - .042, hi + .008)):
            block(k, D_SYC, f, (a + .038, b - .038), q, (-.138, -.100), .005, .35)
        mid = (a + b) / 2
        block(k, D_SYC, f, (mid - .010, mid + .010), (lo + .048, hi - .038), (-.132, -.104), .004, .35)
        for i in (1, 2):
            v = lo + .052 + (h - .094) * i / 3
            block(k, D_SYC, f, (a + .038, b - .038), (v - .010, v + .010), (-.131, -.105), .004, .35)
        k.rect(PANE, f, a + .03, b - .03, lo + .03, hi - .03, -.118, layer=k.plain)
        block(k, BRASS, f, (mid - .035, mid + .035), (lo + .012, lo + .026), (-.100, -.090), .003)
    # Daylight for the room, shining inwards only. The promenade has its own.
    k.rect(SOFT, f, u - HALF, u + HALF, lo, hi, -.20, layer=k.bake_only)
    k.rect(WHITE, f, u - HALF, u + HALF, lo, hi, -.21, layer=k.bake_only)
    dado_panel(k, f, u - .97, u)
    dado_panel(k, f, u, u + .97)


def glazed_door(k, f, u):
    """Mahogany door with a glazed upper half, as at the end of the Olympic room.
    The top rail is deep enough for the plaque that door_portal.gd adds."""
    w, h, face = .90, 2.03, .040
    a, b = u - w / 2, u + w / 2
    k.rect(MAH, f, a, b, 0, h, .004)
    for q in ((a, a + .11), (b - .11, b)):
        block(k, D_MAH, f, q, (.004, h), (.002, face), .004, .3)
    for q in ((.004, .22), (.90, 1.02), (1.855, h)):
        block(k, D_MAH, f, (a + .108, b - .108), q, (.002, face - .001), .004, .2)
    k.panel(f, a + .112, b - .112, .222, .898, MAH, .012)
    ga, gb, g0, g1 = a + .11, b - .11, 1.02, 1.855
    k.rect(STAIR, f, ga, gb, g0, g1, .016, layer=k.plain)
    for i in range(1, 3):
        x = ga + (gb - ga) * i / 3
        block(k, D_MAH, f, (x - .010, x + .010), (g0, g1), (.012, .034), .004, .3)
    for i in range(1, 4):
        y = g0 + (g1 - g0) * i / 4
        block(k, D_MAH, f, (ga, gb), (y - .010, y + .010), (.012, .033), .004, .3)
    k.sweep(D_MAH, [f.at(*p, .016) for p in ((ga, g0), (gb, g0), (gb, g1), (ga, g1))], [(-.014, 0), (-.014, .008), (-.004, .020), (.004, .024), (.004, 0)], f.n, True, .3)
    # Casing, then a frieze with carving and a cap over the head.
    k.sweep(D_MAH, [f.at(a, .001), f.at(a, h), f.at(b, h), f.at(b, .001)],
            [(-c, d) for c, d in ((-.012, 0), (-.012, .050), (.010, .064), (.058, .058), (.080, .040), (.110, .034), (.120, .022), (.120, 0))], f.n, step=.4)
    block(k, D_MAH, f, (a - .10, b + .10), (h + .12, h + .235), (.002, .040), .006, .3)
    block(k, D_MAH, f, (a - .13, b + .13), (h + .235, h + .262), (.002, .068), .009, .3)
    block(k, D_MAH, f, (a - .155, b + .155), (h + .262, h + .285), (.002, .092), .008, .3)
    spray(k, D_MAH, f, u, h + .170, .40, .022, .040, 11)
    block(k, D_MAH, f, (a - .02, b + .02), (.001, .020), (0, .070), .006)
    # Brass plate and knob on the left, hinges on the right.
    x = a + .055
    block(k, BRASS, f, (x - .024, x + .024), (.90, 1.10), (face, face + .005), .002)
    k.lathe(BRASS, f.at(x, 1.03, face + .004), [(.017, 0), (.014, .008), (.009, .012), (.009, .032), (.017, .038), (.027, .050), (.027, .060), (.018, .070), (.004, .073)], 20, f.n)
    k.lathe("RoomV_Ink", f.at(x, .945, face + .004), [(.0055, 0), (.0055, .0016)], 10, f.n)
    for q in (.22, 1.02, 1.80):
        for j in (-1, 0, 1):
            k.lathe(BRASS, f.at(b - .012, q + j * .034 - .0155, .062), [(.0085, 0), (.0085, .031)], 10)


def forward_wall(k):
    f, _ = WALLS["fwd"]
    x = lambda v: v + HX
    for i in range(5):
        bay(k, f, x(-8.80 + 1.165 * i), x(-8.80 + 1.165 * (i + 1)))
    for i in range(2):
        bay(k, f, x(3.0 + .955 * i), x(3.0 + .955 * (i + 1)))
    for i in range(3):
        bay(k, f, x(6.09 + .903 * i), x(6.09 + .903 * (i + 1)))
    for s in (-1, 1):
        # Pier beside the bookcase.
        block(k, D_MAH, f, (x(s * 2.80) - .15, x(s * 2.80) + .15), (.002, DADO + .03), (.001, .075), .008, .3)
        pilaster(k, f, x(s * 2.80), DADO + .035, CORNICE, .24, .05, SYC)
    glazed_door(k, f, DOORS["fwd"])


def side_walls(k):
    for name in ("stbd", "port"):
        f, length = WALLS[name]
        for u in WINDOWS[name]:
            window_pair(k, f, u)
        for a, b in ((2.52, 3.33), (5.37, 6.18)):
            bay(k, f, a, b, True)
        for a, b in ((.03, .47), (length - .47, length - .03)):
            bay(k, f, a, b)
    for name in ("stbd_aft", "port_aft"):
        f, length = WALLS[name]
        window_pair(k, f, 1.75)
        bay(k, f, .04, .74)
        bay(k, f, length - .74, length - .04)
    for name in ("stbd_step", "port_step"):
        f, _ = WALLS[name]
        bay(k, f, .04, .80, True)
        bay(k, f, .80, 1.56, True)
    # Rounded bead on the two outward corners.
    for s in (-1, 1):
        for mat, lo, hi in ((D_SYC, DADO + .03, CORNICE), (D_MAH, .15, DADO - .04)):
            k.tube(mat, [V(s * HX_AFT, lo + (hi - lo) * i / 5, STEP) for i in range(6)], .016, 10)


def aft_wall(k):
    f, length = WALLS["aft"]
    for i in range(6):
        a = .06 + 1.095 * i
        bay(k, f, a, a + 1.095)
        bay(k, f, length - a - 1.095, length - a)
    glazed_door(k, f, DOORS["aft"])


# --- Ceiling, columns and floor ---------------------------------------------------------

def ceiling(k):
    f = Frame((0, CEIL, 0), (1, 0, 0), (0, -1, 0), V(0, 0, 1))
    k.rect(CEILING, f, -HX, HX, FWD, STEP)
    k.rect(CEILING, f, -HX_AFT, HX_AFT, STEP, AFT)
    lines = [FWD] + BEAMS + [AFT]
    for z in BEAMS:
        half = HX if z < STEP + .01 else HX_AFT
        beam(k, (-half, CEIL, z), (half, CEIL, z), CEIL - BEAM_LOW, .13, CEILING, "boxed")
    for z0, z1 in zip(lines, lines[1:]):
        cells = CELLS_FWD if z0 < STEP - .01 else CELLS_AFT
        for s in (-1, 1):
            for x0, x1 in zip(cells, cells[1:]):
                a, b = sorted((s * x0, s * x1))
                q = [(a + .13, z0 + .135), (b - .13, z0 + .135), (b - .13, z1 - .135), (a + .13, z1 - .135)]
                k.sweep(D_CEILING, [f.at(*p) for p in q], [(-.032, 0), (-.032, .010), (-.018, .022), (.004, .024), (.016, .012), (.034, .009), (.034, 0)], f.n, True, .55)
                if x1 not in (3.6, cells[-1]):
                    beam(k, (s * x1, CEIL, z0 + .06), (s * x1, CEIL, z1 - .06), .115, .10, CEILING, "boxed")
        beam(k, (0, CEIL, z0 + .06), (0, CEIL, z1 - .06), .115, .10, CEILING, "boxed")
    # Deep carved girders over the two rows of columns.
    half = [(.150, 0), (.150, .085), (.162, .095), (.162, .112), (.146, .122), (.146, .186), (.156, .196), (.156, .210), (.142, .222), (.120, .238), (.120, .250)]
    for x in GIRDERS:
        k.sweep(D_CEILING, [V(x, CEIL, FWD), V(x, CEIL, AFT)], half + [(-a, b) for a, b in reversed(half)], -UP, step=.40)
        for s in (-1, 1):
            g = Frame((x + s * .146, 0, 0), (0, 0, -s), (s, 0, 0))
            for i in range(84):
                u = FWD + (AFT - FWD) * (i + .5) / 84
                leaf(k, D_CEILING, g, u, CEIL - .183, 0, math.pi / 2, .056, .026, .014)
                k.ball(D_CEILING, g.at(u + .0726, CEIL - .160, .002), .009, 6)


def columns(k):
    for x in GIRDERS:
        for z in COLUMNS_Z:
            column(k, x, z, 0, GIRDER_LOW, .138, WHITE, "fluted", DADO, MAH)
            for i in range(16):                               # carved ring under the cap
                a = i * math.tau / 16
                k.ball(D_WHITE, (x + .150 * math.cos(a), GIRDER_LOW - .195, z + .150 * math.sin(a)), .017, 7, (1, 1.35, 1))


def floors(k):
    floor(k, CARPET, [(-HX, FWD), (HX, FWD), (HX, STEP), (-HX, STEP)])
    floor(k, CARPET, [(-HX_AFT, STEP), (HX_AFT, STEP), (HX_AFT, AFT), (-HX_AFT, AFT)])


def bookcase(k):
    """Cupboards, glazed shelves and a raised middle with a scrolled pediment.
    The handoff note gives the clear space on each shelf for F08's books."""
    f = Frame((0, 0, FWD), (1, 0, 0), (0, 0, 1))
    mid, low, wing_top, mid_top = .87, .90, 1.96, 2.17
    # Base cupboards.
    for a, b, d in ((-CASE_HALF, -mid, .45), (mid, CASE_HALF, .45), (-mid, mid, .50)):
        block(k, D_MAH, f, (a + .02, b - .02), (.001, .09), (.0, d - .03), .004, .3)
        for q in ((a, a + .05), (b - .05, b)):
            block(k, D_MAH, f, q, (.085, low - .035), (0, d), .004, .3)
        for q in ((.085, .145), (low - .085, low - .035)):
            block(k, D_MAH, f, (a + .045, b - .045), q, (0, d - .002), .004, .3)
        k.rect(MAH, f, a + .04, b - .04, .10, low - .06, d - .022)
        c = (a + b) / 2
        block(k, D_MAH, f, (c - .02, c + .02), (.14, low - .08), (d - .03, d - .002), .003, .3)
        for p, q, side in ((a + .05, c - .02, 1), (c + .02, b - .05, -1)):
            k.panel(f, p + .025, q - .025, .175, low - .115, MAH, d - .022)
            k.ball(BRASS, f.at(q - .05 if side > 0 else p + .05, .56, d - .004), .013, 10)
        block(k, D_MAH, f, (a - .012, b + .012), (low - .035, low), (0, d + .022), .010, .3)
    # Glazed upper part.
    for a, b, d, top, shelves in ((-CASE_HALF + .03, -mid, .30, wing_top, 2), (mid, CASE_HALF - .03, .30, wing_top, 2), (-mid, mid, .35, mid_top, 3)):
        k.rect(MAH, f, a, b, low, top, .010)
        for q in ((a, a + .045), (b - .045, b)):
            block(k, D_MAH, f, q, (low, top), (.004, d), .004, .25)
        block(k, D_MAH, f, (a + .04, b - .04), (top - .055, top), (.004, d - .002), .004, .3)
        block(k, D_MAH, f, (a + .04, b - .04), (low, low + .045), (.004, d - .002), .004, .3)
        for i in range(1, shelves + 1):
            y = low + .045 + (top - .055 - low - .045) * i / (shelves + 1)
            block(k, D_MAH, f, (a + .044, b - .044), (y - .009, y + .009), (.012, d - .055), .002, .25)
        c = (a + b) / 2
        block(k, D_MAH, f, (c - .014, c + .014), (low + .04, top - .05), (.012, d - .003), .003, .25)
        y0, y1 = low + .045, top - .055
        for p, q in ((a + .045, c - .014), (c + .014, b - .045)):
            for r in ((p, p + .036), (q - .036, q)):
                block(k, D_MAH, f, r, (y0, y1), (d - .026, d + .002), .004, .3)
            for r in ((y0, y0 + .036), (y1 - .036, y1)):
                block(k, D_MAH, f, (p + .03, q - .03), r, (d - .025, d + .001), .004, .3)
            i0, i1, j0, j1 = p + .034, q - .034, y0 + .034, y1 - .034
            for t in (1 / 3, 2 / 3):
                x = i0 + (i1 - i0) * t
                block(k, D_MAH, f, (x - .006, x + .006), (j0, j1), (d - .018, d - .004), .002, .35)
            for i in range(1, 4):
                y = j0 + (j1 - j0) * i / 4
                block(k, D_MAH, f, (i0, i1), (y - .006, y + .006), (d - .018, d - .005), .002, .35)
            # No panes: the game's clear glass has no reflections and only lays a blue haze over the books.
        for s in (-1, 1):
            k.ball(BRASS, f.at(c + s * .035, 1.42, d + .008), .010, 8)
        # Cornice returned along both ends.
        prof = [(0, 0), (.012, .004), (.020, .020), (.044, .040), (.052, .056), (.052, .070), (0, .070)]
        k.sweep(D_MAH, [f.at(a, top, .002), f.at(a, top, d), f.at(b, top, d), f.at(b, top, .002)], [(-p, q) for p, q in prof], UP, step=.4)
        block(k, D_MAH, f, (a - .004, b + .004), (top + .002, top + .066), (.002, d + .004), .003, .3)
        n = round((b - a) / .055)
        for i in range(n):
            dentil(k, D_MAH, f, a + (b - a) * (i + .5) / n, top - .022, .026, .020, d - .004, d + .012)
    # Swan-neck pediment with carved rosettes, and an urn between them.
    base, d = mid_top + .070, .30
    for s in (-1, 1):
        neck = [(s * (.80 - .62 * t), base + .010 + .150 * (t * t * (3 - 2 * t))) for t in [i / 12 for i in range(13)]]
        k.sweep(D_MAH, [f.at(a, b, d) for a, b in neck], [(-.020, -.020), (-.020, .030), (-.006, .044), (.010, .044), (.018, .030), (.018, -.020)], f.n)
        for p, q in zip(neck, neck[1:]):
            k.poly(MAH, [f.at(p[0], base - .002, d), f.at(q[0], base - .002, d), f.at(*q, d), f.at(*p, d)], f.n)
        end = neck[-1]
        k.lathe(D_MAH, f.at(end[0] - s * .012, end[1] - .022, d - .02), [(.040, 0), (.040, .060), (.030, .068), (.020, .062), (.012, .072), (.002, .074)], 20, f.n)
        for i in range(5):
            leaf(k, D_MAH, f, s * (.60 - .07 * i), base + .030 + .010 * i, d, math.pi if s > 0 else 0, .075, .017)
    block(k, D_MAH, f, (-.075, .075), (base - .002, base + .050), (d - .08, d + .045), .006)
    k.lathe(D_MAH, f.at(0, base + .050, d - .018), [(.030, 0), (.032, .010), (.014, .022), (.014, .032), (.044, .062), (.050, .088), (.044, .100), (.030, .106), (.034, .114), (.016, .130), (.010, .142), (.014, .150), (.002, .160)], 20)


# --- Promenade ----------------------------------------------------------------------------

def promenade(k, s):
    """Enclosed deck outside one side: s is 1 for starboard, -1 for port. It is seen only
    through the library windows."""
    x0, z0, z1 = SCREEN, FWD, AFT
    posts = [max(z0 + .06, min(z1 - .06, -5.95 + 1.7 * i)) for i in range(8)]
    # Deck of narrow planks, lit at their vertices. The caulking lies just below, because
    # a strip on top would bury those vertices and bake the deck black.
    w, inner = .127, HX_AFT + WALL
    for i in range(math.ceil((x0 - inner) / w)):
        b, a = x0 - w * i, max(x0 - w * (i + 1), inner)
        start = z0 if (a + b) / 2 > HX + WALL else STEP + WALL
        m = math.ceil((z1 - start) / .6)
        zs = [start + (z1 - start) * j / m for j in range(m + 1)]
        ju, jv = k.rng.random(), k.rng.random()
        for mat, lo, hi, y in (("RoomV_DeckPine", a + .003, b - .003, 0), ("RoomV_Ink", a - .004, a + .004, -.003)):
            pts = [V(s * x, y, z) for z in zs for x in (lo, hi)]
            faces = [(2 * j, 2 * j + 2, 2 * j + 3, 2 * j + 1) if s > 0 else (2 * j + 1, 2 * j + 3, 2 * j + 2, 2 * j) for j in range(m)]
            k._store(k.detail, mat, pts, faces, [[(pts[q].z / 2.3 + ju, abs(pts[q].x) / 1.16 + jv) for q in face] for face in faces])
    # Deckhead and its beams.
    for a, p, q in ((HX + WALL, z0, STEP + WALL), (inner, STEP + WALL, z1)):
        k.poly(WHITE, [V(s * a, DECKHEAD, p), V(s * x0, DECKHEAD, p), V(s * x0, DECKHEAD, q), V(s * a, DECKHEAD, q)], -UP)
    for z in BEAMS:
        a = (HX if z < STEP + .01 else HX_AFT) + WALL
        beam(k, (s * a, DECKHEAD, z), (s * x0, DECKHEAD, z), .13, .09, WHITE, "riveted", .7)
    # The ship's side, with large framed lights.
    f = Frame((s * x0, 0, 0), (0, 0, s), (-s, 0, 0))
    holes = [(s * z - .68, s * z + .68, .92, 2.18) for z in PORTS]
    sheet(k, WHITE, f, z0, z1, 0, DECKHEAD, holes)
    for a, b, lo, hi in holes:
        reveal(k, WHITE, f, a, b, lo, hi, 0, -.16)
        k.sweep(D_TEAK, [f.at(*p) for p in ((a, lo), (b, lo), (b, hi), (a, hi))], [(-.012, -.05), (-.012, .014), (.004, .024), (.044, .020), (.050, .010), (.050, 0)], f.n, True, .5)
        block(k, D_TEAK, f, ((a + b) / 2 - .022, (a + b) / 2 + .022), (lo, hi), (-.075, -.035), .005, .4)
        k.rect(PANE, f, a, b, lo, hi, -.055, layer=k.plain)
        k.rect(SKY, f, a, b, lo, hi, -.14, layer=k.bake_only)
    k.tube(D_TEAK, [f.at(z0 + (z1 - z0) * i / 24, .845, .17) for i in range(25)], .026, 10)
    for z in posts:
        block(k, D_WHITE, f, (s * z - .045, s * z + .045), (.002, DECKHEAD - .12), (.001, .10), .006, .4)
        for j in range(9):
            k.lathe(D_WHITE, f.at(s * z, .2 + .26 * j, .099), [(.012, 0), (.010, .006), (.004, .009)], 7, f.n)
        k.tube(BRASS, [f.at(s * z, .845, .10), f.at(s * z, .845, .17)], .010, 6)
    block(k, D_WHITE, f, (z0, z1), (.001, .11), (0, .035), .006)
    # End bulkheads with a teak door each, and the house side where the library steps in.
    for z, n in ((z0, 1), (z1, -1)):
        a = (HX if n > 0 else HX_AFT) + WALL
        g = Frame((0, 0, z), (n, 0, 0), (0, 0, n))
        u0, u1 = sorted((n * s * a, n * s * x0))
        k.rect(WHITE, g, u0, u1, 0, DECKHEAD)
        block(k, D_WHITE, g, (u0, u1), (.001, .11), (0, .03), .006)
        c = n * s * 11.3
        for q in (-1.45, 1.45):
            k.panel(g, c + q - .62, c + q + .62, .30, 2.20, WHITE, field=False)
        block(k, D_TEAK, g, (c - .46, c + .46), (.02, 2.04), (.001, .045), .005, .4)
        for lo, hi in ((.18, .92), (1.06, 1.88)):
            k.panel(g, c - .34, c + .34, lo, hi, TEAK, .045)
        k.sweep(D_WHITE, [g.at(c - .47, .001), g.at(c - .47, 2.05), g.at(c + .47, 2.05), g.at(c + .47, .001)], [(0, 0), (0, .06), (-.07, .05), (-.08, 0)], g.n, step=.5)
        k.ball(BRASS, g.at(c + .39, 1.0, .075), .026, 10)
    g = Frame((0, 0, STEP + WALL), (1, 0, 0), (0, 0, 1))
    k.rect(WHITE, g, *sorted((s * (HX_AFT + WALL), s * (HX + WALL))), 0, DECKHEAD)
    # Outer faces of the library walls. Nobody can see them, but they return the light.
    for x, a, b, centres in ((HX + WALL, z0, STEP + WALL, (-4.6, -1.75, 1.1)), (HX_AFT + WALL, STEP + WALL, z1, (4.35,))):
        g = Frame((s * x, 0, 0), (0, 0, -s), (s, 0, 0))
        sheet(k, WHITE, g, *sorted((-s * a, -s * b)), 0, DECKHEAD, [(-s * z - HALF, -s * z + HALF, SILL, HEAD) for z in centres], layer=k.bake_only)


def blockers(k):
    """Live sunlight may come in only at the promenade's windows."""
    m = "Blocker"
    for s in (-1, 1):
        x = s * (SCREEN + .24)
        k.box(m, (x, .35, 0), (.06, 1.14, 13.0), 0, layer=k.plain)
        k.box(m, (x, 2.60, 0), (.06, .84, 13.0), 0, layer=k.plain)
        edge = -6.5
        for z in PORTS + [None]:
            to = z - .68 if z is not None else 6.5
            k.box(m, (x, 1.55, (edge + to) / 2), (.06, 1.40, to - edge), 0, layer=k.plain)
            edge = to + 1.36
    k.box(m, (0, 2.95, 0), (28.0, .06, 13.0), 0, layer=k.plain)
    for s in (-1, 1):
        k.box(m, (0, 1.4, s * 6.45), (28.0, 3.2, .06), 0, layer=k.plain)


# --- Assembly -----------------------------------------------------------------------------

def lamps(k):
    """Ceiling globes. Returns the baked lights: 28 in the library, 6 on the promenade."""
    out = [(globe_lamp(k, (x, CEIL, z), .062, .02, D_WHITE), 22, .025) for x, z in LAMPS]
    return out + [(globe_lamp(k, (x, DECKHEAD, z), .062, 0, D_WHITE), 14, .025) for x, z in DECK_LAMPS]


def structure(k):
    wall_shells(k)
    forward_wall(k)
    side_walls(k)
    aft_wall(k)
    ceiling(k)
    columns(k)
    floors(k)
    bookcase(k)
    for s in (-1, 1):
        promenade(k, s)
    blockers(k)
    return lamps(k)


def furniture(k):
    """Furniture, curtains and books from parts_library.py. Returns the table lamps."""
    return parts_library.furnish(k, WALLS, WINDOWS)


def print_colliders():
    """List the furniture for InteriorColliders in the scene. Boxes only: centre, size."""
    flat = [f"{v:g}" for box in parts_library.SOLIDS for part in box for v in part]
    print(f"[second_class_library] {len(parts_library.SOLIDS)} furniture boxes: " + ", ".join(flat))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    k = Kit(1911)
    lights = structure(k) + furniture(k)
    print_colliders()
    if "--colliders" in sys.argv:
        return
    carpet_texture()
    parts_library.diaper_texture()
    parts_library.books_texture()
    # Lamps this close to a white coffer throw rare, very bright bounces, which bake as
    # specks on dark wood. finish() keeps these scene settings.
    cycles = bpy.context.scene.cycles
    cycles.sample_clamp_indirect = 1.0
    cycles.caustics_reflective = cycles.caustics_refractive = False
    clear = {GLOBE: 0, PANE: 0}
    finish(k, "second_class_library", {SOFT: 26.0, SKY: 14.0, STAIR: .30}, (lights, {**clear, STAIR: .45}),
           {**REFLECT, **parts_library.REFLECT, "Room_CeilingWhite": .82, "Room_DeckPine": .30, "Room_Wilton": .18, "Room_Mahogany": .10}, scale=(.85, .8))


if __name__ == "__main__":
    main()
