"""Draws the Chart in assets/ui/chart/ from the game's own ship: the starboard profile, cut open
at the rooms that can be entered, and the plan from above.

    blender --background --factory-startup --python-exit-code 1 --python tools/ui/build_chart.py
    ... -- profile          (or plan, or both if left out)

Run it again after a change to the exterior, its details or a room. It renders what each point
of the ship is (its slope, depth and material) at twice the final size, and rules a line
wherever one of them changes. Each drawing comes in three sizes with lines of the same weight,
so that it is as sharp from afar as close by, and with a watercolour wash.

scripts/ui/chart/chart_drawing.gd repeats LENGTH, PROFILE, PLAN and the rooms' boxes. Change both.
"""

import math
import os
import re
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np
from mathutils import Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS = os.path.join(ROOT, "assets", "models")
OUT = os.path.join(ROOT, "assets", "ui", "chart")
SHIP = ("exterior/titanic_exterior", "props/boat_deck_details", "props/ship_detail")

LENGTH = (-138.0, 138.0)   # across the sheet, bow at the right
PROFILE = (-12.0, 55.0)    # metres above the waterline
PLAN = (-16.0, 16.0)       # starboard at the foot
FINE = 16384               # pixels across, before the lines are drawn
PX = FINE / (LENGTH[1] - LENGTH[0])
STRIPS = 4

# Each room: origin in Godot ship space (docs/SHIP_GEOMETRY_REFERENCE.md), the plane it is cut
# at (metres to starboard of its origin), and the box shown: aft end, fore end, floor, ceiling.
ROOMS = {
    "boiler_room": ((0.0, -8.4, -67.5), 9.0, (-8.2, 8.1, -0.1, 8.7)),
    "swimming_bath": ((9.8, 1.2, -46.75), 0.6, (-7.25, 7.25, -2.35, 2.55)),
    "second_class_library": ((0.0, 9.5, 75.0), 2.0, (-6.1, 6.1, -0.05, 2.75)),
    "second_class_stateroom": ((10.0, 3.6, 75.0), 0.0, (-1.6, 1.6, -0.05, 2.4)),
    "third_class_general_room": ((5.8, 10.2, 112.0), 1.0, (-5.6, 5.6, -0.05, 2.55)),
    "third_class_cabin": ((10.35, 1.7, 100.0), 0.0, (-1.3, 1.3, -0.05, 2.2)),
    "cafe_parisien": ((11.55, 12.10, 36.07), 0.3, (-12.4, 12.4, -0.05, 2.6)),
    "grand_staircase": ((0.0, 14.89, -45.53), 0.0, (-5.6, 4.1, -0.05, 5.6)),
    "marconi_room": ((0.0, 17.87, -52.0), 0.0, (-2.3, 2.3, -0.05, 2.75)),
}

# Watercolour, by the first of these words found in a material's name.
WASHES = [
    (("glass", "pane"), (0.70, 0.78, 0.80)),
    (("antifouling", "hull_red"), (0.88, 0.68, 0.58)),
    (("hull_white", "house_white"), (1.0, 1.0, 1.0)),
    (("funnel_black", "soot"), (0.50, 0.52, 0.57)),
    (("hull_black",), (0.73, 0.77, 0.82)),
    (("cowl_red", "buoyred"), (0.85, 0.55, 0.45)),
    (("buff",), (0.94, 0.80, 0.57)),
    (("bronze", "brass", "gold"), (0.88, 0.76, 0.48)),
    (("teak", "wood", "plank", "mahogany", "oak", "hatch"), (0.93, 0.85, 0.71)),
    (("canvas", "hemp", "rope"), (0.92, 0.87, 0.75)),
    (("iron", "steel", "graphite", "grey", "roof", "boiler", "coal"), (0.78, 0.78, 0.77)),
]


def write_png(name, grey_or_rgb):
    data = np.clip(grey_or_rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
    high, wide = data.shape[:2]
    rows = data.reshape(high, -1)
    raw = np.concatenate([np.zeros((high, 1), np.uint8), rows], axis=1).tobytes()

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    header = struct.pack(">IIBBBBB", wide, high, 8, 0 if data.ndim == 2 else 2, 0, 0, 0)
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name + ".png"), "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print("[chart] %s %dx%d" % (name, wide, high))


names = []


def base_name(material):
    return re.sub(r"\.\d+$", "", material.name) if material else ""


def new_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.max_bounces = 0
    scene.cycles.pixel_filter_type = "BOX"
    scene.cycles.filter_width = 0.01
    scene.render.film_transparent = False
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.render.image_settings.color_depth = "32"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Raw"
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = "ORTHO"
    camera.data.sensor_fit = "HORIZONTAL"
    scene.collection.objects.link(camera)
    scene.camera = camera
    return scene


def bring_in(model, at=(0.0, 0.0, 0.0)):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, model + ".glb"))
    for obj in set(bpy.data.objects) - before:
        if obj.type == "MESH" and obj.name.startswith("Blockers"):
            obj.hide_render = True
        if obj.parent is None:
            obj.matrix_world = Matrix.Translation((at[0], -at[2], at[1])) @ obj.matrix_world
        if obj.type != "MESH" or "kind" in obj.data.attributes:
            continue
        mesh = obj.data
        ids = []
        for material in mesh.materials:
            name = base_name(material)
            if name not in names:
                names.append(name)
            ids.append(names.index(name))
        slots = np.zeros(len(mesh.polygons), np.int32)
        mesh.polygons.foreach_get("material_index", slots)
        kinds = np.array(ids or [0], np.float32)[np.minimum(slots, max(len(ids) - 1, 0))]
        mesh.attributes.new("kind", "FLOAT", "FACE").data.foreach_set("value", kinds)


def measuring_material(across, up, back):
    """Emits (slope across, slope up, 100 * material + depth), each made positive."""
    material = bpy.data.materials.new("measure")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    geometry = nodes.new("ShaderNodeNewGeometry")
    kind = nodes.new("ShaderNodeAttribute")
    kind.attribute_name = "kind"

    def along(vector, axis, scale, offset):
        dot = nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        links.new(vector, dot.inputs[0])
        dot.inputs[1].default_value = axis
        sum_ = nodes.new("ShaderNodeMath")
        sum_.operation = "MULTIPLY_ADD"
        links.new(dot.outputs["Value"], sum_.inputs[0])
        sum_.inputs[1].default_value, sum_.inputs[2].default_value = scale, offset
        return sum_.outputs[0]
    joined = nodes.new("ShaderNodeCombineXYZ")
    links.new(along(geometry.outputs["Normal"], across, 1.0, 2.0), joined.inputs[0])
    links.new(along(geometry.outputs["Normal"], up, 1.0, 2.0), joined.inputs[1])
    both = nodes.new("ShaderNodeMath")
    both.operation = "MULTIPLY_ADD"
    links.new(kind.outputs["Fac"], both.inputs[0])
    both.inputs[1].default_value = 100.0
    links.new(along(geometry.outputs["Position"], back, 0.5, 40.0), both.inputs[2])
    links.new(both.outputs[0], joined.inputs[2])
    glow = nodes.new("ShaderNodeEmission")
    links.new(joined.outputs[0], glow.inputs[0])
    links.new(glow.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return material


VIEWS = {  # right, up and towards the eye, in Blender axes
    "profile": ((0, 1, 0), (0, 0, 1), (1, 0, 0)),
    "plan": ((0, 1, 0), (-1, 0, 0), (0, 0, 1)),
}


def look(scene, view, left, right, low, high, cut_from, cut_to):
    """The raw measures of a window on the ship, top row first. Nothing there is 0."""
    across, up, back = VIEWS[view]
    wide, tall = round((right - left) * PX), round((high - low) * PX)
    scene.render.resolution_x, scene.render.resolution_y = wide, tall
    camera = scene.camera
    camera.data.ortho_scale = right - left
    camera.data.clip_start, camera.data.clip_end = 0.001, cut_from - cut_to
    turn = Matrix((across, up, back)).transposed().to_4x4()
    at = [across[i] * (left + right) / 2 + up[i] * (low + high) / 2 + back[i] * cut_from for i in range(3)]
    camera.matrix_world = Matrix.Translation(at) @ turn
    bpy.context.view_layer.material_override = measuring_material(across, up, back)
    path = os.path.join(tempfile.gettempdir(), "titanic_chart_%d.exr" % os.getpid())
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    flat = np.empty(wide * tall * 4, np.float32)
    image.pixels.foreach_get(flat)
    bpy.data.images.remove(image)
    os.remove(path)
    return np.flipud(flat.reshape(tall, wide, 4)[:, :, :3]).copy()


def rule_lines(raw):
    """Ink from 0 to 1: outlines strongest, then folds and changes of material."""
    kind = np.floor(raw[:, :, 2] / 100.0)
    depth = (raw[:, :, 2] - kind * 100.0) * 2.0
    kind[raw[:, :, 0] == 0.0] = -1.0
    ink = np.zeros(depth.shape, np.float32)
    for axis in (0, 1):
        a, b, c = (np.roll(depth, s, axis) for s in (1, 0, -1))
        bend = np.abs(a + c - 2.0 * b)
        ink = np.maximum(ink, np.where(bend > 0.45, 1.0, np.where(bend > 0.05, 0.62, 0.0)))
        fold = np.abs(raw[:, :, 0] - np.roll(raw[:, :, 0], 1, axis)) + np.abs(raw[:, :, 1] - np.roll(raw[:, :, 1], 1, axis))
        ink = np.maximum(ink, np.where(fold > 0.55, 0.50, 0.0))
        ink = np.maximum(ink, np.where(kind != np.roll(kind, 1, axis), 0.55, 0.0))
        ink = np.maximum(ink, np.where((kind < 0) != (np.roll(kind, 1, axis) < 0), 1.0, 0.0))
    # Lone specks, where two plates touch, are not drawn.
    marked = np.pad((ink > 0).astype(np.int32), ((9, 8), (9, 8))).cumsum(0).cumsum(1)
    near = marked[17:, 17:] - marked[:-17, 17:] - marked[17:, :-17] + marked[:-17, :-17]
    ink[near < 26] = 0.0
    ink[[0, -1]] = 0.0
    ink[:, [0, -1]] = 0.0
    return ink.astype(np.float32)


def smaller(image, times):
    high, wide = image.shape[0] // times * times, image.shape[1] // times * times
    rows = image[:high, :wide].reshape((high // times, times, wide // times, times) + image.shape[2:])
    return rows.mean(axis=(1, 3))


def wash(raw):
    """Colour laid on the paper, by material, a little darker where a surface turns away."""
    kind = np.floor(raw[:, :, 2] / 100.0).astype(np.int32)
    paint = np.ones((len(names) + 1000, 3), np.float32)
    for i, name in enumerate(names):
        for words, tint in WASHES:
            if any(w in name.lower() for w in words):
                paint[i] = tint
                break
    colour = paint[np.clip(kind, 0, len(paint) - 1)]
    slope = np.clip(np.hypot(raw[:, :, 0] - 2.0, raw[:, :, 1] - 2.0), 0.0, 1.0)
    colour = colour * (1.0 - 0.22 * slope ** 2)[:, :, None]
    colour[raw[:, :, 0] == 0.0] = 1.0
    return colour


def finish(name, raw, boxes=()):
    ink = rule_lines(raw)
    for box in boxes:  # the cut edge of the ship round an open room
        left, right, top, foot = box
        band = 11
        for edge in ((slice(top - band, top), slice(left - band, right + band)), (slice(foot, foot + band), slice(left - band, right + band)),
                     (slice(top, foot), slice(left - band, left)), (slice(top, foot), slice(right, right + band))):
            ink[edge] = 1.0
    write_png(name + "_near", 1.0 - np.exp(-2.6 * smaller(ink, 2)))
    write_png(name + "_mid", 1.0 - np.exp(-3.0 * smaller(ink, 4)))
    write_png(name + "_far", 1.0 - np.exp(-2.6 * smaller(np.where(ink > 0.9, ink * 1.25, ink * 0.62), 8)))
    colour = smaller(wash(raw[::2, ::2]), 4)
    for box in boxes:
        left, right, top, foot = (v // 8 for v in box)
        colour[top:foot, left:right] = 1.0 - (1.0 - colour[top:foot, left:right]) * 0.75
    write_png(name + "_wash", colour)


def draw(view):
    names.clear()
    names.append("")
    scene = new_scene()
    for model in SHIP:
        bring_in(model)
    low, high = PROFILE if view == "profile" else PLAN
    raw = np.zeros((round((high - low) * PX), FINE, 3), np.float32)
    step = (LENGTH[1] - LENGTH[0]) / STRIPS
    for i in range(STRIPS):
        left = LENGTH[0] + i * step
        part = look(scene, view, left, left + step, low, high, 60.0, -0.7 if view == "profile" else -14.0)
        wide = FINE // STRIPS
        raw[:part.shape[0], i * wide:(i + 1) * wide] = part[:raw.shape[0], :wide]
    boxes = []
    if view == "profile":
        for room, (origin, cut, box) in ROOMS.items():
            scene = new_scene()
            bring_in("interiors/" + room, origin)
            left, right = box[0] - origin[2], box[1] - origin[2]
            floor, top = origin[1] + box[2], origin[1] + box[3]
            part = look(scene, view, left, right, floor, top, origin[0] + cut, origin[0] - 14.0)
            x, y = round((left - LENGTH[0]) * PX), round((high - top) * PX)
            raw[y:y + part.shape[0], x:x + part.shape[1]] = part
            boxes.append((x, x + part.shape[1], y, y + part.shape[0]))
    print("[chart] materials", sorted(names))
    finish(view, raw, boxes)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for wanted in args or ["profile", "plan"]:
    draw(wanted)
