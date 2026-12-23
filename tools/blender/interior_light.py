"""Bake a period room's light with Cycles, then export its GLB.

R  daylight from the sky, dome and windows
G  lamplight
B  contact shading
Values are square roots, so eight bits hold the dark corners. The shell stores
them in a texture on UV2 and detail parts in vertex colours. The game blends R
and G through the day/night change. Direct sun stays live in the engine, so
only its bounce is baked.
"""
import math
import os
import sys
import time

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "assets"))
# The engine's daytime sun: travel direction in Godot axes, and its energy.
SUN_DIRECTION, SUN_ENERGY = (-.668, -.407, -.623), 2.65
QUICK = "--quick" in sys.argv  # Low sample count for checking geometry.


def _bake_materials(reflectance, emitters, glow):
    """Swap in plain diffuse materials so metal and tint cannot skew the light."""
    out = {}
    for mat in bpy.data.materials:
        key = mat.name.replace("RoomV_", "Room_")
        mat.use_nodes = True
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        nodes.clear()
        end = nodes.new("ShaderNodeOutputMaterial")
        strength = emitters.get(mat.name, 0) if glow else 0
        if mat.name in emitters:
            # Unlit glass lets light through, so a lamp can sit inside its bowl.
            e = nodes.new("ShaderNodeEmission" if strength else "ShaderNodeBsdfTransparent")
            if strength:
                e.inputs["Strength"].default_value = strength
            links.new(e.outputs[0], end.inputs[0])
        else:
            b = nodes.new("ShaderNodeBsdfDiffuse")
            k = reflectance.get(key, .45)
            b.inputs["Color"].default_value = (k, k, k, 1)
            links.new(b.outputs[0], end.inputs[0])
        out[mat.name] = nodes
    return out


def _smooth_seams(mesh, values):
    """Lift vertices buried inside a neighbouring part. They would read as black."""
    edges = np.empty(len(mesh.edges) * 2, np.int64)
    mesh.edges.foreach_get("vertices", edges)
    a, b = edges.reshape(-1, 2).T
    count = np.bincount(np.r_[a, b], minlength=len(values))[:, None].clip(1)
    for _ in range(3):
        total = np.zeros_like(values)
        np.add.at(total, a, values[b])
        np.add.at(total, b, values[a])
        values = np.maximum(values, total / count * .72)
    return values


def finish(kit, name, day, lamps, reflectance, size=2048, samples=192, detail_samples=128, scale=(1, 1)):
    """day: {material: emission} seen by day. lamps: [(pos, watts, radius)] plus
    {material: emission} by night. Writes <name>.glb and <name>_light.png."""
    started = time.time()
    shell = kit.make_object("Shell", kit.shell, False)
    detail = kit.make_object("Detail", kit.detail, True)
    # Panes never cast shadows and sun blockers do nothing else, so each is its own mesh.
    apart = {"Panes": "WindowGlass", "Blockers": "Blocker"}
    extra = [kit.make_object("Plain", {k: v for k, v in kit.plain.items() if k not in apart.values()}, True)]
    extra += [kit.make_object(n, {m: kit.plain[m]}, True) for n, m in apart.items() if m in kit.plain]
    unseen = kit.make_object("BakeOnly", kit.bake_only, False) if kit.bake_only else None
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "METAL"
    sc.cycles.device = "GPU"
    sc.cycles.max_bounces = sc.cycles.diffuse_bounces = 6
    sc.world = bpy.data.worlds.new("Dark")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0, 0, 0, 1)
    sc.world.light_settings.distance = .9
    sc.render.bake.margin = 6
    if QUICK:
        size, samples, detail_samples = size // 2, 24, 12

    bpy.context.view_layer.objects.active = shell
    shell.select_set(True)
    uv2 = shell.data.uv_layers.new(name="Light")
    shell.data.uv_layers.active = uv2
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=3.0 / size, area_weight=0, correct_aspect=False,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    image = bpy.data.images.new("Light", size, size, alpha=False, float_buffer=True)
    colour = detail.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    detail.data.color_attributes.active_color = colour
    detail.data.color_attributes.render_color_index = 0

    points = []
    for pos, watts, radius in lamps[0]:
        light = bpy.data.lights.new("Lamp", "POINT")
        light.energy, light.shadow_soft_size = watts, radius
        obj = bpy.data.objects.new("Lamp", light)
        obj.location = (pos[0], -pos[2], pos[1])
        sc.collection.objects.link(obj)
        points.append(obj)
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = SUN_ENERGY * math.pi / scale[0]
    x, y, z = SUN_DIRECTION
    sun.rotation_euler = Vector((x, -z, y)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(sun)
    baked = {}
    emitters = {**{k: 0 for k in lamps[1]}, **day}
    for key in ("day", "sun", "lamp", "contact"):
        active = day if key == "day" else lamps[1] if key == "lamp" else {}
        nodes = _bake_materials(reflectance, {k: active.get(k, 0) for k in emitters}, True)
        for mat_nodes in nodes.values():
            target = mat_nodes.new("ShaderNodeTexImage")
            target.image = image
            mat_nodes.active = target
        for p in points:
            p.hide_render = key != "lamp"
        sun.hide_render = key != "sun"
        # Glazing and lamp glass emit. They are not part of the baked surfaces.
        for obj, store, count in ((shell, "IMAGE_TEXTURES", samples), (detail, "VERTEX_COLORS", detail_samples)):
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            sc.cycles.samples = count // 3 if key == "contact" else count
            options = dict(target=store, use_clear=True)
            if key == "contact":
                bpy.ops.object.bake(type="AO", **options)
            else:
                bpy.ops.object.bake(type="DIFFUSE", pass_filter={"INDIRECT"} if key == "sun" else {"DIRECT", "INDIRECT"}, **options)
            if obj is shell:
                data = np.empty(size * size * 4, np.float32)
                image.pixels.foreach_get(data)
            else:
                data = np.empty(len(obj.data.vertices) * 4, np.float32)
                colour = obj.data.color_attributes["Col"]
                colour.data.foreach_get("color", data)
            baked[key, obj.name] = data.reshape(-1, 4)[:, 0].copy()
        print(f"[interior_light] {name} {key} {time.time() - started:.1f}s", flush=True)

    def pack(which):
        field = np.stack([(baked["day", which] + baked["sun", which]) * scale[0], baked["lamp", which] * scale[1], baked["contact", which]], 1)
        print(f"[interior_light] {which} mean {field.mean(0).round(3)} p99 {np.percentile(field, 99, axis=0).round(3)}")
        return field

    field = pack("Shell").reshape(size, size, 3)
    # Edge-preserving filter for the remaining path noise.
    for _ in range(2):
        total, weight = field.copy(), np.ones((size, size, 1), np.float32)
        for axis in (0, 1):
            for shift in (-1, 1):
                near = np.roll(field, shift, axis)
                w = np.exp(-(np.abs(near - field).max(2, keepdims=True) / (.03 + .25 * field.max(2, keepdims=True))) ** 2)
                total, weight = total + near * w, weight + w
        field = total / weight
    pixels = np.ones((size, size, 4), np.float32)
    pixels[..., :3] = np.sqrt(np.clip(field, 0, 1))
    out = bpy.data.images.new("LightOut", size, size, alpha=False)
    out.colorspace_settings.name = "Non-Color"
    out.pixels.foreach_set(pixels.ravel())
    out.filepath_raw = os.path.join(ROOT, "textures", name + "_light.png")
    out.file_format = "PNG"
    out.save()

    values = _smooth_seams(detail.data, pack("Detail"))
    rgba = np.ones((len(values), 4), np.float32)
    rgba[:, :3] = np.sqrt(np.clip(values, 0, 1))
    # The exporter treats colours as linear, which is what the shader expects.
    detail.data.color_attributes["Col"].data.foreach_set("color", rgba.ravel())

    shell.data.uv_layers.active = shell.data.uv_layers["UVMap"]
    shell.data.uv_layers["UVMap"].active_render = True
    for p in points + [sun] + ([unseen] if unseen else []):
        bpy.data.objects.remove(p, do_unlink=True)
    # Neutral, named materials. MaterialEnhancer supplies the finishes.
    for mat in bpy.data.materials:
        mat.node_tree.nodes.clear()
        end = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
        mat.node_tree.links.new(bsdf.outputs[0], end.inputs[0])
    path = os.path.join(ROOT, "models", "interiors", name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True,
                              export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_active_vertex_color_when_no_material=True)
    tris = sum(len(p.vertices) - 2 for o in (shell, detail, *extra) for p in o.data.polygons)
    print(f"[interior_light] {name}: {tris} triangles, {os.path.getsize(path) // 1024} KiB, {time.time() - started:.1f}s")
