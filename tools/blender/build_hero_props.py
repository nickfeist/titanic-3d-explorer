"""
Build high-detail Milestone 1 hero props & Boat Deck architectural dressings in Blender 5.3.1:
  1. assets/models/props/engine_telegraph.glb
       Sculpted fluted cast-brass Chadburn Engine Order Telegraph with:
         - High-segment beveled pedestal, ornamental collars, bolted brass bezels
         - Opposed engraved scales and glazed faces
         - Animated OrderLever (curved brass yoke + twin turned mahogany handles + brass arrow)
         - Independent animated ReplyPointer (crimson Engine Room confirmation arrow)
  2. assets/models/props/boat_deck_details.glb
       Eye-level Boat Deck craftsmanship in canonical Godot ship coordinates:
         - Molded four-panel mahogany Marconi entrance door with brass porthole, threshold & handle
         - Edwardian cast-iron & teak promenade benches along Officers' Quarters
         - Brass cage bulkhead lanterns along the starboard walkway & Marconi entrance
         - White-and-red lifebuoy rings & Bridge Wing brass Binnacle Compass with Kelvin spheres
         - Milestone 2C entrances: the second-class entrance house on the aft Boat Deck, the
           third-class door under the poop and the crew door under the forecastle

Evidence for the 2C entrances:
  Scaled          House about 8.1 x 5.9 m at Z = 63-71, from the 1911 plan (about 5% error).
                  Built 8.0 x 5.8 m between wall faces, so the trim clears both cowl vents.
  Reconstruction  Panelled white walls, sash windows, cornice and door follow the first-class
                  entrance house on this model.
  Estimate        Wall height, window count and positions, roof seams and ventilators, lamps,
                  the design and paint colours of the third-class and crew doors, and the
                  position of both doors in their bulkheads.

Usage:
  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_hero_props.py
"""

import math
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
import fittings
from fittings import add_cyl
import bmesh
import bpy
from mathutils import Euler, Vector

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "props")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.35, metallic=0.85, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(obj, angle_deg=38.0):
    mesh = obj.data
    if len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
    mod.use_edge_angle = True
    mod.split_angle = math.radians(angle_deg)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def add_bevel_box(name, size_g, center_g, mat, rot_g=(0.0, 0.0, 0.0), bevel_w=0.008):
    sx, sy, sz = size_g
    cx, cy, cz = center_g
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, -cz, cy))
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (sx, sz, sy)
    if any(abs(a) > 1e-6 for a in rot_g):
        rx, ry, rz = rot_g
        obj.rotation_euler = Euler((rx, -rz, ry), "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel_w > 0.0:
        mod = obj.modifiers.new(name="Bevel", type="BEVEL")
        mod.width = bevel_w
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.materials.append(mat)
    set_smooth(obj, 36.0)
    return obj


def add_lathe_z(name, profile_rz, loc_blender, mat, segs=48):
    """Build a smooth lathed mesh from list of (radius, z) tuples around Blender Z axis."""
    bm = bmesh.new()
    rings = []
    for r, z in profile_rz:
        ring = []
        for i in range(segs):
            ang = (2.0 * math.pi * i) / segs
            v = bm.verts.new((r * math.cos(ang), r * math.sin(ang), z))
            ring.append(v)
        rings.append(ring)
    for k in range(len(rings) - 1):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
    # Cap bottom & top
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc_blender
    obj.data.materials.append(mat)
    set_smooth(obj, 42.0)
    return obj


def add_arrow_needle(name, x_pos, length, width, thickness, mat, parent_obj):
    bm = bmesh.new()
    # Flat arrow silhouette extending from z=-0.025 to z=+length along local Z
    pts = [
        (-width * 0.65, -0.03),
        (width * 0.65, -0.03),
        (width * 0.42, length * 0.72),
        (width * 1.15, length * 0.72),
        (0.0, length),
        (-width * 1.15, length * 0.72),
        (-width * 0.42, length * 0.72),
    ]
    front = [bm.verts.new((x_pos + thickness * 0.5, y, z)) for y, z in pts]
    back = [bm.verts.new((x_pos - thickness * 0.5, y, z)) for y, z in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(pts)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((front[i], back[i], back[ni], front[ni]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = parent_obj
    return obj


def build_engine_telegraph():
    clear_scene()

    m_brass = make_mat("Telegraph_Brass", (0.86, 0.67, 0.25), roughness=0.20, metallic=0.94)
    m_dark_brass = make_mat("Telegraph_DarkBrass", (0.42, 0.30, 0.12), roughness=0.34, metallic=0.90)
    m_dial = make_mat(
        "Telegraph_Porcelain",
        (0.98, 0.96, 0.90),
        roughness=0.22,
        metallic=0.0,
        emission=(1.0, 0.93, 0.78),
        emission_strength=0.045,
    )
    m_handle = make_mat("Telegraph_Handle", (0.20, 0.08, 0.04), roughness=0.26, metallic=0.04)
    m_reply_red = make_mat("Telegraph_ReplyRed", (0.48, 0.012, 0.006), roughness=0.44, metallic=0.08)
    m_black_needle = make_mat("Telegraph_BlackNeedle", (0.006, 0.008, 0.014), roughness=0.48, metallic=0.1)

    # Ornate lathed cast-brass pedestal (Z = 0.0 .. 0.94m)
    pedestal_profile = [
        (0.24, 0.00), (0.24, 0.03), (0.21, 0.05), (0.19, 0.08),
        (0.15, 0.11), (0.13, 0.15), (0.11, 0.20), (0.095, 0.24),
        (0.088, 0.50), (0.096, 0.53), (0.082, 0.56), (0.072, 0.84),
        (0.105, 0.87), (0.112, 0.90), (0.092, 0.94),
    ]
    ped = add_lathe_z("TelegraphPedestal", pedestal_profile, (0.0, 0.0, 0.0), m_brass, segs=48)

    # Base mounting bolts (8 brass hex bolts on flange)
    for i in range(8):
        ang = i * math.pi / 4.0
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.012, depth=0.025, location=(0.205 * math.cos(ang), 0.205 * math.sin(ang), 0.05))
        b = bpy.context.active_object
        b.data.materials.append(m_dark_brass)

    # Sculpted cylindrical brass drum housing centered at Z = 1.14m
    bpy.ops.mesh.primitive_cylinder_add(vertices=56, radius=0.225, depth=0.17, location=(0.0, 0.0, 1.14))
    drum = bpy.context.active_object
    drum.name = "DialDrum"
    drum.rotation_euler = Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    drum.data.materials.append(m_brass)
    set_smooth(drum, 36.0)

    # Stepped brass bezels + 16 bezel rivets per side
    for side_sign in (1.0, -1.0):
        bpy.ops.mesh.primitive_torus_add(
            major_radius=0.222,
            minor_radius=0.018,
            major_segments=56,
            minor_segments=16,
            location=(side_sign * 0.086, 0.0, 1.14),
            rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ"),
        )
        bezel = bpy.context.active_object
        bezel.data.materials.append(m_dark_brass)
        set_smooth(bezel, 45.0)
        for i in range(16):
            ang = (2.0 * math.pi * i) / 16.0
            bpy.ops.mesh.primitive_uv_sphere_add(
                segments=10,
                ring_count=6,
                radius=0.006,
                location=(side_sign * 0.098, 0.218 * math.cos(ang), 1.14 + 0.218 * math.sin(ang)),
            )
            riv = bpy.context.active_object
            riv.data.materials.append(m_brass)

    # Readable from both wings. Positive lever rotation tips towards +Z,
    # which is left on the starboard face and right on the port face.
    glass = make_mat("InstrumentGlass", (.86,.91,.92), .08, 0)
    for side in (-1, 1):
        add_cyl("Porcelain", .206, .012, (side*.09,1.14,0), m_dial, "X", 96)
        add_cyl("Crystal", .206, .002, (side*.115,1.14,0), glass, "X", 96)
        for j in range(-21, 22):
            a = math.radians(j*4)
            length = .061 if j%6 == 3 else .009
            r = .194-length/2
            add_bevel_box("Graduation", (.0015,length,.0016),
                          (side*.0964,1.14+r*math.cos(a),r*math.sin(a)),
                          m_black_needle, (a,0,0), bevel_w=0)
        for j in range(-3,4):
            a = math.radians(j*24)
            up = (0,math.cos(a),math.sin(a))
            right = (0,side*math.sin(a),-side*math.cos(a))
            ink = m_reply_red if j < 0 else m_black_needle
            fittings.stamp(["STOP","SLOW","HALF","FULL"][abs(j)],
                           (side*.0964,1.14+.159*up[1],.159*up[2]),right,up,.021,ink)
        for title,h,w,size,ink in [
                ("AHEAD",-.024,.092,.022,m_black_needle), ("ASTERN",-.024,-.092,.022,m_reply_red),
                ("C H A D B U R N",- .076,0,.020,m_black_needle),
                ("L I V E R P O O L",-.099,0,.013,m_black_needle)]:
            fittings.stamp(title,(side*.0964,1.14+h,w),(0,0,-side),(0,1,0),size,ink)
        add_cyl("Bearing", .024, .029, (side*.106,1.14,0), m_dark_brass, "X")
        add_cyl("Cap", .015, .009, (side*.122,1.14,0), m_brass,"X", 8)
    fittings.batch("DialAndPedestal", list(bpy.context.scene.objects))

    # Pivot Empty for OrderLever at dial center (0, 0, 1.14)
    lever_pivot = bpy.data.objects.new("OrderLever", None)
    bpy.context.collection.objects.link(lever_pivot)
    lever_pivot.location = (0.0, 0.0, 1.14)

    # Twin brass side arms straddling the drum + ornate turned mahogany handle!
    for sx in (-0.082, 0.082):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.014, depth=0.21, location=(sx, 0.0, 0.315))
        arm = bpy.context.active_object
        arm.data.materials.append(m_brass)
        set_smooth(arm, 45.0)
        arm.parent = lever_pivot
    # Turned mahogany grip bar across top of arms
    bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=0.025, depth=0.29, location=(0.0, 0.0, 0.42))
    grip = bpy.context.active_object
    grip.name = "LeverGrip"
    grip.rotation_euler = Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
    bpy.ops.object.transform_apply(rotation=True)
    grip.data.materials.append(m_handle)
    set_smooth(grip, 45.0)
    grip.parent = lever_pivot
    for sx in (-0.148, 0.148):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.027, location=(sx, 0.0, 0.42))
        knob = bpy.context.active_object
        knob.data.materials.append(m_brass)
        set_smooth(knob, 45.0)
        knob.parent = lever_pivot

    add_arrow_needle("OrderNeedle_R", 0.101, 0.136, 0.012, 0.005, m_black_needle, lever_pivot)
    add_arrow_needle("OrderNeedle_L", -0.101, 0.136, 0.012, 0.005, m_black_needle, lever_pivot)

    # Independent ReplyPointer pivot at dial center (red engine-room arrow!)
    reply_pivot = bpy.data.objects.new("ReplyPointer", None)
    bpy.context.collection.objects.link(reply_pivot)
    reply_pivot.location = (0.0, 0.0, 1.14)
    add_arrow_needle("ReplyNeedle_R", 0.109, 0.110, 0.008, 0.004, m_reply_red, reply_pivot)
    add_arrow_needle("ReplyNeedle_L", -0.109, 0.110, 0.008, 0.004, m_reply_red, reply_pivot)

    fittings.grain_uvs()
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "engine_telegraph.glb")
    result = bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )
    assert "FINISHED" in result and os.path.getsize(out_path) > 0
    print(f"[build_hero_props] Exported {out_path} ({os.path.getsize(out_path) // 1024} KiB)")


class WallFrame:
    """Place boxes and cylinders on a wall: d out of the wall, h up from the origin, w along it.

    Coordinates are computed directly in ship axes, so nothing is rotated afterwards.
    w runs along +Z on a side wall and along +X on an end wall.
    """

    def __init__(self, origin, facing):
        self.origin = origin
        self.along_z = facing[1] == 'X'
        self.sign = 1 if facing[0] == '+' else -1

    def at(self, d, h, w):
        x, y, z = self.origin
        d *= self.sign
        return (x + d, y + h, z + w) if self.along_z else (x + w, y + h, z + d)

    def box(self, name, size, pos, mat, bevel=.004):
        """Size and pos are (d, h, w)."""
        add_bevel_box(name, size if self.along_z else size[::-1], self.at(*pos), mat, bevel_w=bevel)

    def bar(self, name, d, h, w, mat, bevel=.004):
        """The same box from its (from, to) ranges."""
        self.box(name, tuple(b - a for a, b in (d, h, w)), tuple((a + b) / 2 for a, b in (d, h, w)), mat, bevel)

    def pin(self, name, r, length, pos, mat, axis='D', n=16):
        axis = {'D': 'X' if self.along_z else 'Z', 'H': 'Y', 'W': 'Z' if self.along_z else 'X'}[axis]
        add_cyl(name, r, length, self.at(*pos), mat, axis=axis, segs=n)

    def plate(self, name, d, h, w, radius, mat, hole=0.0, bevel=.006):
        """Round-cornered steel plate. With `hole`, a ring that wide around an opening."""
        def outline(inset):
            r = max(radius - inset, .01)
            pts = []
            for ch, cw, start in ((h[1], w[1], 0), (h[1], w[0], 1), (h[0], w[0], 2), (h[0], w[1], 3)):
                ch += (r + inset) * (-1 if ch == h[1] else 1)
                cw += (r + inset) * (-1 if cw == w[1] else 1)
                for k in range(7):
                    a = math.pi / 2 * (start + k / 6)
                    pts.append((ch + r * math.sin(a), cw + r * math.cos(a)))
            return pts
        bm = bmesh.new()
        rings = [[bm.verts.new(fittings.xyz(self.at(dd, hh, ww))) for hh, ww in outline(inset)]
                 for inset in ((0, hole) if hole else (0,)) for dd in d]
        n = len(rings[0])
        pairs = [(0, 1), (3, 2), (1, 3), (2, 0)] if hole else [(0, 1)]
        for a, b in pairs:
            for i in range(n):
                bm.faces.new((rings[a][i], rings[a][(i + 1) % n], rings[b][(i + 1) % n], rings[b][i]))
        if not hole:
            bm.faces.new(rings[0])
            bm.faces.new(rings[1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(mat)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.angle_limit = math.radians(40)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        set_smooth(obj, 36.0)
        return obj


def batch_new(name, before):
    fittings.grain_uvs()
    return fittings.batch(name, [o for o in bpy.context.scene.objects if o not in before])


def third_class_door(origin, facing, paint, white, iron, brass):
    """Plain boarded timber door, 1.04 m leaf. Painted, with iron fittings and no glass."""
    before = set(bpy.context.scene.objects)
    f = WallFrame(origin, facing)
    f.box('Leaf', (.045, 2.07, 1.04), (.004, 1.065, 0), paint)
    for i in range(5):
        # Five boards with open joints, set back behind the rails.
        f.box('Board', (.016, 1.66, .154), (.031, 1.03, (i - 2) * .160), paint, .005)
    for k in (-1, 1):
        f.bar('Stile', (.0, .052), (.03, 2.10), tuple(sorted((k * .402, k * .52))), paint)
        f.bar('Casing', (-.02, .078), (0, 2.13), tuple(sorted((k * .522, k * .630))), white, .008)
    for name, lo, hi in (('BottomRail', .03, .235), ('LockRail', .93, 1.09), ('TopRail', 1.80, 2.10)):
        f.bar(name, (.0, .050), (lo, hi), (-.403, .403), paint)
    f.bar('Header', (-.02, .090), (2.112, 2.225), (-.665, .665), white, .009)
    f.bar('DripStrip', (-.02, .125), (2.225, 2.250), (-.690, .690), white, .006)
    f.bar('Threshold', (-.02, .125), (-.02, .062), (-.600, .600), iron, .008)
    f.bar('Kickplate', (.048, .055), (.055, .215), (-.475, .475), iron, .0015)
    for w in (-.45, -.15, .15, .45):
        for h in (.075, .195):
            f.pin('Screw', .006, .005, (.056, h, w), iron, n=8)
    # Long tee hinges on the side away from the lock.
    for h in (.44, 1.01, 1.72):
        if h != 1.01:
            f.bar('HingeStrap', (.048, .057), (h - .022, h + .022), (-.505, -.13), iron, .002)
            f.pin('HingeTip', .028, .009, (.0525, h, -.13), iron)
            for w in (-.46, -.36, -.26, -.13):
                f.pin('Bolt', .009, .007, (.059, h, w), iron, n=8)
        else:
            f.bar('HingeLeaf', (.048, .057), (h - .06, h + .06), (-.505, -.41), iron, .002)
        f.pin('Knuckle', .015, .125, (.066, h, -.518), iron, 'H')
    f.bar('LockPlate', (.048, .058), (.905, 1.115), (.425, .495), iron, .003)
    f.pin('Keyhole', .009, .004, (.0585, .950, .460), brass)
    f.pin('Rose', .027, .014, (.063, 1.045, .460), iron)
    f.pin('Spindle', .013, .055, (.088, 1.045, .460), iron)
    f.pin('Lever', .013, .150, (.112, 1.045, .398), iron, 'W')
    # Same place as on fittings.panel_door, for the plaque that DoorPortal adds.
    f.box('PlateBorder', (.024, .128, .474), (.0605, 1.938, 0), iron, .002)
    return batch_new('ThirdClassDoor', before)


def crew_door(origin, facing, paint, white, iron, brass):
    """Heavy steel weather door over a raised coaming, with strap hinges and six clamps."""
    before = set(bpy.context.scene.objects)
    f = WallFrame(origin, facing)
    f.plate('Frame', (-.02, .050), (.105, 2.205), (-.655, .655), .19, white, hole=.125)
    f.plate('Seat', (-.015, .022), (.18, 2.13), (-.58, .58), .13, iron)
    f.bar('Coaming', (-.02, .095), (-.03, .215), (-.600, .600), white, .012)
    f.bar('Tread', (.0, .108), (.215, .229), (-.505, .505), iron, .004)
    f.plate('Leaf', (.0, .058), (.236, 2.074), (-.524, .524), .09, paint, bevel=.009)
    for lo, hi in ((.62, .66), (1.34, 1.38)):
        f.bar('Stiffener', (.05, .082), (lo, hi), (-.40, .40), paint, .004)
    f.bar('DripStrip', (-.02, .115), (2.232, 2.256), (-.690, .690), white, .006)
    # Rivets around the frame, and a closer row around the leaf.
    for k in (-1, 1):
        for i in range(12):
            f.pin('Rivet', .012, .012, (.053, .335 + i * .150, k * .592), white, n=10)
        for i in range(6):
            f.pin('Rivet', .012, .012, (.053, 2.143, k * (.05 + i * .078)), white, n=10)
        for i in range(17):
            f.pin('Rivet', .009, .010, (.061, .355 + i * .100, k * .492), paint, n=10)
        for i in range(5):
            for h in (.268, 2.042):
                f.pin('Rivet', .009, .010, (.061, h, k * (.045 + i * .090)), paint, n=10)
    for h in (.50, 1.60):
        f.bar('HingeStrap', (.050, .084), (h - .038, h + .038), (-.550, .150), iron, .005)
        f.bar('HingeBlock', (.040, .100), (h - .062, h + .062), (-.640, -.565), iron, .006)
        f.pin('HingePin', .026, .175, (.090, h, -.556), iron, 'H')
        for w in (-.47, -.30, -.10, .09):
            f.pin('Bolt', .015, .012, (.088, h, w), iron, n=6)
    for h, w, swing in ((.42, .545, 1), (1.12, .545, 1), (1.80, .545, 1), (1.12, -.545, -1)):
        # Clamp: a bossed spindle through the frame, with its handle turned over the leaf.
        f.pin('ClampBoss', .036, .030, (.063, h, w), iron)
        f.pin('ClampSpindle', .018, .055, (.095, h, w), iron)
        f.bar('ClampBar', (.098, .120), (h - .016, h + .016), tuple(sorted((w + swing * .020, w - swing * .170))), iron, .006)
        f.pin('ClampGrip', .017, .075, (.109, h, w - swing * .180), iron, 'W')
    for w in (-.22, .22):
        f.pin('ClampBoss', .034, .030, (.063, .190 + 1.93, w), iron)
        f.pin('ClampSpindle', .016, .045, (.090, .190 + 1.93, w), iron)
        f.bar('ClampBar', (.094, .114), (2.030, 2.140), (w - .015, w + .015), iron, .006)
    # Pull handle
    for h in (.88, 1.04):
        f.pin('PullPost', .012, .050, (.080, h, .335), brass)
    f.pin('Pull', .014, .200, (.106, .96, .335), brass, 'H')
    f.box('PlateBorder', (.020, .128, .474), (.0625, 1.938, 0), iron, .002)
    return batch_new('BoilerRoomDoor', before)


def second_class_entrance_house(mahogany, white, brass, glass, lit, iron, roof, lamp_glow):
    """White panelled house with a flat roof. Its door is on the starboard side."""
    before = set(bpy.context.scene.objects)
    half, fore, aft = 2.90, 63.0, 71.0
    base, eaves, door_z = 17.75, 2.66, 66.0
    mid = (fore + aft) / 2

    def deck(z):
        # Boat Deck plating here, from the aligned exterior (metres).
        return 17.7238 + (z - 63.0) * .00917

    # Shell and mouldings are whole boxes, so no two surfaces share a plane at the corners.
    for name, out, lo, hi, mat, bevel in (
            ('Wall', 0, -.20, eaves + .02, white, .012),
            ('Architrave', .040, 2.42, 2.50, white, .010),
            ('Frieze', .022, 2.49, 2.62, white, .004),
            ('Cornice', .075, 2.60, 2.67, white, .024),
            ('RoofEdge', .115, 2.665, 2.735, white, .014),
            ('Roof', .085, 2.73, 2.752, roof, .008)):
        add_bevel_box(name, (2 * (half + out), hi - lo, aft - fore + 2 * out), (0, base + (lo + hi) / 2, mid), mat, bevel_w=bevel)
    # Joints in the roof covering, and two small ventilators.
    for i in range(7):
        add_bevel_box('RoofSeam', (2 * half - .02, .014, .035), (0, base + 2.755, fore + 1 + i), roof, bevel_w=.004)
    for z in (64.9, 69.1):
        add_lathe_z('RoofVent', [(.20, 0), (.20, .03), (.12, .05), (.12, .26), (.27, .27), (.29, .30), (.24, .37), (.12, .42), (.03, .435)],
                    (0, -z, base + 2.745), white, 32)

    slope = math.atan(.00917)
    for side in (-1, 1):
        runs = [(fore - .02, door_z - .632), (door_z + .632, aft + .02)] if side == 1 else [(fore - .02, aft + .02)]
        for za, zb in runs:
            # Follow the sheer, so the plinth neither floats nor sinks.
            zc = (za + zb) / 2
            add_bevel_box('Plinth', (.09, .22, zb - za), (side * (half + .005), deck(zc) + .06, zc), mahogany, rot_g=(-slope, 0, 0))
    for z, out in ((fore, -1), (aft, 1)):
        add_bevel_box('Plinth', (2 * half + .09, .22, .09), (0, deck(z) + .058, z + out * .008), mahogany)

    def wall(origin, facing, stiles, windows):
        """Stiles are (centre, width). Bays lie between them. `windows` lists glazed bays, None is the door bay."""
        f = WallFrame(origin, facing)
        for c, width in stiles:
            f.bar('Stile', (-.02, .030), (.10, 2.44), (c - width / 2, c + width / 2), white)
        for i, kind in enumerate(windows):
            a = stiles[i][0] + stiles[i][1] / 2
            b = stiles[i + 1][0] - stiles[i + 1][1] / 2
            f.bar('TopRail', (-.02, .026), (2.30, 2.44), (a - .01, b + .01), white)
            if kind is None:
                continue
            f.bar('FootRail', (-.02, .026), (.10, .30), (a - .01, b + .01), white)
            f.bar('SillRail', (-.02, .026), (.98, 1.10), (a - .01, b + .01), white)
            panel(f, a, b, .30, .98)
            if kind:
                window(f, a, b, 1.10, 2.30)
            else:
                panel(f, a, b, 1.10, 2.30)

    def panel(f, a, b, lo, hi):
        for k0, k1 in ((a, a + .026), (b - .026, b)):
            f.bar('Bead', (-.02, .018), (lo, hi), (k0, k1), white, .006)
        for h0, h1 in ((lo, lo + .026), (hi - .026, hi)):
            f.bar('Bead', (-.02, .017), (h0, h1), (a + .02, b - .02), white, .006)
        f.bar('Field', (-.02, .013), (lo + .085, hi - .085), (a + .085, b - .085), white, .012)

    def window(f, a, b, lo, hi):
        c, w = (a + b) / 2, .33
        for k in (-1, 1):
            f.bar('Architrave', (-.02, .050), (lo + .06, hi - .02), tuple(sorted((c + k * w, c + k * (w + .062)))), white, .008)
            f.bar('SashStile', (-.02, .030), (lo + .06, hi - .08), tuple(sorted((c + k * (w - .042), c + k * (w + .01)))), white)
        f.bar('Head', (-.02, .056), (hi - .09, hi - .01), (c - w - .080, c + w + .080), white, .009)
        f.bar('Sill', (-.02, .078), (lo + .012, lo + .066), (c - w - .090, c + w + .090), white, .009)
        f.bar('SashFoot', (-.02, .029), (lo + .05, lo + .125), (c - w, c + w), white)
        f.bar('SashHead', (-.02, .029), (hi - .135, hi - .08), (c - w, c + w), white)
        f.bar('Transom', (-.02, .031), (hi - .42, hi - .38), (c - w, c + w), white)
        for k in (-1, 1):
            f.bar('Glazing bar', (-.02, .024), (hi - .39, hi - .09), (c + k * .098 - .011, c + k * .098 + .011), white, .003)
        # Dark by day. The stair inside is lit at night.
        f.bar('Pane', (-.01, .008), (lo + .08, hi - .1), (c - w, c + w), lit, 0)

    def spread(a, b, count):
        """Evenly spaced .11 m stiles between two edges."""
        pitch = (b - a - .11) / count
        return [(a + .055 + i * pitch, .11) for i in range(count + 1)]

    # Corner posts are .14 m wide. The door bay has wide stiles that carry the lamps.
    posts = [(fore + .07 - mid, .14)], [(aft - .07 - mid, .14)]
    door = door_z - mid
    starboard = (posts[0] + spread(fore - mid + .085, door - .67, 2)[1:-1] + [(door - .80, .26), (door + .80, .26)]
                 + spread(door + .93 - .11, aft - mid - .085, 4)[1:-1] + posts[1])
    wall((half, base, mid), '+X', starboard, [True, True, None, True, True, False, True])
    port = posts[0] + spread(fore - mid + .085, aft - mid - .085, 8)[1:-1] + posts[1]
    wall((-half, base, mid), '-X', port, [True, True, True, False, False, True, True, True])
    ends = [(-half + .07, .14)] + spread(-half + .085, half - .085, 6)[1:-1] + [(half - .07, .14)]
    for z, facing in ((fore, '-Z'), (aft, '+Z')):
        wall((0, base, z), facing, ends, [False, True, False, False, True, False])
    for x in (-1, 1):
        for z, out in ((fore, -1), (aft, 1)):
            add_bevel_box('CornerPost', (.15, 2.40, .15), (x * (half - .041), base + 1.25, z - out * .041), white, bevel_w=.010)
    house = batch_new('SecondClassEntranceHouse', before)

    fittings.panel_door((half, base, door_z), False, add_bevel_box, add_cyl,
                        mahogany, white, brass, glass, iron, name='SecondClassDoor', facing='+X')
    for x, z, facing in ((half + .0605, door_z - .80, '+X'), (half + .0605, door_z + .80, '+X'),
                         (-half - .0605, mid, '-X')):
        fittings.bulkhead_lamp((x, base + 2.10, z), brass, lamp_glow, add_bevel_box, facing=facing)
    return house


def build_boat_deck_details():
    """Eye-level Boat Deck architectural props in canonical Godot coordinates."""
    clear_scene()

    m_mahogany = make_mat("Marconi_Mahogany", (0.28, 0.11, 0.06), roughness=0.34, metallic=0.0)
    m_teak = make_mat("Detail_Teak", (0.45, 0.30, 0.16), roughness=0.52, metallic=0.0)
    m_white = make_mat("Detail_White", (0.90, 0.88, 0.82), roughness=0.48, metallic=0.04)
    m_iron = make_mat("Detail_Iron", (0.14, 0.15, 0.17), roughness=0.45, metallic=0.82)
    m_brass = make_mat("Detail_Brass", (0.85, 0.66, 0.25), roughness=0.22, metallic=0.94)
    m_red = make_mat("Detail_BuoyRed", (0.49, 0.025, 0.013), roughness=0.55, metallic=0.0)
    m_green = make_mat("Detail_KelvinGreen", (0.12, 0.56, 0.22), roughness=0.35, metallic=0.15)
    m_lamp_glow = make_mat(
        "NightGlow_BulkheadLantern",
        (1.0, 0.92, 0.74),
        roughness=0.15,
        metallic=0.0,
        emission=(1.0, 0.82, 0.48),
        emission_strength=1.4,
    )
    m_glass = make_mat("Detail_Glass", (0.12, 0.18, 0.24), roughness=0.08, metallic=0.1)

    fittings.panel_door((2.66,17.87,-52), False, add_bevel_box, add_cyl,
                        m_mahogany, m_white, m_brass, m_glass, m_iron)

    # Milestone 2A exterior companionway doors (reusing M1.5 panel_door craftsmanship)
    # 1. Forward A-Deck Screen Doors (Port & Starboard, brow side facing -Z and promenade side facing +Z)
    for side, tag in ((1, "Stbd"), (-1, "Port")):
        fittings.panel_door((side * 10.25, 15.60, -77.55), True, add_bevel_box, add_cyl,
                            m_mahogany, m_white, m_brass, m_glass, m_iron,
                            name=f"ADeckScreenDoor_{tag}_Out", facing='-Z')
        fittings.panel_door((side * 10.25, 15.60, -77.38), False, add_bevel_box, add_cyl,
                            m_mahogany, m_white, m_brass, m_glass, m_iron,
                            name=f"ADeckScreenDoor_{tag}_In", facing='+Z')
    # 2. A-Deck Starboard Forward Companionway Door (cleanly between A-Deck windows 10 & 11)
    fittings.panel_door((9.54, 15.01, -52.73), False, add_bevel_box, add_cyl,
                        m_mahogany, m_white, m_brass, m_glass, m_iron,
                        name="ADeckCompanionwayDoor_Stbd", facing='+X')

    # 1c. First-class entrance to the Grand Staircase, and the A-Deck door to the aft staircase
    fittings.panel_door((5.5, 17.776, -45.53), False, add_bevel_box, add_cyl,
                        m_mahogany, m_white, m_brass, m_glass, m_iron,
                        name="GrandStaircaseDoor", facing='+X')
    # Closed door in the aft end of the entrance house, to the lounge corridor (est.).
    fittings.panel_door((0, 17.73, -41.53), False, add_bevel_box, add_cyl,
                        m_mahogany, m_white, m_brass, m_glass, m_iron,
                        name="EntranceHouseAftDoor", facing='+Z')
    fittings.panel_door((8.93, 14.783, 18.26), False, add_bevel_box, add_cyl,
                        m_mahogany, m_white, m_brass, m_glass, m_iron,
                        name="AftStaircaseDoor", facing='+X')

    # 1d. Sash frames, plinth and cornice for the plain imported entrance house
    for side in (-1, 1):
        for i in range(5):
            if side == 1 and i == 2:
                continue  # The door stands here.
            wz, wy = -48.63 + 1.55 * i, 19.285 - .0175 * i
            for k in (-1, 1):
                add_bevel_box("SashStile", (.07, 1.53, .075), (side * 5.545, wy, wz + k * .478), m_white)
            add_bevel_box("SashHead", (.09, .1, 1.09), (side * 5.552, wy + .735, wz), m_white)
            add_bevel_box("SashRail", (.05, .05, .9), (side * 5.54, wy + .33, wz), m_white)
            for k in (-1, 0, 1):
                add_bevel_box("SashBar", (.036, .37 if k else 1.4, .03), (side * 5.535, wy + (.51 if k else 0), wz + k * .22), m_white)
        add_bevel_box("HouseCornice", (.1, .09, 8.1), (side * 5.55, 20.275, -45.53), m_white, bevel_w=.03)
        for za, zb in ([(-49.53, -46.19), (-44.87, -41.53)] if side == 1 else [(-49.53, -41.53)]):
            # Follow the sheer, so the plinth neither floats nor sinks.
            slope = math.atan(.0125)
            add_bevel_box("HousePlinth", (.05, .16, zb - za), (side * 5.52, 17.84 - .0125 * ((za + zb) / 2 + 45.53), (za + zb) / 2),
                          m_mahogany, rot_g=(slope, 0, 0))

    # 2. Brass Cage Bulkhead Lanterns along Officers' Quarters, Marconi & A-Deck Companionways
    lantern_spots = [
        (6.646, 20.12, -68.0, '+X'),
        (6.646, 20.00, -61.0, '+X'),
        (6.646, 19.92, -55.2, '+X'),
        (2.646, 19.95, -51.1, '+X'),
        (2.646, 19.95, -52.9, '+X'),
        (9.54, 17.05, -51.90, '+X'),
        (9.54, 17.05, -53.56, '+X'),
        (5.546, 19.87, -44.69, '+X'),
        (5.546, 19.87, -46.37, '+X'),
        (8.976, 17.19, 18.26, '+X'),
        (10.25, 17.72, -77.56, '-Z'),
        (-10.25, 17.72, -77.56, '-Z'),
    ]
    for lx, ly, lz, lface in lantern_spots:
        fittings.bulkhead_lamp((lx, ly, lz), m_brass, m_lamp_glow, add_bevel_box, facing=lface)

    # 3. Edwardian Teak & Cast-Iron Promenade Benches along Officers' Quarters (starboard walkway)
    for b_idx, (bx, by, bz) in enumerate([(6.98, 18.14, -65.0), (6.98, 17.98, -58.2)]):
        # 3 sculpted cast-iron leg frames
        for dz_leg in (-0.75, 0.0, 0.75):
            # Open, splayed feet with a round cast brace under the seat.
            leg_y = by - 0.023 * dz_leg
            add_bevel_box("SeatBearer", (.504,.044,.042), (bx,by+.405,bz+dz_leg), m_iron)
            for k in (-1,1):
                add_bevel_box("BenchLeg", (.042,.394,.044), (bx+k*.174,(leg_y+by)*.5+.211,bz+dz_leg), m_iron,
                              rot_g=(0,0,.19*k))
                add_bevel_box("Shoe", (.098,.042,.069), (bx+k*.21,leg_y+.019,bz+dz_leg), m_iron)
            bpy.ops.mesh.primitive_torus_add(major_radius=.135, minor_radius=.012, major_segments=32,
                minor_segments=8, location=(bx,-bz-dz_leg,by+.25), rotation=(math.pi/2,0,0))
            bpy.context.object.data.materials.append(m_iron)
            add_bevel_box(f"BenchBackStay_{b_idx}_{dz_leg}", (0.045, 0.48, 0.045), (bx - 0.24, by + 0.64, bz + dz_leg), m_iron, rot_g=(0.0, 0.0, -0.18), bevel_w=0.006)
        # Slatted teak seat & backrest
        for s in range(4):
            add_bevel_box(f"BenchSeat_{b_idx}_{s}", (0.10, 0.03, 1.82), (bx - 0.16 + s * 0.115, by + 0.44, bz), m_teak, bevel_w=0.004)
        for s in range(3):
            add_bevel_box(f"BenchBack_{b_idx}_{s}", (0.03, 0.11, 1.82), (bx - 0.22 - s * 0.02, by + 0.58 + s * 0.13, bz), m_teak, rot_g=(0.0, 0.0, -0.18), bevel_w=0.004)

    # 4. Lifebuoy Rings mounted on Officers' Quarters solid bulkhead between windows
    for r_idx, (rx, ry, rz) in enumerate([(6.68, 19.38, -64.6), (6.68, 19.22, -56.4)]):
        bpy.ops.mesh.primitive_torus_add(
            major_radius=0.34, minor_radius=0.075, major_segments=80, minor_segments=14,
            location=(rx, -rz, ry), rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
        )
        buoy = bpy.context.active_object
        buoy.name = f"Lifebuoy_{r_idx}"
        buoy.data.materials.append(m_white)
        set_smooth(buoy, 45.0)
        buoy.data.materials.append(m_red)
        for polygon in buoy.data.polygons:
            # Assign fabric bands directly to the curved cork float.
            if abs(math.sin(2 * math.atan2(polygon.center.y, polygon.center.x))) < .32:
                polygon.material_index = 1

    # 5. Bridge Binnacle Compass Stand with Port (Red) & Starboard (Green) Kelvin Spheres!
    cx, cy, cz = 6.2, 18.43, -75.0
    binnacle_prof = [
        (0.24, 0.00), (0.24, 0.05), (0.18, 0.12), (0.15, 0.85), (0.19, 0.94), (0.17, 1.05)
    ]
    add_lathe_z("BinnacleStand", binnacle_prof, (cx, -cz, cy), m_mahogany, segs=36)
    # Gimballed, glazed compass card. The ship has a fixed heading in this scene.
    start = set(bpy.context.scene.objects)
    ivory = make_mat("CompassIvory", (.84,.78,.62), .43, 0)
    glass = make_mat("InstrumentGlass", (.8,.9,.92), .06, 0)
    ink = make_mat("CompassInk", (.015,.024,.035), .4, 0)
    add_lathe_z("CompassBowl",[(.14,.96),(.207,1.054),(.207,1.132),(.215,1.145),
                               (.215,1.16),(.192,1.164)], (cx,-cz,cy),m_brass,72)
    add_cyl("Card",.183,.007,(cx,cy+1.168,cz),ivory,segs=96)
    add_cyl("Crystal",.184,.002,(cx,cy+1.189,cz),glass,segs=96)
    bpy.ops.mesh.primitive_torus_add(major_radius=.193,minor_radius=.014,major_segments=80,
        minor_segments=12,location=(cx,-cz,cy+1.176))
    bpy.context.object.data.materials.append(m_brass)
    for j in range(120):
        a = math.tau*j/120
        length = .022 if j%5==0 else .009
        r = .177-length/2
        add_bevel_box("CompassTick",(.0017,.0016,length),
                      (cx+r*math.sin(a),cy+1.172,cz-r*math.cos(a)),ink,(0,-a,0),bevel_w=0)
    for j, mark in enumerate(("N","NE","E","SE","S","SW","W","NW")):
        a = j*math.pi/4
        fittings.stamp(mark, (cx+.127*math.sin(a),cy+1.172,cz-.127*math.cos(a)),
                       (1,0,0),(0,0,-1),.034 if j%2==0 else .019, m_red if j==0 else ink)
    for k,mat in [(-1,m_red),(1,ink)]:
        mesh = bpy.data.meshes.new("CompassNeedle")
        mesh.from_pydata([(cx+dx,-cz-dz,cy+h) for dx,dz,h in [
            (-.012,0,1.177),(.012,0,1.177),(0,k*.106,1.177),(0,0,1.185)]],[],
            [(0,1,3),(1,2,3),(2,0,3),(2,1,0)])
        if k < 0:
            mesh.flip_normals()
        obj = bpy.data.objects.new("CompassNeedle",mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(mat)
    add_cyl("Pivot",.014,.015,(cx,cy+1.18,cz),m_brass)
    fittings.batch("CompassCard", [o for o in bpy.context.scene.objects if o not in start])
    # Kelvin iron compensating spheres (Port = red, Starboard = green)
    for sx, mat_k in ((-0.32, m_red), (0.32, m_green)):
        add_bevel_box(f"KelvinArm_{sx}", (0.22, 0.035, 0.035), (cx + sx * 0.55, cy + 0.96, cz), m_brass, bevel_w=0.004)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.105, location=(cx + sx, -cz, cy + 0.98))
        ks = bpy.context.active_object
        ks.data.materials.append(mat_k)
        set_smooth(ks, 45.0)

    # 6. Milestone 2C entrances. Built last, so the generated names above stay the same.
    m_lit = make_mat("NightGlow_House_Window_Second", (0.07, 0.10, 0.13), roughness=0.12, metallic=0.1,
                     emission=(1.0, 0.72, 0.40), emission_strength=1.0)
    m_roof = make_mat("Detail_RoofGrey", (0.40, 0.40, 0.38), roughness=0.85, metallic=0.0)
    m_brown = make_mat("Detail_PaintBrown", (0.31, 0.140, 0.064), roughness=0.46, metallic=0.0)
    m_grey = make_mat("Detail_PaintGrey", (0.20, 0.225, 0.235), roughness=0.50, metallic=0.0)
    second_class_entrance_house(m_mahogany, m_white, m_brass, m_glass, m_lit, m_iron, m_roof, m_lamp_glow)
    # Both bulkheads are flat ivory plate. The doors stay closed, so neither needs an opening.
    third_class_door((3.6, 9.92, 102.48), '-Z', m_brown, m_white, m_iron, m_brass)
    fittings.bulkhead_lamp((3.6, 12.42, 102.4505), m_brass, m_lamp_glow, add_bevel_box, facing='-Z')
    crew_door((3.6, 10.65, -96.40), '+Z', m_grey, m_white, m_iron, m_brass)
    fittings.bulkhead_lamp((3.6, 13.12, -96.3705), m_brass, m_lamp_glow, add_bevel_box, facing='+Z')

    fittings.grain_uvs()
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "boat_deck_details.glb")
    result = bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )
    assert "FINISHED" in result and os.path.getsize(out_path) > 0
    print(f"[build_hero_props] Exported {out_path} ({os.path.getsize(out_path) // 1024} KiB)")


if __name__ == "__main__":
    build_engine_telegraph()
    build_boat_deck_details()
