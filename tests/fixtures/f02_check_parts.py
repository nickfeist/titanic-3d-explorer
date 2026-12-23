"""Build every F02 part alone. Check that it is closed and faces outwards, then
print its size and triangle count.

  blender --background --factory-startup --python-exit-code 1 \
      --python tests/fixtures/f02_check_parts.py
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "blender"))
from interior_kit import Frame, Kit, V
from interior_parts import *

WALL = dict(origin=(0, 0, 0), u=(1, 0, 0), n=(0, 0, 1))
MIRRORED = dict(origin=(0, 0, 0), u=(-1, 0, 0), n=(0, 0, 1))
CASES = {
    "door": lambda k, f: door(k, f, 0, sign="LIBRARY"),
    "porthole (plate, open deadlight)": lambda k, f: porthole(k, f, 0, 1.4, plate="Room_Enamel"),
    "porthole (closed deadlight)": lambda k, f: porthole(k, f, 0, 1.4, deadlight="closed"),
    "beam riveted, 3 m": lambda k, f: beam(k, (0, 2.3, 0), (3, 2.3, 0)),
    "beam boxed, 3 m": lambda k, f: beam(k, (0, 2.3, 0), (0, 2.3, 3), style="boxed"),
    "boarding 3 x 2.2 m": lambda k, f: boarding(k, f, 0, 3, 0, 2.2, holes=[port_hole(1.5, 1.4)]),
    "wall_with_ports 3 x 2.2 m": lambda k, f: wall_with_ports(k, f, 0, 3, 0, 2.2, [(1.5, 1.4)]),
    "panelling 2.4 x 2.2 m": lambda k, f: panelling(k, f, 0, 2.4, 0, 2.2, 3, rows=(1, 2)),
    "dado 2.4 m, 3 panels": lambda k, f: dado(k, f, 0, 2.4, 0, 3),
    "pilaster": lambda k, f: pilaster(k, f, 0, 0, 2.6),
    "berth, plain ends": lambda k, f: berth(k, f, 0),
    "berth, shaped ends": lambda k, f: berth(k, f, 0, mat="Room_Mahogany", end=berth_end_shaped),
    "washbasin fixed": lambda k, f: washbasin(k, f, 0),
    "washbasin folding": lambda k, f: washbasin(k, f, 0, folding=True),
    "mirror": lambda k, f: mirror(k, f, 0, 1.0, 1.5, .4),
    "globe_lamp": lambda k, f: globe_lamp(k, (0, 2.3, 0)),
    "globe_lamp, 0.3 m rod": lambda k, f: globe_lamp(k, (0, 2.3, 0), drop=.3),
    "bulkhead_lamp": lambda k, f: bulkhead_lamp(k, f, 0, 1.8),
    "column ionic, pedestal": lambda k, f: column(k, 0, 0, 0, 2.75, pedestal=.75),
    "column fluted": lambda k, f: column(k, 0, 0, 0, 2.75, style="fluted"),
    "column plain, r 0.05": lambda k, f: column(k, 0, 0, 0, 2.4, r=.05, style="plain"),
    "pipe_run 3 m, 1 elbow, 2 flanges, 2 brackets, 1 valve": lambda k, f: pipe_run(k, [(0, 2, 0), (2, 2, 0), (2, 1, 0)], flanges=(.4, 2.6), brackets=(.7, 1.6), valves=(1.2,)),
    "valve": lambda k, f: valve(k, (0, 1, 0)),
    "window arched": lambda k, f: window(k, f, 0, .8, 2.0, .9),
    "window square": lambda k, f: window(k, f, 0, .8, 2.2, .7, arched=False),
    "settee": lambda k, f: settee(k, 0, 0, 1),
    "curtain 0.8 x 1.5 m": lambda k, f: curtain(k, f, 0, .8, .5, 2.0),
    "curtain tied": lambda k, f: curtain(k, f, 0, .6, .5, 2.0, "Room_Silk", tie=1.0),
}


def islands(faces):
    """Connected faces, by shared vertex."""
    root = {}

    def find(x):
        while root.setdefault(x, x) != x:
            root[x] = root[root[x]]
            x = root[x]
        return x

    for f in faces:
        for v in f[1:]:
            root[find(v)] = find(f[0])
    out = {}
    for f in faces:
        out.setdefault(find(f[0]), []).append(f)
    return out.values()


def examine(name, k):
    """Return problems, triangles and bounds. Shell sheets are open by design."""
    bad, tris, pts = [], 0, []
    for label, layer in (("shell", k.shell), ("detail", k.detail), ("plain", k.plain)):
        for mat, (verts, faces, uvs, soft) in layer.items():
            tris += sum(len(f) - 2 for f in faces)
            pts += verts
            for f in faces:
                normal = sum(((verts[f[i]] - verts[f[0]]).cross(verts[f[i + 1]] - verts[f[0]]) for i in range(1, len(f) - 1)), V(0, 0, 0))
                if normal.length < 1e-12:
                    bad.append(f"{mat}: face without area")
                elif label == "shell" and normal.normalized().z < -.05 and name.startswith(("door", "wall", "boarding", "panelling", "dado")):
                    bad.append(f"{mat}: wall face turned away")
            if label == "shell":
                continue
            for part in islands(faces):
                edges = {}
                for f in part:
                    for a, b in zip(f, f[1:] + f[:1]):
                        edges[a, b] = edges.get((a, b), 0) + 1
                gaps = sum(1 for (a, b), n in edges.items() if n != 1 or (b, a) not in edges)
                if gaps:
                    # Glass is a single pane, and a board joint is an open groove. Blender
                    # does not join the edges of Kit.letters, which F02 did not change.
                    if not (mat in ("WindowGlass", "RoomV_Ink") or name.startswith("boarding")):
                        bad.append(f"{mat}: {gaps} open edges")
                    continue
                o = verts[part[0][0]]
                volume = sum((verts[f[0]] - o).dot((verts[f[i]] - o).cross(verts[f[i + 1]] - o)) for f in part for i in range(1, len(f) - 1))
                if volume <= 0:
                    bad.append(f"{mat}: inside out ({volume:.2e})")
    lo, hi = [min(p[i] for p in pts) for i in range(3)], [max(p[i] for p in pts) for i in range(3)]
    return sorted(set(bad)), tris, [b - a for a, b in zip(lo, hi)]


failed = 0
print(f"{'part':56}{'width':>7}{'height':>7}{'depth':>7}{'triangles':>11}")
for name, make in CASES.items():
    for frame in (WALL, MIRRORED):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        k = Kit()
        make(k, Frame(**frame))
        bad, tris, size = examine(name, k)
        if frame is WALL:
            print(f"{name:56}{size[0]:7.2f}{size[1]:7.2f}{size[2]:7.2f}{tris:11,}")
        for b in bad:
            failed += 1
            print(f"  FAIL {name} {'mirrored ' if frame is MIRRORED else ''}{b}")
    if k.moving_parts:
        print("  moving:", {n: tuple(round(c, 3) for c in p) for n, (p, _) in k.moving_parts.items()})
print(f"=== Parts: {len(CASES)} built twice, {failed} problems ===")
sys.exit(1 if failed else 0)
