"""Builds the menu art in assets/ui/art/: brass parts, paper grain and ornaments.

    blender --background --factory-startup --python-exit-code 1 --python tools/ui/build_ui_art.py
    ... -- switch pointer plate ornament paper      (any of them, all if left out)

The brass is modelled and lit, so it takes the light like the ship's own fittings. Sizes
are three or four times the size on a 1080p screen, enough for 2560 x 1440 and beyond.
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "art")
FRAMES = 9  # the knife switch, from open to closed


def save(name, rgba):
    height, width = rgba.shape[:2]
    image = bpy.data.images.new(name, width, height, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.flipud(rgba).astype(np.float32).ravel())
    image.filepath_raw = os.path.join(OUT, name + ".png")
    image.file_format = "PNG"
    image.save()
    print("[ui_art] %s %dx%d" % (name, width, height))


# --- Modelled parts ---

def new_scene(width, height, span):
    """An empty scene seen square on along -Y. `span` is the width in view."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 160
    scene.cycles.use_denoising = False
    scene.cycles.seed = 1912
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = span
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.location = (0, -10, 0)
    camera.rotation_euler = (math.pi / 2, 0, 0)
    # A dim room with a bright skylight band, which is what makes brass look like brass.
    world = bpy.data.worlds.new("world")
    scene.world = world
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    coord, split, ramp = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeSeparateXYZ"), nodes.new("ShaderNodeValToRGB")
    remap = nodes.new("ShaderNodeMapRange")
    remap.inputs["From Min"].default_value = -1.0
    links.new(coord.outputs["Generated"], split.inputs[0])
    links.new(split.outputs["Z"], remap.inputs["Value"])
    links.new(remap.outputs[0], ramp.inputs[0])
    links.new(ramp.outputs[0], nodes["Background"].inputs[0])
    stops = [(0.0, 0.10), (0.42, 0.16), (0.52, 0.55), (0.66, 0.95), (0.74, 1.9), (0.84, 0.7), (1.0, 0.5)]
    while len(ramp.color_ramp.elements) < len(stops):
        ramp.color_ramp.elements.new(0.5)
    for element, (at, value) in zip(ramp.color_ramp.elements, stops):
        element.position = at
        element.color = (value, value * 0.95, value * 0.87, 1)
    lamp = bpy.data.objects.new("key", bpy.data.lights.new("key", "AREA"))
    lamp.data.energy, lamp.data.size = 380, 3
    lamp.location = (-4, -6, 6)
    lamp.rotation_euler = (Vector((0, 0, 0)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lamp)
    return scene


def material(name, color, metallic, roughness, brushed=0.0):
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    shader = nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    if brushed:
        coord, stretch, grain, bump = (nodes.new(n) for n in ("ShaderNodeTexCoord", "ShaderNodeMapping", "ShaderNodeTexNoise", "ShaderNodeBump"))
        stretch.inputs["Scale"].default_value = (1.2, 1.2, 90)
        grain.inputs["Scale"].default_value = 3
        grain.inputs["Detail"].default_value = 6
        bump.inputs["Strength"].default_value = brushed
        bump.inputs["Distance"].default_value = 0.01
        links.new(coord.outputs["Object"], stretch.inputs[0])
        links.new(stretch.outputs[0], grain.inputs["Vector"])
        links.new(grain.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs[0], shader.inputs["Normal"])
    return made


def brass(brushed=0.0, roughness=0.26):
    return material("brass", (0.78, 0.53, 0.20), 1.0, roughness, brushed)


def finish(obj, made, bevel):
    obj.data.materials.append(made)
    if bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments, mod.limit_method = bevel, 4, "ANGLE"
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def box(size, at, made, bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, made, bevel)


def rod(radius, length, at, made, axis="Y", bevel=0.02, radius2=None):
    turn = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}[axis]
    bpy.ops.mesh.primitive_cone_add(vertices=64, radius1=radius, radius2=radius if radius2 is None else radius2, depth=length, location=at, rotation=turn)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return finish(bpy.context.object, made, bevel)


def outline(points, depth, made, bevel):
    """A flat shape in the picture plane, given a thickness and a round edge."""
    curve = bpy.data.curves.new("shape", "CURVE")
    curve.dimensions, curve.fill_mode = "2D", "BOTH"
    curve.extrude, curve.bevel_depth, curve.bevel_resolution = depth, bevel, 6
    line = curve.splines.new("POLY")
    line.points.add(len(points) - 1)
    for point, (x, y) in zip(line.points, points):
        point.co = (x, y, 0, 1)
    line.use_cyclic_u = True
    obj = bpy.data.objects.new("shape", curve)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.scene.collection.objects.link(obj)
    curve.materials.append(made)
    return obj


def render(name):
    path = os.path.join(bpy.app.tempdir, name + ".png")
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    width, height = image.size
    pixels = np.empty(width * height * 4, np.float32)
    image.pixels.foreach_get(pixels)
    return np.flipud(pixels.reshape(height, width, 4))


def build_switch():
    """A single-pole knife switch on a slate base, 3 x 3 frames, seen from the front."""
    scene = new_scene(432, 216, 4.32)
    scene.camera.location = (0, -10, 2.6)
    scene.camera.rotation_euler = (Vector((0, 0, 0.0)) - Vector((0, -10, 2.6))).to_track_quat("-Z", "Y").to_euler()
    metal, slate = brass(0.0), material("slate", (0.012, 0.016, 0.024), 0.0, 0.55)
    ivory = material("ivory", (0.80, 0.72, 0.56), 0.0, 0.28)
    ground = -0.92
    box((3.9, 1.2, 0.20), (0, 0, ground), slate, 0.06)
    for x in (-1.72, 1.72):
        rod(0.09, 0.06, (x, -0.38, ground + 0.12), metal, "Z")
    for x in (-1.2, 0.75):  # the hinge and the jaws, two leaves each
        box((0.56, 0.62, 0.08), (x, 0, ground + 0.14), metal)
        for y in (-0.15, 0.15):
            box((0.34, 0.07, 0.52), (x, y, ground + 0.42), metal)
    rod(0.10, 0.52, (-1.2, 0, ground + 0.52), metal)
    pivot = bpy.data.objects.new("pivot", None)
    pivot.location = (-1.2, 0, ground + 0.52)
    scene.collection.objects.link(pivot)
    bpy.context.view_layer.update()
    blade = [box((2.25, 0.10, 0.24), (-0.10, 0, ground + 0.52), metal, 0.02),
        rod(0.13, 0.10, (1.06, 0, ground + 0.52), metal, "X"),
        rod(0.15, 0.62, (1.40, 0, ground + 0.52), ivory, "X", 0.07, 0.21)]
    for part in blade:
        part.parent = pivot
        part.matrix_parent_inverse = pivot.matrix_world.inverted()
    sheet = np.zeros((216 * 3, 432 * 3, 4), np.float32)
    for frame in range(FRAMES):
        pivot.rotation_euler.y = -math.radians(27.0 * (1.0 - frame / (FRAMES - 1.0)))
        y, x = divmod(frame, 3)
        sheet[y * 216:(y + 1) * 216, x * 432:(x + 1) * 432] = render("switch")
    save("switch", sheet)


def build_pointer():
    """The index of a slider: a spade, as on the hand of a ship's clock, pointing down."""
    new_scene(144, 192, 1.92)
    shape = ((0.0, 0.05), (0.05, 0.13), (0.12, 0.26), (0.22, 0.36), (0.31, 0.38), (0.40, 0.34), (0.50, 0.22), (0.60, 0.12), (0.75, 0.055), (1.0, 0.012))
    ts = np.linspace(0, 1, 97)
    wide = np.interp(ts, *zip(*shape))
    for _ in range(3):
        wide[1:-1] = (wide[:-2] + 2 * wide[1:-1] + wide[2:]) / 4
    points = [(w, 0.80 - 1.62 * t) for t, w in zip(ts, wide)]
    outline(points + [(-x, y) for x, y in reversed(points)], 0.05, brass(0.0, 0.22), 0.055)
    rod(0.13, 0.30, (0, -0.04, 0.29), brass(0.0, 0.18), "Y", 0.05)
    save("pointer", render("pointer"))


def build_plate():
    """The engraved plate behind the one main action, cut in nine: corners stay 72 px."""
    new_scene(768, 240, 7.68)
    metal = brass(0.35, 0.30)
    box((7.30, 0.16, 2.02), (0, 0, 0), metal, 0.055)
    dark = material("cut", (0.10, 0.06, 0.02), 0.6, 0.5)
    for x in (-3.65 + 0.16, 3.65 - 0.16):
        box((0.022, 0.01, 2.02 - 0.32), (x, -0.082, 0), dark, 0)
    for z in (-1.01 + 0.16, 1.01 - 0.16):
        box((7.30 - 0.32, 0.01, 0.022), (0, -0.082, z), dark, 0)
    save("plate", render("plate"))


# --- Drawn parts ---

def bezier(p0, p1, p2, p3, count=900):
    t = np.linspace(0, 1, count)[:, None]
    p0, p1, p2, p3 = (np.array(p, float) for p in (p0, p1, p2, p3))
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3


def build_ornament():
    """A tailpiece: two whiplash stems that leave one bud, tapering away. White on clear."""
    width, height, over = 1536, 160, 2
    ink = np.zeros((height * over, width * over), np.float32)

    def stroke(path, thick, thin_start=0.0, thin_end=0.0):
        along = np.linspace(0, 1, len(path))
        for (x, y), t in zip(path, along):
            swell = math.sin(math.pi * (0.12 + 0.76 * t)) ** 0.8
            radius = over * thick * (swell * (1 - thin_end * t) * (1 - thin_start * (1 - t)))
            cx, cy = x * over, y * over
            x0, x1 = int(max(0, cx - radius - 2)), int(min(ink.shape[1], cx + radius + 3))
            y0, y1 = int(max(0, cy - radius - 2)), int(min(ink.shape[0], cy + radius + 3))
            if x1 <= x0 or y1 <= y0:
                continue
            yy, xx = np.mgrid[y0:y1, x0:x1]
            patch = np.clip(radius + 0.5 - np.hypot(xx + 0.5 - cx, yy + 0.5 - cy), 0, 1)
            ink[y0:y1, x0:x1] = np.maximum(ink[y0:y1, x0:x1], patch)

    mid = width / 2
    for side in (-1, 1):
        def at(x, y):
            return (mid + side * x, 80 + y)
        stroke(bezier(at(16, 8), at(120, 74), at(190, -78), at(330, -6), 1800), 4.2)
        stroke(bezier(at(300, -18), at(420, 34), at(560, 2), at(740, 0), 2200), 3.0, 0.0, 0.75)
        stroke(bezier(at(150, 10), at(215, -8), at(268, 52), at(214, 50)), 3.0, 0.2, 0.2)
        stroke(bezier(at(214, 50), at(186, 48), at(190, 24), at(212, 28), 500), 2.6, 0.0, 0.3)
        stroke(bezier(at(20, -6), at(60, -50), at(118, -56), at(126, -30)), 3.0, 0.1, 0.2)
        stroke(bezier(at(126, -30), at(128, -14), at(104, -14), at(106, -30), 500), 2.6, 0.0, 0.3)
        stroke(bezier(at(0, 46), at(26, 18), at(22, -18), at(0, -50)), 3.6)
    stroke(bezier((mid, 118), (mid, 100), (mid, 80), (mid, 62), 500), 5.0)
    small = ink.reshape(height, over, width, over).mean((1, 3))
    rgba = np.ones((height, width, 4), np.float32)
    rgba[..., 3] = small
    save("ornament", rgba)


def build_paper():
    """Tiles without a seam. Red: fibres and laid grain. Green: slow clouds, for wear and age."""
    size = 1024
    rng = np.random.default_rng(1912)
    fy, fx = np.meshgrid(np.fft.fftfreq(size) * size, np.fft.fftfreq(size) * size, indexing="ij")
    radius = np.maximum(1.0, np.hypot(fx, fy))

    def noise(power, low, high):
        band = radius ** -power * np.exp(-(radius / high) ** 2) * (1 - np.exp(-(radius / low) ** 2))
        field = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * band))
        return field / field.std()

    grain = 0.55 * noise(0.4, 20, 420) + 0.45 * noise(1.0, 6, 120)
    fibres = np.zeros((size, size))
    for _ in range(2600):
        x, y, turn = rng.uniform(0, size), rng.uniform(0, size), rng.uniform(0, 2 * math.pi)
        tone, bend = rng.choice([-1.0, 0.8]) * rng.uniform(0.3, 1.0), rng.normal(0, 0.03)
        for _step in range(int(rng.uniform(14, 60))):
            fibres[int(y) % size, int(x) % size] += tone
            x, y, turn = x + math.cos(turn), y + math.sin(turn), turn + bend
    soft = np.exp(-(radius / 330.0) ** 2)
    fibres = np.real(np.fft.ifft2(np.fft.fft2(fibres) * soft))
    clouds = noise(1.7, 1.5, 200)
    rgba = np.ones((size, size, 4), np.float32)
    rgba[..., 0] = np.clip(0.5 + 0.085 * grain + 0.42 * fibres, 0, 1)
    rgba[..., 1] = np.clip(0.5 + 0.17 * clouds, 0, 1)
    rgba[..., 2] = 0.5
    save("paper", rgba)


BUILDERS = {"switch": build_switch, "pointer": build_pointer, "plate": build_plate, "ornament": build_ornament, "paper": build_paper}
os.makedirs(OUT, exist_ok=True)
wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS)
for part in wanted:
    BUILDERS[part]()
