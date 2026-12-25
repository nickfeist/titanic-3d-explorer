"""Writes the Grand Staircase's colliders into its scene, from the same plan that its builder uses.

Run it after a change to the plan in build_grand_staircase.py:

  blender --background --factory-startup --python-exit-code 1 --python tools/blender/staircase_colliders.py
"""
import os
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_grand_staircase as G
from interior_light import ROOT

SCENE = os.path.join(ROOT, "..", "scenes", "interiors", "grand_staircase.tscn")
boxes, ramps, hulls = [], [], []


def box(x0, x1, y0, y1, z0, z1, both=True):
    """Given on the starboard side, and mirrored to port."""
    for s in ((1, -1) if both else (1,)):
        boxes.append((s * (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, x1 - x0, y1 - y0, z1 - z0))


def post(x, z, w, y0, y1, both=True):
    box(x - w / 2, x + w / 2, y0, y1, z - w / 2, z + w / 2, both)


def prism(top, low):
    """Solid between a ring of points and the same ring at the heights `low` below it."""
    hulls.append([p for x, y, z in top for p in ((x, y, z), (x, y - low, z))])


def rail(line, below, above, w=.16, both=True):
    """Balustrade along a line of points at its foot."""
    p = np.array(line, float)
    t = np.gradient(p[:, [0, 2]], axis=0)
    t /= np.linalg.norm(t, axis=1)[:, None]
    n = np.stack([-t[:, 1], t[:, 0]], 1) * w / 2
    for s in ((1, -1) if both else (1,)):
        for i in range(len(p) - 1):
            hulls.append([(s * (p[j][0] + q * n[j][0]), p[j][1] + y, p[j][2] + q * n[j][1]) for j in (i, i + 1) for q in (-1, 1) for y in (-below, above)])


def thin(points, count):
    return [points[i] for i in np.linspace(0, len(points) - 1, count).round().astype(int)]


W, F, L, R = G.WELL_X, G.FWD, G.LAND, G.RISE
AFT_A, AFT_B = G.AFT_A + .1, G.AFT_B + .25
# Floors.
box(-5.5, 5.5, -.2, 0, G.FOOT_EDGE, AFT_A, False)
box(W, 5.5, -.2, 0, F - .1, G.FOOT_EDGE)
box(W, 5.5, G.BOAT - .3, G.BOAT, F - .1, AFT_B)
edge = [(W, G.WELL_Z)] + G.bow(n=12) + [(-W, G.WELL_Z)]
for (xa, za), (xb, zb) in zip(edge, edge[1:]):
    prism([(xa, G.BOAT, za), (xb, G.BOAT, zb), (xb, G.BOAT, AFT_B), (xa, G.BOAT, AFT_B)], .3)
box(-G.SIDE_X, G.SIDE_X, L - .2, L, F - .1, G.TOP_Z, False)
# Flights: smooth ramps over the nosings.
foot = [(x * 1.02, 0, z + .30) for x, z in thin(G.front(0), 13) if z > .2]
lines = [foot] + [[(x, R * (i + 1), z) for x, z in thin(G.front(i), 9)] for i in range(11)]
for a, b in zip(lines, lines[1:]):
    prism(a + b, .25)
prism([(x, R, z) for x, z in thin(G.front(0), 13)] + [(-2.4, R, G.FOOT_EDGE), (2.4, R, G.FOOT_EDGE)], .16)
for s in (-1, 1):
    a, b = s * (G.SIDE_X - G.SIDE_RUN), s * W
    ramps += [(a, L, F - .05), (b, G.BOAT, F - .05), (b, G.BOAT, G.TOP_Z), (a, L, G.TOP_Z)]
# Walls, and the clock's base.
box(5.33, 5.6, -.2, 2.58, F - .1, AFT_A)
box(5.33, 5.6, 2.58, 5.6, F - .1, AFT_B - .05)
box(-5.5, 5.5, -.2, 5.6, F - .20, F + .02, False)
box(-5.5, 5.5, 2.58, 5.6, G.AFT_B, G.AFT_B + .27, False)
box(-5.5, 5.5, -.2, 2.88, G.AFT_A - .02, G.AFT_A + .2, False)
box(-.85, .85, L, L + 3.4, F, F + .11, False)
# Balustrades.
box(G.RAIL_X - .08, G.RAIL_X + .08, G.BOAT - .3, G.BOAT + 1.1, G.TOP_Z, G.WELL_Z)
box(G.RAIL_X - .08, G.RAIL_X + .08, 0, 1.1, G.TOP_Z, G.NEWEL_Z)
box(G.spread(G.NEWEL_Z), G.RAIL_X, 0, 1.1, G.NEWEL_Z - .08, G.NEWEL_Z + .08)
rail([(G.RAIL_X, G.BOAT, G.WELL_Z + .02), (G.URN_X + .02, G.BOAT, G.WELL_Z + .11)], .3, 1.1)
rail([(x, G.BOAT, z + .07) for x, z in G.bow(n=12)], .3, 1.1, both=False)
rail(thin(G.side_line(0), 9), .5, 1.05)
slope = R / G.SIDE_RUN
rail([(1.40, L + R - .10 * slope, G.TOP_Z), (G.RAIL_X, G.BOAT + .07 * slope, G.TOP_Z)], .5, 1.05)
z = [G.CHERUB_Z - .20, -.25, -1.19, G.TOP_Z]
rail([(0, float(np.interp(-a, [-q for q in G.FRONT], [R * (i + 1) for i in range(11)])), a) for a in z], .3, 1.1, .14, False)
# Newels, columns, the cherub, the ropes and the furniture.
post(1.40, G.TOP_Z, .24, L - .3, L + 1.35)
post(0, G.TOP_Z, .22, L - .3, L + 1.1, False)
post(G.spread(G.NEWEL_Z), G.NEWEL_Z, .30, 0, R + 1.5)
post(G.URN_X + .02, G.WELL_Z + .11, .26, G.BOAT - .3, G.BOAT + 1.3)
for z in G.COLUMNS:
    post(G.RAIL_X, z, .34, G.BOAT, G.CEIL_B)
for z in (G.NEWEL_Z, -.35, G.TOP_Z, G.WELL_Z, 5.24):
    post(G.RAIL_X, z, .34, 0, 2.5)
post(0, G.CHERUB_Z, .50, 0, R + 1.0, False)
post(0, G.CHERUB_Z, .40, R + 1.0, R + 2.25, False)
box(G.RAIL_X, G.RAIL_X + .12, 0, 1.1, F, G.TOP_Z)
box(4.66, 5.40, 0, 1.1, 1.58, 3.12)
post(4.75, 6.45, .4, 0, 1.6)
post(4.85, .75, .4, 0, 1.6)


def text(points):
    return "PackedVector3Array(%s)" % ", ".join(f"{v + 0:.4g}" for p in points for v in p)


def main():
    s = open(SCENE).read()
    new = f"boxes = {text(boxes)}\nramps = {text(ramps)}\nhulls = Array[PackedVector3Array]([{', '.join(text(h) for h in hulls)}])\n"
    s, n = re.subn(r"boxes = PackedVector3Array\([^\n]*\)\nramps = [^\n]*\n(hulls = [^\n]*\n)?", lambda m: new, s)
    assert n == 1, "The InteriorColliders node was not found."
    open(SCENE, "w").write(s)
    print(f"[staircase_colliders] {len(boxes)} boxes, {len(ramps) // 4} ramps, {len(hulls)} hulls")


if __name__ == "__main__":
    main()
