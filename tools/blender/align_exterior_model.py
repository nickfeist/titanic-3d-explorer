"""
Normalize and export an uncompressed, Godot 4.8-compatible RMS Titanic exterior GLB
in the canonical ship coordinate frame:
  - 1 unit = 1 meter
  - Origin (0, 0, 0) = midship, centerline, load waterline (Y = 0)
  - -Z = Forward (Bow), +Z = Aft (Stern)
  - +X = Starboard, -X = Port
  - +Y = Up

Usage:
  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/align_exterior_model.py -- [--source kantlex|titanic4d]
"""

import argparse
import json
import math
import os
import sys
import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import deck_fittings
import deck_machinery
import deck_seats
import lifeboats
import mast_fittings

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_GLB = os.path.join(REPO_ROOT, "assets", "models", "exterior", "titanic_exterior.glb")
OUT_REPORT = os.path.join(REPO_ROOT, "assets", "models", "exterior", "exterior_alignment_report.json")

KANTLEX_DIR = os.path.join(REPO_ROOT, "third_party_sources", "3D-Titanic-Model", "public", "models")
TITANIC4D_GLB = os.path.join(REPO_ROOT, "third_party_sources", "Titanic-4D", "public", "models", "ship-lod1.glb")

MAST_PIECES = 23
KANTLEX_DRAFT = 10.54  # Load draught (34 ft 7 in) in KantLex dims.js
TITANIC4D_DRAFT = 10.54


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser()
    p.add_argument("--source", choices=["kantlex", "titanic4d"], default="kantlex")
    p.add_argument("--out", default=OUT_GLB)
    p.add_argument("--report", default=OUT_REPORT)
    return p.parse_args(argv)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_objects(objs=None):
    src = bpy.data.objects if objs is None else objs
    return [o for o in src if o.type == "MESH" and o.data is not None and len(o.data.vertices) > 0]


def bake_world_transforms_and_normalize(objs, rot_z_rad, translate_blender):
    """Apply world matrix, then canonical rotation around Blender +Z and translation."""
    # First clear parenting keeping world transforms
    for o in objs:
        if o.parent is not None:
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw

    xform = Matrix.Translation(Vector(translate_blender)) @ Matrix.Rotation(rot_z_rad, 4, "Z")

    for o in objs:
        if o.type != "MESH" or o.data is None:
            continue
        # Ensure single-user mesh data before mutating vertices
        if o.data.users > 1:
            o.data = o.data.copy()
        mat = xform @ o.matrix_world
        o.data.transform(mat)
        o.matrix_world = Matrix.Identity(4)
        o.data.update()


def join_objects(objs, target_name):
    valid = [o for o in objs if o.type == "MESH" and o.data is not None and len(o.data.vertices) > 0]
    if not valid:
        return None
    if len(valid) == 1:
        valid[0].name = target_name
        return valid[0]

    bpy.ops.object.select_all(action="DESELECT")
    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = target_name
    return joined


def smooth_curved_object(obj, split_angle_deg: float = 38.0):
    """Apply smooth shading with crisp hard-edge preservation via EdgeSplit."""
    if obj is None or obj.type != "MESH" or obj.data is None or len(obj.data.polygons) == 0:
        return
    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mod = obj.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
    mod.use_edge_angle = True
    mod.split_angle = math.radians(split_angle_deg)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mesh.update()


def close_strake_laps(hull):
    """The source sets some bands of the hull 2 cm out and leaves the step open, so that sky
    and sea show through as thin white lines. The bands cross the real strakes, which
    ship_paint.gdshader draws, so bring the outer rim of each step in to the inner one."""
    mesh = hull.data
    painted = {i for i, m in enumerate(mesh.materials) if m and m.name.split(".")[0] in ("hull_black", "hull_red", "hull_white")}
    normals = [n.vector.copy() for n in mesh.corner_normals]
    spot = lambda i: tuple(round(x, 3) for x in mesh.vertices[i].co)
    uses, ids = {}, {}
    for f in mesh.polygons:
        if f.material_index in painted:
            corners = list(f.vertices)
            for i in corners:
                ids.setdefault(spot(i), set()).add(i)
            for i, j in zip(corners, corners[1:] + corners[:1]):
                key = frozenset((spot(i), spot(j)))
                uses[key] = uses.get(key, 0) + 1
    rims = sorted({c for key, n in uses.items() if n == 1 for c in key})
    tree = KDTree(len(rims))
    for i, c in enumerate(rims):
        tree.insert(c, i)
    tree.balance()
    moved = 0
    for c in rims:
        # Across the step: at the same frame, 1 to 3 cm nearer the middle of the hull
        middle = lambda q: math.hypot(q[0], q[2] - 5.0)
        inner = [(d, q) for q, _, d in tree.find_range(c, .03) if d > .008 and abs(q.y - c[1]) < .003 and middle(q) < middle(c) - .001]
        if inner:
            to = min(inner, key=lambda pair: pair[0])[1]
            for i in ids[c]:
                mesh.vertices[i].co = to
            moved += 1
    mesh.normals_split_custom_set(normals)
    mesh.update()
    print(f"[align_exterior_model] closed the open strake laps at {moved} points")


def clean_materials_for_godot():
    """Ensure nightglow / porthole materials have clean predictable names for Godot Day/Night control."""
    for mat in bpy.data.materials:
        if mat is None:
            continue
        lname = mat.name.lower()
        if mat.use_nodes and mat.node_tree:
            bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bsdf:
                # Guarantee sane roughness bounds & zero unintended emission on daytime materials
                if "nightglow" in lname or "lamp" in lname or "porthole_lit" in lname:
                    # Keep warm glow color ready; Godot AtmosphereController will drive emission energy
                    if "Emission Color" in bsdf.inputs:
                        bsdf.inputs["Emission Color"].default_value = (1.0, 0.82, 0.52, 1.0)
                    if "Emission Strength" in bsdf.inputs:
                        bsdf.inputs["Emission Strength"].default_value = 0.0


def _bbox_godot_single(obj):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for v in obj.data.vertices:
        gv = blender_to_godot_vec(obj.matrix_world @ v.co)
        for i in range(3):
            mn[i] = min(mn[i], gv[i])
            mx[i] = max(mx[i], gv[i])
    return mn, mx


def take_boats(boats, davits, houses):
    """Remove the source's boats and davits. Returns their finishes, and for each collapsible the
    height and rise of what it stands on: the deck, or the roof of the officers' house."""
    assert len(boats) == 20 and len(davits) == 32, "Expected 20 boats and 32 davits; the source model has changed."
    for obj in boats:
        low, high = _bbox_godot_single(obj)
        x, _, z = (low + high) / 2
        number = obj.name.split("_")[1]
        if number.isdigit() and int(number) > 2:
            # The raw boats were longer, and up to 0.45 m further inboard than they stand now.
            want = lifeboats.BOATS[(int(number) - 3) // 2]
            assert abs(abs(x) - want[0]) < .5 and abs(z - want[1]) < .3 and (x > 0) == (int(number) % 2 == 1), f"{obj.name} is not where it was; the source model has changed."
    finishes = {}
    for obj in boats + davits:
        for mat in obj.data.materials:
            finishes.setdefault(mat.name.split(".")[0], mat)
        bpy.data.objects.remove(obj, do_unlink=True)
    verts, faces = [], []
    for obj in houses:
        faces += [tuple(i + len(verts) for i in f.vertices) for f in obj.data.polygons]
        verts += [ship(v.co) for v in obj.data.vertices]
    roof = BVHTree.FromPolygons(verts, faces)
    beds = {}
    for name, (x, z) in lifeboats.COLLAPSIBLES.items():
        if name in "CD":
            beds[name] = (lifeboats.deck_y(z), lifeboats.slope(z, 1.6))
            continue
        fore, aft = (max(roof.ray_cast(Vector((x + dx, 22.5, z + dz)), Vector((0, -1, 0)), 3)[0].y for dx in (-.6, 0, .6)) for dz in (-2.1, 2.1))
        beds[name] = ((fore + aft) / 2, (aft - fore) / 4.2)
    return finishes, beds


def put_boats(finishes, beds):
    """The models of lifeboats.py. Copies share one mesh for each sort."""
    f = finishes
    brass = plain_finish("Detail_Brass_Boats", (.85, .66, .25), .22, .94)
    white, wood, trim, iron, paint, rope, canvas = (f[k] for k in ("boat_white", "boat_wood", "boat_trim", "davit_iron", "davit_paint", "rope", "canvas"))
    standard = lifeboats.lifeboat(white, trim, iron, rope)
    cutter = lifeboats.cutter(white, wood, trim, iron, rope, canvas, brass)
    for i, (x, z) in enumerate([lifeboats.CUTTER] + lifeboats.BOATS):
        for side in (1, -1):
            # Odd numbers are to starboard, even ones to port, from the bow.
            lifeboats.put(f"Lifeboat_{2 * i + (1 if side > 0 else 2):02d}", standard if i else cutter, lifeboats.boat_matrix(side, x, z, i == 0))
    folded = {"A": lifeboats.collapsible("CollapsibleRoof", 7.30, 2.30, white, wood, trim, iron, rope, canvas, brass),
              "C": lifeboats.collapsible("CollapsibleDeck", 5.28, 1.62, white, wood, trim, iron, rope, canvas, brass)}
    folded |= {"B": folded["A"], "D": folded["C"]}
    for name, (x, z) in lifeboats.COLLAPSIBLES.items():
        height, rise = beds[name]
        lifeboats.put(f"Collapsible_{name}", folded[name], lifeboats.place_matrix((x, height, z), 1, rise))
    arm = lifeboats.davit_arm(paint, iron)
    frame = [lifeboats.davit_frame(twin, paint, iron, rope) for twin in (False, True)]
    for side, tag in ((1, "Stbd"), (-1, "Port")):
        for i, (z, twin) in enumerate(lifeboats.frames()):
            lifeboats.put(f"DavitFrame_{tag}_{i:02d}", frame[twin], lifeboats.frame_matrix(side, z))
        for i, (z, frame_z, x, _) in enumerate(lifeboats.arms()):
            lifeboats.put(f"DavitArm_{tag}_{i:02d}", arm, lifeboats.arm_matrix(side, z, frame_z, x))
        for aft in (False, True):
            mesh = lifeboats.falls(side, aft, trim, iron, rope, canvas)
            lifeboats.put(mesh.name, mesh, Matrix.Identity(4))


def fit_entrance_house(obj):
    """Centre the entrance house's windows, clear the middle one on the starboard side
    for its door, close the bare openings in its end walls, and use the deckhouse
    finishes so paint and night glow match its neighbours."""
    mw = obj.matrix_world
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    # Source frame: +X bow, +Y port, so ship X = -y and ship Z = -x.
    # The source sets the row 0.45 m too far forward: its first pane touches the corner.
    row = set()
    for f in bm.faces:
        at = [mw @ v.co for v in f.verts]
        if all(5.499 < abs(p.y) < 5.6 for p in at) and max(p.x for p in at) - min(p.x for p in at) < 1.1 and max(p.z for p in at) - min(p.z for p in at) < 1.5:
            row.update(f.verts)
    to_source = mw.inverted()
    for v in row:
        v.co = to_source @ (mw @ v.co - Vector((.45, 0, 0)))
    # The doorways at each end have no doors in the source, and show an empty house. The
    # aft one gets a door in build_hero_props.py. The staircase clock backs on to the other.
    layer = bm.loops.layers.uv.active
    for plane, sign in ((49.53, 1), (41.53, -1)):
        near = lambda p: abs(p.x - plane) < .02
        wall = max((f for f in bm.faces if all(near(mw @ v.co) for v in f.verts) and abs((mw.to_3x3() @ f.normal).x) > .9), key=lambda f: f.calc_area())
        foot = min((mw @ v.co).z for f in bm.faces for v in f.verts if near(mw @ v.co))
        a, b, c = [(mw @ l.vert.co, l[layer].uv.copy()) for l in wall.loops[:3]]
        grid = Matrix(((a[0].y, a[0].z, 1), (b[0].y, b[0].z, 1), (c[0].y, c[0].z, 1))).inverted()
        spots = [Vector((plane, y, z)) for y, z in ((-.8, foot), (.8, foot), (.8, foot + 2.2), (-.8, foot + 2.2))]
        patch = bm.faces.new([bm.verts.new(to_source @ p) for p in (spots if sign > 0 else spots[::-1])])
        patch.material_index = wall.material_index
        for l in patch.loops:
            p = mw @ l.vert.co
            w = Vector((p.y, p.z, 1)) @ grid
            l[layer].uv = a[1] * w.x + b[1] * w.y + c[1] * w.z
    bm.normal_update()
    doomed = [f for f in bm.faces if all(
        -(mw @ v.co).y > 5.499 and -46.10 < -(mw @ v.co).x < -44.95 for v in f.verts)]
    if not doomed:
        raise AssertionError("Entrance house window not found; the source model has changed.")
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    finishes = {"entrance_white": "house_white", "entrance_window": "nightglow_house_window"}
    for mat in obj.data.materials:
        if mat and mat.name.split(".")[0] in finishes:
            mat.name = finishes[mat.name.split(".")[0]]


def drop_nest_bell(obj):
    """Remove the source's oversized bell and bracket outside the Crow's Nest rim.
    build_lookout_bell.py makes the bell that visitors ring."""
    mw = obj.matrix_world
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    # Source frame: +X bow, +Y port, heights from the keel.
    low, high = Vector((90.68, -.95, 29.2 + KANTLEX_DRAFT)), Vector((91.28, -.35, 29.93 + KANTLEX_DRAFT))
    inside = lambda v: all(low[i] < (mw @ v.co)[i] < high[i] for i in range(3))
    # Take only whole loose pieces: the rim and wall pass through the same space. The
    # source splits vertices at hard edges, so pieces are joined by position.
    piece = {}

    def root(k):
        while piece.setdefault(k, k) != k:
            k = piece[k]
        return k

    key = lambda v: tuple(round(c, 4) for c in v.co)
    for f in bm.faces:
        for v in f.verts[1:]:
            piece[root(key(v))] = root(key(f.verts[0]))
    kept = {root(key(v)) for v in bm.verts if v.link_faces and not inside(v)}
    doomed = [f for f in bm.faces if root(key(f.verts[0])) not in kept]
    if not doomed:
        raise AssertionError("Crow's Nest bell not found; the source model has changed.")
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def ship(v):
    return Vector((v[0], v[2], -v[1]))


def loose_pieces(obj):
    """The separate pieces of a mesh: (vertex numbers, low corner, high corner, materials) in
    ship axes. The source splits vertices at hard edges, so pieces are joined by position."""
    root = {}

    def find(k):
        while root.setdefault(k, k) != k:
            k = root[k]
        return k

    mesh = obj.data
    key = [tuple(round(c, 4) for c in v.co) for v in mesh.vertices]
    for f in mesh.polygons:
        for i in f.vertices[1:]:
            root[find(key[i])] = find(key[f.vertices[0]])
    found = {}
    for f in mesh.polygons:
        entry = found.setdefault(find(key[f.vertices[0]]), (set(), set()))
        entry[0].update(f.vertices)
        entry[1].add(mesh.materials[f.material_index].name.split(".")[0])
    out = []
    for ids, mats in found.values():
        spots = [ship(mesh.vertices[i].co) for i in ids]
        out.append((ids, Vector([min(p[a] for p in spots) for a in range(3)]), Vector([max(p[a] for p in spots) for a in range(3)]), mats))
    return out


def shift(obj, by, ids=None):
    step = Vector((by[0], -by[2], by[1]))
    for i in (range(len(obj.data.vertices)) if ids is None else ids):
        obj.data.vertices[i].co += step


class Fitting:
    """New geometry in ship axes, one mesh with one material."""

    def __init__(self):
        self.verts, self.faces, self.smooth = [], [], []

    def add(self, verts, faces, smooth=False):
        n = len(self.verts)
        self.verts += [(x, -z, y) for x, y, z in verts]
        self.faces += [tuple(i + n for i in f) for f in faces]
        self.smooth += [smooth] * len(faces)

    def box(self, middle, size):
        x, y, z = middle
        w, h, d = (c / 2 for c in size)
        self.add([(x + i * w, y + j * h, z + k * d) for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)],
                 [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)])

    def turned(self, middle, profile, n=32, rz=0.0):
        """Rings of (radius, height) joined upwards. rz lengthens them fore and aft: an oval."""
        x, y, z = middle
        for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
            ring = [(x + r * math.sin(math.tau * i / n), y + h, z + (r + rz) * math.cos(math.tau * i / n)) for r, h in ((r0, h0), (r1, h1)) for i in range(n)]
            self.add(ring, [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], abs(h1 - h0) > abs(r1 - r0))

    def rod(self, a, b, r, n=16):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        u = axis.orthogonal().normalized()
        v = axis.cross(u)
        ring = [u * r * math.cos(math.tau * i / n) + v * r * math.sin(math.tau * i / n) for i in range(n)]
        self.add([c + p for c in (a, b) for p in ring], [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], True)
        self.add([c + p for c in (a, b) for p in ring], [tuple(reversed(range(n))), tuple(range(n, 2 * n))])

    def flange(self, x, y, z, r, bolts=8):
        """A bolted ring round a pipe of radius r where it goes through a roof."""
        self.turned((x, y, z), [(r + .13, -.01), (r + .13, .026), (r + .124, .032), (r + .045, .032), (r + .04, .10), (r + .032, .108), (r - .02, .108)], 40)
        for i in range(bolts):
            a = math.tau * (i + .5) / bolts
            self.turned((x + (r + .09) * math.sin(a), y + .03, z + (r + .09) * math.cos(a)), [(.017, 0), (.017, .016), (0, .016)], 6)

    def build(self, name, mat, uv=0.0):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.polygons.foreach_set("use_smooth", self.smooth)
        mesh.materials.append(mat)
        if uv:
            layer = mesh.uv_layers.new(name="UVMap")
            for f in mesh.polygons:
                skip = max(range(3), key=lambda a: abs(f.normal[a]))
                a, b = (i for i in range(3) if i != skip)
                for l in f.loop_indices:
                    co = mesh.vertices[mesh.loops[l].vertex_index].co
                    layer.data[l].uv = (co[a] * uv, co[b] * uv)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# Funnel 4 leans: the middle of its oval at height y, and its half width and half length.
def funnel4_middle(y):
    return 46.36 + .0345 * (y - 20)


FUNNEL_RX, FUNNEL_RZ = 2.92, 3.74
ROOF = 20.30            # Top of the new casing roofs, just over the source's 20.28 walls
# How far each stands forward of Funnel 4: funnels 2 and 3. Funnel 1 is on the officers' house.
FUNNEL_STEP = {1: -105.60, 2: -70.86, 3: -35.20, 4: 0.0}
# Casing walls (forward, aft) and roof edges. The source's walls are 7.64 m long for a funnel 8 m
# long with a ladder and pipes outside it, and have no roof. Funnel 4 gets 1.1 m all round. The
# aft end of 2 and both ends of 3 close the narrow slots beside the fan room and the skylight
# house. The front of 2 must stay for the walk behind the gymnasium, so its roof overhangs.
CASINGS = {2: ((-28.32, -20.14), (-29.55, -20.035)), 3: ((6.08, 15.56), (5.975, 15.665)), 4: ((41.27, 51.46), (41.17, 51.56))}


def stretch_casing(obj, fore, aft):
    """Move the end walls, and carry on the paint's texture instead of stretching it."""
    mesh = obj.data
    layer = mesh.uv_layers.active.data
    at = [ship(v.co) for v in mesh.vertices]
    low, high = min(p.z for p in at), max(p.z for p in at)
    middle = (low + high) / 2
    new = [Vector((p.x, p.y, p.z + (fore - low if p.z < middle else aft - high))) for p in at]
    for f in mesh.polygons:
        if max(at[i].z for i in f.vertices) - min(at[i].z for i in f.vertices) < 3:
            continue
        side = 1 if abs(f.normal.z) < .5 else 0     # The axis that, with z, spans the face
        flat = lambda p: Vector((p.z, p[side], 1))
        a, b, c = f.loop_indices[:3]
        corner = [at[mesh.loops[i].vertex_index] for i in (a, b, c)]
        grid = Matrix([flat(p) for p in corner])
        if abs(grid.determinant()) < 1e-6:
            continue
        grid = grid.inverted()
        uvs = [layer[i].uv.copy() for i in (a, b, c)]
        for l in f.loop_indices:
            w = flat(new[mesh.loops[l].vertex_index]) @ grid
            layer[l].uv = uvs[0] * w.x + uvs[1] * w.y + uvs[2] * w.z
    for v, p in zip(mesh.vertices, new):
        v.co = (p.x, -p.z, p.y)


def casing_roof(number, mat):
    """A steel roof with an oval opening for the funnel, and a collar where the two meet."""
    fore, aft = CASINGS[number][1]
    z = funnel4_middle(ROOF) + FUNNEL_STEP[number]
    wide = 4.32
    corners = [math.atan2(x, e - z) for x in (-wide, wide) for e in (fore, aft)]
    turns = sorted({round(math.tau * i / 72 - math.pi, 6) for i in range(72)} | {round(c, 6) for c in corners})
    rx, rz = FUNNEL_RX - .12, FUNNEL_RZ - .12       # Hidden in the thickness of the funnel's skin
    inner, outer = [], []
    for t in turns:
        s, c = math.sin(t), math.cos(t)
        inner.append((rx * s, z + rz * c))
        reach = min((wide / abs(s)) if abs(s) > 1e-6 else 1e9, ((aft - z) / c if c > 0 else (fore - z) / c) if abs(c) > 1e-6 else 1e9)
        outer.append((reach * s, z + reach * c))
    n = len(turns)
    roof = Fitting()
    top, under = ROOF, ROOF - .08
    rings = [[(x, y, w) for x, w in edge] for edge, y in ((inner, top), (outer, top), (outer, under), (inner, under), (inner, top))]
    for a, b in zip(rings, rings[1:]):
        roof.add(a + b, [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)])
    if number == 2:
        # A box on the wall hides the funnel's foot, and knee brackets carry the overhang.
        wall = CASINGS[2][0][0]
        roof.box((0, under - .26, wall - .14), (2.40, .54, .30))
        for x in (-3.7, -1.25, 1.25, 3.7):
            shape = [(under + .01, wall + .01), (under + .01, fore + .14), (under - .07, fore + .14), (under - .72, wall - .07), (under - .72, wall + .01)]
            k = len(shape)
            roof.add([(x + d, y, w) for d in (-.02, .02) for y, w in shape],
                     [tuple(range(k)), tuple(reversed(range(k, 2 * k)))] + [(i, i + k, (i + 1) % k + k, (i + 1) % k) for i in range(k)])
            roof.box((x, under - .36, wall - .005), (.16, .78, .02))
            roof.box((x, under - .008, (wall + fore + .14) / 2), (.16, .02, wall - fore - .14))
    return roof.build(f"casing{number}_roof", mat, .25)


def fit_funnels(groups):
    """Give funnels 2 to 4 casings that clear them, and join pipes, ladders and wires to roofs."""
    houses = groups["Deckhouses"]
    for number, (walls, _) in CASINGS.items():
        obj = bpy.data.objects[f"casing{number}_walls"]
        stretch_casing(obj, *walls)
        houses.append(casing_roof(number, obj.data.materials[0]))
    # Heights of whatever roof is under a point
    verts, faces = [], []
    for o in houses:
        faces += [tuple(i + len(verts) for i in f.vertices) for f in o.data.polygons]
        verts += [v.co.copy() for v in o.data.vertices]
    tree = BVHTree.FromPolygons(verts, faces)
    roof_at = lambda x, z: tree.ray_cast(Vector((x, -z, 23)), Vector((0, 0, -1)))[0].z
    for number, step in FUNNEL_STEP.items():
        fittings = bpy.data.objects[f"funnel{number}_fittings"]
        buff = next(m for m in fittings.data.materials if m.name.startswith("buff"))
        iron = Fitting()
        if number > 1:
            iron.turned((0, ROOF, funnel4_middle(ROOF) + step),
                        [(FUNNEL_RX + .25, -.01), (FUNNEL_RX + .25, .03), (FUNNEL_RX + .24, .04), (FUNNEL_RX + .13, .045), (FUNNEL_RX + .115, .12), (FUNNEL_RX - .06, .125)], 96, FUNNEL_RZ - FUNNEL_RX)
        for x in (-.70, .70):
            z = 42.422 + step
            iron.flange(x, roof_at(x, z), z, .22)
        for x in (-.28, .28):
            z = 50.355 + step
            y = roof_at(x, z)
            iron.box((x, y + .01, z), (.13, .03, .20))
            iron.box((x, y + .07, z), (.085, .12, .075))
        # The pipes end in the thickness of the roof, not below it.
        for ids, low, high, mats in loose_pieces(fittings) if number > 1 else ():
            if high.x - low.x > .4 and high.y - low.y > 20:
                for i in ids:
                    v = fittings.data.vertices[i]
                    if v.co.z < low.y + .05:
                        v.co.z += ROOF - .06 - low.y
        # The whistle wire ends in mid-air: make it fast to an eye in the roof.
        for ids, low, high, mats in loose_pieces(fittings):
            if mats != {"steel"} or high.y - low.y < 5:
                continue
            z = {1: low.z, 2: -29.30, 3: 6.30}[number]
            y = roof_at(0, z)
            for i in ids:
                v = fittings.data.vertices[i]
                if v.co.z < low.y + 1:
                    v.co.y -= z - low.z
                    v.co.z = y + .05
            iron.turned((0, y - .005, z), [(.07, 0), (.07, .015), (.028, .02), (.022, .075), (0, .08)], 16)
        houses.append(iron.build(f"funnel{number}_feet", buff))


def fit_deck_gear(groups):
    """Move or join the source's deck fittings that stand in each other or in the air."""
    named = bpy.data.objects
    # Chairs that shared their place with a cowl vent go to the aft end of the same row.
    for name, z in {"deck_chair_27": 2.88, "deck_chair_29": 4.32, "deck_chair_31": 5.75, "deck_chair_30": 4.32, "deck_chair_28": 4.32}.items():
        shift(named[name], (0, 0, z))
    # A bench ran through a leg of the docking bridge.
    poop = named["deck_b_poop"]
    for ids, low, high, mats in loose_pieces(poop):
        if low.z > 119.4 and high.z < 124 and 6.8 < abs((low.x + high.x) / 2) < 7.5:
            shift(poop, (0, -.042, -1.12), ids)


def drop_dock_rails(groups):
    """The docking bridge's own rails cross the heads of its stairs. build_ship_detail.py makes
    the rails, with openings there."""
    count = 0
    for obj in groups["Deckhouses"]:
        wanted = lambda low, high: 16.4 < low.y and high.y < 17.7 and (122.98 < low.z and high.z < 123.06 or 124.88 < low.z and high.z < 124.96)
        found = sum(wanted(p[1], p[2]) for p in loose_pieces(obj)) if any(122 < ship(obj.matrix_world @ v.co).z < 126 for v in obj.data.vertices) else 0
        if found:
            drop_pieces(obj, wanted, found)
            count += found
    if count != 30:
        raise AssertionError(f"Found {count} pieces of the docking bridge's rails, not 30; the source model has changed.")


def take_mast_gear(groups):
    """Remove the masts' plain derricks, yards, lights and the dark box on the nest. Returns the
    finishes for what mast_fittings.py puts there."""
    found = {}
    for obj in groups["Masts"]:
        for mat in obj.data.materials:
            found.setdefault(mat.name.split(".")[0], mat)
        def wanted(low, high):
            middle, size = (low + high) / 2, high - low
            derrick = low.y > 13.5 and high.y < 21 and abs(middle.x) < 1.2 and low.x * high.x > -.3 and (size.x < 1.2 and .2 < abs(middle.x))
            light = size.x < .45 and size.y < .55 and abs(middle.x) < .02 and (48.3 < low.y < 48.9 and low.z < 0 or 45.6 < low.y < 46.2 and low.z > 0)
            yard = size.x > 6 and size.y < .5 and low.y > 47
            box = .9 < low.x and high.x < 1.1 and 28.3 < low.y and high.y < 29 and size.z > .5
            return derrick or light or yard or box
        pieces = [p for p in loose_pieces(obj) if wanted(p[1], p[2])]
        for p in pieces:
            print("[mast]", obj.name, [round(c, 2) for c in p[1]], [round(c, 2) for c in p[2]], p[3])
        if pieces:
            drop_pieces(obj, wanted, len(pieces))
        found["count"] = found.get("count", 0) + len(pieces)
    if found["count"] != MAST_PIECES:
        raise AssertionError(f"Found {found['count']} pieces of mast gear to replace, not {MAST_PIECES}; the source model has changed.")
    return found


def put_mast_gear(found):
    named = lambda name: next(m for m in bpy.data.materials if m.name.split(".")[0] == name)
    for name in ("Fore", "Main"):
        mesh = mast_fittings.gear(name, found["mast_buff"], named("deck_iron"), named("brass"), found["nest_white"], found["nightglow_masthead"], named("teak"))
        deck_seats.place("MastGear" + name, mesh, (0, 0, 0))


def deck_heights(groups):
    """A function that gives the height of the planks near a height y."""
    verts, faces = [], []
    for obj in groups["Superstructure"]:
        planks = [i for i, m in enumerate(obj.data.materials) if m.name.startswith("deck_planks")]
        faces += [tuple(i + len(verts) for i in f.vertices) for f in obj.data.polygons if f.material_index in planks]
        verts += [ship(v.co) for v in obj.data.vertices]
    deck = BVHTree.FromPolygons(verts, faces)
    return lambda x, y, z: deck.ray_cast(Vector((x, y + .6, z)), Vector((0, -1, 0)), 1.6)[0].y


# The forward capstans stood across the bow rail. They are 1.5 m wide, and the bow is too narrow
# for one between the rail and the walk to the prow, so they stand further aft: from, to.
CAPSTANS = {(3.60, -121.53): (5.0, -112.0), (2.605, -125.03): (3.66, -118.1)}
# The hatches on the forecastle and the poop: middle, and size. The black wheel on each side of
# one stood for a cargo winch.
HATCHES = {(-113.025, 4.00, 3.01), (-102.285, 4.39, 2.49), (110.47, 5.00, 4.00)}
# The hatches on the well decks: middle, a height near the deck, width and length of the coaming,
# and the middle of the mast that passes through. The source's tarpaulins were domes of four
# sides, so each was a diamond that left the corners of its white lid bare.
WELL_HATCHES = [(-89.532, 10.3, 4.80, 4.00, -90.503), (-82.781, 10.1, 4.80, 3.50, None), (93.468, 9.7, 4.80, 4.00, 95.498), (98.970, 9.8, 4.80, 3.00, None)]
MAST_R = .495               # At the height of the hatches
ANCHOR_Z = -116.70          # The centre anchor's origin. 0.3 m ahead of the source's, whose ring was in the hatch.
# The anchor cables: (x, z) of the pipes they come up from and go down by, and the z of the stopper.
# Forward, the source's side cables lay outside the bulwark, and the middle one lay in the deck and
# ran through the anchor's head. Each now comes up and goes below through a pipe.
CABLES = [((s * 1.50, -128.75), (s * 2.40, -125.56), -127.30) for s in (-1, 1)] + [((0, -129.45), (0, -119.05), -126.40)]


def take_machinery(groups):
    """Remove the source's cranes, capstans, winches, hatches and anchor cables. Returns what to
    put in their places, as take_fittings() does, and the function for the cables' deck."""
    fittings, places, finishes = groups["DeckFittings"], [], {}
    deck_at = deck_heights(groups)

    def bed(sort, x, y, z, facing=(1, 0, 0), reach=.6):
        before, after = deck_at(x, y, z - reach), deck_at(x, y, z + reach)
        places.append((sort, Vector((x, (before + after) / 2, z)), facing, (after - before) / (2 * reach)))

    # One crane of each pair is turned inboard, because the tips of facing jibs cut each other.
    for number in range(8):
        crane = bpy.data.objects[f"crane_{number}"]
        for mat in crane.data.materials:
            finishes[mat.name.split(".")[0]] = mat
        pieces = loose_pieces(crane)
        base = min(pieces, key=lambda p: p[1].y)
        sheave = max((p for p in pieces if p[3] == {"deck_iron"}), key=lambda p: p[2].y)
        pivot, hub = (base[1] + base[2]) / 2, (sheave[1] + sheave[2]) / 2
        out = Vector((hub.x - pivot.x, 0, hub.z - pivot.z))
        if abs(out.length - 7) > .02 or abs(hub.y - base[1].y - 6.38) > .02:
            raise AssertionError("Crane jib not found; the source model has changed.")
        if number in (0, 1, 6, 7):
            lean = math.copysign(math.radians(16.5), pivot.x * -out.z)
            # Blender's x and y are ship x and -z.
            out = Vector((out.x * math.cos(lean) + out.z * math.sin(lean), 0, out.z * math.cos(lean) - out.x * math.sin(lean)))
        places.append(("crane", Vector((pivot.x, base[1].y, pivot.z)), tuple(out), 0.0))
        fittings.remove(crane)
        bpy.data.objects.remove(crane, do_unlink=True)

    gear = bpy.data.objects["deck_b_machinery"]
    for name in ("deck_b_machinery", "deck_c_hatches", "deck_b_poop"):
        for mat in bpy.data.objects[name].data.materials:
            finishes[mat.name.split(".")[0]] = mat
    near = lambda low, high, x, z, reach: abs(abs(low.x + high.x) / 2 - x) < reach and abs((low.z + high.z) / 2 - z) < reach and high.x - low.x < 1.6
    for (x, z), (to_x, to_z) in CAPSTANS.items():
        drop_pieces(gear, lambda low, high: near(low, high, x, z, .6) and high.z < z + .8 and low.z > z - .8, 24)
        for side in (-1, 1):
            bed("capstan", side * to_x, 14.7, to_z)
    for z, w, l in sorted(HATCHES):
        drop_pieces(gear, lambda low, high: abs((low.z + high.z) / 2 - z) < .06 and (high.x - low.x > 3.9 or near(low, high, w / 2 + .19, z, .06)), 4)
        y = 13.2 if z > 0 else 14.6 if z < -110 else 14.0
        bed(f"hatch{w:.0f}{l:.0f}", 0, y, z, reach=l / 2)
        for side in (-1, 1):
            bed("winch", side * (w / 2 + .075), y, z, (side, 0, 0))
    old = bpy.data.objects["deck_c_hatches"]
    if len(loose_pieces(old)) != 28:
        raise AssertionError("The well decks' hatches were not found; the source model has changed.")
    fittings.remove(old)
    bpy.data.objects.remove(old, do_unlink=True)
    for i, (z, y, _, l, _) in enumerate(WELL_HATCHES):
        bed(f"well{i}", 0, y, z, reach=l / 2)
    chain = [p for p in loose_pieces(gear) if p[2].z < -125 and abs(p[1].x + p[2].x) / 2 > 1]
    drop_pieces(gear, lambda low, high: high.z < -125 and abs(low.x + high.x) / 2 > 1, len(chain))
    assert len(chain) > 20, "The anchor cables were not found; the source model has changed."
    # The middle anchor: 50 links, and six plain pieces.
    old = bpy.data.objects["anchor_centre"]
    if len(loose_pieces(old)) != 56:
        raise AssertionError("The centre anchor was not found; the source model has changed.")
    finishes["anchor_iron"] = old.data.materials[0]
    groups["Anchors"].remove(old)
    bpy.data.objects.remove(old, do_unlink=True)
    bed("anchor", 0, 14.7, ANCHOR_Z, reach=1.2)
    return places, finishes, deck_at


def put_machinery(places, finishes, deck_at):
    """The models of deck_machinery.py. Copies share one mesh for each sort."""
    white, iron, wood = finishes["fitting_white"], finishes["deck_iron"], finishes["teak"]
    glass = bpy.data.materials["WindowGlass"]        # From put_fittings()
    hatch = lambda name, w, l: deck_machinery.cargo_hatch(name, white, finishes["hatch_tarpaulin"], wood, iron, w, l, 1.32)
    meshes = {"crane": deck_machinery.cargo_crane(finishes["crane_buff"], iron, glass), "capstan": deck_machinery.capstan(iron, finishes["brass"]),
              "winch": deck_machinery.cargo_winch(white, iron)}
    for z, w, l in HATCHES:
        meshes[f"hatch{w:.0f}{l:.0f}"] = hatch(f"CargoHatch{w:.0f}x{l:.0f}", w, l)
    rope = next(m for m in bpy.data.materials if m.name.split(".")[0] == "rope")
    meshes["anchor"] = deck_machinery.stockless_anchor(finishes["anchor_iron"], wood, rope)
    slopes = {sort: slope for sort, _, _, slope in places}
    for i, (z, _, w, l, mast) in enumerate(WELL_HATCHES):
        # Square to the deck, a mast leans by the deck's slope.
        through = mast and (mast - z, MAST_R, slopes[f"well{i}"], rope)
        meshes[f"well{i}"] = deck_machinery.cargo_hatch(f"CargoHatchWell{i}", white, finishes["hatch_tarpaulin"], wood, iron, w, l, mast=through)
    count = {}
    for sort, spot, facing, slope in places:
        name = {"crane": "CargoCrane", "capstan": "Capstan", "winch": "CargoWinch", "anchor": "CentreAnchor"}.get(sort, "CargoHatch")
        count[name] = count.get(name, -1) + 1
        deck_seats.place(f"{name}_{count[name]:02d}", meshes[sort], spot, facing, slope)
    cables = deck_machinery.anchor_cables(iron, lambda x, z: deck_at(x, 15.5, z), CABLES)
    deck_seats.place("AnchorCables", cables, (0, 0, 0))


def take_seats(groups):
    """Remove the source's plain chairs and benches. Returns what to put in their places:
    (sort, place, side) with the place on the deck and the side the seat faces."""
    fittings = groups["DeckFittings"]
    places, finishes = [], {}
    for obj in [o for o in fittings if o.name.startswith("deck_chair_") or o.name == "superBoat_benches"]:
        for mat in obj.data.materials:
            finishes[mat.name.split(".")[0]] = mat
        pieces = loose_pieces(obj)
        if obj.name == "superBoat_benches":
            seats = {}
            for _, low, high, mats in pieces:
                if mats == {"teak"} and high.y - low.y < .06:
                    seats.setdefault((low.x > 0, round(low.z, 1)), []).append((low, high))
            for (starboard, _), slats in seats.items():
                x0, x1 = min(p[0].x for p in slats), max(p[1].x for p in slats)
                spot = Vector(((x0 + x1) / 2, max(p[1].y for p in slats) - .460, (slats[0][0].z + slats[0][1].z) / 2))
                places.append(("bench", spot, 1 if starboard else -1))
        else:
            wood = [p for p in pieces if p[3] == {"teak"}]
            low = Vector([min(p[1][a] for p in wood) for a in range(3)])
            high = Vector([max(p[2][a] for p in wood) for a in range(3)])
            has = {m for p in pieces for m in p[3]}
            sort = ("rug" if "deck_rug" in has else "") + ("paper" if "newspaper" in has else "") + ("hat" if "straw_boater" in has else "")
            spot = (low + high) / 2
            places.append((sort or "plain", Vector((spot.x, min(p[1].y for p in pieces), spot.z)), 1 if spot.x > 0 else -1))
        fittings.remove(obj)
        bpy.data.objects.remove(obj, do_unlink=True)
    sorts = [p[0] for p in places]
    if len(places) - sorts.count("bench") != 104 or sorts.count("bench") != 38:
        raise AssertionError(f"Expected 104 chairs and 38 benches, found {len(places)} seats; the source model has changed.")
    return sorted(places, key=lambda p: (p[1].z, p[1].x)), finishes


def put_seats(places, finishes):
    """The chairs and benches of deck_seats.py. Copies share one mesh for each sort."""
    # "Detail_Teak" and "Brass" are names that MaterialEnhancer knows.
    wood = plain_finish("Detail_Teak_Deck", (.45, .30, .16), .52, 0)
    brass = plain_finish("Detail_Brass_Deck", (.85, .66, .25), .22, .94)
    rug, paper, straw, cushion = (finishes[k] for k in ("deck_rug", "newspaper", "straw_boater", "chair_cushion"))
    chair = lambda name, **extra: deck_seats.steamer_chair(name, wood, brass, straw, cushion, **extra)
    meshes = {
        "bench": deck_seats.bench("DeckBenchBoat", wood, finishes["deck_iron"], brass, 2.0, (-.92, .92), .460, .53, .938, .05),
        "plain": chair("DeckChairPlain"),
        "paper": chair("DeckChairPaper", paper=paper, cup=cushion),
        "rug": chair("DeckChairRug", rug=rug),
        "rugpaperhat": chair("DeckChairHat", rug=rug, paper=paper, hat=straw),
    }
    count = {"DeckBench": 0, "DeckChair": 0}
    for sort, spot, side in places:
        name = "DeckBench" if sort == "bench" else "DeckChair"
        deck_seats.place(f"{name}_{count[name]:03d}", meshes[sort], spot, (side, 0, 0))
        count[name] += 1


# Two cowl vents stood in the funnel guys: where, and the shortest move that clears the wire by 10 cm.
OFF_GUYS = {(-8.5, 17.70, -16.53): (.20, 0, -.10), (9.0, 17.70, 38.47): (0, 0, -.25)}
# Two more stood in the lanes beside the second-class entrance house. COWL_VENTS in
# deck_collider_builder.gd holds the places of all of them.
OFF_LANES = {(-4.0, 17.78, 69.47): (-6, 0, 0), (4.0, 17.78, 69.47): (6, 0, 0)}
MOVED = OFF_GUYS | OFF_LANES


def take_fittings(groups):
    """Remove the source's coarse cowl vents, bollards and telegraphs. Returns what to put in
    their places: (sort, place, the way it faces, rise of the deck for each metre aft)."""
    places, finishes, cleared = [], {}, 0
    fittings = groups["DeckFittings"]
    deck_at = deck_heights(groups)
    for obj in [o for o in fittings if o.name.startswith("cowl_")]:
        for mat in obj.data.materials:
            finishes[mat.name.split(".")[0]] = mat
        spots = [ship(v.co) for v in obj.data.vertices]
        low, high = (Vector([pick(p[a] for p in spots) for a in range(3)]) for pick in (min, max))
        # The collar is the lowest part. It is round, and the mouth reaches out to one side.
        collar = [p for p in spots if p.y < low.y + .12]
        z = (min(p.z for p in collar) + max(p.z for p in collar)) / 2
        aft = high.z - z > z - low.z
        spot = Vector(((low.x + high.x) / 2, low.y + .05, z))
        for at, move in MOVED.items():
            if (spot - Vector(at)).length < .2:
                spot += Vector(move)
                cleared += 1
        places.append(("big" if high.y - low.y > 2.6 else "std", spot, (0, 0, 1 if aft else -1), 0.0))
        fittings.remove(obj)
        bpy.data.objects.remove(obj, do_unlink=True)

    assert cleared == len(MOVED), "The vents that have to move were not found; the source model has changed."

    gear = bpy.data.objects["deck_b_machinery"]
    finishes["deck_iron"] = next(m for m in gear.data.materials if m.name.startswith("deck_iron"))
    gone = []
    for ids, low, high, mats in loose_pieces(gear):
        size = high - low
        if mats != {"deck_iron"} or not .45 < size.x < .55 or not 1.0 < size.z < 1.2 or size.y > .12:
            continue
        x, y, z = (low + high) / 2
        before, after = deck_at(x, y, z - .45), deck_at(x, y, z + .45)
        places.append(("bollards", Vector((x, (before + after) / 2, z)), (1, 0, 0), (after - before) / .9))
        gone.append((x, y, z))
    drop_pieces(gear, lambda low, high: any(abs((low.x + high.x) / 2 - x) < .3 and abs((low.z + high.z) / 2 - z) < .6 and high.x - low.x < .55 and high.z - low.z < 1.2
                                            and low.y > y - .1 and high.y < y + .8 for x, y, z in gone), 3 * len(gone))

    stands = []
    for obj in groups["Deckhouses"] + groups["Bridge"]:
        names = [m.name.split(".")[0] for m in obj.data.materials]
        if "gauge_face" not in names:
            continue
        for ids, low, high, mats in loose_pieces(obj):
            size = high - low
            # The foot and stem of a telegraph; the binnacle and wheel have other sizes.
            if mats == {"brass"} and abs(size.y - .937) < .006 and abs(size.x - .39) < .02:
                stands.append((obj, Vector(((low.x + high.x) / 2, low.y, (low.z + high.z) / 2))))
        for mat in obj.data.materials:
            finishes[mat.name.split(".")[0]] = mat if mat.name.split(".")[0] in ("brass", "gauge_face") else finishes.get(mat.name.split(".")[0])
    for obj in {o for o, _ in stands}:
        mine = [p for o, p in stands if o == obj]
        dials = [(low + high) / 2 for _, low, high, mats in loose_pieces(obj) if mats == {"gauge_face"}]
        for p in mine:
            near = [d for d in dials if (d - p - Vector((0, 1.156, 0))).length < .2]
            assert len(near) == 2, "Telegraph dials not found; the source model has changed."
            out = near[1] - near[0]
            places.append(("telegraph", p, (out.x, 0, out.z), 0.0))
        drop_pieces(obj, lambda low, high: any(abs((low.x + high.x) / 2 - p.x) < .13 and abs((low.z + high.z) / 2 - p.z) < .13 and low.y > p.y - .01 and high.y < p.y + 1.65
                                               and high.x - low.x < .52 and high.z - low.z < .52 for p in mine), 8 * len(mine))
    # The four of the open bridge hung in the air, half a metre in front of its bulwark. Stand
    # them on the bridge, just inside it. The inner two go outboard of the binnacle, to leave the
    # 0.76 m way in front of the wheelhouse free.
    bpy.context.view_layer.update()
    scene, graph = bpy.context.scene, bpy.context.evaluated_depsgraph_get()
    for sort, spot, *_ in places:
        if sort == "telegraph" and spot.z < -77:
            spot.z = -76.05
            if abs(spot.x) < 5:
                spot.x = math.copysign(8.0, spot.x)
            hit, floor, *_ = scene.ray_cast(graph, Vector((spot.x, -spot.z, spot.y + .3)), Vector((0, 0, -1)), distance=.8)
            assert hit, "No deck under a telegraph; the source model has changed."
            spot.y = floor.z
    sorts = [p[0] for p in places]
    found = [sorts.count(s) for s in ("big", "std", "bollards", "telegraph")]
    if found != [5, 8, 10, 9]:
        raise AssertionError(f"Expected 5 large and 8 small vents, 10 pairs of bollards and 9 telegraphs, found {found}; the source model has changed.")
    return sorted(places, key=lambda p: (p[1].z, p[1].x)), finishes


def drop_pieces(obj, wanted, count):
    """Delete the loose pieces of a mesh whose low and high corners the test accepts."""
    ids = set()
    pieces = [p for p in loose_pieces(obj) if wanted(p[1], p[2])]
    if len(pieces) != count:
        raise AssertionError(f"{obj.name}: found {len(pieces)} pieces to replace, not {count}; the source model has changed.")
    for p in pieces:
        ids |= p[0]
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in ids], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def plain_finish(name, color, rough, metal):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    return mat


def put_fittings(places, finishes):
    """The models of deck_fittings.py. Copies share one mesh for each sort."""
    white, red, iron = finishes["fitting_white"], deck_fittings.throat_red(), finishes["deck_iron"]
    ink = plain_finish("CompassInk_Deck", (.015, .024, .035), .4, 0)
    # "WindowGlass" is clear and casts no shadow in MaterialEnhancer. The cranes' cabs share it.
    glass = plain_finish("WindowGlass", (.8, .9, .92), .06, 0)
    # COWL_SIZES in deck_collider_builder.gd repeats these sizes for the solid shapes.
    meshes = {
        "big": deck_fittings.cowl_vent("CowlVentLarge", white, red, .390, .612, 2.24, .66, .447),
        "std": deck_fittings.cowl_vent("CowlVentSmall", white, red, .355, .600, 1.60, .64, .445),
        "bollards": deck_fittings.bollards("BollardsSmall", iron, .50, 1.10, .30, .150, .72),
        "telegraph": deck_fittings.telegraph(finishes["brass"], finishes["gauge_face"], ink, glass),
    }
    count = {}
    for sort, spot, facing, slope in places:
        name = {"bollards": "Bollards", "telegraph": "DeckTelegraph"}.get(sort, "CowlVent")
        count[name] = count.get(name, -1) + 1
        deck_seats.place(f"{name}_{count[name]:02d}", meshes[sort], spot, facing, slope)


def build_kantlex():
    if not os.path.isdir(KANTLEX_DIR):
        raise FileNotFoundError(f"KantLex models directory not found: {KANTLEX_DIR}")

    # Modular exterior groups (skip hidden below-deck cabin furniture & heavy internal blocks)
    groups = {
        "Hull": ["hull.glb"],
        "Superstructure": ["structure.glb"],
        "DeckFittings": ["deckFittings.glb"],
        "Deckhouses": ["deckhouses.glb", "boatHouses.glb", "grandStaircase.glb"],
        "Bridge": ["bridge.glb"],
        "Lifeboats": ["lifeboats.glb"],
        "Anchors": ["anchors.glb"],
        "Funnels": ["funnel1.glb", "funnel2.glb", "funnel3.glb", "funnel4.glb"],
        "Masts": ["masts.glb"],
        "SternGear": ["propellers.glb", "rudder.glb"],
    }

    # Objects inside deckhouses/structure that are concealed interior clutter or redundant for exterior
    skip_substrings = [
        "hull_lining",
        "officers_furniture",
        "officers_partitions",
        "officers_ceilings",
        "officers_floors",
        "officers_lamps",
        "gym_equipment",
        "gym_floor",
        "marconi_equipment",  # Marconi Room interior is a dedicated high-detail Godot scene
        "casing2_floor",
        "casing2_ceiling",
        "casing2_fittings",
        "casing2_lights",
        "casing3_floor",
        "casing3_ceiling",
        "casing3_fittings",
        "casing3_lights",
        "casing4_floor",
        "casing4_ceiling",
        "casing4_fittings",
        "casing4_lights",
        "deck_orlop",
        "deck_tanktop",
        "deck_g_",
        "deck_f_",
        "deck_e_",
        "deck_d_",
    ]

    clear_scene()
    group_objs = {k: [] for k in groups}
    porthole_lit_objs = []
    boat_deck_objs = []
    davit_objs = []
    lifeboat_objs = []
    funnel4_objs = []

    for gname, files in groups.items():
        for fn in files:
            fp = os.path.join(KANTLEX_DIR, fn)
            if not os.path.isfile(fp):
                raise FileNotFoundError(f"Missing KantLex GLB: {fp}")
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=fp)
            bpy.context.view_layer.update()
            added = [o for o in bpy.data.objects if o not in before]
            for o in added:
                if o.type != "MESH":
                    continue
                lname = o.name.lower()
                # The rooms below are separate Godot scenes. Keep the roof house and dome.
                staircase_part = fn == "grandStaircase.glb"
                if staircase_part and not ("entrance" in lname or "dome" in lname):
                    bpy.data.objects.remove(o, do_unlink=True)
                    continue
                if staircase_part and "entrance" in lname:
                    fit_entrance_house(o)
                if lname.startswith("crowsnest_detail"):
                    drop_nest_bell(o)
                if any(s in lname for s in skip_substrings):
                    bpy.data.objects.remove(o, do_unlink=True)
                    continue
                if "porthole_lit" in lname:
                    porthole_lit_objs.append(o)
                elif "deck_boat_plate" in lname:
                    boat_deck_objs.append(o)
                elif gname == "Lifeboats" and "davit" in lname:
                    davit_objs.append(o)
                elif gname == "Lifeboats":
                    lifeboat_objs.append(o)
                elif fn == "funnel4.glb":
                    funnel4_objs.append(o)
                else:
                    group_objs[gname].append(o)

    # Remove leftover empty parent nodes so transforms are baked cleanly
    all_meshes = mesh_objects()
    # Map glTF (+X bow, +Y up, +Z stbd) -> Blender imported (+X bow, -Y stbd, +Z up)
    # Rotate +90 deg around +Z -> (+Y bow, +X stbd, +Z up) -> glTF export (-Z bow, +X stbd, +Y up)
    bake_world_transforms_and_normalize(all_meshes, math.pi / 2.0, (0.0, 0.0, -KANTLEX_DRAFT))

    # Delete all non-mesh empties left from glTF import
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # Ensure lit portholes share a clearly named emissive-ready material
    if porthole_lit_objs:
        lit_mat = bpy.data.materials.new(name="NightGlow_Porthole")
        lit_mat.use_nodes = True
        bsdf = lit_mat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.12, 0.14, 0.18, 1.0)
            bsdf.inputs["Roughness"].default_value = 0.25
            bsdf.inputs["Emission Color"].default_value = (1.0, 0.80, 0.45, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 0.0
        for o in porthole_lit_objs:
            o.data.materials.clear()
            o.data.materials.append(lit_mat)

    boats = take_boats(lifeboat_objs, davit_objs, group_objs["Deckhouses"])

    fit_funnels(group_objs)
    fit_deck_gear(group_objs)
    machinery = take_machinery(group_objs)
    seats = take_seats(group_objs)
    fittings = take_fittings(group_objs)

    drop_dock_rails(group_objs)
    masts = take_mast_gear(group_objs)

    # Join each semantic group into one clean Godot MeshInstance3D
    final_nodes = {}
    for gname, objs in group_objs.items():
        if objs:
            final_nodes[gname] = join_objects(objs, gname)

    close_strake_laps(final_nodes["Hull"])

    if porthole_lit_objs:
        final_nodes["PortholesLit"] = join_objects(porthole_lit_objs, "PortholesLit")
    if boat_deck_objs:
        final_nodes["BoatDeck"] = join_objects(boat_deck_objs, "BoatDeck")
    if funnel4_objs:
        f4 = join_objects(funnel4_objs, "Funnel4")
        smooth_curved_object(f4, 36.0)
        final_nodes["Funnel4"] = f4

    # Preserve full M6 fidelity on curved funnels, masts, hull, and deck fittings with smooth normals
    for k in ("Funnels", "Masts", "DeckFittings", "Anchors", "SternGear"):
        if k in final_nodes:
            smooth_curved_object(final_nodes[k], 38.0)

    put_seats(*seats)
    put_fittings(*fittings)
    put_machinery(*machinery)
    put_boats(*boats)
    put_mast_gear(masts)
    clean_materials_for_godot()
    return "kantlex"


def build_titanic4d():
    if not os.path.isfile(TITANIC4D_GLB):
        raise FileNotFoundError(f"Titanic-4D GLB not found: {TITANIC4D_GLB}")
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=TITANIC4D_GLB)
    bpy.context.view_layer.update()

    # Remove overlapping stern-wreck root
    for o in list(bpy.data.objects):
        if "stern-wreck" in o.name.lower():
            bpy.data.objects.remove(o, do_unlink=True)

    objs = mesh_objects()
    # Compute X bounds in Blender (stem/stern) to recenter midship
    xs = []
    for o in objs:
        for c in o.bound_box:
            xs.append((o.matrix_world @ Vector(c)).x)
    mid_x = 0.5 * (min(xs) + max(xs))
    # Shift -mid_x along X BEFORE +90 deg Z rotation => shifts along Y after rotation.
    # Easier: bake +90 deg first, then recenter Y!
    bake_world_transforms_and_normalize(objs, math.pi / 2.0, (0.0, -mid_x, -TITANIC4D_DRAFT))
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    clean_materials_for_godot()
    return "titanic4d"


def blender_to_godot_vec(v):
    # Blender (x, y, z) with export_yup=True -> glTF/Godot (x, z, -y)
    return Vector((v.x, v.z, -v.y))


def measure_and_validate(source_name):
    objs = mesh_objects()
    if not objs:
        raise RuntimeError("No mesh objects present after alignment!")

    # Measure hull dimensions strictly from hull/superstructure (excluding masts/davits/props)
    hull_objs = [o for o in objs if o.name.lower() in ("hull", "bow", "middle", "stern")]
    if not hull_objs:
        hull_objs = objs

    def bbox_godot(target_objs):
        mn = Vector((1e9, 1e9, 1e9))
        mx = Vector((-1e9, -1e9, -1e9))
        for o in target_objs:
            for v in o.data.vertices:
                gv = blender_to_godot_vec(o.matrix_world @ v.co)
                for i in range(3):
                    mn[i] = min(mn[i], gv[i])
                    mx[i] = max(mx[i], gv[i])
        return mn, mx

    hull_mn, hull_mx = bbox_godot(hull_objs)
    all_mn, all_mx = bbox_godot(objs)

    hull_length = hull_mx.z - hull_mn.z
    hull_beam = hull_mx.x - hull_mn.x

    # Validate canonical dimensions
    if not (268.6 <= hull_length <= 269.6):
        raise AssertionError(f"Hull length {hull_length:.3f}m outside 269.1 ± 0.5m!")
    if not (27.7 <= hull_beam <= 28.7):
        raise AssertionError(f"Hull beam {hull_beam:.3f}m outside 28.2 ± 0.5m!")
    if abs(hull_mn.z + hull_mx.z) > 1.0:
        raise AssertionError(f"Hull not centered midship in Z: [{hull_mn.z:.2f}, {hull_mx.z:.2f}]")
    if abs(hull_mn.y + KANTLEX_DRAFT) > 0.6:
        raise AssertionError(f"Keel Y {hull_mn.y:.2f}m inconsistent with draft -{KANTLEX_DRAFT}m")

    # Verify no stern-wreck node exists
    node_names = sorted(o.name for o in objs)
    for n in node_names:
        if "wreck" in n.lower():
            raise AssertionError(f"Unexpected wreck node still present: {n}")

    # Sample Boat Deck top surface heights along Z for collider verification
    boat_deck_samples = {}
    bd = bpy.data.objects.get("BoatDeck") or bpy.data.objects.get("bow")
    if bd:
        verts_g = [blender_to_godot_vec(bd.matrix_world @ v.co) for v in bd.data.vertices]
        for z_sample in [-75, -72, -68, -64, -60, -56, -52, -48, -44, -40, -30, -20, 0, 30, 60, 74]:
            near = [v.y for v in verts_g if abs(v.z - z_sample) < 1.0 and 16.5 < v.y < 19.5]
            if near:
                boat_deck_samples[str(z_sample)] = round(max(near), 4)

    # Sample additional exterior walkable decks strictly from deck_planks faces
    def sample_deck_band(obj, z_list, y_min, y_max, dz=1.2):
        out = {}
        if not obj:
            return out
        plank_mats = {
            i for i, m in enumerate(obj.data.materials)
            if m and m.name.lower().split(".")[0] == "deck_planks"
        }
        verts_g = []
        if plank_mats:
            seen = set()
            for p in obj.data.polygons:
                if p.material_index in plank_mats:
                    for vi in p.vertices:
                        if vi not in seen:
                            seen.add(vi)
                            verts_g.append(blender_to_godot_vec(obj.matrix_world @ obj.data.vertices[vi].co))
        else:
            verts_g = [blender_to_godot_vec(obj.matrix_world @ v.co) for v in obj.data.vertices]
        for z_s in z_list:
            near = [v.y for v in verts_g if abs(v.z - z_s) < dz and y_min < v.y < y_max]
            if near:
                out[str(z_s)] = round(max(near), 4)
        return out

    sup = bpy.data.objects.get("Superstructure")
    a_deck_samples = sample_deck_band(sup, [-74, -60, -40, -20, 0, 20, 40, 60, 72], 14.3, 15.8)
    forecastle_samples = sample_deck_band(sup, [-132, -124, -116, -108, -100, -97], 13.3, 16.2)
    fwd_well_samples = sample_deck_band(sup, [-95, -91, -86, -82], 9.8, 11.2)
    aft_well_samples = sample_deck_band(sup, [88, 92, 96, 101], 9.3, 10.4)
    poop_deck_samples = sample_deck_band(sup, [104, 110, 118, 124, 130, 133], 12.5, 14.2)

    crows_nest_floor_y = 27.60
    masts_obj = bpy.data.objects.get("Masts")
    if masts_obj:
        nest_mat_idx = [i for i, m in enumerate(masts_obj.data.materials) if m and "nest_white" in m.name.lower()]
        if nest_mat_idx:
            nest_ys = []
            for p in masts_obj.data.polygons:
                if p.material_index in nest_mat_idx:
                    for vi in p.vertices:
                        nest_ys.append(blender_to_godot_vec(masts_obj.matrix_world @ masts_obj.data.vertices[vi].co).y)
            if nest_ys:
                crows_nest_floor_y = round(min(nest_ys), 4)

    total_tris = 0
    per_node = {}
    for o in objs:
        o.data.calc_loop_triangles()
        t = len(o.data.loop_triangles)
        total_tris += t
        per_node[o.name] = {
            "triangles": t,
            "materials": [m.name for m in o.data.materials if m],
        }

    report = {
        "source": source_name,
        "hull_length_m": round(hull_length, 3),
        "hull_beam_m": round(hull_beam, 3),
        "hull_min_godot": [round(v, 3) for v in hull_mn],
        "hull_max_godot": [round(v, 3) for v in hull_mx],
        "all_min_godot": [round(v, 3) for v in all_mn],
        "all_max_godot": [round(v, 3) for v in all_mx],
        "total_triangles": total_tris,
        "node_count": len(node_names),
        "nodes": node_names,
        "per_node": per_node,
        "boat_deck_top_y_by_z": boat_deck_samples,
        "a_deck_top_y_by_z": a_deck_samples,
        "forecastle_top_y_by_z": forecastle_samples,
        "fwd_well_top_y_by_z": fwd_well_samples,
        "aft_well_top_y_by_z": aft_well_samples,
        "poop_deck_top_y_by_z": poop_deck_samples,
        "crows_nest_floor_y": crows_nest_floor_y,
    }
    return report


def main():
    args = parse_args()
    os.makedirs(os.path.dirname(args.out), exist_ok=True)

    if args.source == "kantlex":
        src = build_kantlex()
    else:
        src = build_titanic4d()

    report = measure_and_validate(src)

    # Only the lifeboats' planks carry colours, a shadow under each land. See lifeboats.py.
    for mesh in bpy.data.meshes:
        for layer in [c for c in mesh.color_attributes if c.name != "Shade"]:
            mesh.color_attributes.remove(layer)
    bpy.ops.export_scene.gltf(
        export_vertex_color="ACTIVE",
        filepath=args.out,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_draco_mesh_compression_enable=False,
    )

    if not os.path.isfile(args.out) or os.path.getsize(args.out) < 10000:
        raise RuntimeError(f"Export failed or produced tiny GLB: {args.out}")

    report["output_glb_bytes"] = os.path.getsize(args.out)
    with open(args.report, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print(
        f"[align_exterior_model] OK source={src} len={report['hull_length_m']}m "
        f"beam={report['hull_beam_m']}m nodes={report['node_count']} "
        f"tris={report['total_triangles']} size={report['output_glb_bytes'] // 1024} KiB"
    )


if __name__ == "__main__":
    main()
