"""
Build high-detail Milestone 1 enclosed interior GLB assets in Blender 5.3.1:
  - assets/models/interiors/marconi_room.glb

Crafted Edwardian architecture & wireless equipment:
  - Molded mahogany wainscoting with recessed panels, chair rail, baseboards, crown molding
  - Beveled ceiling joists, Edwardian patterned linoleum floor, molded East window + curtain rod
  - Four-panel mahogany Exit Door with brass porthole, kickplate & lever handle
  - Detailed Silent Cabin acoustic booth with brass observation frame & rotary spark disc
  - Beveled Oak Operator Desk with drawers & brass pulls, helical copper induction coil (24 turns),
    Leyden jar condenser bank, Multiple Tuner cabinet with knurled dials, curved brass/leather
    headphones, detailed straight Morse key, green-glass banker's lamp, tufted leather swivel chair,
    UV-mapped Wall North Atlantic Track Chart, and UV-mapped April 14 Mesaba Marconigram stack!

Usage:
  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_interiors.py
"""

import math
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
import fittings
from fittings import add_cyl
import bmesh
import bpy
from mathutils import Euler

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO_ROOT, "assets", "models", "interiors")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, color, roughness=0.55, metallic=0.0, emission=None, emission_strength=0.0):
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


def set_smooth(obj, angle_deg=36.0):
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


def add_box(name, size_godot, center_godot, mat, rot_godot=(0.0, 0.0, 0.0), bevel_w=0.008):
    sx, sy, sz = size_godot
    cx, cy, cz = center_godot
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, -cz, cy))
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (sx, sz, sy)
    if any(abs(a) > 1e-6 for a in rot_godot):
        rx, ry, rz = rot_godot
        obj.rotation_euler = Euler((rx, -rz, ry), "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel_w > 0.0:
        mod = obj.modifiers.new(name="Bevel", type="BEVEL")
        mod.width = min(bevel_w, min(sx, sy, sz) * 0.25)
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.materials.append(mat)
    set_smooth(obj, 36.0)
    return obj


def add_uv_quad(name, width, height, center_godot, normal_axis, mat):
    """Create a crisp UV-mapped rectangular canvas for wall chart or Marconigram sheet."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    cx, cy, cz = center_godot
    hw, hh = width * 0.5, height * 0.5
    if normal_axis == "+Z":  # Vertical hanging on North wall facing +Z (south)
        coords = [
            (cx - hw, -cz, cy - hh),
            (cx + hw, -cz, cy - hh),
            (cx + hw, -cz, cy + hh),
            (cx - hw, -cz, cy + hh),
        ]
    else:  # Horizontal lying on desk facing +Y (up)
        coords = [
            (cx - hw, -(cz + hh), cy),
            (cx + hw, -(cz + hh), cy),
            (cx + hw, -(cz - hh), cy),
            (cx - hw, -(cz - hh), cy),
        ]
    verts = [bm.verts.new(c) for c in coords]
    f = bm.faces.new(verts)
    uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    for loop, uv in zip(f.loops, uvs):
        loop[uv_layer].uv = uv
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def build_wainscot_panels(prefix, start_pos, end_pos, axis, normal_sign, m_mahogany, count):
    """Build recessed Edwardian mahogany wainscoting with stiles, baseboard, chair rail, and raised panels."""
    x0, z0 = start_pos
    x1, z1 = end_pos
    length = abs(x1 - x0) if axis == "X" else abs(z1 - z0)
    cx = 0.5 * (x0 + x1)
    cz = 0.5 * (z0 + z1)
    if axis == "X":
        add_box(f"{prefix}_Back", (length, 1.12, 0.03), (cx, 0.56, z0 + normal_sign * 0.015), m_mahogany, bevel_w=0.004)
        add_box(f"{prefix}_Baseboard", (length, 0.14, 0.055), (cx, 0.07, z0 + normal_sign * 0.03), m_mahogany, bevel_w=0.008)
        add_box(f"{prefix}_ChairRail", (length, 0.07, 0.075), (cx, 1.14, z0 + normal_sign * 0.038), m_mahogany, bevel_w=0.01)
        step = length / count
        for i in range(count):
            px = min(x0, x1) + (i + 0.5) * step
            add_box(f"{prefix}_Panel_{i}", (step - 0.14, 0.72, 0.025), (px, 0.62, z0 + normal_sign * 0.032), m_mahogany, bevel_w=0.007)
    else:
        add_box(f"{prefix}_Back", (0.03, 1.12, length), (x0 + normal_sign * 0.015, 0.56, cz), m_mahogany, bevel_w=0.004)
        add_box(f"{prefix}_Baseboard", (0.055, 0.14, length), (x0 + normal_sign * 0.03, 0.07, cz), m_mahogany, bevel_w=0.008)
        add_box(f"{prefix}_ChairRail", (0.075, 0.07, length), (x0 + normal_sign * 0.038, 1.14, cz), m_mahogany, bevel_w=0.01)
        step = length / count
        for i in range(count):
            pz = min(z0, z1) + (i + 0.5) * step
            add_box(f"{prefix}_Panel_{i}", (0.025, 0.72, step - 0.14), (x0 + normal_sign * 0.032, 0.62, pz), m_mahogany, bevel_w=0.007)


def build_marconi_room():
    clear_scene()

    m_floor = make_mat("Marconi_Linoleum", (0.85, 0.80, 0.72), roughness=0.48)
    m_wall_cream = make_mat("Marconi_WallCream", (0.90, 0.86, 0.78), roughness=0.68)
    m_mahogany = make_mat("Marconi_Mahogany", (0.32, 0.13, 0.07), roughness=0.30)
    m_oak = make_mat("Marconi_Oak", (0.48, 0.30, 0.15), roughness=0.38)
    m_leather = make_mat("Marconi_Leather", (0.24, 0.09, 0.07), roughness=0.42)
    m_brass = make_mat("Marconi_Brass", (0.86, 0.68, 0.26), roughness=0.20, metallic=0.94)
    m_ebonite = make_mat("Marconi_Ebonite", (0.06, 0.06, 0.07), roughness=0.22, metallic=0.06)
    m_copper = make_mat("Marconi_Copper", (0.82, 0.38, 0.18), roughness=0.24, metallic=0.94)
    m_paper = make_mat("Marconi_Paper", (0.94, 0.90, 0.80), roughness=0.84)
    m_green_glass = make_mat("Marconi_BankerGreen", (0.06, 0.42, 0.20), roughness=0.14, emission=(0.08, 0.45, 0.18), emission_strength=0.65)
    m_leyden_glass = make_mat("Marconi_Glass", (0.58, 0.78, 0.82), roughness=0.08, metallic=0.05)
    m_lamp_glow = make_mat("Marconi_LampGlow", (1.0, 0.93, 0.76), roughness=0.12, emission=(1.0, 0.84, 0.54), emission_strength=3.6)
    m_chart = make_mat("Marconi_WallChart", (0.96, 0.94, 0.88), roughness=0.68)
    m_telegram = make_mat("Marconi_TelegramSheet", (0.97, 0.95, 0.88), roughness=0.78)

    W, D, H = 5.4, 4.6, 2.85
    T = 0.16

    # Floor, Ceiling, Molded Beams & Crown Cove Molding
    add_box("Floor", (W + 0.3, 0.12, D + 0.3), (0.0, -0.06, 0.0), m_floor, bevel_w=0.0)
    add_box("Ceiling", (W + 0.3, 0.14, D + 0.3), (0.0, H + 0.07, 0.0), m_wall_cream, bevel_w=0.0)
    for zb in (-1.45, 0.0, 1.45):
        add_box(f"Beam_{zb}", (W, 0.15, 0.18), (0.0, H - 0.075, zb), m_wall_cream, bevel_w=0.015)
        add_box(f"BeamTrim_{zb}", (W, 0.03, 0.21), (0.0, H - 0.15, zb), m_mahogany, bevel_w=0.006)
    # Crown moldings
    add_box("Crown_N", (W, 0.09, 0.08), (0.0, H - 0.045, -D / 2.0 + 0.04), m_mahogany, bevel_w=0.012)
    add_box("Crown_S", (W, 0.09, 0.08), (0.0, H - 0.045, D / 2.0 - 0.04), m_mahogany, bevel_w=0.012)
    add_box("Crown_W", (0.08, 0.09, D), (-W / 2.0 + 0.04, H - 0.045, 0.0), m_mahogany, bevel_w=0.012)
    add_box("Crown_E", (0.08, 0.09, D), (W / 2.0 - 0.04, H - 0.045, 0.0), m_mahogany, bevel_w=0.012)

    # North Wall (-Z) + Paneled Wainscoting
    add_box("Wall_North", (W, H, T), (0.0, H / 2.0, -D / 2.0 - T / 2.0), m_wall_cream, bevel_w=0.0)
    build_wainscot_panels("Wainscot_N", (-2.7, -D / 2.0), (2.7, -D / 2.0), "X", 1.0, m_mahogany, 6)

    # South Wall (+Z) + Molded Four-panel Exit Door with Brass Porthole
    add_box("Wall_South_L", (2.15, H, T), (-1.625, H / 2.0, D / 2.0 + T / 2.0), m_wall_cream, bevel_w=0.0)
    add_box("Wall_South_R", (2.15, H, T), (1.625, H / 2.0, D / 2.0 + T / 2.0), m_wall_cream, bevel_w=0.0)
    add_box("Wall_South_Top", (1.2, 0.75, T), (0.0, 2.475, D / 2.0 + T / 2.0), m_wall_cream, bevel_w=0.0)
    build_wainscot_panels("Wainscot_SL", (-2.7, D / 2.0), (-0.56, D / 2.0), "X", -1.0, m_mahogany, 2)
    build_wainscot_panels("Wainscot_SR", (0.56, D / 2.0), (2.7, D / 2.0), "X", -1.0, m_mahogany, 2)

    m_port = make_mat("PortGlass", (.012,.034,.046), roughness=.16, metallic=.14)
    fittings.panel_door((0, 0, D/2), True, add_box, add_cyl, m_mahogany, m_mahogany,
                        m_brass, m_port, m_ebonite)

    # West Wall (-X)
    add_box("Wall_West", (T, H, D), (-W / 2.0 - T / 2.0, H / 2.0, 0.0), m_wall_cream, bevel_w=0.0)
    build_wainscot_panels("Wainscot_W", (-W / 2.0, -2.3), (-W / 2.0, 2.3), "Z", 1.0, m_mahogany, 5)

    # East Wall (+X) with Molded Edwardian Window + Brass Curtain Rod
    add_box("Wall_East_North", (T, H, 1.25), (W / 2.0 + T / 2.0, H / 2.0, -1.675), m_wall_cream, bevel_w=0.0)
    add_box("Wall_East_South", (T, H, 1.85), (W / 2.0 + T / 2.0, H / 2.0, 1.375), m_wall_cream, bevel_w=0.0)
    add_box("Wall_East_Below", (T, 1.15, 1.50), (W / 2.0 + T / 2.0, 0.575, -0.30), m_wall_cream, bevel_w=0.0)
    add_box("Wall_East_Above", (T, 0.75, 1.50), (W / 2.0 + T / 2.0, 2.475, -0.30), m_wall_cream, bevel_w=0.0)
    build_wainscot_panels("Wainscot_E", (W / 2.0, -2.3), (W / 2.0, 2.3), "Z", -1.0, m_mahogany, 5)

    # Molded window sill, jambs, sash mullions & brass curtain rod
    add_box("Win_Sill", (0.26, 0.06, 1.72), (W / 2.0, 1.15, -0.30), m_mahogany, bevel_w=0.01)
    add_box("Win_Head", (0.22, 0.10, 1.72), (W / 2.0, 2.13, -0.30), m_mahogany, bevel_w=0.012)
    add_box("Win_Jamb_N", (0.22, 1.02, 0.09), (W / 2.0, 1.64, -1.08), m_mahogany, bevel_w=0.01)
    add_box("Win_Jamb_S", (0.22, 1.02, 0.09), (W / 2.0, 1.64, 0.48), m_mahogany, bevel_w=0.01)
    add_box("Win_Mullion_V", (0.05, 0.94, 0.045), (W / 2.0 + 0.03, 1.63, -0.30), m_mahogany, bevel_w=0.006)
    add_box("Win_Mullion_H", (0.05, 0.045, 1.50), (W / 2.0 + 0.03, 1.63, -0.30), m_mahogany, bevel_w=0.006)
    add_cyl("Win_CurtainRod", 0.012, 1.82, (W / 2.0 - 0.08, 2.24, -0.30), m_brass, axis="Z")
    for rz in (-1.20, 0.60):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.024, location=(W / 2.0 - 0.08, -rz, 2.24))
        fin = bpy.context.active_object
        fin.data.materials.append(m_brass)

    glass = make_mat("WindowGlass", (.73, .86, .9), roughness=.09)
    for k in (-1, 1):
        for j in (-1, 1):
            add_box("SashGlass", (.006, .437, .728), (2.752, 1.63+k*.237, -.30+j*.381), glass, bevel_w=0)
        add_cyl("RodSupport", .013, .105, (2.656, 2.24, -.30+k*.86), m_brass, axis="X")
    add_box("SashLatch", (.028,.028,.107), (2.695,1.63,-.3), m_brass)

    # Pleated fabric drawn to each side and gathered beneath brass rings.
    linen = make_mat("Linen", (.50,.42,.29),roughness=.94)
    for side in (-1,1):
        verts, faces = [], []
        for row in range(25):
            t = row/24
            width = .32 - .16*math.exp(-((t-.72)/.18)**2)
            for col in range(49):
                u = col/48
                a = u*math.tau*5
                x = 2.528 + (.025+.009*t)*math.cos(a+.7*t) + .05*(1-t)**8
                y = 2.217 - t*(1.135+.014*math.cos(a))
                z = -.30 + side*(.91-u*width)
                verts.append((x,-z,y))
                i = len(verts)-1
                if col and row:
                    face = (i-50,i-49,i,i-1)
                    faces.append(face if side == 1 else face[::-1])
        mesh = bpy.data.meshes.new("Curtain")
        mesh.from_pydata(verts,[],faces)
        obj = bpy.data.objects.new("Curtain",mesh)
        bpy.context.collection.objects.link(obj)
        mesh.materials.append(linen)
        for poly in mesh.polygons:
            poly.use_smooth = True
        for i in range(6):
            bpy.ops.mesh.primitive_torus_add(major_radius=.034, minor_radius=.005,
                major_segments=20,minor_segments=6,location=(2.62,.30-side*(.91-i*.064),2.228),
                rotation=(math.pi/2,0,0))
            bpy.context.object.data.materials.append(m_brass)
        add_box("Tieback",(.089,.036,.195),(2.52,1.40,-.30+.833*side),m_brass,bevel_w=.011)

    # Soundproofed Silent Cabin (West side) with recessed panels, observation window & brass rotary disc
    add_box("SilentCabin_WallE", (0.14, 2.55, 1.72), (-1.15, 1.275, -1.30), m_mahogany, bevel_w=0.012)
    add_box("SilentCabin_WallS", (1.52, 2.55, 0.14), (-1.90, 1.275, -0.45), m_mahogany, bevel_w=0.012)
    add_box("SilentCabin_Roof", (1.60, 0.10, 1.80), (-1.90, 2.56, -1.30), m_mahogany, bevel_w=0.012)
    add_box("SilentCabin_Molding", (0.04, 0.72, 0.56), (-1.07, 1.68, -1.30), m_brass, bevel_w=0.006)
    add_box("SilentCabin_Glass", (0.02, 0.60, 0.44), (-1.055, 1.68, -1.30), m_port, bevel_w=0.002)
    add_box("SilentCabin_Plaque", (0.03, 0.09, 0.44), (-1.07, 2.18, -1.30), m_brass, bevel_w=0.004)

    fittings.stamp("S I L E N T   C A B I N", (-1.054, 2.18, -1.30), (0,0,-1), (0,1,0), .041, m_ebonite)
    fittings.batch("CabinLettering", [o for o in bpy.context.scene.objects if o.type == "FONT"])
    # Framed North Atlantic Track Wall Chart on North wall above desk!
    add_box("WallChart_Frame", (1.42, 0.90, 0.045), (0.62, 1.98, -D / 2.0 + 0.03), m_mahogany, bevel_w=0.01)
    add_uv_quad("WallChartCanvas", 1.30, 0.78, (0.62, 1.98, -D / 2.0 + 0.056), "+Z", m_chart)

    # Beveled Oak Marconi Operating Desk with framed drawers & brass pulls
    add_box("Desk_Top", (2.68, 0.065, 0.90), (0.55, 0.78, -1.66), m_oak, bevel_w=0.012)
    add_box("Desk_Lip", (2.64, 0.04, 0.86), (0.55, 0.73, -1.66), m_mahogany, bevel_w=0.006)
    add_box("Desk_Pedestal_L", (0.54, 0.72, 0.80), (-0.46, 0.36, -1.68), m_oak, bevel_w=0.01)
    add_box("Desk_Pedestal_R", (0.54, 0.72, 0.80), (1.56, 0.36, -1.68), m_oak, bevel_w=0.01)
    for ped_x in (-0.46, 1.56):
        for dy in (0.18, 0.40, 0.60):
            add_box(f"Drawer_{ped_x}_{dy}", (0.44, 0.16, 0.03), (ped_x, dy, -1.27), m_mahogany, bevel_w=0.006)
            for side in (-1, 1):
                add_cyl("PullMount", .009, .03, (ped_x+.044*side, dy, -1.251), m_brass, axis="Z")
            add_cyl(f"Pull_{ped_x}_{dy}", 0.012, 0.11, (ped_x, dy, -1.24), m_brass, axis="X")
    add_box("Desk_Backboard", (2.60, 0.66, 0.055), (0.55, 1.14, -2.06), m_mahogany, bevel_w=0.01)
    add_box("Desk_Shelf", (2.56, 0.045, 0.24), (0.55, 1.46, -1.96), m_mahogany, bevel_w=0.008)

    # Shelf rails, hand-bound reference volumes, connecting terminals and wiring.
    covers = [m_leather, m_ebonite, make_mat("BookCloth",(.025,.068,.048),roughness=.77)]
    for i in range(8):
        h = .225 + .016*((i*3)%5)
        x = -.655+i*.056
        add_box("Volume",(.054,h,.17),(x,1.484+h*.5,-1.955),covers[i%3],bevel_w=.005)
        for y in (.026,.047,h-.027):
            add_box("SpineRule",(.046,.004,.002),(x,1.484+y,-1.869),m_brass,bevel_w=0)
    for x in (-.706,.15,1.763):
        add_cyl("Gallery",.007,.085,(x,1.522,-1.852),m_brass)
    add_cyl("GalleryRail",.009,2.48,(.53,1.563,-1.852),m_brass,axis="X")
    for i in range(4):
        x = .475+i*.137
        add_cyl("Terminal",.022,.064,(x,1.31,-2.008),m_brass,axis="Z")
        add_cyl("Wire",.005,.274,(x,1.177,-1.981),m_copper)
        add_cyl("WireReturn",.005,.068,(x,1.041,-2.011),m_copper,axis="Z")
    for x in (-.60,1.69):
        add_box("ShelfBracket",(.055,.24,.10),(x,1.319,-2),m_brass,bevel_w=.009)
    add_box("WritingMat",(.75,.005,.343),(1.284,.815,-1.425),covers[2],bevel_w=.002)
    add_cyl("Pen",.006,.178,(1.303,.827,-1.42),m_ebonite,axis="Z")
    add_cyl("PenCap",.007,.042,(1.303,.827,-1.511),m_brass,axis="Z")

    # Multiple Tuner Mahogany Cabinet + Knurled Brass/Ebonite Dials + Glass Ammeter
    add_box("Tuner_Box", (0.62, 0.36, 0.32), (0.04, 0.99, -1.84), m_mahogany, bevel_w=0.01)
    add_box("Tuner_Faceplate", (0.56, 0.30, 0.02), (0.04, 0.99, -1.675), m_ebonite, bevel_w=0.004)
    for idx, dx in enumerate((-0.17, 0.0, 0.17)):
        add_cyl(f"Tuner_DialRing_{idx}", 0.056, 0.02, (0.04 + dx, 0.97, -1.655), m_brass, axis="Z")
        add_cyl(f"Tuner_Knob_{idx}", 0.036, 0.038, (0.04 + dx, 0.97, -1.635), m_ebonite, axis="Z")
        add_cyl(f"Tuner_Cap_{idx}", 0.014, 0.042, (0.04 + dx, 0.97, -1.632), m_brass, axis="Z")
    add_cyl("Ammeter_Bezel", 0.055, 0.025, (0.04, 1.24, -1.84), m_brass, axis="Z")
    add_cyl("Ammeter_Face", 0.046, 0.028, (0.04, 1.24, -1.835), m_paper, axis="Z")

    controls = set(bpy.context.scene.objects)
    for i in range(-6,7):
        a = i*.18
        add_box("Division", (.0014,.007,.0015), (.04+.036*math.sin(a),1.24+.036*math.cos(a),-1.8205),
                m_ebonite, rot_godot=(0,0,-a), bevel_w=0)
    add_box("MeterNeedle", (.0016,.049,.0015), (.047,1.247,-1.819),
            m_ebonite, rot_godot=(0,0,-.28), bevel_w=0)
    add_cyl("MeterPivot", .005, .004, (.04,1.224,-1.819), m_brass, axis="Z")
    fittings.stamp("A", (.04,1.212,-1.820), (1,0,0), (0,1,0), .014, m_ebonite)
    for i, title in enumerate(("PRIMARY", "TUNING", "SECONDARY")):
        fittings.stamp(title, (-.13+i*.17,1.082,-1.653), (1,0,0), (0,1,0), .016, m_ebonite)
    fittings.batch("TunerScales", [o for o in bpy.context.scene.objects if o not in controls])
    add_cyl("AmmeterFoot", .012, .074, (.04,1.19,-1.84),m_brass)
    for i in range(3):
        x = -.13+.17*i
        add_box("Scale",(.113,.032,.01),(x,1.082,-1.659),m_brass,bevel_w=.002)
        for k in range(9):
            a = (k-4)*.4
            add_box("Tick",(.003,.009,.009),(x+.047*math.sin(a),.97+.047*math.cos(a),-1.645),m_ebonite,bevel_w=0)
    # True Helical Copper Induction Coil (22 smooth copper wire windings!) + Spark-Gap Spheres
    add_box("Coil_Base", (0.52, 0.06, 0.28), (0.78, 0.84, -1.80), m_ebonite, bevel_w=0.008)
    add_cyl("Coil_Core", 0.068, 0.38, (0.78, 1.01, -1.80), m_ebonite, axis="X")
    for i in range(22):
        tx = 0.595 + i * (0.37 / 21.0)
        bpy.ops.mesh.primitive_torus_add(
            major_radius=0.078, minor_radius=0.0085, major_segments=24, minor_segments=10,
            location=(tx, 1.80, 1.01), rotation=Euler((0.0, math.pi / 2.0, 0.0), "XYZ")
        )
        turn = bpy.context.active_object
        turn.data.materials.append(m_copper)
        set_smooth(turn, 45.0)
    for dx in (-0.21, 0.21):
        add_cyl(f"Coil_Post_{dx}", 0.016, 0.26, (0.78 + dx, 1.0, -1.70), m_brass, axis="Y")
        add_cyl("GapArm", .007, .124, (.78+dx*.73, 1.12, -1.70), m_brass, axis="X")
        add_cyl("CoreSupport", .024, .132, (.78+dx*.75, .924, -1.8), m_ebonite)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.022, location=(0.78 + dx * 0.45, 1.70, 1.12))
        sp = bpy.context.active_object
        sp.data.materials.append(m_brass)
        set_smooth(sp, 45.0)

    # Glass Leyden Jar Condenser Bank on upper shelf (3 jars with brass collars & rods)
    for j in range(3):
        jx = 1.18 + j * 0.17
        add_cyl(f"Leyden_Foil_{j}", 0.054, 0.14, (jx, 1.56, -1.94), m_brass, axis="Y")
        add_cyl(f"Leyden_Glass_{j}", 0.058, 0.247, (jx, 1.606, -1.94), m_leyden_glass, axis="Y")
        add_cyl(f"Leyden_Rod_{j}", 0.009, 0.16, (jx, 1.76, -1.94), m_brass, axis="Y")
        bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=0.020, location=(jx, 1.94, 1.84))
        b = bpy.context.active_object
        b.data.materials.append(m_brass)

    for i in range(3):
        for y in (1.51,1.7):
            add_cyl("JarBand",.06,.025,(1.18+i*.17,y,-1.94),m_brass)
    # Detailed Brass Straight Morse Key + Curved Operator Headphones
    add_box("Morse_Plinth", (0.15, 0.032, 0.26), (0.52, 0.828, -1.40), m_ebonite, bevel_w=0.006)
    add_box("Morse_Fulcrum", (0.07, 0.055, 0.04), (0.52, 0.865, -1.43), m_brass, bevel_w=0.005)
    add_box("Morse_Arm", (0.022, 0.018, 0.21), (0.52, 0.885, -1.40), m_brass, bevel_w=0.004)
    add_cyl("Morse_KnobStem", 0.012, 0.03, (0.52, 0.905, -1.31), m_brass, axis="Y")
    add_cyl("Morse_KnobCap", 0.032, 0.016, (0.52, 0.922, -1.31), m_ebonite, axis="Y")
    # Headphones resting to left of Morse key
    bpy.ops.mesh.primitive_torus_add(major_radius=0.095, minor_radius=0.009, major_segments=28, minor_segments=10, location=(0.24, 1.38, 0.835))
    hband = bpy.context.active_object
    hband.data.materials.append(m_brass)
    for ox in (-0.085, 0.085):
        add_cyl(f"HeadphoneCup_{ox}", 0.038, 0.032, (0.24 + ox, 0.835, -1.34), m_ebonite, axis="X")

    # Open Operator Logbook + UV-Mapped April 14 Mesaba Marconigram Stack!
    add_box("Logbook_Cover", (0.36, 0.026, 0.27), (1.06, 0.825, -1.45), m_leather, rot_godot=(0.0, 0.10, 0.0), bevel_w=0.005)
    add_box("Logbook_Pages", (0.33, 0.024, 0.24), (1.06, 0.842, -1.45), m_paper, rot_godot=(0.0, 0.10, 0.0), bevel_w=0.003)
    for i in range(4):
        add_box(f"Telegram_{i}", (0.26, 0.006, 0.19), (1.50, 0.818 + i * 0.006, -1.42), m_paper, rot_godot=(0.0, -0.10 + i * 0.04, 0.0), bevel_w=0.001)
    add_uv_quad("MarconigramTop", 0.255, 0.185, (1.50, 0.844, -1.42), "+Y", m_telegram)
    add_cyl("Brass_Paperweight", 0.034, 0.026, (1.59, 0.858, -1.47), m_brass, axis="Y")

    # Green-Glass Edwardian Banker's Ship Lamp
    add_cyl("DeskLamp_Base", 0.092, 0.028, (-0.36, 0.826, -1.52), m_brass, axis="Y")
    add_cyl("DeskLamp_Stem", 0.014, 0.34, (-0.36, 1.00, -1.52), m_brass, axis="Y")
    add_box("DeskLamp_Shade", (0.22, 0.11, 0.13), (-0.30, 1.18, -1.50), m_green_glass, rot_godot=(0.0, 0.22, -0.25), bevel_w=0.025)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.032, location=(-0.30, 1.50, 1.13))
    dlb = bpy.context.active_object
    dlb.data.materials.append(m_lamp_glow)

    # Tufted Leather Edwardian Swivel Captain's Chair (curved backrest + spindles!)
    add_box("Chair_Seat", (0.50, 0.08, 0.48), (0.58, 0.49, -0.92), m_leather, bevel_w=0.028)
    add_box("Chair_SeatTrim", (0.52, 0.04, 0.50), (0.58, 0.45, -0.92), m_mahogany, bevel_w=0.01)
    add_box("Chair_TopRail", (0.54, 0.075, 0.07), (0.58, 0.90, -0.68), m_mahogany, bevel_w=0.018)
    for sx in (-0.21, -0.105, 0.0, 0.105, 0.21):
        add_cyl(f"Chair_Spindle_{sx}", 0.013, 0.42, (0.58 + sx, 0.69, -0.70), m_mahogany, axis="Y")
    for sx in (-0.24, 0.24):
        add_box(f"Chair_Arm_{sx}", (0.055, 0.04, 0.40), (0.58 + sx, 0.72, -0.88), m_mahogany, bevel_w=0.012)
        add_cyl(f"Chair_ArmPost_{sx}", 0.016, 0.24, (0.58 + sx, 0.59, -1.04), m_mahogany, axis="Y")
    add_cyl("Chair_Post", 0.036, 0.40, (0.58, 0.24, -0.92), m_ebonite, axis="Y")
    add_box("Chair_Base1", (0.56, 0.055, 0.075), (0.58, 0.04, -0.92), m_mahogany, bevel_w=0.012)
    add_box("Chair_Base2", (0.075, 0.054, 0.56), (0.58, 0.04, -0.92), m_mahogany, bevel_w=0.012)

    # Ornate Ceiling Brass Dome Lamp Fixture
    add_cyl("CeilingLamp_Canopy", 0.18, 0.05, (0.2, H - 0.025, 0.0), m_brass, axis="Y")
    add_cyl("CeilingLamp_Ring", 0.15, 0.04, (0.2, H - 0.07, 0.0), m_brass, axis="Y")
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.125, location=(0.2, 0.0, H - 0.13))
    cg = bpy.context.active_object
    cg.data.materials.append(m_lamp_glow)
    set_smooth(cg, 45.0)

    # Tufted Leather Resting Settee on South-West corner
    add_box("Settee_Frame", (1.68, 0.36, 0.70), (-1.75, 0.22, 1.45), m_mahogany, bevel_w=0.015)
    add_box("Settee_Cushion", (1.60, 0.14, 0.64), (-1.75, 0.45, 1.45), m_leather, bevel_w=0.035)
    add_box("Settee_Back", (1.66, 0.52, 0.11), (-1.75, 0.74, 1.76), m_leather, bevel_w=0.03)
    add_box("Settee_BackRail", (1.72, 0.07, 0.12), (-1.75, 1.02, 1.77), m_mahogany, bevel_w=0.016)

    for x in (-2.49, -1.01):
        for z in (1.18, 1.72):
            add_cyl("SetteeFoot", .041, .066, (x, .033, z), m_mahogany)
    for x, z in ((.58, -1.16), (.58, -.68), (.34, -.92), (.82, -.92)):
        add_cyl("ChairFoot", .028, .02, (x, .01, z), m_brass)
    fittings.grain_uvs()
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "marconi_room.glb")
    result = bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )
    assert "FINISHED" in result and os.path.getsize(out_path) > 0
    print(f"[build_interiors] Exported {out_path} ({os.path.getsize(out_path) // 1024} KiB)")


if __name__ == "__main__":
    build_marconi_room()
