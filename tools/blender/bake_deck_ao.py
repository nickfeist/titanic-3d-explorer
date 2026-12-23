"""Bake soft contact shading for the walkable forward Boat Deck.

Run after building the hull, ship_detail and hero props. The output maps from
(-14.4, -77) to (14.4, -41) in ship space, with +Z down the image.
"""
from math import cos, sin, sqrt
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2] / 'assets'
bpy.ops.wm.read_factory_settings(use_empty=True)
for path in ('exterior/titanic_exterior', 'props/boat_deck_details', 'props/ship_detail',
             'props/engine_telegraph'):
    previous = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / 'models' / (path + '.glb')))
    if path.endswith('engine_telegraph'):
        for part in set(bpy.context.scene.objects) - previous:
            if part.parent is None:
                part.location += Vector((4.35,74.9,18.43))
        bpy.context.view_layer.update()

vertices, faces = [], []
for obj in bpy.context.scene.objects:
    if obj.type != 'MESH' or obj.name in ('BoatDeck', 'Hull', 'Superstructure'):
        continue
    base = len(vertices)
    vertices.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
    faces.extend(tuple(base+i for i in tri.vertices) for tri in obj.data.loop_triangles)
tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
width, height = 512, 640
field = np.ones((height,width),dtype=np.float32)
zs, ys = np.array([(-77,18.49),(-75,18.434),(-72,18.339),(-68,18.22),(-64,18.116),
                   (-60,18.02),(-56,17.937),(-52,17.867),(-48,17.806),(-41,17.73)]).T
# Fixed cosine-weighted hemisphere and distance falloff for local occluders.
samples = 48
directions = []
for i in range(samples):
    r = sqrt((i+.5)/samples)
    directions.append(Vector((cos(i*2.39996)*r,sin(i*2.39996)*r,sqrt(1-r*r))))
for row in range(height):
    z = -77 + (row+.5)*36/height
    y = float(np.interp(z,zs,ys)) + .025
    for col in range(width):
        x = -14.4 + (col+.5)*28.8/width
        if -72 < z < -54 and abs(x) < 6.4:
            continue
        origin = Vector((x,-z,y))
        occlusion = 0
        for direction in directions:
            d = tree.ray_cast(origin,direction,2.6)[3]
            if d is not None:
                occlusion += (1-d/2.6)**2
        field[row,col] = max(0,1-occlusion/samples)
for axis in (0,1):
    field = (np.roll(field,1,axis)+np.roll(field,-1,axis)+field*2)*.25
image = bpy.data.images.new('Deck AO', width=width, height=height, alpha=False)
image.colorspace_settings.name = 'Non-Color'
image.pixels.foreach_set(np.repeat(field[::-1].ravel(),4))
image.filepath_raw = str(ROOT / 'textures/boat_deck_ao.png')
image.file_format = 'PNG'
image.save()
