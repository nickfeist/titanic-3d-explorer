"""Build the everyday props: one small GLB and one scene for each.

  assets/models/props/life/<prop>.glb    the prop ("Body"), its shade ("Contact"), and for
                                         a few its clear parts ("Glass") or flame ("Flame")
  assets/models/props/life/life_contact.webp   the shade that each casts where it rests
  assets/models/props/life/catalogue.json     sizes, triangles and places, for tests and notes
  scenes/props/life/<prop>.tscn          what a life scene places

life_shapes.py holds the shapes and the evidence for them, life_textures.py the patterns
and printed matter, and life_light.py measures the rooms' baked light. MaterialEnhancer
gives the finishes, by the material names "Prop_X".

blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_life_props.py [-- --prints] [-- --quick]
--prints draws the pictures again first. --quick shades roughly: never commit that.
No GPU is needed.
"""
import json
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(__file__))
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import life_textures
from interior_kit import Kit, V, blender
from life_shapes import PROPS

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "props", "life")
SCENES = os.path.join(ROOT, "scenes", "props", "life")
QUICK = "--quick" in sys.argv
RAYS, SHADE_RAYS = (24, 24) if QUICK else (96, 160)
CELL, GRID = 128, 8               # One picture of the shade for each prop
APART = {"Prop_Glass": "Glass", "Prop_Flame": "Flame"}
PATCH, LIFT = .0009, .0013       # Heights of the shade and of the prop: too small to see, enough to sort
FAR = .30                         # Metres beyond which nothing shades


def sphere(n):
    """Even directions over the upper half, more of them near the pole as light arrives."""
    i = np.arange(n) + .5
    r, a = np.sqrt(i / n), i * math.pi * (3 - math.sqrt(5))
    return np.column_stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)])


def openness(tree, point, normal, rays, floor):
    """The share of light that reaches a point, with a floor under the prop."""
    n = Vector(normal)
    x = n.orthogonal().normalized()
    y = n.cross(x)
    start = Vector(point) + n * .0008
    total = 0.0
    for a, b, c in rays:
        d = x * a + y * b + n * c
        hit = tree.ray_cast(start, d, FAR)[3]
        if floor and d.z < -1e-4:                          # Blender axes: z is up
            down = max(start.z, 0) / -d.z
            hit = down if hit is None or down < hit else hit
        # What it touches is itself lit, and matters less from further off.
        total += 1 if hit is None else .30 + .70 * min(1, hit / FAR) ** .7
    return total / len(rays)


def shade_vertices(obj, tree, floor):
    me, rays = obj.data, sphere(RAYS)
    values = np.array([openness(tree, v.co, v.normal, rays, floor) for v in me.vertices])
    # Vertices buried in a neighbouring part would read as black.
    edges = np.empty(len(me.edges) * 2, np.int64)
    me.edges.foreach_get("vertices", edges)
    a, b = edges.reshape(-1, 2).T
    count = np.bincount(np.r_[a, b], minlength=len(values)).clip(1)
    for _ in range(2):
        total = np.bincount(a, values[b], len(values)) + np.bincount(b, values[a], len(values))
        values = np.maximum(values, total / count * .75)
    colour = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    colour.data.foreach_set("color", np.column_stack([np.repeat(values[:, None], 3, 1), np.ones(len(values))]).astype(np.float32).ravel())
    me.color_attributes.active_color = colour
    me.color_attributes.render_color_index = 0


def ground(tree, lo, hi, index, sheet, wall):
    """Draw the shade round the foot, or behind a hung prop, and return its patch."""
    margin = min(.06, max(.014, .45 * (hi[2] - lo[2])))
    if wall is None:
        a0, a1, b0, b1 = lo[0] - margin, hi[0] + margin, lo[1] - margin, hi[1] + margin
        place, normal = lambda a, b: Vector((a, b, 0)), Vector((0, 0, 1))
    else:
        margin = .05
        a0, a1, b0, b1 = lo[0] - margin, hi[0] + margin, lo[2] - margin, hi[2] + margin
        place, normal = lambda a, b: Vector((a, -wall, b)), Vector((0, 1, 0))
    n, rays = CELL, sphere(SHADE_RAYS)
    step = 4 if QUICK else 2
    m = n // step
    x = normal.orthogonal().normalized()
    y = normal.cross(x)
    turned = [x * a + y * b + normal * c for a, b, c in rays]
    dark = np.zeros((m, m))
    for j in range(m):
        for i in range(m):
            p = place(a0 + (a1 - a0) * (i + .5) / m, b0 + (b1 - b0) * (j + .5) / m) + normal * .0006
            for d in turned:
                hit = tree.ray_cast(p, d, FAR)[3]
                if hit is not None:
                    dark[j, i] += 1 - .5 * hit / FAR
    dark /= len(rays)
    # Fade to nothing at the rim of the patch, so that it never shows as a square.
    e = np.minimum(np.arange(m) + .5, m - np.arange(m) - .5) / m
    rim = np.minimum.outer(np.minimum(1, e * (b1 - b0) / margin), np.minimum(1, e * (a1 - a0) / margin))
    dark = dark * np.clip(rim, 0, 1) ** .8
    for _ in range(1):                       # Even out the grain of the rays
        for axis in (0, 1):
            pad = np.concatenate([dark.take([0], axis), dark, dark.take([-1], axis)], axis)
            dark = .25 * pad.take(range(m), axis) + .5 * dark + .25 * pad.take(range(2, m + 2), axis)
    at = (np.arange(n) + .5) / step - .5
    low = np.clip(np.floor(at).astype(int), 0, m - 1)
    high, t = np.minimum(low + 1, m - 1), np.clip(at - low, 0, 1)
    rows = dark[low] * (1 - t[:, None]) + dark[high] * t[:, None]
    full = rows[:, low] * (1 - t) + rows[:, high] * t
    full[[0, -1]] = full[:, [0, -1]] = 0
    r, c = divmod(index, GRID)
    sheet[r * n:(r + 1) * n, c * n:(c + 1) * n] = full
    corners = [(a0, b0), (a1, b0), (a1, b1), (a0, b1)]
    mesh = bpy.data.meshes.new("Contact")
    pts = [place(a, b) + normal * PATCH for a, b in corners]
    order = (0, 1, 2, 3) if (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(normal) > 0 else (3, 2, 1, 0)
    mesh.from_pydata(pts, [], [order])
    uv = mesh.uv_layers.new(name="UVMap")
    size = GRID * n
    spots = [((c * n + .5 + (n - 1) * p) / size, (r * n + .5 + (n - 1) * q) / size) for p, q in ((0, 0), (1, 0), (1, 1), (0, 1))]
    uv.data.foreach_set("uv", [v for i in order for v in spots[i]])
    mesh.materials.append(bpy.data.materials.get("Prop_Contact") or bpy.data.materials.new("Prop_Contact"))
    obj = bpy.data.objects.new("Contact", mesh)
    bpy.context.collection.objects.link(obj)
    return obj, margin


def scene(key, spec, parts, lit=False):
    name = "".join(w.title() for w in key.split("_")) + ("Lit" if lit else "")
    end = spec["end"]
    text = f'[gd_scene format=3]\n\n[ext_resource type="PackedScene" path="res://assets/models/props/life/{key}.glb" id="model"]\n\n[node name="{name}" instance=ExtResource("model")]\n'
    for part in parts:
        text += f'\n[node name="{part}" parent="." index="{parts.index(part)}"]\n'
        if part == "Contact":
            text += f"cast_shadow = 0\nvisibility_range_end = {end * .6:.1f}\n"
            continue
        if part in ("Glass", "Flame"):
            text += "cast_shadow = 0\n"
        if part == "Flame" and not lit:
            text += "visible = false\n"
        text += f"visibility_range_end = {end:.1f}\n"
    if lit:
        text += '\n[node name="Glow" type="OmniLight3D" parent="." index="%d"]\nposition = Vector3(0, 0.135, 0)\nlight_color = Color(1, 0.68, 0.36, 1)\nlight_energy = 0.4\nlight_size = 0.02\nlight_cull_mask = 1\nomni_range = 3.2\nomni_attenuation = 1.4\n' % len(parts)
        text += "distance_fade_enabled = true\ndistance_fade_begin = 30.0\n"
    with open(os.path.join(SCENES, key + ("_lit" if lit else "") + ".tscn"), "w") as f:
        f.write(text)


def main():
    started = time.time()
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SCENES, exist_ok=True)
    if "--prints" in sys.argv:
        life_textures.draw()
    sheet = np.zeros((GRID * CELL, GRID * CELL))
    catalogue, total = {}, 0
    assert len(PROPS) <= GRID * GRID
    for index, (key, spec) in enumerate(PROPS.items()):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        k = Kit(1912 + index)
        spec["build"](k)
        every = [p for part in k.detail.values() for p in part[0]]
        if not spec["hung"]:
            # Rest it on the ground, above its patch of shade.
            foot = min(p.y for p in every)
            assert -.012 < foot < .012, f"{key} is {foot * 1000:.1f} mm from the ground"
            for part in k.detail.values():
                part[0][:] = [V(p.x, p.y - foot + LIFT, p.z) for p in part[0]]
        clear = {APART[m]: {m: k.detail.pop(m)} for m in list(k.detail) if m in APART}
        body = k.make_object("Body", k.detail, True)
        co = np.array([v.co for v in body.data.vertices])
        lo, hi = co.min(0), co.max(0)
        tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
        shade_vertices(body, tree, not spec["hung"])
        contact, margin = ground(tree, lo, hi, index, sheet, 0.0 if spec["hung"] else None)
        objects = [body, contact]
        for name, layer in clear.items():
            objects.append(k.make_object(name, layer, True))
        for mat in bpy.data.materials:
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if mat.name == "Prop_Glass":
                bsdf.inputs["Base Color"].default_value, bsdf.inputs["Roughness"].default_value = (.8, .9, .88, 1), .05
        path = os.path.join(OUT, key + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True, export_materials="EXPORT",
                                  export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True, export_animations=False)
        names = sorted(o.name for o in objects)
        scene(key, spec, names)
        if "Flame" in names:
            scene(key, spec, names, True)
        tris = sum(len(p.vertices) - 2 for o in objects for p in o.data.polygons)
        total += tris
        size = [round(float(v), 3) for v in (hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1])]
        catalogue[key] = dict(title=spec["title"], size=size, triangles=tris, rests=spec["rests"], places=spec["places"], margin=round(float(margin), 3), hung=spec["hung"],
                              wall=spec["wall"], low=[round(float(v), 4) for v in (lo[0], lo[2], -hi[1])], high=[round(float(v), 4) for v in (hi[0], hi[2], -lo[1])])
        print(f"[life] {key}: {size}, {tris} triangles, {os.path.getsize(path) // 1024} KiB, {time.time() - started:.0f} s", flush=True)
    life_textures.save("life_contact", np.repeat(np.clip(sheet, 0, 1)[..., None], 3, 2))
    with open(os.path.join(OUT, "catalogue.json"), "w") as f:
        json.dump(catalogue, f, indent="\t")
        f.write("\n")
    print(f"[life] {len(catalogue)} props, {total} triangles, {time.time() - started:.0f} s")


main()
