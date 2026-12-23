"""Bake Marconi shell irradiance. R contact visibility, G sky bounce, B lamp bounce.

Each texel samples the cosine-weighted hemisphere. At each hit, trace a second
segment to the window or a lamp. These are diffuse transfer coefficients, so
the game can mix day and night continuously without baking in direct shadows.
"""
from math import cos, sin, sqrt
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[2] / 'assets'
bpy.ops.wm.read_factory_settings(use_empty=True)
assert 'FINISHED' in bpy.ops.import_scene.gltf(filepath=str(ROOT/'models/interiors/marconi_room.glb'))
vertices, faces, reflectance = [], [], []
for obj in bpy.context.scene.objects:
    if obj.type != 'MESH' or obj.name.startswith('SashGlass'):
        continue
    base = len(vertices)
    vertices.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
    for tri in obj.data.loop_triangles:
        faces.append(tuple(base+i for i in tri.vertices))
        name = obj.data.materials[tri.material_index].name
        reflectance.append(.77 if 'Cream' in name else .26 if 'Mahogany' in name else .42)
tree = BVHTree.FromPolygons(vertices, faces, all_triangles=True)
# Slabs in Blender axes, in the order expected by marconi_shell.gdshader.
planes = [
    ((-2.7,2.3,0), (5.4,0,0), (0,-4.6,0), (0,0,1)),
    ((-2.7,2.3,2.85), (5.4,0,0), (0,-4.6,0), (0,0,-1)),
    ((-2.7,2.3,0), (5.4,0,0), (0,0,2.85), (0,-1,0)),
    ((-2.7,-2.3,0), (5.4,0,0), (0,0,2.85), (0,1,0)),
    ((-2.7,2.3,0), (0,-4.6,0), (0,0,2.85), (1,0,0)),
    ((2.7,2.3,0), (0,-4.6,0), (0,0,2.85), (-1,0,0)),
]
size, samples = 160, 48
atlas = np.ones((size*2,size*3,4), np.float32)
lights = [Vector(p) for p in [(2.77,.6,1.85), (.2,0,2.42), (-.28,1.47,1.07)]]


def transfer(p, n, source):
    ray = source-p
    length = ray.length
    ray.normalize()
    c = ray.dot(n)
    if c <= 0 or tree.ray_cast(p, ray, length-.025)[0] is not None:
        return 0.
    return c/(.5+length*length)


for tile, plane in enumerate(planes):
    origin, u, v, normal = map(Vector, plane)
    directions = []
    for k in range(samples):
        r = sqrt((k+.5)/samples)
        directions.append(u.normalized()*cos(2.39996*k)*r + v.normalized()*sin(2.39996*k)*r
                          + normal*sqrt(1-r*r))
    field = np.zeros((size,size,3))
    for j in range(size):
        for i in range(size):
            pt = origin + (i+.5)/size*u + (j+.5)/size*v + normal*.006
            occlusion = sky = lamp = 0.
            for k, ray in enumerate(directions):
                hit, n, index, d = tree.ray_cast(pt, ray)
                if hit is None:
                    sky += 1
                    continue
                occlusion += max(0, 1-d/.86)**2
                if n.dot(ray) > 0:
                    n = -n
                hit += n*.006
                rho = reflectance[index]
                sky += rho*transfer(hit,n,lights[0])
                lamp += rho*transfer(hit,n,lights[1]) + .26*rho*transfer(hit,n,lights[2])
            field[j,i] = (1-occlusion/samples, sky*4/samples, lamp*4/samples)
    for axis in (0,1,0,1):
        pad = np.pad(field, [(int(a==axis),)*2 for a in range(3)], mode='edge')
        field = (field*2 + np.take(pad,range(size),axis) + np.take(pad,range(2,size+2),axis))*.25
    x, y = tile%3*size, tile//3*size
    atlas[y:y+size,x:x+size,:3] = field
    print('Baked', tile, field.mean(axis=(0,1)), flush=True)
img = bpy.data.images.new('Room transfer', width=size*3, height=size*2, alpha=False)
img.colorspace_settings.name = 'Non-Color'
img.pixels.foreach_set(np.clip(atlas[::-1],0,1).ravel())
img.filepath_raw = str(ROOT/'textures/marconi_bounce.png')
img.file_format = 'PNG'
img.save()
