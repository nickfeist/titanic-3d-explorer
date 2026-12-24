"""Quick workbench-style pictures of a figure's fine parts while shaping it. Not used by the build.

blender ... --python preview.py -- FIGURE OUT_FOLDER
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(__file__))
COLOURS = dict(jacket=(.12, .13, .16), lapel=(.16, .17, .21), front=(.8, .8, .76), collar=(.9, .9, .86), tie=(.25, .03, .04), cuffs=(.9, .9, .86), buttons=(.6, .4, .1), felt=(.03, .03, .03), hatband=(.01, .01, .01), peak=(.01, .01, .01), badge=(.6, .4, .1), skin=(.62, .42, .33), eyes=(.8, .8, .8), hair=(.13, .07, .035), bodice=(.32, .40, .50), skirt=(.28, .36, .46), overskirt=(.34, .42, .52),
               sash=(.06, .07, .12), frill=(.8, .76, .66), hat=(.10, .11, .17), ribbon=(.55, .30, .33), shoes=(.05, .035, .03), singlet=(.42, .40, .36),
               trousers=(.10, .11, .14), belt=(.09, .05, .03), scarf=(.45, .12, .09), cap=(.13, .12, .11), moustache=(.12, .07, .04), wood=(.35, .22, .11), blade=(.10, .10, .11))


def scene(parts, joints=None):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    sc = bpy.context.scene
    for p in parts.values():
        ob = bpy.data.objects.new(p.name, p.mesh())
        mat = bpy.data.materials.new(p.name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*COLOURS.get(p.name, (.5, .5, .5)), 1)
        bsdf.inputs["Roughness"].default_value = .7
        ob.data.materials.append(mat)
        sc.collection.objects.link(ob)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (.42, .47, .52, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(-52), 0, math.radians(-38))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "AgX"


def shoot(path, target, distance, yaw, height, size, lens=60):
    """yaw 0 looks at the figure's front, 90 at its left side."""
    from mathutils import Vector
    sc = bpy.context.scene
    cam = sc.camera
    a = math.radians(yaw)
    at = Vector(target)
    cam.location = at + Vector((-math.sin(a) * distance, math.cos(a) * distance, height))
    cam.rotation_euler = (at - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    which, out = sys.argv[sys.argv.index("--") + 1:][:2]
    import mpfb_body
    assert mpfb_body.available()
    import build_people
    fig = build_people.figure_of(which)[0]
    parts = fig["parts"]
    for p in parts.values():
        print("PART", p.name, len(p.co), p.triangles())
    scene({k: p for k, p in parts.items() if k not in ("wood", "blade", "book", "tray")})
    top = parts["skin"].co[:, 2].max()
    for name, yaw in (("front", 0), ("quarter", 35), ("back", 150)):
        shoot(f"{out}/{which}_{name}.png", (0, 0, top * .5), 5, yaw, .2, (560, 860), 82)
    for name, yaw in (("face", 25), ("side", 85), ("nape", 160)):
        shoot(f"{out}/{which}_{name}.png", (0, .03, fig["marks"]["eye"] - .02), 1.5, yaw, 0, (640, 640), 110)
