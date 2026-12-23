"""Shared close-range fittings. Dimensions in metres, positions in ship axes."""
import math
from zlib import crc32

import bpy
from mathutils import Matrix, Vector


def xyz(p):
    return Vector((p[0], -p[2], p[1]))


def stamp(text, pos, right, up, size, mat):
    """Solid lettering with the factory font, independent of host fonts."""
    curve = bpy.data.curves.new('Engraving', 'FONT')
    curve.body = text
    curve.align_x = 'CENTER'
    curve.align_y = 'CENTER'
    curve.size = size
    curve.extrude = .00035
    curve.resolution_u = 4
    obj = bpy.data.objects.new('Engraving', curve)
    bpy.context.collection.objects.link(obj)
    curve.materials.append(mat)
    obj.location = xyz(pos)
    r, u = xyz(right), xyz(up)
    obj.rotation_euler = Matrix((r, u, r.cross(u))).transposed().to_euler()


def batch(name, objects):
    """Combine stationary parts by finish. Keep moving pivots outside the batch."""
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.convert(target='MESH')
    if len(objects) > 1:
        assert 'FINISHED' in bpy.ops.object.join()
    bpy.context.object.name = name
    return bpy.context.object


def grain_uvs():
    """Use each member's long axis for U and vary the cut between pieces."""
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH" or not obj.active_material or len(obj.data.materials) != 1:
            continue
        if not any(k in obj.active_material.name for k in ('Mahogany', 'Oak', 'Teak', 'Handle')):
            continue
        mesh = obj.data
        coords = [v.co for v in mesh.vertices]
        extent = [max(c[i] for c in coords) - min(c[i] for c in coords) for i in range(3)]
        uv = mesh.uv_layers.active or mesh.uv_layers.new()
        offset = crc32(obj.name.encode()) / 2**32
        for poly in mesh.polygons:
            normal = max(range(3), key=lambda i: abs(poly.normal[i]))
            u, v = sorted((i for i in range(3) if i != normal), key=extent.__getitem__, reverse=True)
            for i in poly.loop_indices:
                co = coords[mesh.loops[i].vertex_index]
                uv.data[i].uv = (co[u]/2.3 + offset, co[v]/1.16 + offset*3)


def panel_door(origin, inside, box, cyl, wood, frame, brass, glass, dark, name=None, facing=None):
    """1.04 m leaf. Local +X projects from the wall, +Z points to the lock.
    Optional `facing` in ('+X', '-X', '+Z', '-Z') rotates the batched door cleanly around its origin."""
    old = set(bpy.context.scene.objects)
    x, y, z = origin

    def at(d, h, w):
        return (x+w, y+h, z-d) if inside else (x+d, y+h, z+w)

    def block(bname, size, pos, mat=wood, bevel=.004):
        box(bname, size[::-1] if inside else size, at(*pos), mat, bevel_w=bevel)

    def pin(pname, r, length, pos, mat=brass, axis='X', n=20):
        if inside:
            axis = dict(X='Z', Z='X', Y='Y')[axis]
        cyl(pname, r, length, at(*pos), mat, axis=axis, segs=n)

    block('Leaf', (.054, 2.09, 1.04), (.008, 1.065, 0))
    block('Header', (.163, .125, 1.29), (.013, 2.17, 0), frame, .011)
    block('Sill', (.205, .061, 1.24), (.038, .027, 0))
    for k in (-1, 1):
        block('Casing', (.145, 2.112, .108), (.016, 1.056, .574*k), frame, .009)
        block('Stop', (.042, 2.056, .025), (.06, 1.08, .512*k))
        block('Stile', (.032, 2.064, .105), (.048, 1.073, .447*k))
        for h, height in ((.525, .48), (1.075, .44)):
            w = k*.216
            block('Field', (.012, height-.059, .296), (.04, h, w))
            for sign in (-1, 1):
                block('Bead', (.035, height, .03), (.046, h, w+.164*sign), bevel=.007)
                block('Bead', (.035, .03, .298), (.046, h+(height-.03)*.5*sign, w), bevel=.007)
    block('Muntin', (.029, 1.07, .073), (.049, .78, 0))
    for h, height in ((.152, .26), (.81, .09), (1.70, .807)):
        block('Rail', (.03, height, .79), (.049, h, 0))
    block('Kickplate', (.007, .163, .947), (.067, .161, 0), brass, .0015)
    for k in (-1, 1):
        for w in (-.451, 0, .451):
            pin('Screw', .005, .004, (.071, .161+k*.062, w), dark, n=8)
    pin('Port flange', .193, .018, (.072, 1.612, 0), n=72)
    pin('Gasket', .157, .011, (.084, 1.612, 0), dark, n=72)
    pin('Deadlight', .146, .006, (.09, 1.612, 0), glass, n=72)
    bpy.ops.mesh.primitive_torus_add(major_radius=.158, minor_radius=.012, major_segments=72,
        minor_segments=12, location=xyz(at(.091, 1.612, 0)),
        rotation=(math.pi/2, 0, 0) if inside else (0, math.pi/2, 0))
    bpy.context.object.data.materials.append(brass)
    for i in range(12):
        a = i * math.tau/12
        pin('Dog', .007, .009, (.083, 1.612+.178*math.sin(a), .178*math.cos(a)), n=6)
    for h in (.315, 1.03, 1.868):
        block('Hinge leaf', (.007, .118, .097), (.067, h, -.457), brass, .001)
        for k in (-1, 0, 1):
            pin('Knuckle', .014, .042, (.081, h+k*.044, -.503), axis='Y')
            pin('Screw', .004, .004, (.071, h+k*.04, -.432), dark, n=8)
        for k in (-1, 1):
            pin('Finial', .016, .012, (.081, h+k*.071, -.503), axis='Y')
    block('Escutcheon', (.011, .225, .067), (.069, 1.016, .442), brass, .002)
    pin('Keyhole', .009, .003, (.075, .973, .442), dark)
    block('Ward', (.003, .021, .009), (.075, .959, .442), dark, .0005)
    pin('Rose', .031, .018, (.082, 1.06, .442))
    pin('Spindle', .017, .069, (.116, 1.06, .442))
    pin('Lever', .017, .178, (.145, 1.06, .371), axis='Z')
    for w in (.288, .45):
        pin('Collar', .022, .014, (.145, 1.06, w), axis='Z')
    # The active plaque is fitted into this border by DoorPortal.
    block('PlateBorder', (.009, .128, .474), (.068, 1.938, 0), dark, .002)
    for w in (-.21, .21):
        pin('Stud', .006, .008, (.09, 1.938, w), n=10)
    grain_uvs()
    obj_name = name if name else ('ExitDoor' if inside else 'EntranceDoor')
    door_obj = batch(obj_name, [o for o in bpy.context.scene.objects if o not in old])
    if facing is not None:
        # Default inside=False faces +X (Blender +X), inside=True faces -Z (Blender +Y).
        base_angle = math.pi / 2.0 if inside else 0.0
        target_angle = {'+X': 0.0, '-Z': math.pi / 2.0, '-X': math.pi, '+Z': -math.pi / 2.0}[facing]
        delta = target_angle - base_angle
        if abs(delta) > 1e-5:
            pivot = xyz(origin)
            rot = Matrix.Translation(pivot) @ Matrix.Rotation(delta, 4, 'Z') @ Matrix.Translation(-pivot)
            door_obj.matrix_world = rot @ door_obj.matrix_world
            bpy.context.view_layer.update()
    return door_obj


def add_cyl(name, radius, height, center_godot, mat, axis="Y", segs=28):
    cx, cy, cz = center_godot
    bpy.ops.mesh.primitive_cylinder_add(vertices=segs, radius=radius, depth=height, location=(cx, -cz, cy))
    obj = bpy.context.active_object
    obj.name = name
    if axis == "X":
        obj.rotation_euler = (0.0, math.pi / 2.0, 0.0)
    elif axis == "Z":
        obj.rotation_euler = (math.pi / 2.0, 0.0, 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return obj


def bulkhead_lamp(center, brass, opal, box, facing='+X'):
    """Wall shoe, opal envelope and protective wire guard. Default faces +X."""
    old = set(bpy.context.scene.objects)
    x, y, z = center
    box('LampBase', (.065,.286,.179), center, brass)
    x += .086
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=.085,
                                       location=xyz((x,y,z)))
    bulb = bpy.context.object
    bulb.scale = (.85,.85,1.25)
    bulb.data.materials.append(opal)
    for poly in bulb.data.polygons:
        poly.use_smooth = True
    for sign in (-1,1):
        add_cyl("Cap",.049,.028,(x,y+sign*.111,z),brass)
        box("Mount",(.09,.026,.055),(x-.044,y+sign*.113,z),brass)
    for a in [i*.68 for i in range(-2,3)]:
        curve = bpy.data.curves.new("Cage", 'CURVE')
        curve.dimensions = '3D'
        curve.bevel_depth = .004
        curve.bevel_resolution = 1
        line = curve.splines.new('POLY')
        line.points.add(16)
        for i, p in enumerate(line.points):
            b = (i-8)*.15
            p.co = (x+.089*math.cos(a)*math.cos(b), -z+.089*math.sin(a)*math.cos(b),
                    y+.121*math.sin(b), 1)
        curve.materials.append(brass)
        bpy.context.collection.objects.link(bpy.data.objects.new("Cage",curve))
    bpy.ops.mesh.primitive_torus_add(major_radius=.089,minor_radius=.005,major_segments=36,
                                    minor_segments=8,location=xyz((x,y,z)))
    bpy.context.object.data.materials.append(brass)
    lamp_obj = batch('BulkheadLamp', [o for o in bpy.context.scene.objects if o not in old])
    if facing != '+X':
        angle = {'+X': 0.0, '-Z': math.pi / 2.0, '-X': math.pi, '+Z': -math.pi / 2.0}[facing]
        pivot = xyz(center)
        rot = Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, 'Z') @ Matrix.Translation(-pivot)
        lamp_obj.matrix_world = rot @ lamp_obj.matrix_world
        bpy.context.view_layer.update()
    return lamp_obj
