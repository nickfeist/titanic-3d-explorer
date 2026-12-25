"""Measure the baked light around any point of a finished room, for loose props.

A room's lamps are baked into its surfaces, so a new object would stand unlit among them.
Each surface already records the light arriving where it lies, from the side it faces. For
a grid of points this fits how much light arrives in all and from which direction, giving
the nearest surfaces most weight, so that a cup matches the table under it. It is the same
idea as F03's grids for people, with smaller cells. It reads the rooms and changes none.

Writes, in assets/models/props/life/light/: <space>_day.png and <space>_lamp.png, which
Godot imports as 3D textures, and grids.gd with the bounds. Run it for a room again after
rebuilding that room, then import and run the tests:

blender --background --factory-startup --python-exit-code 1 --python tools/blender/life_light.py [-- spaces]
"""
import json
import os
import re
import sys
import time

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets"))
OUT = os.path.join(ROOT, "models", "props", "life", "light")
SPACES = ("grand_staircase", "cafe_parisien", "second_class_library", "second_class_stateroom",
          "third_class_general_room", "third_class_cabin", "boiler_room", "swimming_bath")
CELL, LAYER, REACH, DENSITY = .36, .28, .9, 160
SCALE = 2.0      # The brightest mean the red channel can hold

IMPORT = """[remap]

importer="3d_texture"
type="CompressedTexture3D"

[deps]

source_file="res://assets/models/props/life/light/%s"

[params]

compress/mode=0
mipmaps/generate=false
slices/horizontal=1
slices/vertical=%d
"""


def samples(space):
    """Places, facings and baked (day, lamp, contact) roots, in the room's Godot axes."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "interiors", space + ".glb"))
    img = bpy.data.images.load(os.path.join(ROOT, "textures", space + "_light.png"))
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    rng = np.random.default_rng(7)
    place, facing, light = [], [], []

    def read(items, name, width, kind=np.float32):
        out = np.empty(len(items) * width, kind)
        items.foreach_get(name, out)
        return out.reshape(-1, width) if width > 1 else out

    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        me = o.data
        me.calc_loop_triangles()
        names = [m.name if m else "" for m in me.materials] or [""]
        mat = read(me.loop_triangles, "material_index", 1, np.int32)
        loops, verts = read(me.loop_triangles, "loops", 3, np.int32), read(me.loop_triangles, "vertices", 3, np.int32)
        m = np.array(o.matrix_world)
        tri = (read(me.vertices, "co", 3) @ m[:3, :3].T + m[:3, 3])[verts]
        nrm = read(me.corner_normals, "vector", 3) @ m[:3, :3].T
        area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
        uv = read(me.uv_layers[1].data, "uv", 2) if len(me.uv_layers) > 1 else None
        colour = me.color_attributes[0] if me.color_attributes else None
        for prefix in ("Room_", "RoomV_"):
            rows = np.nonzero(np.array([s.startswith(prefix) for s in names])[mat])[0]
            if not len(rows) or (uv is None if prefix == "Room_" else colour is None) or area[rows].sum() <= 0:
                continue
            count = int(np.clip(area[rows].sum() * DENSITY, 200, 400000))
            pick = rng.choice(rows, count, p=area[rows] / area[rows].sum())
            b = rng.random((count, 2))
            b = np.where(b.sum(1, keepdims=True) > 1, 1 - b, b)
            b = np.column_stack([1 - b.sum(1), b])[..., None]
            place.append((tri[pick] * b).sum(1))
            facing.append((nrm[loops[pick]] * b).sum(1))
            if prefix == "Room_":
                at = (uv[loops[pick]] * b).sum(1)
                light.append(px[(at[:, 1] % 1 * h).astype(int).clip(0, h - 1), (at[:, 0] % 1 * w).astype(int).clip(0, w - 1), :3])
            else:
                col = read(colour.data, "color", 4)[:, :3]
                light.append((col[loops[pick] if colour.domain == "CORNER" else verts[pick]] * b).sum(1))
    turn = lambda v: np.column_stack([v[:, 0], v[:, 2], -v[:, 1]])
    place, facing = turn(np.vstack(place)), turn(np.vstack(facing))
    facing /= np.linalg.norm(facing, axis=1, keepdims=True).clip(1e-6)
    return place, facing, np.vstack(light).clip(0, 1)


def fit(space):
    started = time.time()
    place, facing, light = samples(space)
    ends = lambda axis, lo, hi: np.quantile(place[:, axis], (lo, hi))
    (x0, x1), (z0, z1), (y0, y1) = ends(0, .002, .998), ends(2, .002, .998), ends(1, .001, .995)
    lo, hi = np.array([x0, min(0, y0), z0]), np.array([x1, y1, z1])
    n = np.maximum(np.round((hi - lo) / (CELL, LAYER, CELL)).astype(int), 2)
    step = (hi - lo) / n
    contact = light[:, 2]
    # A prop has its own contact shading, so take away the surface's.
    value = light[:, :2] ** 2 / contact[:, None].clip(.45, 1)
    basis = np.column_stack([np.ones(len(place)), facing])
    # Sort the samples into boxes one reach wide, so that each point looks at 27 of them.
    box = np.floor((place - lo) / REACH).astype(int) + 1
    size = box.max(0) + 3
    box = box.clip(0, size - 1)
    key = np.ravel_multi_index(box.T, size)
    order = np.argsort(key)
    first = np.searchsorted(key[order], np.arange(size.prod() + 1))
    few = np.random.default_rng(3).choice(len(place), min(len(place), 12000), replace=False)
    out = np.zeros((n[1], n[2], n[0], 2, 4))
    for iy, iz, ix in np.ndindex(n[1], n[2], n[0]):
        at = lo + (np.array([ix, iy, iz]) + .5) * step
        b = np.floor((at - lo) / REACH).astype(int) + 1
        rows = []
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                c = b + (dx, dy, -1)
                if (c[:2] < 0).any() or (c[:2] >= size[:2]).any():
                    continue
                k = np.ravel_multi_index((c[0], c[1], max(c[2], 0)), size)
                rows.append(order[first[k]:first[min(k + 3, size.prod())]])
        near = np.concatenate(rows) if rows else np.empty(0, int)
        d2 = ((place[near] - at) ** 2).sum(1)
        keep = d2 < REACH ** 2
        near, d2 = near[keep], d2[keep]
        if len(near) < 60:       # Open air: take the nearest surfaces there are
            d2 = ((place[few] - at) ** 2).sum(1)
            near = np.argpartition(d2, 60)[:60]
            near, d2 = few[near], d2[near]
        w = contact[near] ** 3 / (d2 + .03)
        a = basis[near]
        g = (a * w[:, None]).T @ a + np.diag([1e-6, .04, .04, .04]) * w.sum()
        fitted = np.linalg.solve(g, (a * w[:, None]).T @ value[near])
        for k in range(2):
            mean = max(fitted[0, k], 1e-4)
            way = fitted[1:, k] / mean
            out[iy, iz, ix, k] = (mean, *(way * min(1, .92 / max(np.linalg.norm(way), 1e-6))))
    # Even out neighbours a little, because furniture makes single cells jump.
    for axis in range(3):
        pad = np.concatenate([out.take([0], axis), out, out.take([-1], axis)], axis)
        count = out.shape[axis]
        out = .2 * pad.take(range(count), axis) + .6 * out + .2 * pad.take(range(2, count + 2), axis)
    for k, name in enumerate(("day", "lamp")):
        v = out[..., k, :].reshape(n[1] * n[2], n[0], 4)     # Layers of the picture are heights
        img = np.dstack([np.sqrt(v[..., 0] / SCALE), v[..., 1:] * .5 + .5]).astype(np.float32)
        b = bpy.data.images.new(name, n[0], n[1] * n[2], alpha=True, is_data=True)
        b.alpha_mode = "CHANNEL_PACKED"
        b.pixels.foreach_set(img[::-1].clip(0, 1).ravel())
        file = f"{space}_{name}.png"
        b.filepath_raw, b.file_format = os.path.join(OUT, file), "PNG"
        b.save()
        kept = os.path.join(OUT, file + ".import")
        text = open(kept).read() if os.path.exists(kept) else IMPORT % (file, n[1])
        with open(kept, "w") as f:
            f.write(re.sub(r"slices/vertical=\d+", f"slices/vertical={n[1]}", text))
    # How well the grid gives back the light on the surfaces themselves.
    seen = np.nonzero(contact > .6)[0]       # Not those buried under furniture
    pick = np.random.default_rng(1).choice(seen, 4000)
    cell = np.floor((place[pick] - lo) / step).astype(int).clip(0, n - 1)
    v = out[cell[:, 1], cell[:, 2], cell[:, 0]]
    back = v[..., 0] * (1 + (v[..., 1:] * facing[pick][:, None]).sum(2)).clip(0)
    print(f"[life_light] {space}: {n} cells, median error day {np.median(np.abs(back - value[pick])[:, 0]):.3f} of {value[seen, 0].mean():.3f},"
          f" lamps {np.median(np.abs(back - value[pick])[:, 1]):.3f} of {value[seen, 1].mean():.3f}, {time.time() - started:.0f} s", flush=True)
    return dict(low=[round(float(v), 4) for v in lo], high=[round(float(v), 4) for v in hi])


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "grids.gd")
    info = json.loads(re.search(r"GRIDS := (\{.*\})", open(path).read(), re.S)[1]) if os.path.exists(path) else {}
    for space in words or SPACES:
        info[space] = fit(space)
    with open(path, "w") as f:
        f.write("extends RefCounted\n\n## Written by tools/blender/life_light.py. Corners of each room's light grid, in the space's own metres.\n")
        f.write(f"const SCALE := {SCALE}\nconst GRIDS := {json.dumps(info, indent=chr(9), sort_keys=True)}\n")


if __name__ == "__main__":
    main()
