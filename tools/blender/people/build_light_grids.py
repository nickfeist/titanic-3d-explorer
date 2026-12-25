"""Measure how much baked light reaches a person anywhere in a finished room.

A room's lamps are baked into its surfaces, so a person would stand unlit among them. Each
surface already records the light that arrives at its spot from the side it faces. Around
any point there are floors, walls and furniture facing many ways, and together they say how
much light comes from each direction. This fits that for a coarse grid of points and writes
assets/models/people/light/<space>.png and grids.json. It reads the rooms and changes none.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_light_grids.py [-- spaces]
Run it again after rebuilding a room.
"""
import json
import os
import sys

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets"))
OUT = os.path.join(ROOT, "models", "people", "light")
SPACES = ("second_class_library", "boiler_room", "second_class_stateroom", "third_class_general_room", "third_class_cabin", "cafe_parisien", "grand_staircase", "swimming_bath")
CELL, LAYER, REACH = .7, .45, 1.7
SCALE = 2.0      # The brightest mean the red channel can hold


def samples(space):
    """Places, facings and baked (day, lamp, contact) values, in the room's Godot axes."""
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "interiors", space + ".glb"))
    img = bpy.data.images.load(os.path.join(ROOT, "textures", space + "_light.png"))
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rng = np.random.default_rng(7)
    place, facing, light = [], [], []
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.data
        me.calc_loop_triangles()
        n = len(me.loop_triangles)
        names = [m.name if m else "" for m in me.materials]
        mat = np.empty(n, np.int32)
        me.loop_triangles.foreach_get("material_index", mat)
        flat = np.array([s.startswith("Room_") for s in names] or [False])[mat]
        solid = np.array([s.startswith("RoomV_") for s in names] or [False])[mat]
        if not (flat | solid).any():
            continue
        loops, verts = np.empty(n * 3, np.int32), np.empty(n * 3, np.int32)
        me.loop_triangles.foreach_get("loops", loops)
        me.loop_triangles.foreach_get("vertices", verts)
        loops, verts = loops.reshape(-1, 3), verts.reshape(-1, 3)
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        m = np.array(o.matrix_world)
        co = co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
        nrm = np.empty(len(me.loops) * 3, np.float32)
        me.corner_normals.foreach_get("vector", nrm)
        nrm = nrm.reshape(-1, 3) @ m[:3, :3].T
        tri = co[verts]
        area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
        uv = None
        if len(me.uv_layers) > 1:
            uv = np.empty(len(me.loops) * 2, np.float32)
            me.uv_layers[1].data.foreach_get("uv", uv)
            uv = uv.reshape(-1, 2)
        col = None
        if me.color_attributes:
            layer = me.color_attributes[0]
            col = np.empty(len(layer.data) * 4, np.float32)
            layer.data.foreach_get("color", col)
            col = col.reshape(-1, 4)[:, :3]
            by_corner = layer.domain == "CORNER"
        for on, kind in ((flat, "map"), (solid, "vertex")):
            rows = np.nonzero(on)[0]
            if not len(rows) or (kind == "map" and uv is None) or (kind == "vertex" and col is None):
                continue
            count = int(min(60000, max(200, area[rows].sum() * 60)))
            pick = rng.choice(rows, count, p=area[rows] / area[rows].sum())
            b = rng.random((count, 2))
            b = np.where(b.sum(1, keepdims=True) > 1, 1 - b, b)
            b = np.column_stack([1 - b.sum(1), b])[..., None]
            place.append((tri[pick] * b).sum(1))
            facing.append((nrm[loops[pick]] * b).sum(1))
            if kind == "map":
                at = (uv[loops[pick]] * b).sum(1)
                at[:, 1] %= 1.0
                light.append(px[(at[:, 1] * h).astype(int).clip(0, h - 1), (at[:, 0] * w).astype(int).clip(0, w - 1), :3])
            else:
                light.append((col[loops[pick] if by_corner else verts[pick]] * b).sum(1))
    bpy.data.images.remove(img)
    turn = lambda v: np.column_stack([v[:, 0], v[:, 2], -v[:, 1]])
    place, facing = turn(np.vstack(place)), turn(np.vstack(facing))
    facing /= np.linalg.norm(facing, axis=1, keepdims=True).clip(1e-6)
    return place, facing, np.vstack(light).clip(0, 1)


def fit(space):
    place, facing, light = samples(space)
    low = place[(facing[:, 1] > .9)]
    lo = np.array([np.quantile(place[:, 0], .002), min(0, np.quantile(low[:, 1], .001)), np.quantile(place[:, 2], .002)])
    hi = np.array([np.quantile(place[:, 0], .998), np.quantile(place[:, 1], .995), np.quantile(place[:, 2], .998)])
    n = np.maximum(np.round((hi - lo) / (CELL, LAYER, CELL)).astype(int), 2)
    step = (hi - lo) / n
    contact = light[:, 2]
    # A person stands clear of the crevices that darken a surface's own bake.
    value = light[:, :2] ** 2 / contact[:, None].clip(.45, 1)
    out = np.zeros((n[1], n[2], n[0], 2, 4))
    basis = np.column_stack([np.ones(len(place)), facing])
    for iy in range(n[1]):
        for iz in range(n[2]):
            for ix in range(n[0]):
                at = lo + (np.array([ix, iy, iz]) + .5) * step
                off = place - at
                d2 = (off ** 2).sum(1)
                near = d2 < REACH ** 2
                if near.sum() < 60:
                    near = d2 < np.partition(d2, 60)[60]
                # A surface facing away across the room says more than a dark crevice does.
                w = contact[near] ** 3 / (d2[near] + .25)
                a = basis[near]
                g = (a * w[:, None]).T @ a
                g += np.diag([1e-6, .06, .06, .06]) * w.sum()
                fitted = np.linalg.solve(g, (a * w[:, None]).T @ value[near])
                for k in range(2):
                    mean = max(fitted[0, k], 1e-4)
                    way = fitted[1:, k] / mean
                    way *= min(1, .92 / max(np.linalg.norm(way), 1e-6))
                    out[iy, iz, ix, k] = (mean, *way)
    # Even out neighbours, because furniture makes single cells jump.
    for _ in range(2):
        for axis in range(3):
            pad = np.concatenate([out.take([0], axis), out, out.take([-1], axis)], axis)
            size = out.shape[axis]
            out = .25 * pad.take(range(size), axis) + .5 * out + .25 * pad.take(range(2, size + 2), axis)
    # One picture: height layers below each other, daylight on the left and lamps on the right.
    img = np.zeros((n[1] * n[2], n[0] * 2, 4), np.float32)
    for k in range(2):
        v = out[..., k, :].reshape(n[1] * n[2], n[0], 4)
        img[:, k * n[0]:(k + 1) * n[0], 0] = np.sqrt(v[..., 0] / SCALE)
        img[:, k * n[0]:(k + 1) * n[0], 1:] = v[..., 1:] * .5 + .5
    b = bpy.data.images.new(space, img.shape[1], img.shape[0], alpha=True, is_data=True)
    b.alpha_mode = "CHANNEL_PACKED"
    b.pixels.foreach_set(img[::-1].clip(0, 1).ravel())     # The first row of the file is the lowest layer
    b.filepath_raw = os.path.join(OUT, space + ".png")
    b.file_format = "PNG"
    b.save()
    mid = out[min(2, n[1] - 1)]
    print(f"{space}: {n} cells from {lo.round(2)} to {hi.round(2)}, chest-height mean day {mid[..., 0, 0].mean():.3f}, lamp {mid[..., 1, 0].mean():.3f}")
    return dict(cells=[int(v) for v in n], low=[round(float(v), 4) for v in lo], high=[round(float(v), 4) for v in hi], scale=SCALE)


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "grids.json")
    info = json.load(open(path)) if os.path.exists(path) else {}
    for space in words or SPACES:
        info[space] = fit(space)
    with open(path, "w") as f:
        json.dump(info, f, indent="\t", sort_keys=True)
        f.write("\n")


main()
