"""The bronze cherub at the foot of the Grand Staircase, and the glass flame it lifts.

The figure is "Cherub with Torch Lamp" by robloxdoge479 (CC BY 4.0, made with Meshy), 560,864 triangles:
https://sketchfab.com/3d-models/cherub-with-torch-lamp-d12813a8eb894a79bf71c279c4a8f873
This script fits it to the 1914 photograph of Olympic's staircase and cuts it down to cherub.npz, which
build_grand_staircase.py loads. Run it again only to change the figure:

  put the download's model.glb in third_party_sources/cherub-with-torch-lamp/, then
  blender --background --factory-startup --python-exit-code 1 --python tools/blender/cherub.py

Changes to the original: its square plinth is replaced by an oval plate and the twisted part of the shaft by
a plain one, as in the photograph. The flame is separate, because it is glass.
"""
import math
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "..", "third_party_sources", "cherub-with-torch-lamp", "model.glb")
KEPT = os.path.join(HERE, "cherub.npz")

BRONZE, FLAME = 76000, 6000     # triangles
EVEN = 140000                   # triangles before the plain parts are cut further
CROWN, SOLES = .468, -.690      # heights in the original
FLOOR = -.800                   # where the rocks meet its plinth
GLASS = .640                    # where the flame meets the torch's ring
SHAFT = (.075, .322)            # heights of the twisted part of the shaft


def load():
    """(bronze, flame, centre of the flame). Each mesh is (vertices, faces, None), in metres: Y up, facing +Z,
    standing on the origin, 1 m from the soles to the crown."""
    d = np.load(KEPT)
    mesh = lambda n: (d[n + "_v"].astype(float), [tuple(q) for q in d[n + "_f"].tolist()], None)
    return mesh("bronze"), mesh("flame"), d["light"].astype(float)


def convert():
    import bmesh
    import bpy
    from mathutils import Vector

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SOURCE)
    src = next(o for o in bpy.data.objects if o.type == "MESH")
    bm = bmesh.new()
    bm.from_mesh(src.data)
    bm.transform(src.matrix_world)
    assert len(bm.faces) == 560864, "The source model has changed."
    for v in bm.verts:                                   # Blender's axes to the room's
        v.co = (v.co.x, v.co.z, -v.co.y)

    # The plinth shows which way the statue faced: turn its nearest side to +Z.
    base = np.array([v.co for v in bm.verts if v.co.y < -.93])[:, [0, 2]]
    width = lambda a: np.ptp(base @ (math.cos(a), -math.sin(a))) * np.ptp(base @ (math.sin(a), math.cos(a)))
    yaw = min(np.radians(np.arange(5, 50, .1)), key=width)
    print(f"[cherub] plinth turned {math.degrees(yaw):.1f} degrees")

    def cut(mesh, y, keep_above):
        geom = mesh.verts[:] + mesh.edges[:] + mesh.faces[:]
        bmesh.ops.bisect_plane(mesh, geom=geom, plane_co=(0, y, 0), plane_no=(0, 1, 0), clear_inner=keep_above, clear_outer=not keep_above)

    flame = bm.copy()
    cut(flame, GLASS, True)
    cut(bm, GLASS, False)
    cut(bm, FLOOR, True)
    drop_loose(bm)

    # Take out the twisted part of the shaft. It hangs free between the hand and the collar.
    def axis(y):
        p = np.array([v.co for v in bm.verts if abs(v.co.y - y) < .008])
        c = np.array([np.interp(y, (0, .34), (.235, .305)), np.interp(y, (0, .34), (.045, -.030))])
        for _ in range(12):
            near = p[np.linalg.norm(p[:, [0, 2]] - c, axis=1) < .046][:, [0, 2]]
            c = (near.min(0) + near.max(0)) / 2
        return Vector((c[0], y, c[1]))

    a, b = axis(SHAFT[0]), axis(SHAFT[1])
    way = (b - a).normalized()
    length = (b - a).length
    gone = []
    for v in bm.verts:
        t = (v.co - a).dot(way)
        if 0 < t < length and (v.co - a - way * t).length < .050:
            gone.append(v)
    print(f"[cherub] shaft from {tuple(round(q, 3) for q in a)} to {tuple(round(q, 3) for q in b)}, {len(gone)} vertices replaced")
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    drop_loose(bm)

    out = {}
    scale = 1 / (CROWN - SOLES)
    foot = np.array([v.co for v in bm.verts if v.co.y < FLOOR + .02])
    middle = (foot.min(0) + foot.max(0)) / 2
    c, s = math.cos(yaw), math.sin(yaw)

    def fit(p):
        p = (np.asarray(p, float) - (middle[0], FLOOR, middle[2])) * scale
        return np.stack([p[:, 0] * c - p[:, 2] * s, p[:, 1] + .012, p[:, 0] * s + p[:, 2] * c], 1)

    for name, mesh, count in (("bronze", bm, BRONZE), ("flame", flame, FLAME)):
        data = bpy.data.meshes.new(name)
        bmesh.ops.triangulate(mesh, faces=mesh.faces[:])
        mesh.to_mesh(data)
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        if name == "bronze":
            # Evenly at first, then only away from the face, hair and hands. Weight 0 is left alone.
            obj.modifiers.new("even", "DECIMATE").ratio = EVEN / len(data.polygons)
            group = obj.vertex_groups.new(name="plain")
            for v in data.vertices:
                p = v.co
                fine = (p.y > .16 and p.x < .125 and p.z > -.14) or (p.x > .12 and -.06 < p.y < .07) or (p.x > .24 and .30 < p.y < .50)
                group.add([v.index], 0 if fine else 1, "REPLACE")
            mod = obj.modifiers.new("cut", "DECIMATE")
            mod.ratio, mod.vertex_group = count / EVEN, "plain"
        else:
            obj.modifiers.new("cut", "DECIMATE").ratio = count / len(data.polygons)
        small = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        v = fit([q.co for q in small.vertices])
        f = np.array([tuple(p.vertices) for p in small.polygons])
        print(f"[cherub] {name}: {len(data.polygons)} triangles reduced to {len(f)}")
        out[name] = (v, f)

    v, f = out["bronze"]
    parts = [(v, f), tube(fit([a - way * .012, b + way * .012]), (.0205, .0235)), plate(v)]
    base = np.cumsum([0] + [len(p[0]) for p in parts])
    v, f = np.concatenate([p[0] for p in parts]), np.concatenate([p[1] + n for p, n in zip(parts, base)])
    fv, ff = out["flame"]
    low = fv[fv[:, 1] < fv[:, 1].min() + .01]
    light = np.array([*low[:, [0]].mean(0), fv[:, 1].min() + .10, *low[:, [2]].mean(0)])
    np.savez_compressed(KEPT, bronze_v=v.astype(np.float32), bronze_f=f.astype(np.uint32), flame_v=fv.astype(np.float32), flame_f=ff.astype(np.uint32), light=light.astype(np.float32))
    print(f"[cherub] height {v[:, 1].max():.3f}, flame tip {fv[:, 1].max():.3f}, light {light.round(3)}, bounds {v.min(0).round(3)} {v.max(0).round(3)}, {os.path.getsize(KEPT) / 1e6:.2f} MB")


def drop_loose(bm):
    """Keep the largest connected piece."""
    import bmesh
    seen, best = set(), []
    for first in bm.verts:
        if first in seen:
            continue
        piece, todo = [], [first]
        seen.add(first)
        while todo:
            v = todo.pop()
            piece.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w not in seen:
                    seen.add(w)
                    todo.append(w)
        if len(piece) > 3000:
            best.extend(piece)
    keep = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context="VERTS")


def rings_mesh(rings):
    n = len(rings[0])
    f = []
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            f += [(a, d, c), (a, c, b)]
    return np.concatenate(rings), np.array(f)


def tube(ends, radii, n=24):
    """Plain round shaft with a small bead at each end."""
    a, b = ends
    way = (b - a) / np.linalg.norm(b - a)
    side = np.cross(way, (0, 0, 1))
    side /= np.linalg.norm(side)
    out = np.cross(side, way)
    turn = np.arange(n) * math.tau / n
    rings = []
    for t, more in ((0, 0), (.03, .004), (.05, .0055), (.07, .004), (.09, 0), (.36, 0), (.64, 0), (.91, 0), (.93, .004), (.95, .0055), (.97, .004), (1, 0)):
        r = radii[0] + (radii[1] - radii[0]) * t + more
        rings.append(a + (b - a) * t + r * (np.cos(turn)[:, None] * side - np.sin(turn)[:, None] * out))
    return rings_mesh(rings)


def plate(v, n=64):
    """Oval plate under the rocks."""
    low = v[v[:, 1] < .035]
    rx, rz = np.abs(low[:, 0]).max() * .99, np.abs(low[:, 2]).max() * .99
    turn = np.arange(n) * math.tau / n
    rings = [np.stack([(rx + e) * np.cos(turn), np.full(n, y), -(rz + e) * np.sin(turn)], 1)
             for e, y in ((0, 0), (.004, .003), (.004, .012), (-.002, .017), (-.10, .020))]
    v, f = rings_mesh(rings)
    return v, f[:, ::-1]


if __name__ == "__main__":
    convert()
