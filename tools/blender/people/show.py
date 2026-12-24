"""Render moments of a built figure's clips, to check poses and texture before opening the game.

blender ... --python show.py -- NAME OUT.png clip:time:yaw[:close] ...
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview  # noqa: E402

FOLDER = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "models", "people"))


def main():
    name, out, *shots = sys.argv[sys.argv.index("--") + 1:]
    preview.scene({})
    bpy.ops.import_scene.gltf(filepath=os.path.join(FOLDER, name + ".glb"))
    mat = bpy.data.materials.new("seen")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    tex = {}
    for k, space in (("color", "sRGB"), ("relief", "Non-Color")):
        tex[k] = nodes.new("ShaderNodeTexImage")
        tex[k].image = bpy.data.images.load(os.path.join(FOLDER, f"{name.removesuffix('_bare')}_{k}.webp"))
        tex[k].image.colorspace_settings.name = space
        tex[k].image.alpha_mode = "CHANNEL_PACKED"
    links.new(tex["color"].outputs[0], bsdf.inputs["Base Color"])
    links.new(tex["relief"].outputs[1], bsdf.inputs["Roughness"])
    split = nodes.new("ShaderNodeSeparateColor")
    both = nodes.new("ShaderNodeCombineColor")
    both.inputs[2].default_value = 1
    links.new(tex["relief"].outputs[0], split.inputs[0])
    links.new(split.outputs[0], both.inputs[0])
    links.new(split.outputs[1], both.inputs[1])
    bump = nodes.new("ShaderNodeNormalMap")
    links.new(both.outputs[0], bump.inputs["Color"])
    links.new(bump.outputs[0], bsdf.inputs["Normal"])
    # The game does not draw the backs of faces. Here they are magenta, so that a part made inside out is plain to see.
    back, pick, side = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeMixShader"), nodes.new("ShaderNodeNewGeometry")
    back.inputs[0].default_value = (1, 0, 1, 1)
    links.new(side.outputs["Backfacing"], pick.inputs[0])
    links.new(bsdf.outputs[0], pick.inputs[1])
    links.new(back.outputs[0], pick.inputs[2])
    links.new(pick.outputs[0], next(n for n in nodes if n.type == "OUTPUT_MATERIAL").inputs[0])
    rig = None
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(mat)
            o.hide_render = "LOD1" in o.name or "LOD2" in o.name
        if o.type == "ARMATURE":
            rig = o
    images = []
    for k, shot in enumerate(shots):
        clip, t, yaw, *more = shot.split(":")
        act = next(a for a in bpy.data.actions if a.name.split("_Rig")[0] == clip)
        for tr in rig.animation_data.nla_tracks:
            tr.mute = True
        rig.animation_data.action = act
        for o in bpy.data.objects:
            if "Tool" in o.name:
                o.hide_render = not o.name.endswith("Tool" if clip == "work" else "Tool_" + clip)
        bpy.context.scene.frame_set(int(float(t) * bpy.context.scene.render.fps) + 1)
        head = rig.matrix_world @ rig.pose.bones["head"].tail
        path = f"{out[:-4]}_{k}.png"
        if more and more[0] in rig.pose.bones:
            hand = rig.matrix_world @ rig.pose.bones[more[0]].head
            preview.shoot(path, hand, 1.0, float(yaw), .25, (620, 760), 90)
        elif more:
            preview.shoot(path, (head.x, head.y + .03, head.z - .03 - (.1 if more[0] == "far" else 0)), {"close": 1.2, "far": 2.0}[more[0]], float(yaw), 0, (620, 760), 90)
        else:
            preview.shoot(path, (0, .1, .88), 5, float(yaw), .3, (620, 760), 78)
        im = bpy.data.images.load(path)
        px = np.empty(620 * 760 * 4, np.float32)
        im.pixels.foreach_get(px)
        images.append(px.reshape(760, 620, 4))
        os.remove(path)
    row = 5
    images += [np.zeros_like(images[0])] * (-len(images) % min(row, len(images)))
    sheet = np.concatenate([np.concatenate(images[k:k + row], 1) for k in range(0, len(images), row)][::-1], 0)
    im = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
    im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw = out
    im.file_format = "PNG"
    im.save()


main()
