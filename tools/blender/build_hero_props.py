"""
Build high-detail Milestone 1 hero props & Boat Deck architectural dressings in Blender 5.3.1:
  1. assets/models/props/engine_telegraph.glb
       Sculpted fluted cast-brass Chadburn Engine Order Telegraph with:
         - High-segment beveled pedestal, ornamental collars, bolted brass bezels
         - Planar UV-mapped DialFace_R / DialFace_L for crisp Chadburn Liverpool dial texture
         - Animated OrderLever (curved brass yoke + twin turned mahogany handles + brass arrow)
         - Independent animated ReplyPointer (crimson Engine Room confirmation arrow)
  2. assets/models/props/boat_deck_details.glb
       Eye-level Boat Deck craftsmanship in canonical Godot ship coordinates:
         - Molded 6-panel mahogany Marconi entrance door with brass porthole, threshold & handle
         - Edwardian cast-iron & teak promenade benches along Officers' Quarters
         - Brass cage bulkhead lanterns along the starboard walkway & Marconi entrance
         - White-and-red lifebuoy rings & Bridge Wing brass Binnacle Compass with Kelvin spheres

Usage:
  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_hero_props.py
"""

import math
import os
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


def add_uv_disc(name, radius, x_pos, z_center, face_right, mat, segs=48):
    """Create a circular dial face with planar [0..1] UVs so SVG dial artwork maps cleanly."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    center_v = bm.verts.new((x_pos, 0.0, z_center))
    rim = []
    for i in range(segs):
        ang = (2.0 * math.pi * i) / segs
        # Blender Y = forward/aft, Blender Z = up
        y = radius * math.cos(ang)
        z = z_center + radius * math.sin(ang)
        rim.append(bm.verts.new((x_pos, y, z)))
    for i in range(segs):
        ni = (i + 1) % segs
        verts = (center_v, rim[i], rim[ni]) if face_right else (center_v, rim[ni], rim[i])
        f = bm.faces.new(verts)
        for loop in f.loops:
            co = loop.vert.co
            # Map +Y (bow/ahead) to left side of SVG dial (U < 0.5) when viewed from +X starboard
            u = 0.5 + (co.y / (2.0 * radius)) if face_right else 0.5 - (co.y / (2.0 * radius))
            v = 0.5 + ((co.z - z_center) / (2.0 * radius))
            loop[uv_layer].uv = (u, v)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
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
        "Telegraph_DialFace",
        (0.98, 0.96, 0.90),
        roughness=0.22,
        metallic=0.0,
        emission=(1.0, 0.93, 0.78),
        emission_strength=0.28,
    )
    m_handle = make_mat("Telegraph_Handle", (0.20, 0.08, 0.04), roughness=0.26, metallic=0.04)
    m_reply_red = make_mat("Telegraph_ReplyRed", (0.82, 0.10, 0.09), roughness=0.24, metallic=0.20)
    m_black_needle = make_mat("Telegraph_BlackNeedle", (0.08, 0.08, 0.09), roughness=0.28, metallic=0.65)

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
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.012, depth=0.025, location=(0.205 * math.cos(ang), 0.205 * math.sin(ang), 0.04))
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

    # UV-mapped crisp Chadburn dial faces (facing +X and -X)
    add_uv_disc("DialFace_R", 0.204, 0.094, 1.14, True, m_dial, segs=56)
    add_uv_disc("DialFace_L", 0.204, -0.094, 1.14, False, m_dial, segs=56)

    # Center brass hub caps
    for side_sign in (1.0, -1.0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.024, location=(side_sign * 0.106, 0.0, 1.14))
        cap = bpy.context.active_object
        cap.scale = (0.45, 1.0, 1.0)
        bpy.ops.object.transform_apply(scale=True)
        cap.data.materials.append(m_dark_brass)
        set_smooth(cap, 45.0)

    # Pivot Empty for OrderLever at dial center (0, 0, 1.14)
    lever_pivot = bpy.data.objects.new("OrderLever", None)
    bpy.context.collection.objects.link(lever_pivot)
    lever_pivot.location = (0.0, 0.0, 1.14)

    # Twin brass side arms straddling the drum + ornate turned mahogany handle!
    for sx in (-0.115, 0.115):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.014, depth=0.42, location=(sx, 0.0, 0.21))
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

    add_arrow_needle("OrderNeedle_R", 0.101, 0.175, 0.015, 0.006, m_black_needle, lever_pivot)
    add_arrow_needle("OrderNeedle_L", -0.101, 0.175, 0.015, 0.006, m_black_needle, lever_pivot)

    # Independent ReplyPointer pivot at dial center (red engine-room arrow!)
    reply_pivot = bpy.data.objects.new("ReplyPointer", None)
    bpy.context.collection.objects.link(reply_pivot)
    reply_pivot.location = (0.0, 0.0, 1.14)
    add_arrow_needle("ReplyNeedle_R", 0.109, 0.158, 0.013, 0.005, m_reply_red, reply_pivot)
    add_arrow_needle("ReplyNeedle_L", -0.109, 0.158, 0.013, 0.005, m_reply_red, reply_pivot)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "engine_telegraph.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )
    print(f"[build_hero_props] Exported {out_path} ({os.path.getsize(out_path) // 1024} KiB)")


def build_boat_deck_details():
    """Eye-level Boat Deck architectural props in canonical Godot coordinates."""
    clear_scene()

    m_mahogany = make_mat("Marconi_Mahogany", (0.28, 0.11, 0.06), roughness=0.34, metallic=0.0)
    m_teak = make_mat("Detail_Teak", (0.45, 0.30, 0.16), roughness=0.52, metallic=0.0)
    m_white = make_mat("Detail_White", (0.90, 0.88, 0.82), roughness=0.48, metallic=0.04)
    m_iron = make_mat("Detail_Iron", (0.14, 0.15, 0.17), roughness=0.45, metallic=0.82)
    m_brass = make_mat("Detail_Brass", (0.85, 0.66, 0.25), roughness=0.22, metallic=0.94)
    m_red = make_mat("Detail_BuoyRed", (0.76, 0.14, 0.12), roughness=0.55, metallic=0.0)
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

    # 1. Molded 6-panel Mahogany Marconi Entrance Door on starboard wall of marconi_house (X=2.66, Y=17.87, Z=-52.0)
    dx, dy, dz = 2.66, 17.87, -52.0
    # White outer architrave frame + teak weather threshold
    add_bevel_box("MarconiDoor_Arch_N", (0.14, 2.18, 0.12), (dx, dy + 1.09, dz - 0.58), m_white, bevel_w=0.012)
    add_bevel_box("MarconiDoor_Arch_S", (0.14, 2.18, 0.12), (dx, dy + 1.09, dz + 0.58), m_white, bevel_w=0.012)
    add_bevel_box("MarconiDoor_Arch_T", (0.16, 0.14, 1.30), (dx, dy + 2.20, dz), m_white, bevel_w=0.014)
    add_bevel_box("MarconiDoor_Sill", (0.24, 0.08, 1.24), (dx + 0.06, dy + 0.04, dz), m_teak, bevel_w=0.01)
    # Recessed door slab + 4 molded panels + brass kickplate + brass porthole + brass handle
    add_bevel_box("MarconiDoor_Slab", (0.07, 2.08, 1.04), (dx + 0.01, dy + 1.08, dz), m_mahogany, bevel_w=0.008)
    for py, ph in ((0.46, 0.52), (1.12, 0.42)):
        for pz in (-0.23, 0.23):
            add_bevel_box(f"MarconiDoor_Panel_{py}_{pz}", (0.03, ph, 0.34), (dx + 0.055, dy + py, dz + pz), m_mahogany, bevel_w=0.006)
    add_bevel_box("MarconiDoor_Kickplate", (0.015, 0.18, 0.96), (dx + 0.052, dy + 0.14, dz), m_brass, bevel_w=0.003)
    # Brass porthole in upper door
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.17, minor_radius=0.026, major_segments=32, minor_segments=12,
        location=(dx + 0.055, -dz, dy + 1.62), rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
    )
    ph = bpy.context.active_object
    ph.data.materials.append(m_brass)
    set_smooth(ph, 45.0)
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=28, radius=0.155, depth=0.02, location=(dx + 0.048, -dz, dy + 1.62),
        rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
    )
    pg = bpy.context.active_object
    pg.data.materials.append(m_glass)
    # Brass lever handle
    add_bevel_box("MarconiDoor_HandlePlate", (0.02, 0.22, 0.06), (dx + 0.055, dy + 1.04, dz + 0.38), m_brass, bevel_w=0.004)
    add_bevel_box("MarconiDoor_Lever", (0.08, 0.025, 0.12), (dx + 0.095, dy + 1.02, dz + 0.35), m_brass, bevel_w=0.005)

    # 2. Brass Cage Bulkhead Lanterns along Officers' Quarters & Marconi Door
    lantern_spots = [
        (6.66, 20.12, -68.0),
        (6.66, 20.00, -61.0),
        (6.66, 19.92, -55.2),
        (2.74, 19.95, -51.1),
        (2.74, 19.95, -52.9),
    ]
    for idx, (lx, ly, lz) in enumerate(lantern_spots):
        add_bevel_box(f"LanternBase_{idx}", (0.06, 0.26, 0.16), (lx, ly, lz), m_brass, bevel_w=0.008)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.085, location=(lx + 0.07, -lz, ly))
        bulb = bpy.context.active_object
        bulb.scale = (0.85, 0.85, 1.25)
        bpy.ops.object.transform_apply(scale=True)
        bulb.data.materials.append(m_lamp_glow)
        set_smooth(bulb, 45.0)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.092, minor_radius=0.009, major_segments=20, minor_segments=8, location=(lx + 0.07, -lz, ly))
        cage = bpy.context.active_object
        cage.data.materials.append(m_brass)

    # 3. Edwardian Teak & Cast-Iron Promenade Benches along Officers' Quarters (starboard walkway)
    for b_idx, (bx, by, bz) in enumerate([(6.98, 18.14, -65.0), (6.98, 17.98, -58.2)]):
        # 3 sculpted cast-iron leg frames
        for dz_leg in (-0.75, 0.0, 0.75):
            add_bevel_box(f"BenchLeg_{b_idx}_{dz_leg}", (0.52, 0.44, 0.045), (bx, by + 0.22, bz + dz_leg), m_iron, bevel_w=0.006)
            add_bevel_box(f"BenchBackStay_{b_idx}_{dz_leg}", (0.045, 0.48, 0.045), (bx - 0.24, by + 0.64, bz + dz_leg), m_iron, rot_g=(0.0, 0.0, -0.18), bevel_w=0.006)
        # Slatted teak seat & backrest
        for s in range(4):
            add_bevel_box(f"BenchSeat_{b_idx}_{s}", (0.10, 0.03, 1.82), (bx - 0.16 + s * 0.115, by + 0.44, bz), m_teak, bevel_w=0.004)
        for s in range(3):
            add_bevel_box(f"BenchBack_{b_idx}_{s}", (0.03, 0.11, 1.82), (bx - 0.22 - s * 0.02, by + 0.58 + s * 0.13, bz), m_teak, rot_g=(0.0, 0.0, -0.18), bevel_w=0.004)

    # 4. Lifebuoy Rings mounted on Officers' Quarters solid bulkhead between windows
    for r_idx, (rx, ry, rz) in enumerate([(6.68, 19.38, -64.6), (6.68, 19.22, -56.4)]):
        bpy.ops.mesh.primitive_torus_add(
            major_radius=0.34, minor_radius=0.075, major_segments=32, minor_segments=14,
            location=(rx, -rz, ry), rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
        )
        buoy = bpy.context.active_object
        buoy.name = f"Lifebuoy_{r_idx}"
        buoy.data.materials.append(m_white)
        set_smooth(buoy, 45.0)
        for a_deg in (0, 90, 180, 270):
            ang = math.radians(a_deg)
            add_bevel_box(
                f"BuoyBand_{r_idx}_{a_deg}", (0.16, 0.12, 0.16),
                (rx, ry + 0.34 * math.sin(ang), rz + 0.34 * math.cos(ang)), m_red, bevel_w=0.005
            )

    # 5. Bridge Binnacle Compass Stand with Port (Red) & Starboard (Green) Kelvin Spheres!
    cx, cy, cz = 6.2, 18.43, -75.0
    binnacle_prof = [
        (0.24, 0.00), (0.24, 0.05), (0.18, 0.12), (0.15, 0.85), (0.19, 0.94), (0.17, 1.05)
    ]
    add_lathe_z("BinnacleStand", binnacle_prof, (cx, -cz, cy), m_mahogany, segs=36)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=16, radius=0.165, location=(cx, -cz, cy + 1.12))
    hood = bpy.context.active_object
    hood.data.materials.append(m_brass)
    set_smooth(hood, 45.0)
    # Kelvin iron compensating spheres (Port = red, Starboard = green)
    for sx, mat_k in ((-0.32, m_red), (0.32, m_green)):
        add_bevel_box(f"KelvinArm_{sx}", (0.22, 0.035, 0.035), (cx + sx * 0.55, cy + 0.96, cz), m_brass, bevel_w=0.004)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.105, location=(cx + sx, -cz, cy + 0.98))
        ks = bpy.context.active_object
        ks.data.materials.append(mat_k)
        set_smooth(ks, 45.0)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "boat_deck_details.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )
    print(f"[build_hero_props] Exported {out_path} ({os.path.getsize(out_path) // 1024} KiB)")


if __name__ == "__main__":
    build_engine_telegraph()
    build_boat_deck_details()
